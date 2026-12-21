"""Copyright: Hafenkurve import pipeline. Source and license receipts in assets credits."""
import bpy, sys, math
from mathutils import Vector, Matrix
from pathlib import Path
src=Path(sys.argv[-2]); dst=Path(sys.argv[-1]); dst.mkdir(parents=True,exist_ok=True)
def reset(): bpy.ops.wm.read_factory_settings(use_empty=True)
def activate(o):
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True); bpy.context.view_layer.objects.active=o
def set_alpha(m):
    if hasattr(m,'surface_render_method'):m.surface_render_method='DITHERED'
    else:m.blend_method='BLEND'
def material(name,color,metal=0,rough=.45,alpha=1):
    m=bpy.data.materials.new(name);m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value=(*color,1)
    p.inputs['Metallic'].default_value=metal
    p.inputs['Roughness'].default_value=rough
    p.inputs['Alpha'].default_value=alpha
    if alpha<1:
        set_alpha(m)
    if 'Paint 1' in name:
        p.inputs['Coat Weight'].default_value=.85
        p.inputs['Coat Roughness'].default_value=.13
    if any(k in name for k in ('Brakelight','Headlight','Indicator')):
        p.inputs['Emission Color'].default_value=(*color,1)
        p.inputs['Emission Strength'].default_value=.3
    return m
def empty(name,position):
    o=bpy.data.objects.new(name,None); bpy.context.collection.objects.link(o);o.location=position
    return o
def parent(o,p):
    mw=o.matrix_world.copy();o.parent=p;bpy.context.view_layer.update();o.matrix_world=mw
def join(objs,name):
    if not objs:return None
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0]
    bpy.ops.object.join();o=bpy.context.object;o.name=name
    return o
def export(name):
    bpy.ops.export_scene.gltf(filepath=str(dst/(name+'.glb')),export_format='GLB',export_animations=False,export_cameras=False,export_lights=False)
def spectral():
    reset();bpy.ops.import_scene.gltf(filepath=str(src/'spectral.glb'))
    # Bake the source pose. Front +X becomes Blender -Y (Godot +Z).
    rot=Matrix.Rotation(-math.pi/2,4,'Z')
    meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
    data=[(o,rot@o.matrix_world.copy()) for o in meshes]
    for o,mw in data:
        o.parent=None;o.animation_data_clear();o.matrix_world=mw
    for o in list(bpy.context.scene.objects):
        if o.type!='MESH':bpy.data.objects.remove(o,do_unlink=True)
    bpy.context.view_layer.update()
    # Group motorized wheels using original tire pivots. Preserve caliper meshes
    # separately from rotating tire/rim groups where possible.
    for axle in ['Front','Rear']:
        for side in ['Left','Right']:
            prefix=f'{axle}_{side}_'
            tire=bpy.data.objects[prefix+'Tire']
            pivot=tire.matrix_world.translation.copy()
            group=empty('Wheel'+axle+('L' if pivot.x>0 else 'R'),pivot)
            objs=[o for o in meshes if o.name.startswith(prefix)]
            # Join by group to reduce draw overhead; retain material surfaces.
            for o in objs: meshes.remove(o)
            o=join(objs,prefix+'Assembly');parent(o,group)
    # Label side-specific original lamp materials. Keep glass transparent.
    for o in meshes:
        n=o.name
        for sl in o.material_slots:
            m=sl.material
            if not m:continue
            if ('Indicator Amber' in m.name and ('Tail_Light_Accent' in n or 'Indicator' in n or 'Signal' in n)) or (n.startswith('Headlight_LED') and n.endswith('_3')):
                new=m.copy();new.name='Indicator'+('L' if o.matrix_world.translation.x>0 else 'R');sl.material=new
                p=new.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(.65,.18,.012,1);p.inputs['Emission Color'].default_value=(.85,.22,.01,1)
            elif 'Tail Lamp Red' in m.name: m.name='Brakelight'
            elif 'Headlamp White' in m.name:m.name='Headlight'
            elif 'Spectral Blue' in m.name:m.name='Paint 1 Spectral Blue'
            elif 'Smoked Smart Glass' in m.name:
                p=m.node_tree.nodes.get('Principled BSDF')
                p.inputs['Transmission Weight'].default_value=0
                p.inputs['Alpha'].default_value=.42
                set_alpha(m)
    join(meshes,'Coachwork_and_cockpit')
    export('spectral_rs')
def classic():
    reset();bpy.ops.import_scene.fbx(filepath=str(src/'body.fbx'))
    body=next(o for o in bpy.context.scene.objects if o.type=='MESH')
    # The source contains a fully modeled engine compartment below the closed hood.
    # It intersects the hood after decimation. This game currently has a fixed hood.
    import bmesh
    bm=bmesh.new();bm.from_mesh(body.data)
    hidden={i for i,m in enumerate(body.data.materials) if m and m.name in ('engine_room','engine')}
    bmesh.ops.delete(bm,geom=[f for f in bm.faces if f.material_index in hidden],context='FACES')
    bm.to_mesh(body.data);bm.free()
    body.data.update()
    def palette(n):
        low=n.lower()
        if 'paint_w_stripes' in low or low=='paint':return ('Paint 1 Classic',(.19,.035,.012),.43,.25,1)
        if 'rear_lights' in low:return ('RearTurnBase',(.45,.009,.006),.2,.23,1)
        if 'b-light' in low or 'red_reflect' in low or 'plastic_red' in low:return ('Brakelight',(.45,.009,.006),.2,.23,1)
        if 'head_lights' in low:return ('Headlight',(.75,.8,.83),.2,.19,1)
        if 'yellowglass' in low or 'park_light' in low:return ('Indicator',(.76,.19,.014),.2,.22,1)
        if 'reverse_light' in low or 'blight_withe' in low:return ('ReverseLens',(.65,.7,.73),.15,.22,1)
        if 'lisenceplate' in low:return ('PlateBacking',(.08,.08,.08),.15,.52,1)
        if 'glass' in low or 'windshield' in low:return ('Window',(.09,.13,.16),.15,.15,.3)
        if any(s in low for s in ('chrome','mirror','alumin','metal','exhaust','reflect')):return ('Polished Metal',(.56,.59,.63),.92,.21,1)
        if 'wood' in low:return ('Wood trim',(.17,.067,.028),.07,.42,1)
        return ('Dark '+low.split('.')[0],(.025,.027,.03),.05,.63,1)
    cache={}
    for sl in body.material_slots:
        key=palette(sl.material.name if sl.material else '')
        if key not in cache:cache[key]=material(*key)
        sl.material=cache[key]
    # Side-specific turns in original lamp housings; the body front is -X.
    amber=next(m for m in cache.values() if m.name=='Indicator')
    left=material('IndicatorL',(.76,.19,.014),.2,.22)
    right=material('IndicatorR',(.76,.19,.014),.2,.22)
    body.data.materials.append(left);li=len(body.data.materials)-1
    body.data.materials.append(right);ri=len(body.data.materials)-1
    rear=next(m for m in cache.values() if m.name=='RearTurnBase')
    body.data.materials.append(material('BrakelightTurnL',(.45,.009,.006),.2,.23));rli=len(body.data.materials)-1
    body.data.materials.append(material('BrakelightTurnR',(.45,.009,.006),.2,.23));rri=len(body.data.materials)-1
    for p in body.data.polygons:
        if body.data.materials[p.material_index]==rear:
            p.material_index=rli if (body.matrix_world@p.center).y<0 else rri
        if body.data.materials[p.material_index]==amber:
            p.material_index=li if (body.matrix_world@p.center).y<0 else ri
    # Keep smoothing and material borders; reduce ~1M source vertices for mobile.
    activate(body)
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    mod=body.modifiers.new('Mobile mesh','DECIMATE');mod.ratio=.22
    bpy.ops.object.modifier_apply(modifier=mod.name)
    rot=Matrix.Rotation(math.pi/2,4,'Z')
    body.matrix_world=rot@body.matrix_world
    body.name='Classic_body'
    before=set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=str(src/'wheel.fbx'))
    wheel=next(o for o in bpy.data.objects if o not in before and o.type=='MESH')
    for sl in wheel.material_slots:
        low=sl.material.name.lower()
        if 'rim' in low or 'metal' in low:sl.material=material('Rim Alloy',(.57,.60,.63),.88,.23)
        else:sl.material=material('Tire Rubber',(.018,.019,.02),.01,.78)
    activate(wheel);bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    # Original 684 mm diameter tire, measured from the source mesh.
    for axle,x in [('Front',-1.42),('Rear',1.40)]:
        for sy in [-1,1]:
            o=wheel.copy();o.data=wheel.data;bpy.context.collection.objects.link(o)
            o.matrix_world=rot@Matrix.Translation(Vector((x,sy*.819,.344)))@Matrix.Rotation(0 if sy>0 else math.pi,4,'Z')
            bpy.context.view_layer.update()
            p=empty('Wheel'+axle+('L' if o.location.x>0 else 'R'),o.matrix_world.translation)
            parent(o,p)
    bpy.data.objects.remove(wheel,do_unlink=True)
    export('classic_v8')
spectral()
classic()
