#!/usr/bin/env python3
"""Reject Android packages with missing Godot bootstrap data or altered assets."""
import argparse
from collections import Counter
import json
from pathlib import Path
import re
import sys
import zipfile

# Deliberate safety budget, not an Android platform limit. Large worlds belong
# in independent resource packs, not padding in the application's base APK.
MAX_APK_BYTES = 1_500_000_000


def ensure(condition, message):
    if not condition:
        raise ValueError(message)


def verify_resource(z, names, name):
    """Check that the original file or its exported remap resolves in the APK."""
    if name in names:
        ensure(z.getinfo(name).file_size > 0, f"Empty resource: {name}")
        return
    configs = [name + ending for ending in (".remap", ".import") if name + ending in names]
    ensure(configs, f"Missing export resource: {name}")
    targets = []
    for config in configs:
        data = z.read(config).decode("utf-8")
        targets.extend(re.findall(r'^path(?:\.[\w]+)?="res://([^"]+)"', data, re.M))
    ensure(targets, f"No remap destination: {name}")
    ensure(any("assets/" + target in names and z.getinfo("assets/" + target).file_size > 0
               for target in targets), f"Missing exported remap destination: {name} -> {targets}")


def verify(path, reference=None, max_bytes=MAX_APK_BYTES):
    size = path.stat().st_size
    ensure(0 < size <= max_bytes, f"APK is outside safety budget ({size} > {max_bytes} bytes)")
    with zipfile.ZipFile(path) as z:
        counts = Counter(z.namelist())
        ensure(not any(n > 1 for n in counts.values()), "Duplicate ZIP entries in APK")
        names = set(counts)
        for required in ("AndroidManifest.xml", "assets/project.binary", "lib/arm64-v8a/libgodot_android.so"):
            ensure(required in names, f"Missing Android bootstrap entry: {required}")
            ensure(z.getinfo(required).file_size > 0, f"Empty Android bootstrap entry: {required}")
        # Reading the complete binary also checks its ZIP CRC.
        info = z.getinfo("assets/project.binary")
        ensure(8 <= info.file_size < 8 * 1024 * 1024, "Invalid project.binary size")
        project = z.read(info)
        ensure(project.startswith(b"ECFG"), "Invalid Godot project.binary header")
        ensure(b"application/run/main_scene" in project, "No main scene configured in exported project")
        verify_resource(z, names, "assets/main.tscn")
        verify_resource(z, names, "assets/scripts/game.gd")
        # No offset, compressed entry or extraction size may approach signed
        # 32-bit boundaries; those paths can differ across Android devices.
        for entry in z.infolist():
            ensure(max(entry.header_offset, entry.file_size, entry.compress_size) < 0x7fffffff,
                   f"Oversized entry: {entry.filename}")
        index = "assets/assets/streets/index.json"
        ensure(index in names, "Missing street material manifest (empty is permitted)")
        if index in names:
            sets = json.loads(z.read(index))
            ensure(isinstance(sets, list), "Invalid street manifest")
            seen = set()
            for item in sets:
                ensure(isinstance(item, list) and len(item) == 2, "Invalid material set")
                kind, slug = item
                ensure(kind in ("road", "walk", "wall") and isinstance(slug, str)
                       and re.fullmatch(r"[a-zA-Z_][a-zA-Z0-9_]*", slug), "Invalid material ID")
                ensure(slug not in seen, "Duplicate material ID")
                seen.add(slug)
                for suffix in ("albedo", "normal", "roughness"):
                    verify_resource(z, names, f"assets/assets/streets/{slug}_{suffix}.png")
        assets = {e.filename: (e.file_size, e.CRC) for e in z.infolist()
                  if e.filename.startswith("assets/")}
        if reference is not None:
            with zipfile.ZipFile(reference) as ref:
                original = {e.filename: (e.file_size, e.CRC) for e in ref.infolist()
                            if e.filename.startswith("assets/")}
            ensure(original == assets, "Project data changed during APK alignment/signing")
    print(f"APK BOOT DATA OK: {size} bytes, {len(assets)} Godot asset entries", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk", type=Path)
    parser.add_argument("--reference", type=Path)
    args = parser.parse_args()
    try:
        verify(args.apk, args.reference)
    except (ValueError, OSError, zipfile.BadZipFile, UnicodeError) as exc:
        print("APK BOOT DATA FAILED:", exc, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
