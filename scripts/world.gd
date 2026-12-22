class_name HarborWorld
extends Node3D

const StreetTraffic = preload("res://scripts/street_traffic.gd")
const StagedLoad = preload("res://scripts/staged_load.gd")
const RegionalTowns = preload("res://scripts/regional_towns.gd")
const RoadClearance = preload("res://scripts/road_clearance.gd")
var road_clearance:=RoadClearance.new()
var city_resources:Dictionary={}
var city_preloaded:=false
# Original coastal city. Geometry is measured in metres; street and collision
# layouts use one grid rather than placing randomly rotated buildings on roads.
var traffic_signals:Array[Dictionary]=[]
var signal_clock:=0.0
var park_spots: Array[Vector3] = []
var map_lines:Array[PackedVector2Array]=[]
var landmarks:Array[Dictionary]=[]
var atlas:CoastalExpansion
var rotors:Array[Node3D]=[]
var road_points: Array[Vector3] = []
var rng := RandomNumberGenerator.new()
var groups := {}
var palette := {}
var glass: StandardMaterial3D
var concrete: StandardMaterial3D
var asphalt: StandardMaterial3D
var asphalt_ribbon: StandardMaterial3D
var brick: StandardMaterial3D
var roof: StandardMaterial3D
var paint: StandardMaterial3D
var metal: StandardMaterial3D
var grass: StandardMaterial3D
var dark: StandardMaterial3D
const ROAD_TOP:=0.048
const GRID := 48.0
const ROAD_HALF := 6.5

var facade_materials:Dictionary={}
var proxy_mesh_cache:Dictionary={}
var shared_window_mesh:=BoxMesh.new()
var safe_mode:=OS.has_feature("android") or "--safe-mode" in OS.get_cmdline_user_args()

func city_scene(path:String)->PackedScene:
	if city_preloaded:
		return city_resources.get(path) as PackedScene
	return load(path) as PackedScene if ResourceLoader.exists(path) else null

func _prepare_city_assets(progress:Callable)->void:
	var paths:Array[String]=[]
	for spec in Catalog.CARS:
		paths.append(str(spec.traffic))
	for name in TREE_ASSETS:
		paths.append("res://assets/district/"+str(name)+".glb")
	for i in range(paths.size()):
		if progress.is_valid():
			progress.call("Stadtmodelle %d/%d"%[i+1,paths.size()])
		await get_tree().process_frame
		var scene:=await StagedLoad.resource(get_tree(),paths[i],"PackedScene",15000) as PackedScene
		if scene!=null:
			city_resources[paths[i]]=scene
	city_preloaded=true

func _plan_roads()->void:
	for district in [[Vector2.ZERO,4],[Vector2(480,0),2],[Vector2(-480,0),2]]:
		var origin:Vector2=district[0]
		var rings:int=district[1]
		var extent:=float(rings)*GRID+ROAD_HALF
		for i in range(-rings,rings+1):
			var q:=i*GRID
			road_clearance.register(PackedVector2Array([origin+Vector2(q,-extent),origin+Vector2(q,extent)]),ROAD_HALF,"city")
			road_clearance.register(PackedVector2Array([origin+Vector2(-extent,q),origin+Vector2(extent,q)]),ROAD_HALF,"city")
	for span in [Vector2(-384,-192),Vector2(192,384)]:
		road_clearance.register(PackedVector2Array([Vector2(span.x,0),Vector2(span.y,0)]),ROAD_HALF,"connector")
	road_clearance.register(PackedVector2Array([Vector2(-197,204),Vector2(197,204)]),4.5,"quay road")
	for x in [-192,0,192]:
		road_clearance.register(PackedVector2Array([Vector2(x,192),Vector2(x,204)]),4.5,"quay access")
	atlas=CoastalExpansion.new()
	atlas.prepare(self)
	road_clearance.register(PackedVector2Array([Vector2(950,-170),Vector2(950,100)]),14.5,"runway")
	road_clearance.register(PackedVector2Array([Vector2(950,-127),Vector2(1030,-127)]),8.0,"taxiway")
	road_clearance.register(PackedVector2Array([Vector2(-935,-195),Vector2(-935,-29)]),5.4,"drift access")
	for town in RegionalTowns.TOWNS:
		var c:Vector2=town.center
		var xs:Array=town.xs
		var zs:Array=town.zs
		for x in xs:
			road_clearance.register(PackedVector2Array([c+Vector2(x,zs[0]-RegionalTowns.HALF),c+Vector2(x,zs[-1]+RegionalTowns.HALF)]),RegionalTowns.HALF,str(town.name))
		for z in zs:
			road_clearance.register(PackedVector2Array([c+Vector2(xs[0]-RegionalTowns.HALF,z),c+Vector2(xs[-1]+RegionalTowns.HALF,z)]),RegionalTowns.HALF,str(town.name))

func build(stream:=false, progress:=Callable()) -> void:
	rng.seed = 783
	_plan_roads()
	asphalt = Pbr.material("asphalt", Color("92989f"))
	if stream:
		await get_tree().process_frame
	concrete = Pbr.material("concrete", Color("c4bcb0"))
	if stream:
		await get_tree().process_frame
	brick = Pbr.material("brick", Color("c6ada0"))
	if stream:
		await get_tree().process_frame
	roof = Pbr.material("roof", Color("737578"))
	if stream:
		await get_tree().process_frame
	metal = Pbr.material("metal", Color("8d9297"))
	if stream:
		await get_tree().process_frame
	grass = Pbr.material("grass", Color("89ae7c"))
	if stream:
		await get_tree().process_frame
	glass = _mat("203344", 0.2, 0.63)
	glass.clearcoat_enabled=true
	glass.clearcoat=0.82
	asphalt.roughness=0.74
	asphalt.normal_scale=0.48
	# Curved coastal roads already carry continuous metre-based UVs.
	# Preserve the PBR textures without the triple-axis sampling cost.
	asphalt_ribbon=asphalt.duplicate() as StandardMaterial3D
	asphalt_ribbon.uv1_triplanar=false
	asphalt_ribbon.uv1_world_triplanar=false
	asphalt_ribbon.uv1_scale=Vector3.ONE*(0.19/0.17)
	paint = _mat("ded8c4", 0.79)
	dark = _mat("30363b", 0.86)
	bulbs=_mat("e5dfc6",0.22)
	bulbs.emission_enabled=true
	bulbs.emission=Color("ffdc9e")
	bulbs.emission_energy_multiplier=0.05
	lit_glass=_mat("344857",0.21,0.46)
	lit_glass.emission_enabled=true
	lit_glass.emission=Color("ffcd88")
	lit_glass.emission_energy_multiplier=0.035
	if stream:
		progress.call("Gelände")
		await _terrain(true)
	else:
		_terrain()
	_water()
	if stream:
		await _prepare_city_assets(progress)
		progress.call("Innenstadt")
		await _district(Vector3.ZERO, 4, true, true)
		progress.call("Stadtviertel")
		await _district(Vector3(480, 0, 0), 2, false, true)
		await _district(Vector3(-480, 0, 0), 2, false, true)
	else:
		_district(Vector3.ZERO, 4, true)
		_district(Vector3(480, 0, 0), 2, false)
		_district(Vector3(-480, 0, 0), 2, false)
	_connector(-384.0, -192.0)
	_connector(192.0, 384.0)
	_harbor()
	_parking()
	if stream:
		progress.call("Küstenstraßen")
		await atlas.build(self,true)
		progress.call("Lindenfeld, Falkenstadt, Seeblick, Auenried")
		await RegionalTowns.new().build(self,true)
		progress.call("Stadtgeometrie")
		await _flush(true)
		await _flush_trees(true)
	else:
		atlas.build(self)
		RegionalTowns.new().build(self,false)
		_flush()
		_flush_trees()
	road_points = [Vector3(0, 0, -144), Vector3(0, 0, 0), Vector3(480, 0, 0)]

func height_at(x: float, z: float) -> float:
	var coast := smoothstep(214.0, 270.0, z) * (1.0 - smoothstep(235.0, 340.0, absf(x)))
	var edge := maxf(absf(x) - 620.0, absf(z) - 270.0)
	var hill := smoothstep(0.0, 220.0, edge)
	var wave := 24.0 + 14.0 * sin(x * 0.009 + z * 0.003) + 10.0 * cos(z * 0.013 - x * 0.004)
	var natural:=hill * maxf(wave, 3.0) - coast * 6.0
	# Level the runway, apron and test area with broad graded shoulders.
	var air:=maxf(absf(x-992.0)-110.0,absf(z+40.0)-168.0)
	var drift:=maxf(absf(x+935.0)-73.0,absf(z+112.0)-103.0)
	natural=lerpf(9.0,natural,smoothstep(0.0,95.0,air))
	natural=lerpf(11.0,natural,smoothstep(0.0,90.0,drift))
	return RegionalTowns.grade(x,z,natural)

const HEIGHT_MIN_X:=-144
const HEIGHT_MIN_Z:=-144
const HEIGHT_NX:=289
const HEIGHT_NZ:=241
var grid_heights:=PackedFloat64Array()

func _prepare_height_grid(stream:bool)->void:
	grid_heights.resize(HEIGHT_NX*HEIGHT_NZ)
	for x in range(HEIGHT_NX):
		for z in range(HEIGHT_NZ):
			grid_heights[x*HEIGHT_NZ+z]=height_at(float(x+HEIGHT_MIN_X)*10.0,float(z+HEIGHT_MIN_Z)*10.0)
		if stream and x%12==11:
			await get_tree().process_frame

func _grid_height(x:int,z:int)->float:
	var ix:=x-HEIGHT_MIN_X
	var iz:=z-HEIGHT_MIN_Z
	if not grid_heights.is_empty() and ix>=0 and ix<HEIGHT_NX and iz>=0 and iz<HEIGHT_NZ:
		return grid_heights[ix*HEIGHT_NZ+iz]
	return height_at(float(x)*10.0,float(z)*10.0)

# Existing terrain triangles use diagonal a-c on a 10m grid.
func terrain_surface(x:float,z:float)->float:
	var ix:=floori(x/10.0)
	var iz:=floori(z/10.0)
	var u:float=(x-ix*10.0)/10.0
	var v:float=(z-iz*10.0)/10.0
	var a:=_grid_height(ix,iz)
	var c:=_grid_height(ix+1,iz+1)
	if u>=v:
		return a*(1-u)+_grid_height(ix+1,iz)*(u-v)+c*v
	return a*(1-v)+_grid_height(ix,iz+1)*(v-u)+c*u

func _terrain(stream:=false) -> void:
	await _prepare_height_grid(stream)
	# The heightfield has continuous UVs and tangents; box props retain triplanar mapping.
	var ground_material:=grass.duplicate() as StandardMaterial3D
	ground_material.uv1_triplanar=false
	ground_material.uv1_world_triplanar=false
	ground_material.uv1_scale=Vector3.ONE*(0.19/0.18)
	var cell := 240.0
	var steps := 24
	for cx in range(-6, 6):
		for cz in range(-6, 4):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for ix in range(steps):
				for iz in range(steps):
					var x := float(cx) * cell + float(ix) * cell / steps
					var z := float(cz) * cell + float(iz) * cell / steps
					var d := cell / steps
					var gx:=floori(x/10.0)
					var gz:=floori(z/10.0)
					var a := Vector3(x, _grid_height(gx,gz), z)
					var b := Vector3(x+d, _grid_height(gx+1,gz), z)
					var c := Vector3(x+d, _grid_height(gx+1,gz+1), z+d)
					var e := Vector3(x, _grid_height(gx,gz+1), z+d)
					for v in [a,b,c,a,c,e]:
						st.set_uv(Vector2(v.x,v.z) * 0.18)
						st.add_vertex(v)
			st.generate_normals()
			st.generate_tangents()
			st.index()
			var mesh := st.commit()
			var instance := MeshInstance3D.new()
			instance.mesh = mesh
			instance.material_override = ground_material
			if safe_mode:
				instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(instance)
			var body := StaticBody3D.new()
			body.set_meta("tire_grip",0.64)
			body.set_meta("rolling_resistance",0.78)
			var shape := CollisionShape3D.new()
			shape.shape = mesh.create_trimesh_shape()
			body.add_child(shape)
			add_child(body)
			if stream:
				await get_tree().process_frame

func _water() -> void:
	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(510, 620)
	surface.mesh = plane
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/harbor_water.gdshader")
	surface.material_override = material
	surface.position = Vector3(0, -0.75, 520)
	surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)

func _mat(hex: String, rough: float, metallic: float = 0.0) -> StandardMaterial3D:
	var key := hex + str(rough) + str(metallic)
	if palette.has(key):
		return palette[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(hex)
	m.roughness = rough
	m.metallic = metallic
	palette[key] = m
	return m

func _box(p: Vector3, size: Vector3, material: Material, yaw: float = 0.0) -> void:
	# Smaller spatial batches allow the renderer to reject off-camera geometry.
	var tile := Vector2i(floori(p.x / 48.0), floori(p.z / 48.0))
	var key := [tile, material]
	if not groups.has(key):
		groups[key] = []
	var basis := Basis(Vector3.UP, yaw).scaled_local(size)
	groups[key].append(Transform3D(basis, p))

# One static body per grid cell. Collision shapes are shared, independent of
# visual LODs. Layer 2 blocks the chassis without pulling the chase camera
# into the car each time a thin pole passes between it and the player.
const PROP_LAYER:=2
var prop_cells:Dictionary={}
var prop_shapes:Dictionary={}
var ground_cells:Dictionary={}

func _obstacle(p:Vector3,size:Vector3,yaw:=0.0,round_post:=false)->void:
	var cell:=Vector2i(floori(p.x/32.0),floori(p.z/32.0))
	if not prop_cells.has(cell):
		var body:=StaticBody3D.new()
		body.position=Vector3(cell.x*32.0,0,cell.y*32.0)
		body.collision_layer=PROP_LAYER
		body.collision_mask=0
		add_child(body)
		prop_cells[cell]=body
	var owner_body:StaticBody3D=prop_cells[cell]
	var key:=[size,round_post]
	if not prop_shapes.has(key):
		if round_post:
			var cylinder:=CylinderShape3D.new()
			cylinder.radius=size.x*0.5
			cylinder.height=size.y
			prop_shapes[key]=cylinder
		else:
			var box:=BoxShape3D.new()
			box.size=size
			prop_shapes[key]=box
	var id:=owner_body.create_shape_owner(owner_body)
	owner_body.shape_owner_set_transform(id,Transform3D(Basis(Vector3.UP,yaw),p-owner_body.position))
	owner_body.shape_owner_add_shape(id,prop_shapes[key])

func _solid(p: Vector3, size: Vector3, material: Material) -> void:
	_box(p, size, material)
	# Flat road and sidewalk boxes retain exact positions, dimensions and
	# surface metadata. One compound static body per cell/class replaces
	# dozens of individual scene nodes without affecting contact physics.
	if size.y<=0.25 and minf(size.x,size.z)>=3.0:
		var curb:=material==concrete
		var cell:=Vector2i(floori(p.x/96.0),floori(p.z/96.0))
		var key:=[cell,curb]
		if not ground_cells.has(key):
			var tile:=StaticBody3D.new()
			tile.position=Vector3(cell.x*96.0,0,cell.y*96.0)
			tile.collision_mask=0
			if curb:
				tile.set_meta("tire_grip",0.88)
				tile.set_meta("rolling_resistance",0.20)
			add_child(tile)
			ground_cells[key]=tile
		var tile:StaticBody3D=ground_cells[key]
		var shape_key:=[size,false]
		if not prop_shapes.has(shape_key):
			var box:=BoxShape3D.new()
			box.size=size
			prop_shapes[shape_key]=box
		var id:=tile.create_shape_owner(tile)
		tile.shape_owner_set_transform(id,Transform3D(Basis.IDENTITY,p-tile.position))
		tile.shape_owner_add_shape(id,prop_shapes[shape_key])
		return
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var collision := BoxShape3D.new()
	if material==concrete and size.y<=0.25:
		body.set_meta("tire_grip",0.88)
		body.set_meta("rolling_resistance",0.20)
	collision.size = size
	shape.shape = collision
	body.add_child(shape)
	body.position = p
	add_child(body)
	# Only solid, large opaque geometry may occlude. In particular never
	# use glass, fences or collision-only proxy geometry as occluders.
	if size.x>=5.0 and size.y>=4.0 and size.z>=5.0 and material is StandardMaterial3D and material.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED:
		var occluder:=OccluderInstance3D.new()
		var core:=BoxOccluder3D.new()
		core.size=size*0.97
		occluder.occluder=core
		occluder.position=p
		add_child(occluder)

func _flush(stream:=false) -> void:
	var count:=0
	var cube:=BoxMesh.new()
	for key in groups:
		var transforms: Array = groups[key]
		var material:Material=key[1]
		var instance:GeometryInstance3D
		if safe_mode and material is StandardMaterial3D and material.uv1_world_triplanar:
			var baked:=MeshInstance3D.new()
			baked.mesh=Pbr.box_uv_mesh(transforms)
			baked.material_override=Pbr.planar_material(material)
			instance=baked
		else:
			var batch:=MultiMeshInstance3D.new()
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=cube
			mm.instance_count=transforms.size()
			for i in range(transforms.size()):
				mm.set_instance_transform(i,transforms[i])
			batch.multimesh=mm
			batch.material_override=material
			instance=batch
		# Roads, tiny trim and thin flat markings don't need shadow passes.
		var casts_shadow:=false
		for transform in transforms:
			if transform.basis.y.length()>(0.65 if safe_mode else 0.04):
				casts_shadow=true
				break
		if material==asphalt or not casts_shadow:
			instance.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		count+=1
		if stream and count%12==0:
			await get_tree().process_frame
	groups.clear()

func _district(origin: Vector3, rings: int, downtown: bool, stream:=false) -> void:
	var extent := float(rings) * GRID
	for i in range(-rings, rings+1):
		var q := float(i) * GRID
		map_lines.append(PackedVector2Array([Vector2(origin.x+q,origin.z-extent-ROAD_HALF),Vector2(origin.x+q,origin.z+extent+ROAD_HALF)]))
		map_lines.append(PackedVector2Array([Vector2(origin.x-extent-ROAD_HALF,origin.z+q),Vector2(origin.x+extent+ROAD_HALF,origin.z+q)]))
		# Horizontal strips own the intersections; vertical strips fill only the gaps.
		_solid(origin+Vector3(0,0.024,q), Vector3(extent*2+ROAD_HALF*2,0.048,ROAD_HALF*2), asphalt)
		for segment in range(-rings,rings):
			var z:float=(float(segment)+0.5)*GRID
			_box(origin+Vector3(q,0.024,z),Vector3(ROAD_HALF*2,0.048,GRID-ROAD_HALF*2),asphalt)
		# One continuous physics shape per vertical road, independent of render segments.
		var road_body:=StaticBody3D.new()
		var road_shape:=CollisionShape3D.new()
		var road_bounds:=BoxShape3D.new()
		road_bounds.size=Vector3(ROAD_HALF*2,0.046,extent*2+ROAD_HALF*2)
		road_shape.shape=road_bounds
		road_body.add_child(road_shape)
		road_body.position=origin+Vector3(q,0.023,0)
		add_child(road_body)
		for j in range(-rings,rings):
			var mid := (float(j)+0.5)*GRID
			_mark_segment(origin+Vector3(q,0.06,mid),false,downtown)
			_mark_segment(origin+Vector3(mid,0.06,q),true,downtown)
	for i in range(-rings,rings):
		for j in range(-rings,rings):
			var c := origin + Vector3((float(i)+0.5)*GRID,0,(float(j)+0.5)*GRID)
			var is_service:=not downtown and c.distance_to(Vector3(504,0,-24))<1.0
			_solid(c+Vector3.UP*0.09, Vector3(35,0.18,35), concrete)
			for sign_x in [-1,1]:
				for section in range(-5,6):
					var shift:=float(section)*3.1
					_box(c+Vector3(sign_x*17.35,0.19,shift),Vector3(0.27,0.09,3.06),concrete)
					if not (is_service and sign_x==1 and absf(shift)<6.5):
						_box(c+Vector3(shift,0.19,sign_x*17.35),Vector3(3.06,0.09,0.27),concrete)
				var drain:=c+Vector3(sign_x*17.94,0.054,sign_x*11)
				_box(drain,Vector3(0.44,0.01,0.81),dark)
				for k in range(-4,5):
					_box(drain+Vector3(0,0.009,k*0.085),Vector3(0.42,0.01,0.033),metal)
			if downtown and (absf(c.x)<78 or absf(c.z)<30):
				_pedestrian_paving(c)
				_furniture(c)
			var is_park := (not downtown and i==0 and j==0) or downtown and ((i==0 and j==0) or (i == -2 and j == 1) or (i==1 and j==0))
			var is_square:=downtown and ((i==-1 and j==-1) or (i==2 and j==1) or (i==-3 and j==-2))
			var zone:=_district_style(c)
			if is_service:
				_service_station(c)
			elif is_park:
				_lot(c)
			elif is_square:
				_public_square(c, i==-1)
			else:
				var profile := rng.randi_range(0,4)
				var stories := rng.randi_range(2,7) if downtown else rng.randi_range(1,3)
				var w := rng.randf_range(24,30)
				var d := rng.randf_range(22,29)
				if zone=="residential":
					stories=2
					w=minf(w,18.0)
					d=minf(d,20.0)
					_residential_garden(c)
				elif zone=="industrial":
					stories=2
					# Service aprons remain within the block, not in the live lanes.
					_box(c+Vector3(0,0.187,-14.0),Vector3(26.0,0.012,5.0),asphalt)
					for bay in range(-2,3):
						_box(c+Vector3(bay*4.5,0.197,-14.0),Vector3(0.10,0.008,4.8),paint)
				elif zone=="oldtown":
					stories=3
				_building(c,w,d,stories,profile)
			for offset in [Vector3(-16,0,-13),Vector3(16,0,13)]:
				_lamp(c+offset)
			for offset in [Vector3(-14,0,15),Vector3(14,0,-15),Vector3(-15.8,0,1),Vector3(15.8,0,-1)]:
				if not is_park and not is_square and not is_service:
					_tree(c+offset)
			if stream:
				await get_tree().process_frame
	if downtown:
		for ix in [-2,0,2]:
			for iz in [-2,0,2]:
				_add_signal_intersection(origin+Vector3(ix*GRID,0,iz*GRID))
	# Zebra markings and stop lines only at intersections, not under buildings.
	for i in range(-rings+1,rings):
		for j in range(-rings+1,rings):
			var c := origin+Vector3(i*GRID,0.061,j*GRID)
			for side in [-1,1]:
				for n in range(-5,6):
					var stripe:=float(n)*1.05
					_box(c+Vector3(stripe,0,side*8.0),Vector3(0.52,0.016,2.1),paint)
					_box(c+Vector3(side*8.0,0,stripe),Vector3(2.1,0.016,0.52),paint)
				# Stop lines are on the approaching right-hand lane, before the zebra crossing.
				_box(c+Vector3(side*3.1,0,side*10.0),Vector3(5.7,0.016,0.24),paint)
				_box(c+Vector3(side*10.0,0,-side*3.1),Vector3(0.24,0.016,5.7),paint)
				# Tactile paving at each crossing entrance.
				for corner in [-1,1]:
					var tactile:=_mat("c7b58d",0.92)
					_box(c+Vector3(corner*7.0,0.185,side*9.5),Vector3(0.8,0.025,1.8),tactile)
					_box(c+Vector3(side*9.5,0.185,corner*7.0),Vector3(1.8,0.025,0.8),tactile)
			if stream:
				await get_tree().process_frame

# Original neighbourhood fuel/service forecourt. The access is cut through
# the sidewalk trim; canopy supports and pump islands have real collisions.
func _service_station(c:Vector3)->void:
	var ivory:=_mat("e5e3d8",0.76)
	var petrol:=_mat("236b65",0.57,0.12)
	var yellow:=_mat("e4b85d",0.7)
	_box(c+Vector3(0,0.185,3),Vector3(30,0.014,26),asphalt)
	_solid(c+Vector3(0,2.38,-11.2),Vector3(27,4.4,10.4),ivory)
	_box(c+Vector3(0,4.67,-11.2),Vector3(28,0.3,11.4),roof)
	_box(c+Vector3(0,3.8,-5.88),Vector3(26.5,0.75,0.2),petrol)
	_sign(c+Vector3(0,3.83,-5.73),0.0,"KAI   /   SERVICE",0.51)
	for side in [-1,1]:
		_box(c+Vector3(side*6.2,1.79,-5.93),Vector3(9.2,2.8,0.15),glass)
		for j in [-1,0,1]:
			_box(c+Vector3(side*6.2+j*3,1.79,-5.80),Vector3(0.06,2.8,0.18),metal)
	_box(c+Vector3(0,1.54,-5.77),Vector3(2.4,2.67,0.15),glass)
	# Four metres of vertical clearance for normal traffic.
	_box(c+Vector3(0,4.78,5),Vector3(25.2,0.38,13.2),ivory)
	_box(c+Vector3(0,4.83,11.66),Vector3(25.4,0.64,0.20),petrol)
	_box(c+Vector3(0,4.47,11.77),Vector3(25.4,0.10,0.07),yellow)
	_sign(c+Vector3(0,4.86,11.8),0,"KAI  ·  24h",0.4)
	for x in [-8.0,8.0]:
		var base:=c+Vector3(x,0.19,5)
		_box(base+Vector3.UP*0.10,Vector3(1.7,0.20,7.8),concrete)
		_obstacle(base+Vector3.UP*0.10,Vector3(1.7,0.20,7.8))
		for z in [-2.7,2.7]:
			var p:=base+Vector3(0,0,z)
			_box(p+Vector3.UP*2.15,Vector3(0.24,4.3,0.24),metal)
			_obstacle(p+Vector3.UP*2.15,Vector3(0.24,4.3,0.24))
		for z in [-1.25,1.25]:
			var p:=base+Vector3(0,0,z)
			_box(p+Vector3.UP*0.89,Vector3(0.85,1.55,0.70),ivory)
			_box(p+Vector3(0,1.27,0.37),Vector3(0.65,0.43,0.06),dark)
			_box(p+Vector3.UP*1.72,Vector3(0.88,0.14,0.74),petrol)
			_obstacle(p+Vector3.UP*0.89,Vector3(0.85,1.78,0.70))
	# High street-facing sign and contrasting service-bay markings.
	var p:=c+Vector3(-12.4,0.19,14.2)
	_box(p+Vector3.UP*2.5,Vector3(0.35,5,0.35),metal)
	_obstacle(p+Vector3.UP*2.5,Vector3(0.35,5,0.35))
	_box(p+Vector3.UP*4,Vector3(3.2,2.4,0.40),petrol)
	_sign(p+Vector3(0,4.45,0.23),0,"KAI",0.69)
	_sign(p+Vector3(0,3.75,0.23),0,"SERVICE",0.31)
	for x in [-4.6,4.6]:
		_box(c+Vector3(x,0.20,6),Vector3(0.12,0.018,10),paint)
	for x in [-2.3,2.3]:
		_box(c+Vector3(x,0.20,14),Vector3(0.16,0.018,4),yellow)

func _district_style(c:Vector3)->String:
	if c.z>105.0 or c.x>380.0:
		return "industrial"
	if c.x< -380.0 or c.z< -115.0:
		return "residential"
	if c.x< -38.0:
		return "oldtown"
	if absf(c.x)<78.0 and absf(c.z)<95.0:
		return "financial"
	return "mixed"

func _residential_garden(c:Vector3)->void:
	# Two garden wings and a paved entrance leave room for the authored house.
	for side in [-1,1]:
		_box(c+Vector3(side*12.0,0.188,0),Vector3(5.2,0.016,25.0),grass)
		_box(c+Vector3(side*14.50,0.205,0),Vector3(0.14,0.04,25.0),concrete)
	_box(c+Vector3(0,0.188,-13.1),Vector3(18.0,0.016,5.0),grass)
	_box(c+Vector3(0,0.201,-13.1),Vector3(2.1,0.014,5.0),concrete)

func _public_square(c:Vector3,market:bool)->void:
	var stone:=_mat("9e9c94",0.88)
	var soil:=_mat("514637",0.96)
	var timber:=_mat("79563d",0.82)
	# A pedestrian plaza with broad access from all four sides.
	_box(c+Vector3.UP*0.188,Vector3(29.0,0.016,29.0),stone)
	for x in [-1,1]:
		for z in [-1,1]:
			var garden:=c+Vector3(x*8.6,0.18,z*8.6)
			_box(garden+Vector3.UP*0.075,Vector3(8.8,0.15,8.8),concrete)
			_box(garden+Vector3.UP*0.157,Vector3(8.42,0.014,8.42),grass)
			_box(garden+Vector3.UP*0.175,Vector3(1.7,0.018,1.7),soil)
			_tree(garden)
			# Benches face the public paths rather than the road.
			var seat:=c+Vector3(x*4.0,0.66,z*8.6)
			_obstacle(seat+Vector3.UP*0.015,Vector3(0.55,0.99,2.4))
			_box(seat,Vector3(0.52,0.10,2.4),timber)
			_box(seat+Vector3(x*0.24,0.29,0),Vector3(0.09,0.44,2.4),timber)
			for leg in [-1,1]:
				_box(seat+Vector3(0,-0.23,leg*0.90),Vector3(0.36,0.42,0.09),metal)
	if market:
		# A shallow stone basin with an opaque water surface avoids extra
		# reflection passes, and its central plinth has real collision.
		var water_material:=_mat("49717a",0.23,0.20)
		for rim in [-1,1]:
			_solid(c+Vector3(rim*3.05,0.42,0),Vector3(0.44,0.48,6.54),concrete)
			_solid(c+Vector3(0,0.42,rim*3.05),Vector3(5.66,0.48,0.44),concrete)
		_box(c+Vector3.UP*0.43,Vector3(5.62,0.028,5.62),water_material)
		_solid(c+Vector3.UP*0.64,Vector3(1.15,0.92,1.15),stone)
		_box(c+Vector3.UP*1.17,Vector3(1.65,0.18,1.65),concrete)
		var post:=c+Vector3(0,1.45,-14.5)
		_obstacle(post-Vector3.UP*0.63,Vector3(0.10,1.28,0.10))
		_box(post-Vector3.UP*0.63,Vector3(0.09,1.28,0.09),metal)
		_box(post,Vector3(3.2,0.55,0.13),dark)
		_sign(post+Vector3(0,0,-0.075),PI,"MARKTPLATZ",0.31)

func _mark_segment(c: Vector3, horizontal: bool, arrows:=false) -> void:
	for side in [-1,1]:
		var offset := float(side)*5.85
		var p := c + (Vector3(0,0,offset) if horizontal else Vector3(offset,0,0))
		_box(p,Vector3(32,0.014,0.13) if horizontal else Vector3(0.13,0.014,32),paint)
	for j in range(-2,3):
		var p := c + (Vector3(float(j)*6,0,0) if horizontal else Vector3(0,0,float(j)*6))
		_box(p,Vector3(3.1,0.014,0.12) if horizontal else Vector3(0.12,0.014,3.1),paint)
	if arrows:
		for side in [-1,1]:
			var direction:=Vector3(float(side),0,0) if horizontal else Vector3(0,0,float(side))
			var right:=direction.cross(Vector3.UP)
			var arrow_at:=c+right*3.2+direction*8.0
			var yaw:=atan2(direction.x,direction.z)
			# Real metre-scale lane arrows; use the existing paint batch, not decals/lights.
			_box(arrow_at-direction*0.52,Vector3(0.18,0.012,1.35),paint,yaw)
			for arm in [-1,1]:
				_box(arrow_at+direction*0.44+right*float(arm)*0.25,Vector3(0.18,0.012,0.86),paint,yaw+float(arm)*0.65)

func _connector(a: float,b: float) -> void:
	map_lines.append(PackedVector2Array([Vector2(a,0),Vector2(b,0)]))
	_solid(Vector3((a+b)*0.5,0.024,0),Vector3(b-a+12,0.048,13),asphalt)
	for i in range(int((b-a)/48.0)):
		var c := Vector3(a+24+float(i)*48.0,0.061,0)
		_mark_segment(c,true)
		_lamp(c+Vector3(0,0,8.5))
		_lamp(c+Vector3(0,0,-8.5))

		for side in [-1,1]:
			var edge:=c+Vector3(0,0,side*8.15)
			_box(edge,Vector3(48,0.12,3.3),concrete)
			_box(edge+Vector3(0,0.09,-side*1.52),Vector3(48,0.08,0.19),paint)
			for k in [-16,-6,6,16]:
				_tree(edge+Vector3(k,0,side*2.15))
			for k in range(-22,24,4):
				_box(edge+Vector3(k,0.4,side*4.5),Vector3(0.13,0.84,0.13),metal)
			_box(edge+Vector3(0,0.71,side*4.5),Vector3(48,0.28,0.12),metal)
			_obstacle(edge+Vector3(0,0.47,side*4.5),Vector3(48,0.82,0.14))
			if i in [0,2]:
				_building(c+Vector3(0,0,side*32),29,22,3,3)
			else:
				for k in [-12,0,12]:
					_tree(c+Vector3(k,0,side*23))
		if i in [0,3]:
			var frame:=c+Vector3(0,5.9,0)
			for side in [-1,1]:
				_box(c+Vector3(0,3,side*7.1),Vector3(0.24,6,0.24),metal)
				_obstacle(c+Vector3(0,3,side*7.1),Vector3(0.24,6,0.24))
			_box(frame,Vector3(0.32,0.28,14.4),metal)
			for side in [-1,1]:
				var sign_pos:=frame+Vector3(0,0,side*3.1)
				_box(sign_pos,Vector3(0.37,1.52,5.9),_mat("13547c",0.48))
				var label:=Label3D.new()
				label.text="↑  Zentrum" if signf(c.x)==side else ("↑  Westkai" if side>0 else "↑  Ostkai")
				label.font_size=64
				label.pixel_size=0.012
				label.outline_size=0
				label.rotation.y=side*PI/2
				label.position=sign_pos+Vector3(side*0.2,0,0)
				add_child(label)

const BLOCKS = ["apartment-tower-block","art-deco-apartment-building","bookstore-storefront","brick-apartment-building","brick-bakery-shop","brownstone-townhouse","car-mechanic-workshop","concrete-parking-garage","corner-cafe-building","downtown-storefront-row","glass-office-building","glass-skyscraper-tower","hotel-building","industrial-metal-warehouse","mid-rise-office-building","modern-apartment-building","modern-coffee-shop","modern-office-building","modern-townhouse","parisian-apartment-building","pizza-restaurant-building","restaurant-building","small-apartment-building","townhouse-row"]
# Keep the entire road/collision map resident, but only nearby high-detail houses.
const DETAIL_LIMIT:=12
const DETAIL_RADIUS:=145.0
var street_stream:Array[Dictionary]=[]
var stream_pending:=-1
var stream_clock:=0.0
var street_stream_anchor:=Vector3.INF
var stream_failures:Dictionary={}

func _proxy_box(parent:Node3D,p:Vector3,size:Vector3,mat:Material)->void:
	var instance:=MeshInstance3D.new()
	var planar:bool=safe_mode and mat is StandardMaterial3D and mat.uv1_world_triplanar
	var key:=[size,planar]
	if not proxy_mesh_cache.has(key):
		if planar:
			proxy_mesh_cache[key]=Pbr.box_uv_mesh([Transform3D(Basis.IDENTITY.scaled(size),Vector3.ZERO)])
		else:
			var mesh:=BoxMesh.new()
			mesh.size=size
			proxy_mesh_cache[key]=mesh
	instance.mesh=proxy_mesh_cache[key]
	instance.material_override=Pbr.planar_material(mat) if planar else mat
	instance.position=p
	parent.add_child(instance)

const BUILDING_HEIGHTS:Dictionary={
	"apartment-tower-block":30.0,"art-deco-apartment-building":17.0,"bookstore-storefront":5.6,
	"brick-apartment-building":13.0,"brick-bakery-shop":5.6,"brownstone-townhouse":10.0,
	"car-mechanic-workshop":5.5,"concrete-parking-garage":12.5,"corner-cafe-building":6.2,
	"downtown-storefront-row":11.0,"glass-office-building":24.0,"glass-skyscraper-tower":43.0,
	"hotel-building":23.0,"industrial-metal-warehouse":8.0,"mid-rise-office-building":19.0,
	"modern-apartment-building":15.0,"modern-coffee-shop":5.5,"modern-office-building":20.0,
	"modern-townhouse":8.0,"parisian-apartment-building":16.5,"pizza-restaurant-building":5.6,
	"restaurant-building":6.5,"small-apartment-building":10.0,"townhouse-row":10.0
}

func _asset_height(path:String)->float:
	return float(BUILDING_HEIGHTS.get(path.get_file().get_basename(),12.0))

func _queue_street(path:String,c:Vector3,w:float,d:float,stories:int)->void:
	var h:=_asset_height(path)
	stories=maxi(1,roundi((h-1.1)/3.3))
	var proxy:=Node3D.new()
	proxy.position=c
	add_child(proxy)
	var zone:=_district_style(c)
	var facade:=brick if zone=="oldtown" else (metal if zone=="industrial" else concrete)
	_proxy_box(proxy,Vector3.UP*(h*0.5+0.18),Vector3(w,h,d),facade)
	_proxy_box(proxy,Vector3.UP*(h+0.32),Vector3(w+0.35,0.28,d+0.35),roof)
	var panes:=MultiMesh.new()
	panes.transform_format=MultiMesh.TRANSFORM_3D
	panes.mesh=shared_window_mesh
	var nx:=maxi(2,int(w/3.2))
	var nz:=maxi(2,int(d/3.2))
	panes.instance_count=stories*2*(nx+nz)
	var index:=0
	var pane_transforms:Array[Transform3D]=[]
	for floor in range(stories):
		var y:=2.0+floor*3.3
		for side in [-1,1]:
			for k in range(nx):
				var x:float=(float(k)+0.5)*w/nx-w*0.5
				pane_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(w/nx*0.62,1.65,0.07)),Vector3(x,y,side*(d*0.5+0.035))))
				panes.set_instance_transform(index,pane_transforms[index])
				index+=1
			for k in range(nz):
				var z:float=(float(k)+0.5)*d/nz-d*0.5
				pane_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.07,1.65,d/nz*0.62)),Vector3(side*(w*0.5+0.035),y,z)))
				panes.set_instance_transform(index,pane_transforms[index])
				index+=1
	var windows:=MultiMeshInstance3D.new()
	windows.multimesh=panes
	windows.material_override=glass
	windows.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	proxy.add_child(windows)
	# Architectural depth on the fallback facade, batched into one mesh.
	var trim:=MultiMesh.new()
	trim.transform_format=MultiMesh.TRANSFORM_3D
	trim.mesh=shared_window_mesh
	trim.instance_count=stories*2*(nx+nz)+4
	for j in range(panes.instance_count):
		var pane:=pane_transforms[j]
		var front:=pane.basis.x.length()>0.1
		var sill_size:=Vector3(pane.basis.x.length()+0.22,0.12,0.24) if front else Vector3(0.24,0.12,pane.basis.z.length()+0.22)
		var outward:=Vector3(0,0,signf(pane.origin.z)*0.08) if front else Vector3(signf(pane.origin.x)*0.08,0,0)
		trim.set_instance_transform(j,Transform3D(Basis.IDENTITY.scaled(sill_size),pane.origin+outward-Vector3.UP*0.88))
	var base:=panes.instance_count
	for side in [-1,1]:
		var j:=base+(0 if side<0 else 2)
		trim.set_instance_transform(j,Transform3D(Basis.IDENTITY.scaled(Vector3(w+0.12,0.48,0.16)),Vector3(0,0.42,side*d*0.5)))
		trim.set_instance_transform(j+1,Transform3D(Basis.IDENTITY.scaled(Vector3(0.16,0.48,d+0.12)),Vector3(side*w*0.5,0.42,0)))
	var details:=MultiMeshInstance3D.new()
	details.multimesh=trim
	details.material_override=concrete
	if safe_mode:
		details.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		details.visibility_range_end=100.0
	proxy.add_child(details)
	# The proxy is a solid opaque box, so its interior is a safe occluder.
	var occluder:=OccluderInstance3D.new()
	var core:=BoxOccluder3D.new()
	core.size=Vector3(w*0.94,h*0.94,d*0.94)
	occluder.occluder=core
	occluder.position=Vector3.UP*(h*0.5+0.18)
	proxy.add_child(occluder)
	var body:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	var block:=BoxShape3D.new()
	block.size=Vector3(w*0.87,h,d*0.87)
	shape.shape=block
	body.add_child(shape)
	body.position=c+Vector3.UP*(h*0.5+0.18)
	add_child(body)
	street_stream.append({"path":path,"center":c,"w":w,"d":d,"proxy":proxy,"model":null,"shape":shape,"body":body,"proxy_size":block.size})

func _evict_street(record:Dictionary)->void:
	if not is_instance_valid(record.model):
		return
	record.model.queue_free()
	record.model=null
	record.proxy.show()
	var restored:=BoxShape3D.new()
	restored.size=record.proxy_size
	record.shape.set_deferred("shape",restored)
	record.body.set_deferred("position",record.center+Vector3.UP*(restored.size.y*0.5+0.18))

func stream_tick(anchor:Vector3,dt:float)->void:
	if not safe_mode or street_stream.is_empty():
		return
	stream_clock+=dt
	# A fast-travel jump must release distant high-detail models at once,
	# even if an earlier threaded load is not ready yet. Normal movement
	# retains the existing hysteresis and 0.4-second update cadence.
	if not street_stream_anchor.is_finite() or street_stream_anchor.distance_squared_to(anchor)>64.0*64.0:
		street_stream_anchor=anchor
		for record in street_stream:
			if is_instance_valid(record.model) and anchor.distance_squared_to(record.center)>(DETAIL_RADIUS+32.0)*(DETAIL_RADIUS+32.0):
				_evict_street(record)
		stream_clock=maxf(stream_clock,0.40)
	if stream_pending>=0:
		var record:Dictionary=street_stream[stream_pending]
		var status:=ResourceLoader.load_threaded_get_status(record.path)
		if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		stream_pending=-1
		if status==ResourceLoader.THREAD_LOAD_LOADED:
			var packed:=ResourceLoader.load_threaded_get(record.path) as PackedScene
			if packed and anchor.distance_to(record.center)<DETAIL_RADIUS+20:
				var result:=_place_street(packed,record.center,record.w,record.d,_asset_height(record.path))
				if not result.is_empty():
					record.model=result.node
					record.proxy.hide()
					# Same footprint/height as the actual model, updated safely away from player.
					var block:=BoxShape3D.new()
					block.size=result.size*Vector3(0.9,1,0.9)
					record.shape.set_deferred("shape",block)
					record.body.set_deferred("position",record.center+Vector3.UP*(result.size.y*0.5+0.18))
				else:
					stream_failures[record.path]=true
		else:
			stream_failures[record.path]=true
		stream_clock=0.0
		return
	if stream_clock<0.40:
		return
	stream_clock=0.0
	street_stream_anchor=anchor
	var ranked:Array[Dictionary]=[]
	for i in range(street_stream.size()):
		var record:Dictionary=street_stream[i]
		var dist:float=anchor.distance_squared_to(record.center)
		if dist<DETAIL_RADIUS*DETAIL_RADIUS and not stream_failures.has(record.path):
			ranked.append({"i":i,"distance":dist})
	ranked.sort_custom(func(a,b):return a.distance<b.distance)
	var wanted:Dictionary={}
	for i in range(mini(DETAIL_LIMIT,ranked.size())):
		wanted[ranked[i].i]=true
	for i in range(street_stream.size()):
		var record:Dictionary=street_stream[i]
		var distance_sq:=anchor.distance_squared_to(record.center)
		if is_instance_valid(record.model) and not wanted.has(i) and distance_sq>55.0*55.0 and (distance_sq>pow(DETAIL_RADIUS+32.0,2) or ranked.size()>=DETAIL_LIMIT):
			_evict_street(record)
	for candidate in ranked:
		var i:int=candidate.i
		if not wanted.has(i):
			break
		var record:Dictionary=street_stream[i]
		if not is_instance_valid(record.model):
			var err:=ResourceLoader.load_threaded_request(record.path,"PackedScene",false)
			if err==OK:
				stream_pending=i
			else:
				stream_failures[record.path]=true
			break

func _street_model(c:Vector3,w:float,d:float,stories:int,override_zone:="")->bool:
	var zone:=_district_style(c) if override_zone.is_empty() else override_zone
	var choices:Array
	match zone:
		"industrial":
			choices=["industrial-metal-warehouse","car-mechanic-workshop","concrete-parking-garage","modern-office-building"]
		"residential":
			choices=["brownstone-townhouse","modern-townhouse","townhouse-row","small-apartment-building"]
		"oldtown":
			choices=["art-deco-apartment-building","brick-apartment-building","parisian-apartment-building","brick-bakery-shop","bookstore-storefront","corner-cafe-building","pizza-restaurant-building"]
		"financial":
			choices=["apartment-tower-block","glass-office-building","glass-skyscraper-tower","hotel-building","mid-rise-office-building","modern-office-building","modern-coffee-shop"]
		_:
			choices=["downtown-storefront-row","modern-apartment-building","restaurant-building","small-apartment-building","modern-coffee-shop"]
	var index:=posmod(hash(Vector2i(roundi(c.x),roundi(c.z))),choices.size())
	var slug:=str(choices[index])
	var path:="res://assets/district/"+slug+".glb"
	# Small establishments have human-scale footprints, never the whole 35m lot.
	if _asset_height(path)<7.0:
		w=minf(w,13.0)
		d=minf(d,14.0)
	if not ResourceLoader.exists(path):
		return false
	if safe_mode:
		_queue_street(path,c,w,d,stories)
		return true
	var packed:=load(path) as PackedScene
	if not packed:
		return false
	var result:=_place_street(packed,c,w,d,_asset_height(path))
	if result.is_empty():
		return false
	var size:Vector3=result.size
	var body:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	var block:=BoxShape3D.new()
	block.size=size*Vector3(0.9,1,0.9)
	shape.shape=block
	body.add_child(shape)
	body.position=c+Vector3.UP*(size.y*0.5+0.18)
	add_child(body)
	return true

func _place_street(packed:PackedScene,c:Vector3,w:float,d:float,height_limit:float=58.0)->Dictionary:
	var node:=packed.instantiate() as Node3D
	if node==null:
		return {}
	add_child(node)
	node.rotation.y=signf(-c.x)*PI/2 if absf(c.x)<30 else (PI if c.z>0 else 0.0)
	var b:=_bounds(node)
	if minf(b.size.x,b.size.z)<0.01:
		node.free()
		return {}
	var factor:=minf(minf(w/b.size.x,d/b.size.z),height_limit/maxf(b.size.y,0.1))
	# Preserve authored proportions and leave a small clearance to adjacent lots.
	factor*=0.96
	node.scale*=factor
	node.position=c-Vector3(b.get_center().x,b.position.y,b.get_center().z)*factor+Vector3.UP*0.18
	var size:=b.size*factor
	for mesh in node.find_children("*","MeshInstance3D",true,false):
		var detail:=mesh as MeshInstance3D
		detail.visibility_range_end=0.0
		detail.lod_bias=0.8 if safe_mode else 2.0
	return {"node":node,"size":size}

func _building(c: Vector3,w: float,d: float,stories: int,profile: int,override_zone:="") -> void:
	if _street_model(c,w,d,stories,override_zone):
		return
	var h := float(stories)*3.3+1.1
	if not facade_materials.has(profile):
		facade_materials[profile]=brick if profile == 0 else Pbr.material("plaster", Color(["a7b3b6","c7bcac","d7d1c5","b2b5ae","97a1a5"][profile]))
	var wall:Material=facade_materials[profile]
	_solid(c+Vector3.UP*(h*0.5+0.18),Vector3(w,h,d),wall)
	_box(c+Vector3.UP*(h+0.30),Vector3(w+0.44,0.27,d+0.44),roof)
	_box(c+Vector3(0,h+0.68,d*0.5),Vector3(w+0.2,0.66,0.24),concrete)
	_box(c+Vector3(0,h+0.68,-d*0.5),Vector3(w+0.2,0.66,0.24),concrete)
	for side in [-1,1]:
		_box(c+Vector3(side*w*0.5,h+0.68,0),Vector3(0.22,0.66,d),concrete)
	_box(c+Vector3(w*0.2,h+1.1,-d*0.2),Vector3(4,1.5,3),metal)
	_box(c+Vector3(-w*0.2,h+0.5,d*0.24),Vector3(3,0.55,4),metal)
	for floor in range(stories):
		var y := 2.0+float(floor)*3.3
		var win_height := 2.1 if floor==0 else 1.65
		var pane:=lit_glass if floor%3==1 else glass
		for side in [-1,1]:
			for k in range(1, int(w/3.2)):
				var x := -w*0.5+float(k)*3.2
				var z := float(side)*d*0.5
				_box(c+Vector3(x,y,z),Vector3(2.30,win_height+0.14,0.18),dark)
				_box(c+Vector3(x,y,z+side*0.11),Vector3(2.10,win_height,0.06),pane)
				_box(c+Vector3(x,y-win_height*0.52,z+side*0.16),Vector3(2.52,0.11,0.28),concrete)
				_box(c+Vector3(x,y,z+side*0.16),Vector3(0.065,win_height,0.07),metal)
			for k in range(1,int(d/3.2)):
				var z := -d*0.5+float(k)*3.2
				var x := float(side)*w*0.5
				_box(c+Vector3(x,y,z),Vector3(0.18,win_height+0.14,2.30),dark)
				_box(c+Vector3(x+side*0.11,y,z),Vector3(0.06,win_height,2.10),pane)
				_box(c+Vector3(x+side*0.16,y-win_height*0.52,z),Vector3(0.28,0.11,2.52),concrete)
			if profile==2 and floor>0:
				_box(c+Vector3(0,y-1.0,side*(d*0.5+0.55)),Vector3(w*0.64,0.17,1.3),concrete)
				_box(c+Vector3(0,y-0.42,side*(d*0.5+1.1)),Vector3(w*0.64,0.95,0.09),glass)
		_box(c+Vector3.UP*(y-1.45),Vector3(w+0.18,0.13,d+0.18),concrete)
	_box(c+Vector3(0,1.45,-d*0.5-0.19),Vector3(3.5,2.66,0.12),glass)
	_box(c+Vector3(0,3.15,-d*0.5-0.75),Vector3(4.6,0.17,1.5),metal)

	if absf(c.x)<80 or absf(c.z)<80:
		var cloth:=_mat("284f48" if profile==0 else "723529",0.79)
		for side in [-1,1]:
			for offset in [-1,1]:
				var start:=c+Vector3(side*(w*0.5+0.14),3.29,offset*d*0.25)
				var shop:String=["KAFFEE   07","NORD   RAD","STUDIO   K","BÄCKEREI","WERFT   9","MARKTHALLE"][posmod(roundi(c.z+offset*7+side*2+c.x/48),6)]
				_box(start+Vector3(0,0.56,0),Vector3(0.28,0.84,5.55),dark)
				_sign(start+Vector3(side*0.15,0.56,0),PI*side/2,shop,0.49)
				for k in range(-2,3):
					var frame:=start+Vector3(-side*0.07,-1.47,k*1.04)
					_box(frame,Vector3(0.22,2.74,1.05),dark)
					_box(frame+Vector3(side*0.127,0,0),Vector3(0.05,2.57,0.97),lit_glass)
					_box(frame+Vector3(side*0.17,0.78,0),Vector3(0.065,0.055,1.05),metal)
				for step in range(5):
					_box(start+Vector3(side*step*0.25,-step*0.08,0),Vector3(0.27,0.10,d*0.32),cloth)
				_box(start+Vector3(side*1.1,-0.43,0),Vector3(0.1,0.28,d*0.32),cloth)
				_box(start+Vector3(side*1.16,-0.525,0),Vector3(0.02,0.045,d*0.32),paint)

func _lot(c: Vector3) -> void:
	for i in [-3,-1,2,3]:
		var path:String=Catalog.CARS[posmod(i,Catalog.CARS.size())].traffic
		if not ResourceLoader.exists(path):
			continue
		var packed:=city_scene(path)
		if packed==null:
			continue
		var parked:Node3D=packed.instantiate()
		add_child(parked)
		var b:=_bounds(parked)
		if b.size.x>b.size.z:
			parked.rotation.y=PI/2
			b=_bounds(parked)
		# Park nose-in toward the aisle, with varied original paint surfaces.
		if i<0:
			parked.rotation.y+=PI
			b=_bounds(parked)
		StreetTraffic.configure_visual(parked,roundi(c.x+c.z)+i)
		var scale_factor:=1.0
		parked.scale*=scale_factor
		var slot:=c+Vector3((i+0.5)*3.1,0.19,11 if i<0 else -11)
		parked.position=slot-Vector3(b.get_center().x,b.position.y,b.get_center().z)*scale_factor
		var body:=StaticBody3D.new()
		var shape:=CollisionShape3D.new()
		var bounds:=BoxShape3D.new()
		bounds.size=b.size*scale_factor*0.91
		shape.shape=bounds
		body.add_child(shape)
		body.position=slot+Vector3.UP*bounds.size.y*0.5
		add_child(body)
		for obj in parked.find_children("*","MeshInstance3D",true,false):
			obj.visibility_range_end=125.0
	_box(c+Vector3.UP*0.16, Vector3(32,0.05,32),asphalt)
	for row in [-1,1]:
		for i in range(-4,5):
			_box(c+Vector3(float(i)*3.1,0.195,float(row)*11),Vector3(0.12,0.01,5.6),paint)
		_box(c+Vector3(0,0.195,float(row)*13.8),Vector3(27.5,0.01,0.12),paint)

var lamp_points:Array[Vector3]=[]
var light_pool:Array[OmniLight3D]=[]
var bulbs:StandardMaterial3D
var lit_glass:StandardMaterial3D
var last_anchor:=Vector3(9999,9999,9999)
var night_active:=false
func _process(dt:float)->void:
	if visible:
		for rotor in rotors:
			rotor.rotate_z(dt*0.48)

func lights(anchor:Vector3,night:bool)->void:
	if night==night_active and (not night or last_anchor.distance_to(anchor)<7):
		return
	last_anchor=anchor
	night_active=night
	bulbs.emission_energy_multiplier=3.0 if night else 0.05
	lit_glass.emission_energy_multiplier=0.82 if night else 0.035
	for lamp in light_pool:
		lamp.visible=false
	if not night:
		return
	var near:Array[Vector3]=[]
	for p in lamp_points:
		if p.distance_squared_to(anchor)<2400:
			near.append(p)
	near.sort_custom(func(a:Vector3,b:Vector3):return a.distance_squared_to(anchor)<b.distance_squared_to(anchor))
	for i in range(mini(near.size(),5)):
		if i>=light_pool.size():
			var lamp:=OmniLight3D.new()
			lamp.light_color=Color("ffcd92")
			lamp.light_energy=3.4
			lamp.omni_range=13.0
			lamp.shadow_enabled=false
			add_child(lamp)
			light_pool.append(lamp)
		light_pool[i].position=near[i]
		light_pool[i].visible=true

func _sign(p:Vector3,yaw:float,word:String,font_height:float,color:=Color.WHITE)->void:
	var label:=Label3D.new()
	label.position=p
	label.rotation.y=yaw
	label.text=word
	label.modulate=color
	label.pixel_size=font_height/60.0
	label.font_size=60
	label.outline_size=0
	label.shaded=false
	label.alpha_cut=Label3D.ALPHA_CUT_DISCARD
	label.visibility_range_end=85.0
	label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(label)

func _pedestrian_paving(c:Vector3)->void:
	var stone:=_mat("aaa39a",0.91)
	var border:=_mat("777b7b",0.89)
	var accent:=_mat("b5aca0",0.92)
	# Keep all decorative paving on the sidewalk, outside building footprints.
	for side in [-1,1]:
		_box(c+Vector3(side*16.1,0.184,0),Vector3(2.35,0.012,34.0),stone)
		_box(c+Vector3(0,0.185,side*16.1),Vector3(29.5,0.014,2.35),stone)
		for k in range(-16,17):
			var offset:=float(k)
			_box(c+Vector3(side*16.1,0.194,offset),Vector3(2.35,0.006,0.025),border)
			if absf(offset)<15:
				_box(c+Vector3(offset,0.195,side*16.1),Vector3(0.025,0.006,2.35),border)
		_box(c+Vector3(side*16.1,0.196,0),Vector3(0.025,0.006,34.0),border)
		_box(c+Vector3(side*17.05,0.197,0),Vector3(0.18,0.008,34.0),accent)
		_box(c+Vector3(0,0.197,side*17.05),Vector3(29.5,0.008,0.18),accent)
		var planter:=c+Vector3(side*16.0,0.18,-side*7.5)
		_obstacle(planter+Vector3.UP*0.19,Vector3(0.85,0.38,1.65))
		_box(planter+Vector3.UP*0.19,Vector3(0.85,0.38,1.65),border)
		_box(planter+Vector3.UP*0.39,Vector3(0.71,0.04,1.51),_mat("514637",0.96))
		for j in [-1,0,1]:
			_box(planter+Vector3(0,0.47,float(j)*0.43),Vector3(0.55,0.18,0.38),grass)

func _furniture(c:Vector3)->void:
	var timber:=_mat("9e7046",0.76)
	for side in [-1,1]:
		var place:=c+Vector3(16*side,0.18,6*side)
		_obstacle(place+Vector3.UP*0.47,Vector3(0.49,0.94,1.98))
		for dz in [-0.73,0.73]:
			_box(place+Vector3(0,0.23,dz),Vector3(0.44,0.46,0.065),dark)
			_box(place+Vector3(-0.2*side,0.64,dz),Vector3(0.06,0.59,0.06),dark)
		for k in range(4):
			_box(place+Vector3(k*0.13-0.18,0.47,0),Vector3(0.108,0.045,1.98),timber)
			_box(place+Vector3(-0.16*side,0.6+0.096*k,0),Vector3(0.045,0.074,1.98),timber)
		# Small cafe terrace, kept inside the pedestrian strip.
		var cafe:=c+Vector3(side*15.65,0.18,side*10.0)
		_obstacle(cafe+Vector3.UP*1.35,Vector3(0.09,2.7,0.09))
		var wood:=_mat("79563d",0.82)
		var fabric:=_mat("ded2b7",0.91)
		for table_offset in [-1.25,1.25]:
			var table_pos:=cafe+Vector3(0,0,float(table_offset))
			_obstacle(table_pos+Vector3.UP*0.38,Vector3(0.66,0.76,0.66))
			_box(table_pos+Vector3.UP*0.36,Vector3(0.08,0.72,0.08),metal)
			_box(table_pos+Vector3.UP*0.74,Vector3(0.66,0.055,0.66),wood)
			for chair_side in [-1,1]:
				var chair:=table_pos+Vector3(0,0,chair_side*0.53)
				_obstacle(chair+Vector3.UP*0.44,Vector3(0.36,0.88,0.36))
				for leg_x in [-0.15,0.15]:
					for leg_z in [-0.15,0.15]:
						_box(chair+Vector3(leg_x,0.22,leg_z),Vector3(0.035,0.44,0.035),metal)
				_box(chair+Vector3.UP*0.45,Vector3(0.36,0.055,0.36),wood)
				_box(chair+Vector3(0,0.69,chair_side*0.16),Vector3(0.36,0.38,0.045),wood)
		_box(cafe+Vector3.UP*1.35,Vector3(0.055,2.7,0.055),metal)
		_box(cafe+Vector3.UP*2.65,Vector3(1.65,0.075,3.8),fabric)
		var post:=c+Vector3(side*16.72,0.18,-side*15.3)
		_obstacle(post+Vector3.UP*1.54,Vector3(0.10,3.08,0.10))
		_box(post+Vector3.UP*1.54,Vector3(0.065,3.08,0.065),metal)
		_box(post+Vector3.UP*2.85,Vector3(2.42,0.46,0.087),_mat("16446b",0.6))
		var street:String=["Fischmarkt","Am Speicher","Werftstraße","Am Kai","Hafenallee","Seetor","Fleetweg","Elbtor","Nordstraße"][posmod(roundi((post.z-8*side)/48),9)]
		_sign(post+Vector3(0,2.85,-side*0.05),PI if side>0 else 0.0,street,0.277)

func _lamp(p: Vector3) -> void:
	if not road_clearance.clear(Vector2(p.x,p.z),Vector2(0.20,0.20)):
		return
	lamp_points.append(p+Vector3(0,5.04,1.0))
	_obstacle(p+Vector3.UP*2.7,Vector3(0.15,5.4,0.15))
	_box(p+Vector3.UP*2.7,Vector3(0.13,5.4,0.13),metal)
	_box(p+Vector3(0,5.35,0.55),Vector3(0.16,0.15,1.2),metal)
	_box(p+Vector3(0,5.25,1.0),Vector3(0.34,0.10,0.58),bulbs)

var canopies:Dictionary={}
var foliage_groups:Dictionary={}
const TREE_ASSETS:=["elm-tree","large-green-oak-tree","tall-poplar-tree","sugar-maple-tree"]
const TREE_TRIANGLE_BUDGET:=36000
var authored_tree_parts:Dictionary={}
var authored_tree_groups:Dictionary={}

func _prepare_authored_tree(kind:int)->Array:
	if authored_tree_parts.has(kind):
		return authored_tree_parts[kind]
	var parts:Array=[]
	authored_tree_parts[kind]=parts
	var path:="res://assets/district/"+str(TREE_ASSETS[kind])+".glb"
	if not ResourceLoader.exists(path) or not is_inside_tree():
		return parts
	var packed:=city_scene(path)
	if packed==null:
		return parts
	parts=_authored_tree_meshes(packed)
	authored_tree_parts[kind]=parts
	return parts

func _authored_tree_meshes(packed:PackedScene)->Array:
	var parts:Array=[]
	var template:=packed.instantiate() as Node3D
	if template==null:
		return parts
	template.hide()
	add_child(template)
	var bounds:=_bounds(template)
	var meshes:=template.find_children("*","MeshInstance3D",true,false)
	var triangles:=0
	for child in meshes:
		var mi:=child as MeshInstance3D
		if mi.mesh:
			for surface in range(mi.mesh.get_surface_count()):
				var count:int
				if mi.mesh is ArrayMesh:
					var imported:=mi.mesh as ArrayMesh
					count=imported.surface_get_array_index_len(surface)
					if count<=0:
						count=imported.surface_get_array_len(surface)
				else:
					var arrays:=mi.mesh.surface_get_arrays(surface)
					count=arrays[Mesh.ARRAY_INDEX].size() if arrays[Mesh.ARRAY_INDEX]!=null else arrays[Mesh.ARRAY_VERTEX].size()
				triangles+=ceili(float(count)/3.0)
	if bounds.size.y<0.05 or meshes.size()>8 or triangles>TREE_TRIANGLE_BUDGET or triangles==0:
		template.free()
		return parts
	var center:=bounds.get_center()
	var normalizer:=Transform3D(Basis.IDENTITY.scaled(Vector3.ONE/bounds.size.y),-Vector3(center.x,bounds.position.y,center.z)/bounds.size.y)
	for child in meshes:
		var mi:=child as MeshInstance3D
		if mi.mesh==null:
			continue
		var mesh:=mi.mesh
		for surface in range(mesh.get_surface_count()):
			var mat:=mi.get_active_material(surface)
			var base:=mat as BaseMaterial3D
			if base and base.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA:
				# Preserve leaf cutouts without costly sorted blending.
				var cutout:=base.duplicate() as BaseMaterial3D
				cutout.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				cutout.alpha_scissor_threshold=0.36
				mat=cutout
			if mat!=mesh.surface_get_material(surface):
				mesh.surface_set_material(surface,mat)
		parts.append({"mesh":mesh,"transform":normalizer*mi.global_transform})
	template.free()
	return parts

func _queue_authored_tree(kind:int,tile:Vector2i,foot:Vector3,height:float,yaw:float)->bool:
	var parts:=_prepare_authored_tree(kind)
	if parts.is_empty():
		return false
	var placement:=Transform3D(Basis(Vector3.UP,yaw).scaled_local(Vector3.ONE*height),foot)
	for i in range(parts.size()):
		var key:=[tile,kind,i]
		if not authored_tree_groups.has(key):
			authored_tree_groups[key]=[]
		authored_tree_groups[key].append(placement*parts[i].transform)
	return true

func _tree(p:Vector3)->void:
	var height:=rng.randf_range(7.5,11.0)
	var rot:=rng.randf_range(0,PI)
	var tile:=Vector2i(floori(p.x/48),floori(p.z/48))
	var kind:=rng.randi_range(0,3)
	if not road_clearance.clear(Vector2(p.x,p.z),Vector2(0.62,0.62)):
		return
	var foot:=p+Vector3.UP*0.16
	_obstacle(foot+Vector3.UP*1.6,Vector3(0.42,3.2,0.42),0.0,true)
	if _queue_authored_tree(kind,tile,foot,height,rot):
		return
	if not canopies.has(-1):
		var trunk:=CylinderMesh.new()
		trunk.top_radius=0.105
		trunk.bottom_radius=0.205
		trunk.height=1.0
		trunk.radial_segments=20
		trunk.material=_mat("514637",0.9)
		canopies[-1]=trunk
	if not canopies.has(kind):
		var mat:=StandardMaterial3D.new()
		mat.roughness=0.94
		mat.metallic_specular=0.06
		mat.albedo_color=[Color("527b36"),Color("648e40"),Color("3e692e"),Color("78994a")][kind]
		var crown:=SphereMesh.new()
		crown.radial_segments=12 if safe_mode else 24
		crown.rings=6 if safe_mode else 16
		crown.material=mat
		canopies[kind]=crown
	for id in [-1,kind]:
		if not foliage_groups.has([tile,id]):
			foliage_groups[[tile,id]]=[]
	# Branches connect the trunk to the individual crown volumes.
	if not canopies.has(-2):
		var branch:=CylinderMesh.new()
		branch.top_radius=0.035
		branch.bottom_radius=0.105
		branch.height=1.0
		branch.radial_segments=12
		branch.material=_mat("514637",0.9)
		canopies[-2]=branch
	if not foliage_groups.has([tile,-2]):
		foliage_groups[[tile,-2]]=[]
	var trunk_h:=height*0.43
	for n in range(5):
		var angle:=rot+n*TAU/5.0
		var start:=foot+Vector3.UP*trunk_h*0.72
		var end:=foot+Vector3(cos(angle)*height*0.18,height*0.65,sin(angle)*height*0.18)
		var axis:Vector3=end-start
		var orientation:=Quaternion(Vector3.UP,axis.normalized())
		var branch_basis:=Basis(orientation).scaled_local(Vector3(1,axis.length(),1))
		foliage_groups[[tile,-2]].append(Transform3D(branch_basis,(start+end)*0.5))
	foliage_groups[[tile,-1]].append(Transform3D(Basis(Vector3.UP,rot).scaled_local(Vector3(1,trunk_h,1)),foot+Vector3.UP*trunk_h*0.5))
	for n in range(7):
		var angle:=rot+n*TAU/6.0
		var offset:=Vector3(cos(angle)*height*0.18,height*0.68,sin(angle)*height*0.18) if n<6 else Vector3.UP*height*0.85
		var b:=Basis(Vector3.UP,angle).scaled_local(Vector3(height*0.36,height*0.42,height*0.36))
		foliage_groups[[tile,kind]].append(Transform3D(b,foot+offset))

func _flush_trees(stream:=false)->void:
	var count:=0
	# All trees in a 48m tile share their imported mesh/material resources.
	# Nearby foliage keeps real silhouettes and authored textures; imported
	# mesh LODs are selected conservatively on mobile.
	for key in authored_tree_groups:
		var multimesh:=MultiMesh.new()
		multimesh.transform_format=MultiMesh.TRANSFORM_3D
		multimesh.mesh=authored_tree_parts[key[1]][key[2]].mesh
		var transforms:Array=authored_tree_groups[key]
		multimesh.instance_count=transforms.size()
		for i in range(transforms.size()):
			multimesh.set_instance_transform(i,transforms[i])
		var group:=MultiMeshInstance3D.new()
		group.multimesh=multimesh
		group.visibility_range_end=180.0 if safe_mode else 215.0
		group.lod_bias=0.6 if safe_mode else 1.0
		group.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		add_child(group)
		count+=1
		if stream and count%12==0:
			await get_tree().process_frame
	authored_tree_groups.clear()
	for key in foliage_groups:
		var transforms:Array=foliage_groups[key]
		var mesh:=MultiMesh.new()
		mesh.transform_format=MultiMesh.TRANSFORM_3D
		mesh.mesh=canopies[key[1]]
		mesh.instance_count=transforms.size()
		for i in range(transforms.size()):
			mesh.set_instance_transform(i,transforms[i])
		var group:=MultiMeshInstance3D.new()
		group.multimesh=mesh
		group.visibility_range_end=180.0 if safe_mode else 215.0
		group.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(group)
		count+=1
		if stream and count%12==0:
			await get_tree().process_frame
	foliage_groups.clear()

func _bounds(node: Node3D) -> AABB:
	var combined := AABB()
	var first := true
	for item in node.find_children("*","MeshInstance3D",true,false):
		var mi := item as MeshInstance3D
		if mi.mesh == null:
			continue
		var box := mi.global_transform * mi.get_aabb()
		combined = box if first else combined.merge(box)
		first=false
	return combined

func _harbor() -> void:
	# Continuous waterfront service road. Lower the apron to street level
	# (the old 15 cm lip crossed the entire southern city road). Storage
	# halls face the service lane without occupying its carriageway.
	_solid(Vector3(0,-0.376,208),Vector3(410,0.848,32),concrete)
	_solid(Vector3(0,-0.6,225),Vector3(410,1.7,1.3),concrete)
	_solid(Vector3(0,0.052,204),Vector3(405,0.016,9),asphalt)
	map_lines.append(PackedVector2Array([Vector2(-197,204),Vector2(197,204)]))
	for x in [-192,0,192]:
		_solid(Vector3(x,0.052,198),Vector3(9,0.016,12),asphalt)
		map_lines.append(PackedVector2Array([Vector2(x,192),Vector2(x,204)]))
	for x in range(-189,190,12):
		if abs(x)>9 and abs(x)<182:
			_box(Vector3(x,0.067,204),Vector3(5.5,0.014,0.13),paint)
	for side in [-1,1]:
		for i in range(3):
			var p := Vector3(float(side)*(66+float(i)*44),0,217)
			_solid(p+Vector3.UP*3.05,Vector3(30,6.0,12),metal)
			_box(p+Vector3(0,6.25,0),Vector3(30.8,0.42,13),roof)
			for j in [-1,0,1]:
				_box(p+Vector3(float(j)*8,2.5,-6.12),Vector3(5,4.6,0.16),dark)
			_sign(p+Vector3(0,5.25,-6.28),PI,"HALLE %02d"%[(i+1)+(0 if side<0 else 3)],0.43)
		for i in range(8):
			var p := Vector3(float(side)*(18.0+float(i)*5.0),1.34,222)
			_container(p, _mat(["a54c37","3a707d","b8a47a","425665"][i%4],0.7,0.25))
		var p := Vector3(side*190,0,220)
		for dx in [-4,4]:
			_box(p+Vector3(dx,8,0),Vector3(0.8,16,0.8),metal)
			_obstacle(p+Vector3(dx,8,0),Vector3(0.8,16,0.8))
		_box(p+Vector3(0,16,0),Vector3(11,1.1,1.5),metal)
		_box(p+Vector3(0,17,7),Vector3(1.0,0.7,16),_mat("a18a39",0.63,0.35))
	for i in range(-18,19):
		_box(Vector3(float(i)*11,0.55,224),Vector3(0.45,0.85,0.45),dark)
		_obstacle(Vector3(float(i)*11,0.55,224),Vector3(0.45,0.85,0.45))

func _container(p: Vector3, m: Material) -> void:
	_solid(p,Vector3(2.44,2.59,6.06),m)
	for i in range(1,15):
		for side in [-1,1]:
			_box(p+Vector3(side*1.24,0,-3.0+float(i)*0.4),Vector3(0.08,2.43,0.1),m)
	for i in [-1,1]:
		_box(p+Vector3(i*0.5,0,3.06),Vector3(0.07,2.45,0.08),metal)

func _parking() -> void:
	park_spots = [Vector3(24,0.19,24),Vector3(72,0.19,24),Vector3(-72,0.19,72),Vector3(504,0.19,24)]
	var line := _mat("69d7ba",0.55)
	for p in park_spots:
		for side in [-1,1]:
			_box(p+Vector3(side*1.5,0.013,0),Vector3(0.11,0.025,5.7),line)
			_box(p+Vector3(0,0.013,side*2.8),Vector3(3.1,0.025,0.11),line)

const STREET_ROOT := "res://assets/streets/"
const STREET_SUFFIXES := ["albedo", "normal", "roughness"]
var surface_sets: Array=[]
var surface_index: Dictionary={}
var surfaces_checked:=false
var pending:=false
func street_choices() -> Array:
	if not surfaces_checked:
		surfaces_checked=true
		var data=JSON.parse_string(FileAccess.get_file_as_string(STREET_ROOT+"index.json")) if FileAccess.file_exists(STREET_ROOT+"index.json") else []
		if data is Array:
			for entry in data:
				if not entry is Array or entry.size()!=2 or entry[0] not in ["road","walk","wall"] or not entry[1] is String:
					continue
				var slug:String=entry[1]
				if slug.is_empty() or not slug.is_valid_identifier():
					continue
				var available:=true
				for suffix in STREET_SUFFIXES:
					if not ResourceLoader.exists(STREET_ROOT+slug+"_"+suffix+".png","Texture2D"):
						available=false
						break
				if available:
					surface_sets.append(entry)
	return surface_sets

func change_surface(kind:String,button:Button)->void:
	if pending or asphalt==null:
		return
	var choices: Array=[]
	for entry in street_choices():
		if entry[0]==kind:
			choices.append(entry[1])
	if choices.is_empty():
		if is_instance_valid(button):
			button.text="Standard"
		return
	pending=true
	var index: int=(int(surface_index.get(kind,-1))+1)%choices.size()
	var slug: String=choices[index]
	if is_instance_valid(button):
		button.text="Lädt …"
	var textures: Array[Texture2D]=[]
	# Imported textures retain Android VRAM compression. Load on a background
	# thread, rather than decoding three large 4K images on the render thread.
	for suffix in STREET_SUFFIXES:
		var path:String=STREET_ROOT+slug+"_"+suffix+".png"
		var requested:=ResourceLoader.load_threaded_request(path,"Texture2D")
		if requested!=OK and requested!=ERR_BUSY:
			break
		var deadline:=Time.get_ticks_msec()+20000
		var status:=ResourceLoader.load_threaded_get_status(path)
		while status==ResourceLoader.THREAD_LOAD_IN_PROGRESS and Time.get_ticks_msec()<deadline:
			await get_tree().process_frame
			status=ResourceLoader.load_threaded_get_status(path)
		if status!=ResourceLoader.THREAD_LOAD_LOADED:
			break
		var texture:=ResourceLoader.load_threaded_get(path) as Texture2D
		if texture==null:
			break
		textures.append(texture)
	if textures.size()!=STREET_SUFFIXES.size():
		if is_instance_valid(button):
			button.text="Ladefehler"
		pending=false
		return
	var materials:Array[StandardMaterial3D]=[]
	materials.append(asphalt if kind=="road" else (concrete if kind=="walk" else brick))
	if kind=="road":
		materials.append(asphalt_ribbon)
	for material in materials:
		if material==null:
			continue
		material.albedo_texture=textures[0]
		material.normal_enabled=true
		material.normal_texture=textures[1]
		material.roughness_texture=textures[2]
		material.albedo_color=Color.WHITE
		Pbr.sync_planar(material)
	surface_index[kind]=index
	if is_instance_valid(button):
		button.text=("%s %d/%d"%[{"road":"Straße","walk":"Beton","wall":"Wand"}[kind],index+1,choices.size()])
	pending=false


func _add_signal_intersection(center:Vector3)->void:
	var record:Dictionary={"center":center,"heads":[],"phase":0}
	for axis in range(2):
		for side in [-1,1]:
			# Put each signal pole on the right-hand kerb of the approaching lane.
			var pos:=center+(Vector3(side*9.0,0,-side*7.3) if axis==0 else Vector3(side*7.3,0,side*9.0))
			_obstacle(pos+Vector3.UP*2.15,Vector3(0.15,4.3,0.15))
			_box(pos+Vector3.UP*2.15,Vector3(0.13,4.3,0.13),metal)
			var head:=Node3D.new()
			add_child(head)
			head.position=pos+Vector3.UP*3.65
			head.rotation.y=(PI*0.5 if axis==0 else 0.0)+(PI if side<0 else 0.0)
			_proxy_box(head,Vector3.ZERO,Vector3(0.32,0.94,0.24),dark)
			var lamps:Array[StandardMaterial3D]=[]
			for k in range(3):
				var mat:=StandardMaterial3D.new()
				mat.albedo_color=Color("252525")
				mat.emission_enabled=true
				var lens:=MeshInstance3D.new()
				var sphere:=SphereMesh.new()
				sphere.radius=0.105
				sphere.height=0.21
				lens.mesh=sphere
				lens.scale=Vector3(1,1,0.35)
				lens.position=Vector3(0,0.29-k*0.29,0.13)
				lens.material_override=mat
				head.add_child(lens)
				lamps.append(mat)
			record.heads.append({"axis":axis,"lamps":lamps})
	traffic_signals.append(record)
	_update_signal(record,0)

func _update_signal(record:Dictionary,phase:int)->void:
	record.phase=phase
	for head in record.heads:
		var active:=0
		if phase==0 and head.axis==0 or phase==3 and head.axis==1:
			active=2
		elif phase==1 and head.axis==0 or phase==4 and head.axis==1:
			active=1
		for k in range(3):
			var mat:StandardMaterial3D=head.lamps[k]
			var color:Color=[Color("ff2424"),Color("ffb323"),Color("27f65b")][k]
			mat.albedo_color=color if k==active else Color("242424")
			mat.emission=color if k==active else Color.BLACK
			mat.emission_energy_multiplier=1.5

func tick_signals(dt:float)->void:
	signal_clock=fmod(signal_clock+dt,32.0)
	for record in traffic_signals:
		var t:=fmod(signal_clock+absf(record.center.x+record.center.z)*0.035,32.0)
		var phase:=0 if t<12.0 else (1 if t<15.0 else (2 if t<16.0 else (3 if t<28.0 else (4 if t<31.0 else 5))))
		if record.phase!=phase:
			_update_signal(record,phase)

func traffic_must_stop(position:Vector3,direction:Vector3)->bool:
	var axis:=0 if absf(direction.x)>absf(direction.z) else 1
	for record in traffic_signals:
		var delta:Vector3=record.center-position
		var ahead:=delta.dot(direction)
		var lateral:float=absf(delta.z) if axis==0 else absf(delta.x)
		if lateral<5.5 and ahead>=9.0 and ahead<19.0:
			if not (record.phase==0 and axis==0 or record.phase==3 and axis==1):
				return true
	return false

# Allow approaching cars to brake over distance rather than snapping to zero.
func traffic_speed_limit(position:Vector3,direction:Vector3,cruise:float)->float:
	var axis:=0 if absf(direction.x)>absf(direction.z) else 1
	var limit:=cruise
	for record in traffic_signals:
		var delta:Vector3=record.center-position
		var ahead:=delta.dot(direction)
		var lateral:float=absf(delta.z) if axis==0 else absf(delta.x)
		if lateral<5.5 and ahead>=9.0 and ahead<45.0:
			if not (record.phase==0 and axis==0 or record.phase==3 and axis==1):
				# Vehicle centre stops ahead of the stop line by a half car length.
				limit=minf(limit,sqrt(2.0*3.6*maxf(0.0,ahead-12.65)))
	return limit

