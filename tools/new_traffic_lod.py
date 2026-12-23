"""Generate separate traffic meshes; never modify playable GLBs."""
from pathlib import Path
import bpy

source = Path("assets/new_cars")
dest = Path("assets/new_traffic")
dest.mkdir(exist_ok=True)
names = ("1999_bmw_m3_e36_coupe", "nissan_skyline_r32_gt-r", "nissan_skyline_r34_gt-r")

def triangles(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)

for name in names:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str((source / (name + ".glb")).resolve()))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    before = sum(triangles(o) for o in meshes)
    if not before:
        raise RuntimeError("Empty traffic model: " + name)
    # Budget total geometry rather than applying the same ratio to every car.
    eligible = [o for o in meshes if triangles(o) >= 500 and not o.data.shape_keys
                and not any(m.type == "ARMATURE" for m in o.modifiers)]
    reducible = sum(triangles(o) for o in eligible)
    fixed = before - reducible
    budget = 12000
    ratio = max(0.12, min(0.45, (budget - fixed) / max(1, reducible)))
    for obj in eligible:
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        if obj.data.users > 1:
            obj.data = obj.data.copy()
        mod = obj.modifiers.new("Traffic reduction", "DECIMATE")
        mod.ratio = ratio
        bpy.ops.object.modifier_apply(modifier=mod.name)
        obj.select_set(False)
    after = sum(triangles(o) for o in meshes)
    out = dest / (name + ".glb")
    bpy.ops.export_scene.gltf(filepath=str(out.resolve()), export_format="GLB", export_animations=False)
    if after > before:
        raise RuntimeError("Traffic mesh reduction increased triangle count: " + name)
    if not out.is_file() or after <= 0:
        raise RuntimeError("Traffic export failed: " + name)
    print(f"TRAFFIC LOD {name}: {before} -> {after} triangles; target={budget}, protected={fixed}, ratio={ratio:.3f}")
    if after > budget:
        print(f"TRAFFIC LOD WARNING {name}: protected geometry or decimation limits exceed target")
