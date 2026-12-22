#!/usr/bin/env python3
"""Vendor a finite selection of CC0 Poly Haven 4K material sets before export.

No APK modification or arbitrary minimum APK size. All image files are normal
Godot imports, which mobile_imports.py converts into GPU-compressed textures.
"""
from io import BytesIO
from pathlib import Path
import hashlib
import json
import shutil

from PIL import Image
from high_quality_assets import get

ROOT = Path(__file__).resolve().parents[1]
# These exact assets were previously downloaded successfully for Hafenkurve.
SETS = {
    "road": ("asphalt_01", "asphalt_02"),
    "walk": ("brick_pavement", "brick_pavement_02"),
    "wall": ("brick_wall_005", "brick_wall_006"),
}
CHANNELS = (("diff", "albedo"), ("nor_gl", "normal"), ("rough", "roughness"))


def entries(node):
    if isinstance(node, dict):
        if isinstance(node.get("url"), str):
            yield node
        else:
            for child in node.values():
                yield from entries(child)


def source_entry(meta, channel):
    candidates = [
        item for item in entries(meta)
        if f"_{channel}_4k." in item["url"].lower()
        and item["url"].lower().endswith((".png", ".jpg"))
    ]
    preferred = ".png" if channel == "nor_gl" else ".jpg"
    candidates.sort(key=lambda e: (not e["url"].lower().endswith(preferred), e["url"]))
    if not candidates:
        raise ValueError(f"No 4K {channel} image")
    return candidates[0]


def build_set(slug, destination, fetch=get):
    metadata = json.loads(fetch("https://api.polyhaven.com/files/" + slug))
    temporary = destination / (".pending-" + slug)
    temporary.mkdir(exist_ok=True)
    try:
        for channel, suffix in CHANNELS:
            entry = source_entry(metadata, channel)
            data = fetch(entry["url"])
            if entry.get("md5") and hashlib.md5(data).hexdigest() != entry["md5"]:
                raise ValueError("Source checksum differs")
            with Image.open(BytesIO(data)) as original:
                if max(original.size) != 4096 or min(original.size) <= 0:
                    raise ValueError(f"Unexpected image dimensions {original.size}")
                image = original.convert("L" if suffix == "roughness" else "RGB")
                image.save(temporary / f"{slug}_{suffix}.png")
        # Commit a set only when all three images are verified and decoded.
        for _, suffix in CHANNELS:
            name = f"{slug}_{suffix}.png"
            (temporary / name).replace(destination / name)
    finally:
        shutil.rmtree(temporary, ignore_errors=True)


def main():
    destination = ROOT / "assets/streets"
    destination.mkdir(parents=True, exist_ok=True)
    manifest = []
    for kind, slugs in SETS.items():
        for slug in slugs:
            try:
                build_set(slug, destination)
            except Exception as exc:
                # The optional workshop choices must never make the core game
                # unexportable when a remote asset source is temporarily down.
                print("Optional street material unavailable:", slug, exc, flush=True)
                continue
            manifest.append([kind, slug])
            print("4K imported material", kind, slug, flush=True)
    temporary = destination / "index.json.tmp"
    temporary.write_text(json.dumps(manifest) + "\n")
    temporary.replace(destination / "index.json")
    print("SURFACES", len(manifest), "optional 4K sets prepared before export", flush=True)


if __name__ == "__main__":
    main()
