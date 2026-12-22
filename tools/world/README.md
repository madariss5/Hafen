# Hafenkurve: merged real-map import (development branch)

This branch is the conversion/streaming layer, **not an imported CARLA map**.
The old playable world in main is not removed until we have the actual map
assets, connected roads, collisions and an Android smoke test.

## Planned source regions

| Source region | Role |
|---|---|
| Town01, Town02 | small towns |
| Town03, Town05 | urban districts |
| Town04 | mountain town and motorway |
| Town06 | motorway |
| Town07 | rural area |
| Town10 | coast city |
| Town12, Town13 | two large metropolitan regions (100 km² each) |
| Town15 | university district |

Sources: [CARLA](https://github.com/carla-simulator/carla),
[map catalogue](https://carla.readthedocs.io/en/latest/catalogue/),
[Town12](https://carla.readthedocs.io/en/latest/map_town12/),
[Town13](https://carla.readthedocs.io/en/0.9.15/map_town13/).
CARLA-specific assets are CC-BY according to the project's README, but each
actual export and its dependencies still need a license/attribution review.
Do not use Unreal-only third-party content or redistribute the Unreal engine.
Do not mark a region reviewed before the actual source assets have been
checked. Do not copy a proprietary game's map.

The official CARLA map assets are Unreal levels with many placed assets,
not ready-to-import Godot GLBs. An appropriate CARLA/Unreal editor export is
required; the editor and those exported bytes are not bundled in this repo.
See [CARLA export discussion](https://github.com/carla-simulator/carla/discussions/6000).
A road-only OpenDRIVE XODR is useful metadata but does not contain buildings
or terrain meshes.

## Export and bake

1. Export actual licensed visual geometry/materials and a separate simplified
   static collision mesh for each cell from the source level (GLB or FBX).
   Retain CC-BY credits, source version, hashes and any third-party notices.
2. Use metres, Y-up, consistent axes and the same origin for visual and
   collision. Choose about 450–512m square cells after splitting the large
   source tiles. Visually check textures, building scale, wheel contact and
   road seams. Avoid saving the entire 200+ km² as one mesh.
   The Blender splitter automates cell clipping for a pre-exported map
   and its simplified collision source:
   ```sh
   blender -b --python-exit-code 1 --python tools/world/split_tiles.py -- \
     exported_map.fbx exported_collision.fbx /path/to/empty/output --size 500
   ```
   It preserves metre-space placement, clips cross-boundary geometry and
   emits matching GLB cells plus a hash/coordinate roster. Inspect custom
   normals, materials and vegetation after export; this is not an Unreal
   level extractor.
3. Put the reviewed sources under `res://assets/world/<region>/` only after
   approval. Import into Godot. Bake a tile with dedicated collision:
   ```sh
   godot --headless --editor --path . --import
   godot --headless --path . --script res://tools/world/bake_tile.gd -- \
     res://assets/world/Town12/cell000.glb \
     res://assets/world/Town12/cell000_collision.glb \
     res://assets/world/Town12/cell000.tscn
   ```
4. Export or sample the road polylines from the source OpenDRIVE, including
   elevation, with the **same coordinate transform** as the meshes.
   Author real connector roads between city boundaries, as their own
   reviewed tiles. Do not just teleport to another town or join random
   roads that are not physically connected.

## Assemble placements once the exports exist

`assemble.py` accepts a JSON specification with version 1 and a list
`regions`. Each region has `id`, `offset` (x,y,z in m), `yaw_deg`,
`license`, `source_url`, `credit`, `reviewed`, `tiles`, `roads`, and
`landmarks`. Each tile has an id, project-relative `scene`, local
`origin`, local XZ `bounds` [minX,minZ,maxX,maxZ], optional local yaw,
scene SHA-256, and a `dependencies` object mapping res paths to verified
SHA-256 hashes. Road lines are arrays of [x,y,z] points, landmarks include
name, position and yaw_deg.

A connector is a region with an exported geometry tile and roads. The
top-level `links` list names pairs of connected road ends via
`a`, `b`, `road_a`, `road_b`, `end_a`, `end_b` (start or end).
The assembler rejects road-end gaps over 2 m (including elevation), missing
towns, unreviewed sources, incomplete scene rosters, missing dependencies and
disconnected regions. This is a data integrity check; it does not prove a
mesh seam, licensing or actual driveability.

```sh
python3 tools/world/assemble.py /path/to/actual_exports.json --project . \
  --output assets/world/combined/manifest.json
```

The default validation requires all eleven requested CARLA regions.
The opt-out `require_all_carla_towns: false` is intended for small
development/fixture packs only; do not present them as the combined world.

## Runtime and integration checkpoint

`WorldTileStream` consumes the validated pack. It loads the spawn area
before letting the car move, then streams scenes asynchronously within a
550 m distance of tile bounds, retains a hysteresis margin to 850 m,
limits concurrent loads to two, installs at most one per tick and releases
far geometry/collision. The initial limits are tunable and need Adreno
840 device measurements; they do not prove 120 FPS.

Before replacing `HarborWorld`, wire the real pack's paths into the game
spawn, reset, parking, map bounds, navigation and traffic. Freeze the car
until nearby collision is ready on new spawn/fast travel; remove the fixed
legacy +/-1140 m x +/-900 m reset limits and replace them with pack
coverage; use region road graph instead of the legacy tiny-city paths.
Verify the actual driving surface and terrain on each seam, then remove
the legacy world in its own commit. No placeholder tile or test fixture
is activated in the game.

## Local validation

```sh
python3 -m unittest discover -s tools/world -p 'test_*.py'
godot --headless --editor --path . --import
godot --headless --path . --script res://tools/world/stream_smoke.gd
```

The tiny collision-only fixture scenes are strictly for automated tests
and are not part of gameplay. Real map data is a pending prerequisite.
