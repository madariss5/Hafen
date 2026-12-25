class_name TuningMesh
extends RefCounted

# Original parametric vehicle parts. No copied meshes from another game.
# All dimensions are fitted to the licensed vehicle's measured wheel centres
# and lower silhouette. These are additive aftermarket components.
static var _carbon:StandardMaterial3D

static func material(color:Color,metal:float,rough:float)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=color
	m.metallic=metal
	m.roughness=rough
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

static func carbon()->StandardMaterial3D:
	if _carbon:
		return _carbon
	_carbon=material(Color("24282c"),0.36,0.27)
	_carbon.clearcoat_enabled=true
	_carbon.clearcoat=0.8
	var img:=Image.create(128,128,false,Image.FORMAT_RGBA8)
	for y in range(128):
		for x in range(128):
			var weave:=((x/4+y/4)%2)
			var value:=0.30+0.12*float(weave)+0.06*sin(float((x+y)%8)*PI/4)
			img.set_pixel(x,y,Color(value,value,value))
	img.generate_mipmaps()
	_carbon.albedo_texture=ImageTexture.create_from_image(img)
	_carbon.uv1_triplanar=true
	_carbon.uv1_scale=Vector3.ONE*7.0
	return _carbon

static func _add_mesh(parent:Node3D,st:SurfaceTool,mat:Material,label:String)->MeshInstance3D:
	st.generate_normals()
	st.index()
	var mi:=MeshInstance3D.new()
	mi.name=label
	mi.mesh=st.commit()
	mi.material_override=mat
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.lod_bias=8.0
	parent.add_child(mi)
	return mi

static func _face(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

static func _quad(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3)->void:
	_face(st,a,b,c)
	_face(st,a,c,d)

# Loft closed cross sections, with real surface thickness and rounded edges.
static func loft(parent:Node3D,sections:Array,mat:Material,label:String,smooth:bool=false)->MeshInstance3D:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0 if smooth else -1)
	var n:int=sections[0].size()
	for i in range(sections.size()-1):
		for j in range(n):
			var next:=(j+1)%n
			_quad(st,sections[i][j],sections[i][next],sections[i+1][next],sections[i+1][j])
	for j in range(1,n-1):
		_face(st,sections[0][0],sections[0][j+1],sections[0][j])
		var last:int=sections.size()-1
		_face(st,sections[last][0],sections[last][j],sections[last][j+1])
	return _add_mesh(parent,st,mat,label)

static func revolve(parent:Node3D,profile:Array,segments:int,mat:Material,label:String,grooves:bool=false)->MeshInstance3D:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for j in range(profile.size()-1):
		for k in range(segments):
			var a:=TAU*float(k)/segments
			var b:=TAU*float(k+1)/segments
			var p:Vector2=profile[j]
			var q:Vector2=profile[j+1]
			# Use consistent radii at shared angular vertices. This produces
			# shallow tread cuts without cracks, and outward-facing normals.
			var pa:=p.y
			var pb:=p.y
			var qa:=q.y
			var qb:=q.y
			if grooves:
				var g0:=0.0025 if k%8==0 else 0.0
				var g1:=0.0025 if (k+1)%8==0 else 0.0
				if absf(p.x)<0.075 and p.y>profile[0].y+0.02:
					pa-=g0
					pb-=g1
				if absf(q.x)<0.075 and q.y>profile[0].y+0.02:
					qa-=g0
					qb-=g1
			_quad(st,Vector3(p.x,pa*cos(a),pa*sin(a)),Vector3(q.x,qa*cos(a),qa*sin(a)),Vector3(q.x,qb*cos(b),qb*sin(b)),Vector3(p.x,pb*cos(b),pb*sin(b)))
	return _add_mesh(parent,st,mat,label)

static func _spoke(parent:Node3D,angle:float,x:float,r0:float,r1:float,wide:float,sweep:float,mat:Material)->void:
	var rows:Array=[]
	for i in range(6):
		var f:=float(i)/5.0
		var r:=lerpf(r0,r1,f)
		var a:=angle+sweep*(f*f)
		var radial:=Vector3(0,cos(a),sin(a))
		var tangent:=Vector3(0,-sin(a),cos(a))
		var w:=wide*(0.72+0.35*sin(f*PI)+0.2*f)
		var depth:=0.013*(1.0-f)+0.004
		var c:=Vector3(x-0.032*sin(f*PI),0,0)+radial*r
		rows.append([c+tangent*w+Vector3.RIGHT*depth,c-tangent*w+Vector3.RIGHT*depth,c-tangent*w-Vector3.RIGHT*0.012,c+tangent*w-Vector3.RIGHT*0.012])
	loft(parent,rows,mat,"Forged spoke",true)

# Merge identical-material wheel surfaces in local wheel coordinates.
static func _batch_wheel(root:Node3D)->void:
	var groups:Dictionary={}
	for child in root.get_children():
		var part:=child as MeshInstance3D
		if part==null or part.mesh==null or part.mesh.get_surface_count()!=1:
			continue
		var mat:=part.material_override
		if mat==null:
			continue
		if not part.mesh is ArrayMesh:
			continue
		var array_mesh:=part.mesh as ArrayMesh
		if array_mesh.surface_get_primitive_type(0)!=Mesh.PRIMITIVE_TRIANGLES:
			continue
		var key:=str([mat.get_instance_id(),array_mesh.surface_get_format(0),part.cast_shadow,part.lod_bias])
		if not groups.has(key):
			groups[key]=[]
		groups[key].append(part)
	for key in groups:
		var parts:Array=groups[key]
		if parts.size()<2:
			continue
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for part in parts:
			st.append_from(part.mesh,0,part.transform)
		var merged:=MeshInstance3D.new()
		merged.name="BatchedWheelSurface"
		merged.mesh=st.commit()
		merged.material_override=parts[0].material_override
		merged.cast_shadow=parts[0].cast_shadow
		merged.lod_bias=parts[0].lod_bias
		root.add_child(merged)
		for part in parts:
			root.remove_child(part)
			part.queue_free()

static var wheel_mesh_cache:Dictionary={}

static func wheel(parent:Node3D,radius:float,width:float,style:int,diameter:int,finish:int,side:float)->Node3D:
	var root:=Node3D.new()
	root.name="AftermarketWheel"
	parent.add_child(root)
	if side<0:
		root.rotation.y=PI
	var cache_key:=str([radius,width,style,diameter,finish,OS.has_feature("android")])
	if wheel_mesh_cache.has(cache_key):
		for entry in wheel_mesh_cache[cache_key]:
			var part:=MeshInstance3D.new()
			part.mesh=entry.mesh
			part.material_override=entry.material
			part.transform=entry.transform
			part.name=entry.name
			part.cast_shadow=entry.shadow
			part.lod_bias=entry.lod
			root.add_child(part)
		return root
	var alloy:=material(Color(TuningData.RIM_COLORS[finish]),0.84,0.24)
	var cut:=material(Color("b9c1c8"),0.96,0.20)
	var rubber:=material(Color("15171a"),0.0,0.86)
	var black:=material(Color("22262b"),0.25,0.52)
	var mobile:=OS.has_feature("android")
	var w:=width*0.5
	var rr:float=radius*[0.70,0.76,0.81,0.85][diameter]
	# Rounded carcass and four circumferential grooves, not a solid cylinder.
	var profile:Array=[Vector2(-w,rr*0.99),Vector2(-w*1.01,lerpf(rr,radius,0.33)),Vector2(-w*0.92,radius*0.96),Vector2(-w*0.73,radius)]
	for f in [-0.57,-0.27,0.06,0.39,0.67]:
		profile.append(Vector2(f*w-0.004,radius))
		profile.append(Vector2(f*w,radius-0.005))
		profile.append(Vector2(f*w+0.004,radius))
	profile.append_array([Vector2(w*0.75,radius),Vector2(w*0.94,radius*0.956),Vector2(w*1.01,lerpf(rr,radius,0.34)),Vector2(w,rr*0.99),Vector2(-w,rr*0.99)])
	revolve(root,profile,80 if mobile else 112,rubber,"Tire carcass and grooves",true)
	var outer:=w*0.90
	revolve(root,[Vector2(-w*0.79,rr*0.96),Vector2(-w*0.79,rr*0.82),Vector2(outer-0.022,rr*0.84),Vector2(outer,rr*0.96),Vector2(outer,rr*0.999),Vector2(-w*0.79,rr*0.96)],64 if mobile else 80,black,"Deep alloy barrel")
	revolve(root,[Vector2(outer-0.022,rr*0.90),Vector2(outer,rr*0.90),Vector2(outer+0.005,rr*0.97),Vector2(outer-0.006,rr),Vector2(outer-0.023,rr*0.99),Vector2(outer-0.022,rr*0.90)],72 if mobile else 96,cut,"Machined rim lip")
	var count:int=[5,5,10,6,5,12,10,6,15,8][style]
	var width_scale:float=[0.050,0.050,0.023,0.042,0.029,0.018,0.014,0.022,0.018,0.037][style]
	for k in range(count):
		var a:=TAU*float(k)/count
		if style in [4,6,7]:
			_spoke(root,a-0.085,outer-0.018,rr*0.22,rr*0.92,width_scale,-0.075,alloy)
			_spoke(root,a+0.085,outer-0.018,rr*0.22,rr*0.92,width_scale,0.075,alloy)
		else:
			_spoke(root,a,outer-0.018,rr*0.20,rr*0.93,width_scale,0.14 if style==8 else (0.06 if style==5 else 0.02),alloy)
	revolve(root,[Vector2(outer-0.024,0.012),Vector2(outer-0.024,rr*0.25),Vector2(outer+0.003,rr*0.25),Vector2(outer+0.01,rr*0.18),Vector2(outer+0.01,0.012),Vector2(outer-0.024,0.012)],48,alloy,"Hub")
	for k in range(5):
		var a:=TAU*k/5.0
		var lug:=MeshInstance3D.new()
		var mesh:=CylinderMesh.new()
		mesh.top_radius=0.010
		mesh.bottom_radius=0.012
		mesh.height=0.015
		mesh.radial_segments=6
		lug.mesh=mesh
		lug.material_override=cut
		lug.rotation.z=PI*0.5
		lug.position=Vector3(outer+0.012,rr*0.14*cos(a),rr*0.14*sin(a))
		root.add_child(lug)
	# Ventilated disc rotates with the hub. Caliper is separately attached to
	# the non-rolling steering frame by DriveVehicle.
	var disc:=material(Color("777c80"),0.75,0.46)
	var dr:float=rr*0.73
	revolve(root,[Vector2(outer-0.076,rr*0.24),Vector2(outer-0.076,dr),Vector2(outer-0.055,dr),Vector2(outer-0.055,rr*0.24),Vector2(outer-0.076,rr*0.24)],48 if mobile else 72,disc,"Vented brake disc")
	# All twenty engraved slots are drawn in one mesh surface.
	var slot_mesh:=SurfaceTool.new()
	slot_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in range(20):
		var a:=TAU*k/20.0
		var point:=Vector3(outer-0.053,dr*0.79*cos(a),dr*0.79*sin(a))
		var tangent:=Vector3(0,-sin(a+0.28),cos(a+0.28))*0.026
		var radial:=Vector3(0,cos(a+0.28),sin(a+0.28))*0.004
		_quad(slot_mesh,point+tangent+radial,point+tangent-radial,point-tangent-radial,point-tangent+radial)
	_add_mesh(root,slot_mesh,black,"Machined brake slots")
	_batch_wheel(root)
	var entries:Array=[]
	for child in root.get_children():
		var part:=child as MeshInstance3D
		if part:
			entries.append({"mesh":part.mesh,"material":part.material_override,"transform":part.transform,"name":part.name,"shadow":part.cast_shadow,"lod":part.lod_bias})
	if wheel_mesh_cache.size()>=12:
		wheel_mesh_cache.erase(wheel_mesh_cache.keys()[0])
	wheel_mesh_cache[cache_key]=entries
	return root

static func brake_caliper(parent:Node3D,radius:float,width:float,side:float,color:int,diameter:int)->Node3D:
	var root:=Node3D.new()
	root.name="FixedCaliper"
	parent.add_child(root)
	if side<0:
		root.rotation.y=PI
	var rr:float=radius*[0.70,0.76,0.81,0.85][diameter]
	var mat:=material(Color(TuningData.CALIPER_COLORS[color]),0.34,0.24)
	var rows:Array=[]
	for k in range(8):
		var a:=lerpf(-0.88,0.05,float(k)/7.0)
		var ax:=width*0.45-0.062
		var r:float=rr*0.72
		var v:=Vector3(0,cos(a),sin(a))
		rows.append([Vector3(ax-0.033,0,0)+v*(r-0.022),Vector3(ax+0.031,0,0)+v*(r-0.022),Vector3(ax+0.04,0,0)+v*(r+0.025),Vector3(ax-0.030,0,0)+v*(r+0.025)])
	loft(root,rows,mat,"Fixed forged caliper",true)
	return root

# A fitted splitter/diffuser follows a sampled lower bumper silhouette.
# Each profile point is (lateral x, lower y, bumper z).
static func lip(parent:Node3D,profile:Array,front:bool,level:int)->void:
	if level==0 or profile.size()<2:
		return
	var dir:=1.0 if front else -1.0
	var depth:float=[0.0,0.075,0.12,0.17][level]
	var rows:Array=[]
	for i in range(profile.size()):
		var p:Vector3=profile[i]
		var f:float=absf(float(i)/(profile.size()-1)*2.0-1.0)
		var y:=maxf(0.09,p.y-0.028)
		var d:=depth*(1.0-f*0.42)
		var z:=p.z
		rows.append([Vector3(p.x,y,z-dir*0.13),Vector3(p.x,y+0.018,z-dir*0.10),Vector3(p.x,y+0.016,z+dir*(d-0.012)),Vector3(p.x,y+0.004,z+dir*d),Vector3(p.x,y-0.009,z+dir*(d-0.008)),Vector3(p.x,y-0.01,z-dir*0.13)])
	loft(parent,rows,carbon(),"Front splitter" if front else "Rear diffuser",true)
	if not front:
		var middle:Vector3=profile[profile.size()/2]
		for k in range(-level,level+1):
			var x:=float(k)*0.20
			var z:=middle.z
			var y:=maxf(0.10,middle.y)
			var seq:Array=[]
			for side in [-1,1]:
				var px:float=x+side*0.009
				seq.append([Vector3(px,y+0.048,z+0.15),Vector3(px,y+0.032,z-0.035),Vector3(px,y-0.045,z-depth*0.72),Vector3(px,y-0.045,z+0.15)])
			loft(parent,seq,carbon(),"Diffuser vane")

static func skirts(parent:Node3D,centers:Array[Vector3],radius:float,level:int)->void:
	if level==0:
		return
	for side in [-1,1]:
		var f:Vector3=centers[0] if side==1 else centers[1]
		var r:Vector3=centers[2] if side==1 else centers[3]
		var rows:Array=[]
		for i in range(13):
			var t:=float(i)/12.0
			var z:=lerpf(r.z+radius*0.92,f.z-radius*0.92,t)
			var x:=lerpf(absf(r.x),absf(f.x),t)+0.09
			var d:float=(0.045+level*0.019)*sin(t*PI)*0.7+0.035
			var y:=0.14+0.033*absf(2*t-1)
			rows.append([Vector3(side*(x-0.10),y+0.06,z),Vector3(side*x,y+0.035,z),Vector3(side*(x+d),y,z),Vector3(side*(x+d-0.016),y-0.016,z),Vector3(side*(x-0.10),y-0.015,z)])
		loft(parent,rows,carbon(),"Sculpted sill",true)

static func arches(parent:Node3D,centers:Array[Vector3],radii:Array[float],widths:Array[float],level:int)->void:
	if level==0:
		return
	for i in range(centers.size()):
		var c:Vector3=centers[i]
		var side:=signf(c.x)
		var r:float=radii[i]+0.048
		var rows:Array=[]
		for j in range(19):
			var t:=float(j)/18
			var a:=lerpf(-1.25,1.25,t)
			var radial:=Vector3(0,cos(a),sin(a))
			var x:=absf(c.x)+widths[i]*0.5-0.035
			var out:=0.024+level*0.022*sin(t*PI)
			var p:=Vector3(side*x,c.y,c.z)
			rows.append([p+radial*(r-0.008),p+Vector3(side*out,0,0)+radial*(r+0.008),p+Vector3(side*out*0.7,0,0)+radial*(r+0.047),p+Vector3(-side*0.035,0,0)+radial*(r+0.052)])
		loft(parent,rows,carbon(),"Fender extension",true)

static func wing(parent:Node3D,center:Vector3,width:float,level:int)->void:
	if level==0:
		return
	var rise:float=[0.0,0.025,0.14,0.24][level]
	var span:=width*(0.62 if level==1 else 0.88)
	var chord:float=[0.0,0.085,0.18,0.22][level]
	var rows:Array=[]
	for i in range(17):
		var f:=float(i)/16.0*2.0-1.0
		var y:=center.y+rise+absf(f)*0.025
		var z:=center.z-absf(f)*0.035
		rows.append([Vector3(f*span*0.5,y,z+chord*0.50),Vector3(f*span*0.5,y+0.022,z+chord*0.20),Vector3(f*span*0.5,y+0.018,z-chord*0.37),Vector3(f*span*0.5,y+0.004,z-chord*0.52),Vector3(f*span*0.5,y-0.008,z-chord*0.40),Vector3(f*span*0.5,y-0.012,z+chord*0.18)])
	loft(parent,rows,carbon(),"Multi-section airfoil",true)
	if level>1:
		for side in [-1,1]:
			var x:float=side*span*0.32
			var support:Array=[]
			for s in [-1,1]:
				var xx:float=x+s*0.012
				support.append([Vector3(xx,center.y-0.018,center.z+0.065),Vector3(xx,center.y+rise,center.z-0.025),Vector3(xx,center.y+rise,center.z+0.025),Vector3(xx,center.y-0.018,center.z+0.115)])
			loft(parent,support,carbon(),"Wing support")
			var end:Array=[]
			for s in [-1,1]:
				var xx:float=side*span*0.5+s*0.008
				end.append([Vector3(xx,center.y+rise-0.028,center.z-0.13),Vector3(xx,center.y+rise+0.066,center.z-0.10),Vector3(xx,center.y+rise+0.04,center.z+0.075),Vector3(xx,center.y+rise-0.01,center.z+0.10)])
			loft(parent,end,carbon(),"Wing end plate")

static func exhaust(parent:Node3D,center:Vector3,width:float,level:int)->void:
	if level==0:
		return
	var mat:=material(Color("8198a8") if level==2 else Color("b6b9b9"),0.93,0.22)
	var inner:=material(Color("12161a"),0.4,0.72)
	for side in [-1,1]:
		for pair in range(2 if level==3 else 1):
			var pipe:=Node3D.new()
			parent.add_child(pipe)
			pipe.position=center+Vector3(side*(width*0.30+pair*0.101),0,0)
			pipe.rotation.y=PI*0.5
			var r:=0.047 if level==3 else 0.055
			revolve(pipe,[Vector2(-0.095,r*0.83),Vector2(-0.02,r*1.04),Vector2(0.015,r*1.03),Vector2(0.024,r*0.93),Vector2(0.018,r*0.79),Vector2(-0.07,r*0.79),Vector2(-0.095,r*0.83)],40,mat,"Rolled exhaust tip")
			revolve(pipe,[Vector2(-0.075,0.001),Vector2(-0.075,r*0.79),Vector2(-0.065,r*0.79),Vector2(-0.065,0.001)],36,inner,"Dark exhaust bore")

# Small genuine three dimensional accessories, sized to measured front outline.
static func canards(parent:Node3D,profile:Array,level:int)->void:
	if level==0:
		return
	for side in [-1,1]:
		var edge:Vector3=profile[-1] if side==1 else profile[0]
		for j in range(2 if level==3 else 1):
			var y:=edge.y+0.13+float(j)*0.105
			var sections:Array=[]
			for i in range(8):
				var t:=float(i)/7.0
				var x:float=edge.x+side*(0.015+0.13*t)
				var z:=edge.z-0.22+0.15*t
				var thick:=0.014+0.007*sin(t*PI)
				var chord:=lerpf(0.20,0.065,t)*(1.0+0.1*level)
				sections.append([Vector3(x,y+0.035*t,z-chord),Vector3(x,y+0.035*t+thick,z-chord*0.78),Vector3(x,y+0.035*t+thick,z),Vector3(x,y+0.035*t,z+0.006)])
			loft(parent,sections,carbon(),"Layered front canard",true)

static func tow_ring(parent:Node3D,profile:Array,level:int)->void:
	if level==0:
		return
	var edge:Vector3=profile[profile.size()/2+2]
	var holder:=Node3D.new()
	parent.add_child(holder)
	holder.position=edge+Vector3(0.0,0.14,0.038)
	var mat:=material([Color.WHITE,Color("b72e32"),Color("dfbf37"),Color("aebac7")][level],0.72,0.25)
	var tor:=TorusMesh.new()
	tor.inner_radius=0.025
	tor.outer_radius=0.038
	tor.rings=32
	tor.ring_segments=12
	var mesh:=MeshInstance3D.new()
	mesh.mesh=tor
	mesh.material_override=mat
	mesh.rotation.x=PI/2
	holder.add_child(mesh)
	var stem:=MeshInstance3D.new()
	var box:=BoxMesh.new()
	box.size=Vector3(0.019,0.03,0.065)
	stem.mesh=box
	stem.material_override=mat
	stem.position=Vector3(0,0.026,-0.021)
	holder.add_child(stem)

static func plate(parent:Node3D,front:Array,rear:Array,level:int,height:float)->void:
	if level==0:
		return
	for side in [-1,1]:
		var profile:Array=front if side>0 else rear
		var mid:Vector3=profile[profile.size()/2]
		var at:=Vector3(0,clampf(height*0.30,0.33,0.49),mid.z+side*0.055)
		var frame:=MeshInstance3D.new()
		var box:=BoxMesh.new()
		box.size=Vector3(0.49,0.125,0.022)
		frame.mesh=box
		frame.material_override=material(Color("dfe3dd"),0.08,0.4)
		frame.position=at
		parent.add_child(frame)
		var label:=Label3D.new()
		label.text=["","HH · 081","HK · 204","HAFEN"][level]
		label.font_size=42
		label.pixel_size=0.002
		label.outline_size=0
		label.modulate=Color("202b34")
		label.rotation.y=0.0 if side>0 else PI
		label.position=at+Vector3(0,0,side*0.013)
		parent.add_child(label)

static func underglow(parent:Node3D,bounds:AABB,level:int)->void:
	if level==0:
		return
	var tint:Color=[Color.WHITE,Color("3cf6e1"),Color("4283ff"),Color("ef343c"),Color("bc53ff"),Color("e6f4fd")][level]
	# Actual localized lights with capped range; no screen-wide fake glow.
	for side in [-1,1]:
		var lamp:=OmniLight3D.new()
		lamp.position=Vector3(side*bounds.size.x*0.36,0.10,0)
		lamp.light_color=tint
		lamp.light_energy=0.65
		lamp.omni_range=1.65
		lamp.omni_attenuation=1.4
		lamp.shadow_enabled=false
		parent.add_child(lamp)

# Front projection samples (centre to outer edge), rear channels and sill kick.
const FIT := {
	"bmw_m4":["G82 Twin", [88,82,69,76,108,116,112,94], [-0.69,-0.43,-0.14,0.14,0.43,0.69],0.084],
	"bmw_e34":["E34 M5 Touring", [92,88,84,82,91,96,92,86], [-0.68,-0.42,-0.14,0.14,0.42,0.68],0.072],
	"bmw_e36_coupe":["E36 M3 Coupé", [86,82,78,76,88,94,90,84], [-0.66,-0.40,-0.13,0.13,0.40,0.66],0.068],
	"bmw_e39":["E39 M5", [94,90,86,84,92,98,94,88], [-0.70,-0.44,-0.15,0.15,0.44,0.70],0.074],
	"bmw_e46":["E46 M3", [82,80,76,74,86,92,88,82], [-0.64,-0.39,-0.12,0.12,0.39,0.64],0.066],
	"bmw_e60":["E60 M5", [98,94,90,88,96,102,98,92], [-0.72,-0.46,-0.16,0.16,0.46,0.72],0.078],
	"bmw_e34_stance":["E34 Stance", [92,88,84,82,91,96,92,86], [-0.68,-0.42,-0.14,0.14,0.42,0.68],0.072],
	"bmw_e36":["E36 M3", [84,80,76,74,86,92,88,82], [-0.65,-0.40,-0.13,0.13,0.40,0.65],0.067],
	"bmw_e46_gtr":["E46 GTR", [86,82,78,76,88,94,90,84], [-0.67,-0.41,-0.14,0.14,0.41,0.67],0.070],
	"bmw_e30":["E30 M3", [74,72,68,66,78,84,80,74], [-0.60,-0.36,-0.11,0.11,0.36,0.60],0.060],
	"nissan_r32":["R32 GT-R", [88,84,80,78,90,96,92,86], [-0.67,-0.41,-0.14,0.14,0.41,0.67],0.070],
	"nissan_r34":["R34 GT-R", [90,86,82,80,92,98,94,88], [-0.69,-0.43,-0.15,0.15,0.43,0.69],0.073],
	"toyota_supra":["Supra MK4", [92,88,84,82,94,100,96,90], [-0.70,-0.44,-0.15,0.15,0.44,0.70],0.075],
	"bmw_m2":["F87 Clubsport", [54,54,58,66,79,97,96,81], [-0.57,-0.19,0.19,0.57],0.058],
	"nissan_gtr":["R35 Circuit", [155,153,148,138,130,124,128,134], [-0.8,-0.54,-0.29,0,0.29,0.54,0.8],0.122],
	"audi_r8":["R8 V-Fin", [65,68,72,78,91,112,120,112], [-0.78,-0.58,-0.26,0.26,0.58,0.78],0.095],
	"mazda_rx7":["FD Under Sweep", [139,138,132,121,108,95,78,63], [-0.64,-0.32,0,0.32,0.64],0.046]
}

static func fitted(parent:Node3D,id:String,front:Array,rear:Array,centers:Array[Vector3],radii:Array[float],widths:Array[float],level:int)->void:
	if not FIT.has(id):
		return
	var cfg:Array=FIT[id]
	var scale_factor:=0.76 if level==1 else 1.0
	var mat:=carbon()
	var rows:Array=[]
	var edge:Array=[]
	var half:float=front.back().x
	for i in range(15):
		var p:Vector3=front[i]
		var depth:=float(cfg[1][absi(i-7)])*0.001*scale_factor
		var h:=maxf(0.094,p.y-0.017)
		var z:=p.z+depth
		var flare:=smoothstep(0.75,1.0,absf(p.x)/half)*float(cfg[3])*scale_factor
		rows.append([Vector3(p.x,h,p.z-0.135),Vector3(p.x,h+0.032,p.z-0.026),Vector3(p.x,h+0.017,z-0.024),Vector3(p.x,h+0.011,z-0.004),Vector3(p.x,h,z),Vector3(p.x,h-0.008,z-0.016),Vector3(p.x,h-0.009,p.z-0.135)])
		edge.append(Vector3(p.x,h,z))
		if flare>0.0:
			var fin:Array=[]
			for dx in [-0.005,0.005]:
				var x:float=p.x+dx
				fin.append([Vector3(x,h,p.z-0.058),Vector3(x,h+flare+0.018,p.z-0.035),Vector3(x,h+0.018,z-0.009),Vector3(x,h,z-0.009)])
			loft(parent,fin,mat,"Lip end fence")
	loft(parent,rows,mat,str(cfg[0])+" nose",true)
	if id in ["bmw_m4","nissan_gtr","audi_r8"] and level==2:
		for start in [0,10]:
			var tier:Array=[]
			for j in range(5):
				var p:Vector3=edge[start+j]
				var y:=p.y+0.036+0.019*sin(PI*j/4.0)
				tier.append([Vector3(p.x,y,p.z-0.155),Vector3(p.x,y+0.012,p.z-0.15),Vector3(p.x,y+0.009,p.z-0.026),Vector3(p.x,y,p.z-0.022)])
			loft(parent,tier,mat,"Upper corner blade",true)
	var pan:Array=[]
	for p in rear:
		var y:=maxf(0.118,p.y-0.01)
		var z:float=p.z-0.067*scale_factor
		pan.append([Vector3(p.x,y-0.018,z+0.39),Vector3(p.x,y+0.008,z+0.39),Vector3(p.x,y+0.048,z+0.045),Vector3(p.x,y+0.035,z),Vector3(p.x,y+0.016,z)])
	loft(parent,pan,mat,"Rising diffuser tray",true)
	for frac in cfg[2]:
		var f:=7.0+7.0*float(frac)
		var p:Vector3=rear[floori(f)].lerp(rear[ceili(f)],f-floorf(f))
		var y:=maxf(0.118,p.y-0.01)
		var z:=p.z-0.067*scale_factor
		var vane:Array=[]
		for dx in [-0.006,0.006]:
			var x:float=p.x+dx
			vane.append([Vector3(x,y+0.025,z+0.34),Vector3(x,y+0.045,z+0.013),Vector3(x,y-0.047*scale_factor,z-0.028),Vector3(x,y-0.049*scale_factor,z+0.2),Vector3(x,y-0.021,z+0.34)])
		loft(parent,vane,mat,"Rear channel")
	for side in [-1,1]:
		var rail:Array=[]
		for i in range(25):
			var t:=float(i)/24
			var z:=lerpf(centers[2].z+radii[2]+0.025,centers[0].z-radii[0]-0.025,t)
			var kick:float=cfg[3]*pow(1.0-t,6)*scale_factor
			var x:=lerpf(absf(centers[2].x)+widths[2]*0.43,absf(centers[0].x)+widths[0]*0.43,t)
			var outer:float=side*(x+scale_factor*(0.039+0.029*cos(TAU*t)))
			var inner:float=side*(x-0.136)
			rail.append([Vector3(inner,0.13,z),Vector3(inner,0.176,z),Vector3(outer-side*0.025,0.163+kick,z),Vector3(outer,0.148+kick,z),Vector3(outer,0.127,z)])
		loft(parent,rail,mat,"Rocker extension",true)
