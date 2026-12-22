"""Re-rig licensed authored car models for Hafenkurve. +Z forward in Godot."""
import bpy,bmesh,sys,math,re,os
from mathutils import Vector,Matrix
from pathlib import Path
src,dst=map(Path,sys.argv[-2:]);dst.mkdir(parents=True,exist_ok=True)
SPECS={'bmw_m4':4.794,'nissan_gtr':4.71,'audi_r8':4.43,'mazda_rx7':4.28,'bmw_m2':4.468,'mercedes_300sl':4.52}

def bounds(objects):
    vs=[v.co for o in objects for v in o.data.vertices]
    return (Vector([min(v[i] for v in vs) for i in range(3)]),Vector([max(v[i] for v in vs) for i in range(3)]))

def new_mat(name,col,metal,rough):
    m=bpy.data.materials.new(name);m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value=(*col,1)
    p.inputs['Metallic'].default_value=metal;p.inputs['Roughness'].default_value=rough
    return m

def rename_paint(m,name):
    m.name='Paint 1 '+name
    p=m.node_tree.nodes.get('Principled BSDF') if m.use_nodes else None
    if p:
        p.inputs['Coat Weight'].default_value=.82;p.inputs['Coat Roughness'].default_value=.16
        p.inputs['Metallic'].default_value=.50;p.inputs['Roughness'].default_value=.28

def split(o,choose):
    # Split an already world-space mesh into four local wheel quadrants, preserving UVs.
    result=[]
    for xsign,front in [(1,True),(-1,True),(1,False),(-1,False)]:
        new=o.copy();new.data=o.data.copy();bpy.context.collection.objects.link(new)
        bm=bmesh.new();bm.from_mesh(new.data)
        bmesh.ops.delete(bm,geom=[f for f in bm.faces if not choose(f.calc_center_median(),xsign,front)],context='FACES')
        # Ensure unused verts cannot inflate the wheel bounds.
        bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS')
        bm.to_mesh(new.data);bm.free()
        if len(new.data.polygons):result.append((xsign,front,new))
        else:bpy.data.objects.remove(new,do_unlink=True)
    bpy.data.objects.remove(o,do_unlink=True);return result

def join(obs,name):
    bpy.ops.object.select_all(action='DESELECT')
    for o in obs:o.select_set(True)
    bpy.context.view_layer.objects.active=obs[0];bpy.ops.object.join()
    o=bpy.context.object;o.name=name;return o

def prep(name,length):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(src/(name+'.glb')))
    obs=[o for o in bpy.context.scene.objects if o.type=='MESH']
    rot=Matrix.Rotation(math.pi/2,4,'Z') if name=='mazda_rx7' else Matrix.Identity(4)
    for o in obs[:]:
        if 'floor' in o.name.lower() or (name=='bmw_m2' and (o.name in ('defaultMaterial.074','defaultMaterial.070','defaultMaterial.072','defaultMaterial.075') or any(m and m.name=='Piano' for m in o.data.materials))) or (name=='bmw_m4' and o.name in ('Object_14','Object_26')):
            obs.remove(o);bpy.data.objects.remove(o,do_unlink=True)
    # Bake world transforms, including rotated meshes, before evaluating bounds.
    transforms=[(o,rot@o.matrix_world.copy()) for o in obs]
    for o,mw in transforms:
        o.parent=None;o.animation_data_clear();o.data=o.data.copy();o.data.transform(mw);o.matrix_world=Matrix.Identity(4)
    for o in list(bpy.context.scene.objects):
        if o.type!='MESH':bpy.data.objects.remove(o,do_unlink=True)
    mi,ma=bounds(obs);center=(mi+ma)*.5
    scale=length/(ma.y-mi.y)
    xf=Matrix.Scale(scale,4)@Matrix.Translation(Vector((-center.x,-center.y,-mi.z)))
    for o in obs:o.data.transform(xf)
    # Detailed materials are retained except the moving lamp surfaces.
    lenses={k:new_mat(k,col,.10,.23) for k,col in {
        'Headlight':(.66,.77,.88),'Brakelight':(.36,.009,.005),
        'IndicatorL':(.16,.10,.045),'IndicatorR':(.16,.10,.045),'ReverseLight':(.73,.80,.85),
        'BrakelightTurnL':(.40,.012,.008),'BrakelightTurnR':(.40,.012,.008)}.items()}
    wheelgroups={(x,f):[] for x in [-1,1] for f in [True,False]}
    shell=[]
    for o in obs:
        n=o.name;m=o.data.materials[0] if o.data.materials else None;key=m.name.lower() if m else ''
        # Do not let the garage recolour the rubber along with the alloys.
        if name=='bmw_m4' and n in ('Object_33','Object_34') and m:
            m=m.copy();m.name='Rim alloy BMW' if n=='Object_33' else 'Tire rubber BMW';o.data.materials[0]=m
        if name=='audi_r8' and n.startswith(('Object051','Object055','Object057','Object060')) and m:
            m=m.copy();m.name='Rim alloy Audi';o.data.materials[0]=m
        if name=='mercedes_300sl' and key=='tire_mat':
            for x,f,p in split(o,lambda c,x,f:(c.x>0)==(x>0) and (c.y<0)==f):wheelgroups[x,f].append(p)
            continue
        if name=='mercedes_300sl' and key=='window_mat' and m:
            m.name='Window'
        if name=='mercedes_300sl' and key=='base_color' and m:
            rename_paint(m,'Mercedes 300 SL')
        if name=='bmw_m2' and key.startswith('mat_rim1'):
            if m:
                m=m.copy();m.name='Rim alloy and tyre M2';o.data.materials[0]=m
            for x,f,p in split(o,lambda c,x,f:(c.x>0)==(x>0) and (c.y<0)==f):wheelgroups[x,f].append(p)
            continue
        if name=='bmw_m2' and n in ['defaultMaterial.062','defaultMaterial.063'] and m:
            rename_paint(m,'BMW M2')
        if name=='bmw_m2' and n in ['defaultMaterial.039','defaultMaterial.040','defaultMaterial.041'] and m:
            m=m.copy();m.name='Window';o.data.materials[0]=m
        if (name=='bmw_m4' and n in ['Object_33','Object_34']) or (name=='mazda_rx7' and n.startswith('Cylinder.026_')) or (name=='audi_r8' and n.startswith(('Circle005','Cylinder011'))):
            for x,f,p in split(o,lambda c,x,f:(c.x>0)==(x>0) and (c.y<0)==f):wheelgroups[x,f].append(p)
            continue
        wheel=(name=='nissan_gtr' and (n.startswith('sub') or bool(re.match(r'NIS(16[89]|17[1246789]|18[15689]|19[14567])_',n)))) or (name=='audi_r8' and n.startswith(('Object050','Object051','Object054','Object055','Object056','Object057','Object059','Object060')))
        if wheel:
            mn,mx=bounds([o]);c=(mn+mx)*.5;wheelgroups[1 if c.x>0 else -1,c.y<0].append(o);continue
        if m and ((name=='bmw_m4' and n=='Object_23') or (name=='nissan_gtr' and key=='body') or (name=='audi_r8' and key=='material_22') or (name=='mazda_rx7' and key in ('body.001','body.002','body_kit.001','spoiler.001'))):
            rename_paint(m,name)
        def lamp(c):
            side='L' if c.x>0 else 'R'
            if name=='mercedes_300sl':
                if n.startswith('Cylinder_front_light'):return 'Headlight'
                if n.startswith('small_front_light'):return 'Indicator'+side
                if n.startswith('small_back_light'):return 'BrakelightTurn'+side
            if name=='bmw_m2':
                if n in ('defaultMaterial.019','defaultMaterial.033','defaultMaterial.034') and abs(c.x)>.63:return 'Indicator'+side
                if n in ('defaultMaterial.014','defaultMaterial.016','defaultMaterial.022','defaultMaterial.026','defaultMaterial.028','defaultMaterial.030'):return 'Headlight'
                if n in ('defaultMaterial.002','defaultMaterial.003','defaultMaterial.005','defaultMaterial.066','defaultMaterial.067'):
                    return 'Indicator'+side if abs(c.x)>.69 else 'Brakelight'
            if name=='nissan_gtr':
                if 'indicator_' in key:return 'Indicator'+side
                if key in ['taillight2s','tail_light_lod0','detail_glass_red']:return 'Brakelight'
                if key in ['hidhead','xenonhead']:return 'Headlight'
                if 'reverse_light' in key:return 'ReverseLight'
            if name=='bmw_m4':
                if n=='Object_27':return 'Headlight'
                if n=='Object_20':return 'Indicator'+side if abs(c.x)>.57 else 'Headlight'
                if n=='Object_17':return 'Indicator'+side if c.z<.87 else 'Brakelight'
            if name=='audi_r8':
                if n.startswith(('Object047','Object066')):return 'Headlight'
                if n.startswith(('Object044','Object048')):return 'Indicator'+side
                if n.startswith(('Object067','Object068')):return 'Indicator'+side if abs(c.x)>.76 else 'Brakelight'
            if name=='mazda_rx7':
                if n.startswith('Cylinder.014_'):return 'Headlight'
                if n.startswith('Cylinder.000_'):return 'Indicator'+side
                if n.startswith('Cylinder.004_'):return 'Indicator'+side
                if n.startswith(('Cylinder.006_','Cylinder.016_')):return 'Brakelight'
            return None
        # Classify polygons inside the modeled lamp assembly, not proxy cubes.
        mapping={}
        for p in o.data.polygons:
            kind=lamp(p.center)
            if kind:
                if kind not in mapping:
                    o.data.materials.append(lenses[kind]);mapping[kind]=len(o.data.materials)-1
                p.material_index=mapping[kind]
        if len(o.data.polygons)>(4500 if name=='mercedes_300sl' else 18000):
            bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
            mod=o.modifiers.new('Mobile detail','DECIMATE');mod.ratio=.35 if name=='mercedes_300sl' else (.62 if name=='bmw_m2' else .80)
            bpy.ops.object.modifier_apply(modifier=mod.name)
        shell.append(o)
    # Preserve tire/rim geometry and centered independent wheel pivots.
    for (x,f),pieces in wheelgroups.items():
        assert pieces,(name,x,f)
        mn,mx=bounds(pieces);pivot=(mn+mx)*.5
        assert .22<(mx.z-mn.z)*.5<.50,(name,x,f,mn,mx)
        for o in pieces:
            if len(o.data.polygons)>12000:
                bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
                mod=o.modifiers.new('Mobile tread','DECIMATE');mod.ratio=.25 if name=='mercedes_300sl' else (.40 if name=='bmw_m2' else .60)
                bpy.ops.object.modifier_apply(modifier=mod.name)
        group=bpy.data.objects.new('Wheel'+('Front' if f else 'Rear')+('L' if x>0 else 'R'),None)
        bpy.context.collection.objects.link(group);group.location=pivot
        obj=join(pieces,'Tire and alloy assembly')
        obj.data.transform(Matrix.Translation(-pivot));obj.parent=group;obj.matrix_parent_inverse=Matrix.Identity(4);obj.matrix_basis=Matrix.Identity(4)
        if name=='mercedes_300sl':
            group.location.z=(mx.z-mn.z)*.5
        print('WHEEL',name,group.name,tuple(round(q,3) for q in pivot),round((mx.z-mn.z)*.5,3),flush=True)
    join(shell,'Original body, glass and interior')
    # Preserve the attribution receipt separately and remove vendor animations.
    for im in bpy.data.images:
        if max(im.size)>3072:
            factor=3072/max(im.size);im.scale(max(1,round(im.size[0]*factor)),max(1,round(im.size[1]*factor)))
    bpy.ops.export_scene.gltf(filepath=str(dst/(name+'.glb')),export_format='GLB',export_animations=False,export_cameras=False,export_lights=False)
    print('REAL CAR OK',name,sum(len(o.data.polygons) for o in bpy.context.scene.objects if o.type=='MESH'),flush=True)
    # NPC and parked cars use the same actual vehicle model with a reduced mesh.
    lod_dir=dst.parent/'real_traffic';lod_dir.mkdir(exist_ok=True)
    # The GT-R source has individually modeled tread blocks. For the street-only
    # version replace only those tire surfaces (not the alloy or the body) with a
    # smooth revolved tire profile sized from the original mesh.
    if name=='nissan_gtr':
        rubber=new_mat('Traffic tire rubber',(.017,.018,.02),0,.87)
        for o in [o for o in bpy.context.scene.objects if o.type=='MESH' and o.parent and o.parent.name.startswith('Wheel')]:
            indices={i for i,m in enumerate(o.data.materials) if m and m.name.startswith('Material__6')}
            if not indices:continue
            bm=bmesh.new();bm.from_mesh(o.data)
            faces=[f for f in bm.faces if f.material_index in indices]
            pts=[v.co.copy() for f in faces for v in f.verts]
            if not pts:bm.free();continue
            xmin=min(v.x for v in pts);xmax=max(v.x for v in pts)
            r=max(math.hypot(v.y,v.z) for v in pts)
            bmesh.ops.delete(bm,geom=faces,context='FACES')
            bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS')
            bm.to_mesh(o.data);bm.free()
            mid=(xmin+xmax)/2;half=(xmax-xmin)/2
            profile=[(-.70,.70),(-.95,.79),(-1,.90),(-.86,.98),(-.58,1),(.58,1),(.86,.98),(1,.90),(.95,.79),(.70,.70)]
            verts=[];quads=[];segments=48
            for ax,rad in profile:
                for k in range(segments):
                    a=2*math.pi*k/segments;verts.append((mid+ax*half,r*rad*math.cos(a),r*rad*math.sin(a)))
            for j in range(len(profile)):
                for k in range(segments):
                    n=(k+1)%segments;nextj=(j+1)%len(profile)
                    quads.append((j*segments+k,j*segments+n,nextj*segments+n,nextj*segments+k))
            mesh=bpy.data.meshes.new('Distant tire');mesh.from_pydata(verts,[],quads);mesh.update()
            tire=bpy.data.objects.new('Distant tire',mesh);bpy.context.collection.objects.link(tire);tire.parent=o.parent
            mesh.materials.append(rubber)
            for poly in mesh.polygons:poly.use_smooth=True
    for o in [o for o in bpy.context.scene.objects if o.type=='MESH']:
        if len(o.data.polygons)>250:
            bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
            if name=='nissan_gtr':
                bm=bmesh.new();bm.from_mesh(o.data)
                bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.0004)
                bm.to_mesh(o.data);bm.free()
            mod=o.modifiers.new('Traffic LOD','DECIMATE');mod.ratio=min(.22,4500/max(1,len(o.data.polygons)))
            bpy.ops.object.modifier_apply(modifier=mod.name)
    for im in bpy.data.images:
        if max(im.size)>2048:
            factor=2048/max(im.size);im.scale(max(1,round(im.size[0]*factor)),max(1,round(im.size[1]*factor)))
    bpy.ops.export_scene.gltf(filepath=str(lod_dir/(name+'.glb')),export_format='GLB',export_animations=False,export_cameras=False,export_lights=False)
    print('TRAFFIC LOD',name,sum(len(o.data.polygons) for o in bpy.context.scene.objects if o.type=='MESH'),flush=True)

def prepare_city_tree(path):
    """Keep authored tree shapes/materials, but bound expensive geometry for instancing.

    The reviewed source is replaced only after a successful mobile export. A
    malformed asset or an unsuccessful simplification leaves the source intact.
    """
    temporary=path.with_name(path.stem+'.mobile-temp.glb')
    try:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(path))
        meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
        if not meshes:
            return False
        def triangles(objects):
            return sum(max(0,len(poly.vertices)-2) for obj in objects for poly in obj.data.polygons)
        original=triangles(meshes)
        if original<=18000 and len(meshes)<=8:
            print('TREE READY',path.stem,original,flush=True)
            return True
        transforms=[(o,o.matrix_world.copy()) for o in meshes]
        for o,xf in transforms:
            o.parent=None
            o.animation_data_clear()
            o.data=o.data.copy()
            o.data.transform(xf)
            o.matrix_world=Matrix.Identity(4)
        for o in list(bpy.context.scene.objects):
            if o.type!='MESH':
                bpy.data.objects.remove(o,do_unlink=True)
        tree=join(meshes,'Authored mobile tree') if len(meshes)>1 else meshes[0]
        if original>18000:
            bpy.ops.object.select_all(action='DESELECT')
            tree.select_set(True)
            bpy.context.view_layer.objects.active=tree
            modifier=tree.modifiers.new('Mobile foliage budget','DECIMATE')
            modifier.ratio=18000.0/original
            bpy.ops.object.modifier_apply(modifier=modifier.name)
        remaining=triangles([tree])
        if remaining<100 or remaining>36000:
            print('TREE SOURCE RETAINED',path.stem,original,remaining,flush=True)
            return False
        bpy.ops.export_scene.gltf(filepath=str(temporary),export_format='GLB',export_animations=False,export_cameras=False,export_lights=False)
        with temporary.open('rb') as f:
            if f.read(4)!=b'glTF':
                raise ValueError('Tree GLB export invalid')
        temporary.replace(path)
        print('TREE MOBILE',path.stem,original,'->',remaining,flush=True)
        return True
    except Exception as exc:
        print('TREE SOURCE RETAINED',path.stem,str(exc),flush=True)
        return False
    finally:
        if temporary.exists():
            temporary.unlink()

for name,length in SPECS.items():
    if not os.getenv("HAFEN_ONLY") or os.getenv("HAFEN_ONLY")==name:prep(name,length)

# The build already opens Blender for the cars. Reuse that invocation for the
# already vendored, CC0 city trees; no additional downloads or dependencies.
if not os.getenv("HAFEN_ONLY"):
    district=dst.parent.parent/'district'
    for slug in ['elm-tree','large-green-oak-tree','tall-poplar-tree','sugar-maple-tree']:
        tree_path=district/(slug+'.glb')
        if tree_path.is_file():
            prepare_city_tree(tree_path)

