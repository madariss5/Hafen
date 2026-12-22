#!/usr/bin/env python3
"""Merge exported, licensed town tiles, never download or invent geometry."""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path

TOWNS = ("Town01", "Town02", "Town03", "Town04", "Town05", "Town06",
         "Town07", "Town10", "Town12", "Town13", "Town15")


def fail(message):
    raise ValueError(message)


def numbers(value, size, label):
    if not isinstance(value, list) or len(value) != size:
        fail(f"{label}: expected {size} numbers")
    if any(type(n) not in (int, float) or not math.isfinite(n) for n in value):
        fail(f"{label}: non-finite coordinates")
    return [float(n) for n in value]


def point(value, shift, yaw):
    x, y, z = numbers(value, 3, "point")
    a = math.radians(yaw)
    return [math.cos(a)*x + math.sin(a)*z + shift[0], y+shift[1],
            -math.sin(a)*x + math.cos(a)*z + shift[2]]


def sha(path):
    digest = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024*1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def assemble(spec, project):
    if spec.get("version") != 1:
        fail("unsupported input version")
    regions = spec.get("regions")
    if not isinstance(regions, list) or not regions:
        fail("no region exports")
    tiles, roads, landmarks, provenance, parking_spots = [], [], [], [], []
    ids, paths, by_region = set(), set(), {}
    project = project.resolve()
    for region in regions:
        ident = region["id"]
        if ident in by_region or not ident:
            fail(f"duplicate region {ident}")
        if not region.get("license") or not region.get("source_url") or not region.get("credit"):
            fail(f"{ident}: asset license, source and credit required")
        if region.get("reviewed") is not True:
            fail(f"{ident}: explicit per-region rights review required")
        shift = numbers(region["offset"], 3, ident)
        yaw = float(region.get("yaw_deg", 0))
        if not math.isfinite(yaw):
            fail(f"{ident}: invalid rotation")
        town_tiles = region.get("tiles", [])
        if not town_tiles:
            fail(f"{ident}: no exported tiles")
        for tile in town_tiles:
            id_ = ident+"/"+str(tile["id"])
            scene = tile["scene"]
            if id_ in ids or scene in paths:
                fail(f"{id_}: duplicate tile or scene")
            if not scene.startswith("res://assets/world/") or not scene.endswith(".tscn"):
                fail(f"{id_}: expected baked Godot tile scene")
            path = (project/scene[6:]).resolve()
            if not path.is_relative_to(project/"assets/world") or not path.is_file():
                fail(f"{id_}: scene missing or escapes world directory")
            if sha(path) != tile.get("sha256"):
                fail(f"{id_}: scene digest mismatch")
            # Full dependencies (GLB, texture and mesh files) must also be listed
            # and hashed; scene text by itself does not prove asset integrity.
            deps = tile.get("dependencies")
            if not isinstance(deps, dict) or not deps:
                fail(f"{id_}: no dependency hash roster")
            for name, digest in deps.items():
                if not name.startswith("res://assets/world/"):
                    fail(f"{id_}: unexpected dependency {name}")
                dep = (project/name[6:]).resolve()
                if not dep.is_relative_to(project/"assets/world") or not dep.is_file() or sha(dep)!=digest:
                    fail(f"{id_}: missing or changed dependency {name}")
            x0,z0,x1,z1 = numbers(tile["bounds"],4,id_)
            if x1<=x0 or z1<=z0 or max(x1-x0,z1-z0)>512:
                fail(f"{id_}: tiles must have positive bounds and be at most 512m across")
            # For a text Godot scene, reject omitted direct world dependencies.
            # The roster must still include transitive GLB/texture dependencies
            # from the exporter, not just these directly visible references.
            refs = re.findall(r'\[ext_resource[^\]]*\bpath="([^"]+)"', path.read_text())
            if any(ref not in deps for ref in refs):
                fail(f"{id_}: scene references an unlisted dependency")
            tile_yaw = float(tile.get("yaw_deg",0))
            if not math.isfinite(tile_yaw):
                fail(f"{id_}: invalid tile rotation")
            corners = [point([x,0,z],shift,yaw) for x in (x0,x1) for z in (z0,z1)]
            ids.add(id_)
            paths.add(scene)
            tiles.append(dict(id=id_, scene=scene, origin=point(tile["origin"],shift,yaw),
                              yaw_deg=yaw+tile_yaw,
                              bounds=[min(p[0] for p in corners),min(p[2] for p in corners),
                                      max(p[0] for p in corners),max(p[2] for p in corners)]))
        rlines=[]
        for line in region.get("roads",[]):
            if len(line)<2:
                fail(f"{ident}: short road line")
            converted=[point(p,shift,yaw) for p in line]
            road=dict(region=ident, points=converted)
            roads.append(road)
            rlines.append(converted)
        if not rlines:
            fail(f"{ident}: no road geometry metadata")
        by_region[ident]=rlines
        for lm in region.get("landmarks",[]):
            landmarks.append(dict(name=lm["name"],position=point(lm["position"],shift,yaw),
                                  yaw_deg=float(lm.get("yaw_deg",0))+yaw,region=ident))
        for spot in region.get("parking_spots",[]):
            p=point(spot,shift,yaw)
            if not any(t["bounds"][0]<=p[0]<=t["bounds"][2] and t["bounds"][1]<=p[2]<=t["bounds"][3]
                       for t in tiles if t["id"].startswith(ident+"/")):
                fail(f"{ident}: parking spot outside tile coverage")
            parking_spots.append(p)
        provenance.append({k:region[k] for k in ("id","license","source_url","credit")})
    # Explicit inter-region roads must already exist as exported scenes.
    # A connector can be a region of its own; its endpoints must join both
    # sides within 2m (including elevation).
    connected={name:set() for name in by_region}
    for link in spec.get("links",[]):
        a,b=link["a"],link["b"]
        if a==b or a not in by_region or b not in by_region:
            fail("invalid connector")
        ia,ib=link["road_a"],link["road_b"]
        if (type(ia) is not int or type(ib) is not int or not 0<=ia<len(by_region[a])
            or not 0<=ib<len(by_region[b]) or link["end_a"] not in ("start","end")
            or link["end_b"] not in ("start","end")):
            fail("invalid connector endpoint")
        pa=by_region[a][ia][0 if link["end_a"]=="start" else -1]
        pb=by_region[b][ib][0 if link["end_b"]=="start" else -1]
        if math.dist(pa,pb)>2.0:
            fail(f"unconnected road ends {a} -> {b}: {math.dist(pa,pb):.1f}m")
        connected[a].add(b)
        connected[b].add(a)
    reached=set()
    queue=[next(iter(by_region))]
    while queue:
        node=queue.pop()
        if node in reached:
            continue
        reached.add(node)
        queue.extend(connected[node]-reached)
    if reached!=set(by_region):
        fail(f"disconnected regions: {sorted(set(by_region)-reached)}")
    if spec.get("require_all_carla_towns",True):
        missing=set(TOWNS)-set(by_region)
        if missing:
            fail(f"missing requested CARLA exports: {sorted(missing)}")
        no_spawns=set(TOWNS)-{item["region"] for item in landmarks}
        if no_spawns:
            fail(f"missing reviewed spawn positions: {sorted(no_spawns)}")
    if not landmarks:
        fail("pack needs at least one named road spawn")
    for item in landmarks:
        x,_,z=item["position"]
        if not any(t["bounds"][0]<=x<=t["bounds"][2] and t["bounds"][1]<=z<=t["bounds"][3]
                   for t in tiles if t["id"].startswith(item["region"]+"/")):
            fail(f"landmark outside tile coverage: {item['name']}")
    return dict(version=1, tiles=tiles, roads=roads, landmarks=landmarks, provenance=provenance, parking_spots=parking_spots)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("spec",type=Path)
    parser.add_argument("--project",type=Path,default=Path("."))
    parser.add_argument("--output",type=Path,required=True)
    arg=parser.parse_args()
    result=assemble(json.loads(arg.spec.read_text()),arg.project)
    # Only publish after every validation succeeds.
    temporary=arg.output.with_suffix(arg.output.suffix+".tmp")
    arg.output.parent.mkdir(parents=True,exist_ok=True)
    temporary.write_text(json.dumps(result,indent=2,allow_nan=False)+"\n")
    temporary.replace(arg.output)
    print(f"WORLD PACK VALIDATED: {len(result['tiles'])} tiles, {len(result['roads'])} roads, "
          f"{len(result['provenance'])} regions")

if __name__=="__main__":
    main()
