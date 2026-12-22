"""Blender 4.x: split an already exported real map and its collision scene.

Run:
  blender -b --python-exit-code 1 --python tools/world/split_tiles.py -- \
    world.fbx simplified_collision.fbx output_dir --size 500

Preserves scene transforms, materials/UVs and mesh instances contained inside
a cell. Spanning meshes are clipped at cell edges, not stretched or copied
whole into neighbouring cells. Input must use Blender metres, Z-up and the
same coordinates for visual/collision. No external files are downloaded.
"""
import argparse
import hashlib
import json
import math
import sys
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix, Vector


def digest(path):
    result=hashlib.sha256()
    with Path(path).open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024*1024),b""):
            result.update(chunk)
    return result.hexdigest()


def read_source(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    suffix=path.suffix.lower()
    if suffix==".blend":
        bpy.ops.wm.open_mainfile(filepath=str(path))
    elif suffix==".fbx":
        bpy.ops.import_scene.fbx(filepath=str(path))
    elif suffix in (".glb",".gltf"):
        bpy.ops.import_scene.gltf(filepath=str(path))
    else:
        raise ValueError(f"unsupported source {suffix}")
    if bpy.context.scene.unit_settings.scale_length != 1.0:
        raise ValueError("normalize source to one metre per Blender unit")


def collect(size):
    graph=bpy.context.evaluated_depsgraph_get()
    cells={}
    meshes={}
    for instance in graph.object_instances:
        obj=instance.object
        if obj.type!="MESH" or obj.hide_render:
            continue
        matrix=instance.matrix_world.copy()
        mesh=meshes.get(obj.name)
        if mesh is None:
            mesh=bpy.data.meshes.new_from_object(obj,preserve_all_data_layers=True,depsgraph=graph)
            meshes[obj.name]=mesh
        if not mesh.polygons:
            continue
        corners=[matrix@Vector(p) for p in obj.bound_box]
        lo=[min(p[i] for p in corners) for i in range(2)]
        hi=[max(p[i] for p in corners) for i in range(2)]
        first=[math.floor(x/size) for x in lo]
        last=[max(first[i],math.floor((hi[i]-1e-6)/size)) for i in range(2)]
        shared=first==last
        for x in range(first[0],last[0]+1):
            for y in range(first[1],last[1]+1):
                cells.setdefault((x,y),[]).append((mesh,matrix,shared))
    return cells,meshes


def clipped(mesh,matrix,origin,size):
    bm=bmesh.new()
    bm.from_mesh(mesh)
    bm.transform(matrix)
    bounds=[((origin.x,0,0),(-1,0,0)),((origin.x+size,0,0),(1,0,0)),
            ((0,origin.y,0),(0,-1,0)),((0,origin.y+size,0),(0,1,0))]
    for co,normal in bounds:
        bmesh.ops.bisect_plane(bm,geom=list(bm.verts)+list(bm.edges)+list(bm.faces),
                              dist=1e-6,plane_co=co,plane_no=normal,clear_outer=True)
        if not bm.faces:
            bm.free()
            return None
    bm.transform(Matrix.Translation(-origin))
    bm.normal_update()
    out=bpy.data.meshes.new("TileClip")
    for mat in mesh.materials:
        out.materials.append(mat)
    bm.to_mesh(out)
    bm.free()
    out.update()
    return out


def export_source(path,output,size,kind):
    read_source(path)
    cells,_=collect(size)
    result={}
    if not cells:
        raise ValueError(f"{path}: no mesh geometry")
    for (x,y),items in sorted(cells.items()):
        origin=Vector((x*size,y*size,0))
        created=[]
        copied=[]
        bpy.ops.object.select_all(action="DESELECT")
        for mesh,matrix,inside in items:
            if inside:
                tile_mesh=mesh
                transform=Matrix.Translation(-origin)@matrix
            else:
                tile_mesh=clipped(mesh,matrix,origin,size)
                if tile_mesh is None:
                    continue
                copied.append(tile_mesh)
                transform=Matrix.Identity(4)
            obj=bpy.data.objects.new("TileObject",tile_mesh)
            bpy.context.scene.collection.objects.link(obj)
            obj.matrix_world=transform
            obj.select_set(True)
            created.append(obj)
        if created:
            bpy.context.view_layer.objects.active=created[0]
            filename=f"{x}_{y}_{kind}.glb"
            bpy.ops.export_scene.gltf(filepath=str(output/filename),export_format="GLB",
                                      use_selection=True,export_yup=True)
            result[(x,y)]={"file":filename,"sha256":digest(output/filename)}
        for obj in created:
            bpy.data.objects.remove(obj,do_unlink=True)
        for mesh in copied:
            bpy.data.meshes.remove(mesh)
    return result


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("visual",type=Path)
    parser.add_argument("collision",type=Path)
    parser.add_argument("output",type=Path)
    parser.add_argument("--size",type=int,default=500)
    args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    if not 128<=args.size<=512:
        raise ValueError("tile size must be 128–512m")
    visual,collision=args.visual.resolve(),args.collision.resolve()
    output=args.output.resolve()
    if output.exists() and any(output.iterdir()):
        raise ValueError("output must be an empty directory")
    output.mkdir(parents=True,exist_ok=True)
    source_hashes={"visual":digest(visual),"collision":digest(collision)}
    visuals=export_source(visual,output,args.size,"visual")
    solids=export_source(collision,output,args.size,"collision")
    if set(visuals)!=set(solids):
        raise ValueError("visual/collision coverage differs; review missing cells: "
                         f"visual-only={sorted(set(visuals)-set(solids))}, "
                         f"collision-only={sorted(set(solids)-set(visuals))}")
    entries=[]
    for (x,y) in sorted(visuals):
        # Blender Z-up to glTF/Godot Y-up: (X,Y,Z) -> (X,Z,-Y).
        x0,y0=x*args.size,y*args.size
        entries.append({"id":f"{x}_{y}","origin":[x0,0,-y0],
                        "bounds":[x0,-y0-args.size,x0+args.size,-y0],
                        "visual":visuals[x,y],"collision":solids[x,y]})
    (output/"exported_tiles.json").write_text(json.dumps({"version":1,"size":args.size,
        "source_sha256":source_hashes,"tiles":entries},indent=2)+"\n")
    print(f"WORLD SPLIT OK: {len(entries)} cells, {args.size}m")

if __name__=="__main__":
    main()
