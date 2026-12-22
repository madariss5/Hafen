class_name CoastalExpansion
extends RefCounted

const RegionalTowns = preload("res://scripts/regional_towns.gd")
const RoadMeshChunks = preload("res://scripts/road_mesh_chunks.gd")

# Original, contiguous road network outside the old three towns.
# Points are horizontal metres. All road vertices follow the *same*
# triangulated terrain surface used by collision, not a second height field.
const ROUTES := [
	{"name":"Panorama-Ring","width":6.2,"points":[Vector2(-578,0),Vector2(-674,0),Vector2(-795,-105),Vector2(-825,-280),Vector2(-748,-435),Vector2(-563,-565),Vector2(-340,-630),Vector2(-142,-590),Vector2(0,-612),Vector2(175,-660),Vector2(380,-620),Vector2(570,-530),Vector2(735,-450),Vector2(842,-260),Vector2(815,-115),Vector2(690,0),Vector2(578,0)]},
	{"name":"Nordpass","width":5.0,"points":[Vector2(0,-198),Vector2(0,-270),Vector2(-28,-347),Vector2(38,-420),Vector2(84,-485),Vector2(39,-550),Vector2(0,-612)]},
	{"name":"Westlicher Zubringer","width":5.1,"points":[Vector2(-480,-101),Vector2(-480,-177),Vector2(-505,-250),Vector2(-575,-321),Vector2(-666,-397),Vector2(-748,-435)]},
	{"name":"Östlicher Zubringer","width":5.1,"points":[Vector2(480,-101),Vector2(480,-210),Vector2(538,-300),Vector2(625,-380),Vector2(735,-450)]},
	{"name":"Küstenstraße","width":5.7,"points":[Vector2(480,101),Vector2(480,177),Vector2(530,250),Vector2(662,300),Vector2(786,290),Vector2(880,207),Vector2(900,90),Vector2(815,-115)]},
	{"name":"Werftstraße","width":5.0,"points":[Vector2(-480,101),Vector2(-480,181),Vector2(-535,249),Vector2(-680,265),Vector2(-798,212),Vector2(-838,110),Vector2(-795,-105)]},
	{"name":"Flugplatz-Zufahrt","width":5.0,"points":[Vector2(842,-260),Vector2(910,-260),Vector2(950,-215),Vector2(950,-145)]},
	{"name":"Testfeld-Zufahrt","width":5.0,"points":[Vector2(-825,-280),Vector2(-907,-286),Vector2(-935,-240),Vector2(-935,-184)]}
]
const LANDMARKS := [
	{"name":"Nordhafen","point":Vector2(-3.2,-72),"yaw":0.0},
	{"name":"Westkai","point":Vector2(-480,-48),"yaw":0.0},
	{"name":"Ostkai","point":Vector2(480,-48),"yaw":0.0},
	{"name":"Panoramapass","point":Vector2(-142,-590),"yaw":1.57},
	{"name":"Flugplatz","point":Vector2(950,-140),"yaw":0.0},
	{"name":"Driftpark","point":Vector2(-935,-180),"yaw":0.0},
	{"name":"Küstenblick","point":Vector2(662,300),"yaw":1.57},
	{"name":"Werft","point":Vector2(-680,265),"yaw":1.57}
]
var world
var route_lines:Array[PackedVector2Array]=[]
var total_length:=0.0
var render_batches:Array[Dictionary]=[]
var render_tiles:Array[Dictionary]=[]
var render_groups:Dictionary={}
var render_source_triangles:=0
var render_partition_triangles:=0

func prepare(owner:Node3D)->void:
	world=owner
	if not route_lines.is_empty():
		return
	for route in ROUTES+RegionalTowns.CONNECTORS:
		var points:Array=route.points
		var curve:=Curve3D.new()
		curve.bake_interval=3.0
		for i in range(points.size()):
			var p:Vector2=points[i]
			var prev:Vector2=points[maxi(i-1,0)]
			var next:Vector2=points[mini(i+1,points.size()-1)]
			var tangent:Vector2=(next-prev)*0.13
			curve.add_point(Vector3(p.x,0,p.y),Vector3(-tangent.x,0,-tangent.y),Vector3(tangent.x,0,tangent.y))
		var baked:=curve.get_baked_points()
		var line:=PackedVector2Array()
		for p in baked:
			line.append(Vector2(p.x,p.z))
		route_lines.append(line)
		total_length+=curve.get_baked_length()
		world.road_clearance.register(line,float(route.width),str(route.name))

func build(owner:Node3D,stream:=false)->void:
	prepare(owner)
	var specs:Array=ROUTES+RegionalTowns.CONNECTORS
	for i in range(route_lines.size()):
		_road(route_lines[i],float(specs[i].width))
		if stream:
			await world.get_tree().process_frame
	await _flush_road_meshes(stream)
	# Flat industrial pads: zoned terrain blends gradually into natural hills.
	_airfield()
	if stream:
		await world.get_tree().process_frame
	_driftpark()
	if stream:
		await world.get_tree().process_frame
	_shipyard()
	_festival_venues()
	if stream:
		await world.get_tree().process_frame
	_landscape()
	if stream:
		await world.get_tree().process_frame
	_rest_stop(Vector2(-142,-590), "PANORAMAPASS")
	_rest_stop(Vector2(662,300), "KÜSTENBLICK")
	for loc in LANDMARKS:
		var p:Vector2=loc.point
		world.landmarks.append({"name":loc.name,"point":p,"yaw":loc.yaw})
	print("ATLAS ROADS ",roundi(total_length)," m / ",route_lines.size()," connected routes")
	
func _v(p:Vector2,lift:float)->Vector3:
	return Vector3(p.x,world.terrain_surface(p.x,p.y)+lift,p.y)

func _vertex(st:SurfaceTool,p:Vector2,lift:float)->void:
	st.set_uv(p*0.17)
	st.add_vertex(_v(p,lift))

func _ribbon_face(st:SurfaceTool,a:Vector2,b:Vector2,c:Vector2,d:Vector2,lift:float)->void:
	var order: Array=[a,b,c,a,c,d] if (b-a).cross(c-a)>0 else [a,c,b,a,d,c]
	for p in order:
		_vertex(st,p,lift)

func _mesh(st:SurfaceTool,mat:Material,_label:String,collide:bool)->void:
	st.generate_normals()
	st.generate_tangents()
	st.index()
	var arrays:=st.commit_to_arrays()
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX].is_empty():
		return
	var chunks:=RoadMeshChunks.partition(arrays)
	render_source_triangles+=int(chunks.source_triangles)
	render_partition_triangles+=int(chunks.triangles)
	var bounds:=AABB()
	var first:=true
	for chunk in chunks.chunks:
		var key:=[chunk.tile,mat]
		if not render_groups.has(key):
			render_groups[key]=[]
		render_groups[key].append(chunk.arrays)
		bounds=chunk.bounds if first else bounds.merge(chunk.bounds)
		first=false
	render_batches.append({"bounds":bounds,"triangles":chunks.source_triangles})
	if collide:
		# Same full collision surface as before, independent of render
		# partition. Wheel raycasts see no seams or changed normal data.
		var body:=StaticBody3D.new()
		body.name="AtlasRoadCollision"
		var shape:=CollisionShape3D.new()
		var concave:=ConcavePolygonShape3D.new()
		concave.set_faces(RoadMeshChunks.collision_faces(arrays))
		shape.shape=concave
		body.add_child(shape)
		world.add_child(body)

func _flush_road_meshes(stream:bool)->void:
	var count:=0
	for key in render_groups:
		var mesh:=RoadMeshChunks.mesh_for(render_groups[key])
		var mi:=MeshInstance3D.new()
		mi.name="Road tile"
		mi.mesh=mesh
		mi.material_override=key[1]
		mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(mi)
		render_tiles.append({"bounds":mesh.get_aabb(),"triangles":mesh.surface_get_array_index_len(0)/3})
		count+=1
		if stream and count%12==0:
			await world.get_tree().process_frame
	render_groups.clear()

func _road(line:PackedVector2Array,half:float)->void:
	var asphalt:=SurfaceTool.new()
	var marks:=SurfaceTool.new()
	var shoulder:=SurfaceTool.new()
	for st in [asphalt,marks,shoulder]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var acc:=0.0
	var last_tree:=-100.0
	var last_guard:=-100.0
	var last_lamp:=-100.0
	for i in range(line.size()-1):
		var a:=line[i]
		var b:=line[i+1]
		if a.distance_to(b)<0.001:
			continue
		var t0:Vector2=(line[mini(i+1,line.size()-1)]-line[maxi(0,i-1)]).normalized()
		var t1:Vector2=(line[mini(i+2,line.size()-1)]-line[i]).normalized()
		var n0:=Vector2(-t0.y,t0.x)
		var n1:=Vector2(-t1.y,t1.x)
		# Two strips per lane avoid a broad cross-section bridging curved terrain.
		for u in range(4):
			var lo:=lerpf(-half,half,u/4.0)
			var hi:=lerpf(-half,half,(u+1)/4.0)
			_ribbon_face(asphalt,a+n0*hi,b+n1*hi,b+n1*lo,a+n0*lo,0.12)
		for s in [-1,1]:
			var h:float=float(s)*half
			_ribbon_face(shoulder,a+n0*(h+s*1.1),b+n1*(h+s*1.1),b+n1*h,a+n0*h,0.085)
			_ribbon_face(marks,a+n0*(h-s*0.34),b+n1*(h-s*0.34),b+n1*(h-s*0.48),a+n0*(h-s*0.48),0.143)
		if int(acc/5.5)%2==0:
			_ribbon_face(marks,a+n0*0.09,b+n1*0.09,b-n1*0.09,a-n0*0.09,0.143)
		if acc-last_tree>27.0 and i>9 and i<line.size()-9 and not RegionalTowns.near_junction(a):
			last_tree=acc
			for s in [-1,1]:
				var p:Vector2=a+n0*float(s)*(half+7.5+world.rng.randf_range(0,6))
				if not _in_pad(p):
					world._tree(_v(p,0.0))
		if acc-last_guard>6.0 and world.terrain_surface(a.x,a.y)>4.5 and i>9 and i<line.size()-9 and not RegionalTowns.near_junction(a) and not RegionalTowns.in_settlement(a,12):
			last_guard=acc
			for s in [-1,1]:
				var p:Vector2=a+n0*float(s)*(half+0.78)
				var yaw:=atan2(t0.x,t0.y)
				if not world.road_clearance.clear(p,Vector2(0.16,6.1),yaw):
					continue
				var q:=_v(p,0.0)
				world._box(q+Vector3.UP*0.48,Vector3(0.10,0.96,0.12),world.metal)
				world._box(q+Vector3.UP*0.73,Vector3(0.16,0.23,6.1),world.metal,atan2(t0.x,t0.y))
				world._obstacle(q+Vector3.UP*0.47,Vector3(0.16,0.86,6.1),atan2(t0.x,t0.y))
		if acc-last_lamp>67 and world.terrain_surface(a.x,a.y)<1.0 and i>12 and i<line.size()-12 and not RegionalTowns.near_junction(a):
			last_lamp=acc
			world._lamp(_v(a+n0*(half+1.6),0.0))
		acc+=a.distance_to(b)
	_mesh(asphalt,world.asphalt_ribbon,"Atlas asphalt road",true)
	_mesh(shoulder,world.concrete,"Gravel shoulder",false)
	_mesh(marks,world.paint,"Road markings",false)
	world.map_lines.append(line)

func _in_pad(p:Vector2)->bool:
	return RegionalTowns.in_settlement(p,16) or absf(p.x-950)<94 and absf(p.y+70)<188 or absf(p.x+935)<80 and absf(p.y+112)<150

func _flat_box(p:Vector2,size:Vector2,mat:Material)->void:
	world._solid(_v(p,0.06),Vector3(size.x,0.12,size.y),mat)

func _mark(p:Vector2,size:Vector2)->void:
	world._box(_v(p,0.136),Vector3(size.x,0.018,size.y),world.paint)

func _airfield()->void:
	var p:=Vector2(950,-35)
	_flat_box(p,Vector2(29,270),world.asphalt)
	_flat_box(Vector2(1014,-127),Vector2(76,99),world.concrete)
	_flat_box(Vector2(986,-127),Vector2(82,16),world.asphalt)
	for s in [-1,1]:
		_mark(p+Vector2(s*13.4,0),Vector2(0.22,266))
		for k in range(5):
			_mark(p+Vector2(s*2.7+float(k-2)*1.5,-153),Vector2(0.75,8))
			_mark(p+Vector2(s*2.7+float(k-2)*1.5,83),Vector2(0.75,8))
	for z in range(-130,70,19):
		_mark(Vector2(950,z),Vector2(0.38,8.5))
	for z in [-156,-98]:
		var h:=Vector2(1048,z)
		world._solid(_v(h,3.8),Vector3(35,7.6,34),world.metal)
		world._box(_v(h+Vector2(-17.65,0),3.1),Vector3(0.15,5.9,22),world.dark)
		world._box(_v(h,7.8),Vector3(36,0.4,35),world.roof)
	world._solid(_v(Vector2(1017,-65),6),Vector3(7,12,7),world.concrete)
	world._box(_v(Vector2(1017,-65),12.8),Vector3(11,2.1,11),world.glass)
	world._sign(_v(Vector2(1017,-59),4.4),0,"NORDHAFEN AIRFIELD",0.48)
	world.map_lines.append(PackedVector2Array([Vector2(950,-170),Vector2(950,100)]))
	world.map_lines.append(PackedVector2Array([Vector2(950,-127),Vector2(1030,-127)]))

func _driftpark()->void:
	_flat_box(Vector2(-935,-112),Vector2(100,166),world.asphalt)
	for s in [-1,1]:
		_mark(Vector2(-935+s*47,-112),Vector2(0.2,157))
		_mark(Vector2(-935,-112+s*79),Vector2(93,0.2))
	# Coned slalom and circular skidpad, open rather than solid barriers.
	for i in range(8):
		var p:=Vector2(-960+sin(i*1.8)*4,-172+i*14)
		world._box(_v(p,0.15),Vector3(0.42,0.08,0.42),world.dark)
		world._box(_v(p,0.34),Vector3(0.19,0.35,0.19),world._mat("ef5b23",0.8))
	for ring in [17.0,27.0]:
		for i in range(72):
			var a:=TAU*i/72
			var p:Vector2=Vector2(-916,-99)+Vector2(cos(a),sin(a))*float(ring)
			world._box(_v(p,0.137),Vector3(0.13,0.014,ring*TAU/72.0+0.08),world.paint, -a)
	world._sign(_v(Vector2(-935,-26),2.7),PI,"HAFENWERK DRIFTPARK",0.54)
	world.map_lines.append(PackedVector2Array([Vector2(-935,-195),Vector2(-935,-29)]))

func _shipyard()->void:
	for i in range(4):
		var p:=Vector2(-630-i*43,307)
		var base:float=world.terrain_surface(p.x,p.y)
		world._solid(Vector3(p.x,base+4.4,p.y),Vector3(31,8.8,25),world.metal)
		world._box(Vector3(p.x,base+9.0,p.y),Vector3(32,0.41,26),world.roof)
		for k in range(3):
			world._box(Vector3(p.x+(k-1)*9,base+3,p.y-12.65),Vector3(7,5.8,0.19),world.dark)
		world._lamp(_v(Vector2(p.x,p.y-17),0))
		world._container(_v(p+Vector2(-15,20),1.3),world._mat(["9e4d32","3a707d","b8a47a","425665"][i],0.7,0.25))

# Original motorsport venues, built into existing graded pads. Shared
# spatial batches handle trim, seating, railings, paint, posts and roof.
func _festival_venues()->void:
	var teal:Material=world._mat("286c67",0.58,0.12)
	var white:Material=world._mat("e5dfd1",0.78)
	var amber:Material=world._mat("d28b43",0.72)
	var black:Material=world._mat("252f36",0.86)
	# Runway timing zones: markings only, no collider or geometry over the lanes.
	for z in [-145.0,55.0,72.0]:
		for i in range(14):
			world._box(_v(Vector2(950+(i-6.5)*2,z),0.139),Vector3(1.95,0.012,0.8),white if i%2==0 else black)
		for side in [-1,1]:
			var p:=Vector2(950+side*15.3,z)
			world._box(_v(p,1.1),Vector3(0.23,2.2,0.23),world.metal)
			world._box(_v(p,1.99),Vector3(0.46,0.35,0.43),amber)
			world._obstacle(_v(p,1.1),Vector3(0.23,2.2,0.23))
	# Apron grandstand sits outside the runway edge. Actual stepped seating,
	# roof supports, fascia, rail and a viewing pavement.
	var stand:=Vector2(983,-35)
	_flat_box(stand,Vector2(26,42),world.concrete)
	for i in range(5):
		var p:=stand+Vector2(-6+i*2.7,0)
		world._solid(_v(p,0.25+i*0.23),Vector3(2.7,0.50+i*0.46,33),world.concrete)
		for k in range(11):
			var seat:=p+Vector2(0,(k-5)*2.8)
			world._box(_v(seat,0.66+i*0.46),Vector3(1.15,0.19,2.3),teal if k%3!=0 else white)
			world._box(_v(seat+Vector2(0.48,0),0.86+i*0.46),Vector3(0.16,0.45,2.3),teal)
	for z in [-18.0,18.0]:
		for x in [-10.0,9.0]:
			var post:=stand+Vector2(x,z)
			world._box(_v(post,2.8),Vector3(0.28,5.6,0.28),world.metal)
			world._obstacle(_v(post,2.8),Vector3(0.28,5.6,0.28))
	world._box(_v(stand,5.6),Vector3(23,0.30,38),world.roof)
	world._box(_v(stand+Vector2(-11.5,0),5.45),Vector3(0.23,0.72,38),teal)
	world._sign(_v(stand+Vector2(-11.65,0),5.45),-PI/2,"NORDHAFEN  MOTOR CLUB",0.5)
	for side in [-1,1]:
		var p:=stand+Vector2(-9.8,side*17)
		world._box(_v(p,0.72),Vector3(0.12,1.4,1.8),world.metal)
		world._obstacle(_v(p,0.72),Vector3(0.12,1.4,1.8))
	# Drift paddock garage, windows, shutters, identity, paved working apron.
	# West of the skidpad; no wall on the circle or the entry road.
	var shop:=Vector2(-1001,-105)
	_flat_box(shop+Vector2(7,0),Vector2(26,47),world.concrete)
	world._solid(_v(shop,2.8),Vector3(16,5.6,38),world.metal)
	world._box(_v(shop,5.75),Vector3(17,0.30,39),world.roof)
	world._box(_v(shop+Vector2(8.13,0),4.75),Vector3(0.20,1.10,37),teal)
	world._sign(_v(shop+Vector2(8.28,0),4.81),PI/2,"HAFENWERK   PERFORMANCE",0.62)
	for z in [-12.0,0.0,12.0]:
		var door:=shop+Vector2(8.14,z)
		world._box(_v(door,2.05),Vector3(0.18,3.8,8.5),black)
		for row in range(9):
			world._box(_v(door+Vector2(0.13,0),0.40+row*0.40),Vector3(0.09,0.055,8.3),world.metal)
		world._box(_v(door+Vector2(0.25,0),2.85),Vector3(0.07,0.66,6.6),world.glass)
		for side in [-1,1]:
			var post:=door+Vector2(2.0,side*4.9)
			world._box(_v(post,0.60),Vector3(0.18,1.20,0.18),amber)
			world._obstacle(_v(post,0.60),Vector3(0.18,1.20,0.18))
		_mark(shop+Vector2(12,z+4.4),Vector2(6.5,0.12))
	# Low spectator barrier behind the paddock, open entrances at both ends.
	for z in range(-73,-41,4):
		var p:=Vector2(-990,z)
		world._box(_v(p,0.55),Vector3(0.16,1.1,0.16),world.metal)
		world._box(_v(p,0.83),Vector3(0.10,0.20,3.8),teal)
		world._obstacle(_v(p,0.55),Vector3(0.14,1.1,3.8))
	# Racing approach: numbered practice bays with unique linings.
	for z in [-166.0,-155.0,-144.0]:
		for dx in [-1.6,1.6]:
			_mark(Vector2(-972+dx,z),Vector2(0.13,5.3))
		_mark(Vector2(-972,z-2.65),Vector2(3.2,0.14))

func _rest_stop(p:Vector2,caption:String)->void:
	var q:=p+Vector2(0,14)
	for offset in [14.0,20.0,26.0,32.0]:
		q=p+Vector2(0,offset)
		if world.road_clearance.clear(q,Vector2(18,9)):
			break
	if not world.road_clearance.clear(q,Vector2(18,9)):
		return
	world._box(_v(q,0.10),Vector3(18,0.20,8),world.concrete)
	world._box(_v(q,0.55),Vector3(13,1.1,0.26),world.metal)
	world._obstacle(_v(q,0.55),Vector3(13,1.1,0.26))
	world._sign(_v(q,2.15),0,caption,0.54)
	for dx in [-7,7]:
		world._lamp(_v(q+Vector2(dx,2),0))

func _round_structure(p:Vector3,radius:float,top:float,height:float,mat:Material,label:String)->MeshInstance3D:
	var mesh:=CylinderMesh.new()
	mesh.top_radius=top
	mesh.bottom_radius=radius
	mesh.height=height
	mesh.radial_segments=24
	var obj:=MeshInstance3D.new()
	obj.name=label
	obj.mesh=mesh
	obj.position=p
	obj.material_override=mat
	world.add_child(obj)
	return obj

func _landscape()->void:
	var ivory:Material=world._mat("d4d7d2",0.67,0.12)
	var red:Material=world._mat("a53a35",0.68,0.08)
	# Lighthouse on the far coastal ridge, distinct silhouette at night.
	var center:=Vector2(706,385)
	var foot:=_v(center,0.0)
	world._obstacle(foot+Vector3.UP*2,Vector3(4.6,4,4.6),0.0,true)
	_round_structure(foot+Vector3.UP*7.0,2.4,1.8,14.0,ivory,"Coast lighthouse")
	for i in [3.0,8.5]:
		_round_structure(foot+Vector3.UP*float(i),2.3-float(i)*0.043,2.25-float(i)*0.043,1.9,red,"Painted tower band")
	_round_structure(foot+Vector3.UP*14.2,2.3,2.3,0.36,world.metal,"Lighthouse gallery")
	_round_structure(foot+Vector3.UP*15.3,1.55,1.55,1.8,world.glass,"Lighthouse lantern")
	_round_structure(foot+Vector3.UP*16.65,1.9,0.15,1.1,red,"Metal cap")
	for q in range(12):
		var angle:=TAU*q/12
		world._box(foot+Vector3(cos(angle)*2.12,14.7,sin(angle)*2.12),Vector3(0.055,0.82,0.055),world.metal)
	# Rolling wind turbines on northern ridges, far from the carriageway.
	for i in range(4):
		var p:=Vector2(-385+i*123,-750+37*sin(i*1.6))
		var at:=_v(p,0)
		world._obstacle(at+Vector3.UP*2,Vector3(2.2,4,2.2),0.0,true)
		_round_structure(at+Vector3.UP*15,1.15,0.49,30,ivory,"Wind turbine tower")
		world._box(at+Vector3(0,30,0),Vector3(3.1,1.0,1.0),ivory)
		var rotor:=Node3D.new()
		rotor.position=at+Vector3(0,30,0.68)
		world.add_child(rotor)
		var hub:=_round_structure(Vector3.ZERO,0.45,0.45,0.65,ivory,"Turbine hub")
		hub.reparent(rotor,false)
		hub.position=Vector3.ZERO
		hub.rotation.x=PI*0.5
		for n in range(3):
			var blade:=MeshInstance3D.new()
			var shape:=BoxMesh.new()
			shape.size=Vector3(0.53,10.0,0.13)
			blade.mesh=shape
			blade.material_override=ivory
			var a:=TAU*n/3.0
			blade.rotation.z=a
			blade.position=Vector3(-sin(a)*5.35,cos(a)*5.35,0)
			rotor.add_child(blade)
		world.rotors.append(rotor)
	# Forest groups at varied distances from the new passes. Never put trees
	# within the traversable road or the two paved driving venues.
	var forest_centers:=[Vector2(-626,-690),Vector2(-250,-490),Vector2(190,-475),Vector2(445,-740),Vector2(660,-550),Vector2(-691,367),Vector2(789,400)]
	for c in forest_centers:
		for i in range(24):
			var p:Vector2=c+Vector2(world.rng.randf_range(-48,48),world.rng.randf_range(-41,41))
			if _near_road(p,15.0) or _in_pad(p):
				continue
			world._tree(_v(p,0.0))
	# Physically shaded irregular rocks grouped in a single instanced mesh.
	var rock:=SphereMesh.new()
	rock.radius=0.8
	rock.height=1.6
	rock.radial_segments=9
	rock.rings=5
	var rock_tiles:Dictionary={}
	for center_point in [Vector2(-614,-623),Vector2(105,-520),Vector2(550,-605),Vector2(681,378)]:
		for i in range(15):
			var p:Vector2=center_point+Vector2(world.rng.randf_range(-36,36),world.rng.randf_range(-40,40))
			if _near_road(p,10.0):
				continue
			var dims:=Vector3(world.rng.randf_range(0.8,2.7),world.rng.randf_range(0.7,1.9),world.rng.randf_range(1.0,3.8))
			var yaw:float=world.rng.randf_range(0,TAU)
			if not world.road_clearance.clear(p,Vector2(dims.x,dims.z)*1.6,yaw):
				continue
			var tile:=Vector2i(floori(p.x/64.0),floori(p.y/64.0))
			if not rock_tiles.has(tile):
				rock_tiles[tile]=[]
			rock_tiles[tile].append(Transform3D(Basis(Vector3.UP,yaw).scaled_local(dims),_v(p,0.20)))
			# low boulders are physical away from every traversable road
			var height:=dims.y*1.6
			world._obstacle(_v(p,maxf(0.20,height*0.16)),Vector3(dims.x*1.30,height*0.65,dims.z*1.30),yaw)
	for tile in rock_tiles:
		var transforms:Array=rock_tiles[tile]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=rock
		mm.instance_count=transforms.size()
		for i in range(transforms.size()):
			mm.set_instance_transform(i,transforms[i])
		var group:=MultiMeshInstance3D.new()
		group.multimesh=mm
		group.material_override=Pbr.material("rock",Color("747973"))
		world.add_child(group)

func _near_road(p:Vector2,radius:float)->bool:
	for line in route_lines:
		for i in range(0,line.size(),4):
			if line[i].distance_squared_to(p)<radius*radius:
				return true
	return false

