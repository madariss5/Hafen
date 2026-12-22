class_name WorkshopStage
extends Node3D

# An isolated, original industrial tuning bay built from reusable geometry.
# The same drivable car is frozen here for a live preview, never a fake image.
const ORIGIN:=Vector3(-1600,12,0)
var reflection:ReflectionProbe
var safe_mode:=OS.has_feature("android") or "--safe-mode" in OS.get_cmdline_user_args()

func build()->void:
	position=ORIGIN
	var concrete:=Pbr.material("concrete",Color("777f83"))
	var brick:=Pbr.material("brick",Color("8b7770"))
	var paint:=TuningMesh.material(Color("354047"),0.25,0.65)
	var ceiling:=TuningMesh.material(Color("19232a"),0.25,0.75)
	var metal:=TuningMesh.material(Color("343f45"),0.68,0.36)
	var aluminum:=TuningMesh.material(Color("89989b"),0.65,0.34)
	var red:=TuningMesh.material(Color("9e352b"),0.23,0.45)
	var cyan:=TuningMesh.material(Color("347b7e"),0.20,0.54)
	var rubber:=TuningMesh.material(Color("202327"),0,0.9)
	var orange:=TuningMesh.material(Color("b37a32"),0.15,0.65)
	var white:=TuningMesh.material(Color("d4e4e6"),0.10,0.45)
	var lamp:=TuningMesh.material(Color("d7edf0"),0.0,0.28)
	lamp.emission_enabled=true
	lamp.emission=Color("d4f1ff")
	lamp.emission_energy_multiplier=1.6
	# Large enclosed bay, original workshop layout, steel beams and concrete.
	_box(Vector3(0,-0.13,0),Vector3(18,0.26,20),concrete)
	_box(Vector3(0,5.6,0),Vector3(18,0.28,20),ceiling)
	for side in [-1,1]:
		_box(Vector3(side*9,2.7,0),Vector3(0.30,5.4,20),brick)
		_box(Vector3(side*9,0.40,0),Vector3(0.33,0.8,20),paint)
		for z in [-9,-4,1,6,9]:
			_box(Vector3(side*8.6,2.7,z),Vector3(0.30,5.4,0.34),metal)
		_box(Vector3(0,2.7,side*10),Vector3(18,5.4,0.25),brick)
	# Roll-up door and panels with real geometry and trim.
	for j in range(19):
		_box(Vector3(0,0.23+j*0.215,-9.80),Vector3(6.6,0.19,0.07),aluminum)
	for side in [-1,1]:
		_box(Vector3(side*3.4,2.2,-9.68),Vector3(0.12,4.4,0.19),metal)
		_box(Vector3(side*3.62,2.1,-9.62),Vector3(0.25,4.2,0.13),orange)
		for j in range(12):
			var hazard:=_box(Vector3(side*3.62,0.15+j*0.36,-9.54),Vector3(0.24,0.14,0.022),rubber)
			hazard.rotation.z=side*0.52
	_box(Vector3(0,4.45,-9.65),Vector3(7.1,0.35,0.2),metal)
	for z in [-7,-3.5,0,3.5,7]:
		_box(Vector3(0,5.22,z),Vector3(17.6,0.24,0.24),metal)
		for x in [-4.7,0,4.7]:
			_box(Vector3(x,5.05,z),Vector3(3.0,0.055,0.13),lamp)
	# Flush marked service area around the car.
	for s in [-1,1]:
		_box(Vector3(s*2.35,0.007,0),Vector3(0.075,0.014,7.2),cyan)
		_box(Vector3(0,0.007,s*3.6),Vector3(4.7,0.014,0.075),cyan)
	# Hydraulic lift and storage bays deliberately clear of the main car.
	for s in [-1,1]:
		var x:float=s*5.25
		_box(Vector3(x,1.98,-3.65),Vector3(0.29,3.96,0.43),red)
		_box(Vector3(x,0.08,-3.65),Vector3(0.67,0.16,0.75),metal)
		_box(Vector3(x,0.32,-3.05),Vector3(0.16,0.16,1.15),metal)
		_box(Vector3(x,0.26,-2.46),Vector3(0.54,0.11,0.16),rubber)
		_box(Vector3(x,3.3,-3.37),Vector3(0.17,0.45,0.10),metal)
	_box(Vector3(0,4.0,-3.65),Vector3(10.8,0.19,0.24),metal)
	for s in [-1,1]:
		# Workbench, cabinet fronts, handles, and tool board.
		var x:float=s*6.7
		_box(Vector3(x,0.47,-7.55),Vector3(2.7,0.94,1.0),metal)
		_box(Vector3(x,1.01,-7.55),Vector3(2.9,0.14,1.13),aluminum)
		_box(Vector3(x,1.84,-7.95),Vector3(2.7,1.42,0.085),paint)
		for d in range(5):
			_box(Vector3(x,0.16+d*0.165,-7.027),Vector3(2.57,0.145,0.05),red if s==1 else paint)
			_box(Vector3(x,0.17+d*0.165,-6.991),Vector3(0.54,0.026,0.045),aluminum)
		for i in range(7):
			var xx:=x-1.10+i*0.36
			_box(Vector3(xx,2.04,-7.83),Vector3(0.045,0.37,0.045),aluminum)
			_box(Vector3(xx,2.23,-7.81),Vector3(0.15,0.065,0.085),metal)
		_box(Vector3(x,2.64,-7.75),Vector3(2.8,0.07,0.3),lamp)
	# Rack with visible tyre sidewalls, shelves and a floor trolley.
	for x in [-7.8,-5.7]:
		for z in [4.6,7.0]:
			_box(Vector3(x,1.4,z),Vector3(0.10,2.8,0.10),metal)
	for y in [0.2,1.32,2.43]:
		_box(Vector3(-6.75,y,5.8),Vector3(2.25,0.12,2.5),metal)
	for j in range(6):
		var tire:=Node3D.new()
		add_child(tire)
		tire.position=Vector3(-7.3+(j%3)*0.46,0.63+float(j/3)*1.12,5.5)
		TuningMesh.revolve(tire,[Vector2(-0.15,0.25),Vector2(-0.17,0.30),Vector2(-0.13,0.36),Vector2(0.13,0.36),Vector2(0.17,0.30),Vector2(0.15,0.25),Vector2(-0.15,0.25)],48,rubber,"Stored tire")
	_box(Vector3(5.8,0.19,5.5),Vector3(1.0,0.32,0.64),red)
	_box(Vector3(5.8,0.49,5.5),Vector3(0.82,0.24,0.56),metal)
	var lever:=_box(Vector3(5.8,0.9,5.81),Vector3(0.06,1.22,0.06),aluminum)
	lever.rotation.x=0.56
	# Back wall wordmark (original project identity).
	var sign:=Label3D.new()
	sign.text="HAFENWERK"
	sign.font_size=92
	sign.pixel_size=0.009
	sign.modulate=Color("cfdfdf")
	sign.outline_size=0
	sign.position=Vector3(0,4.87,-9.58)
	add_child(sign)
	if safe_mode:
		_batch_fixture_boxes()
	for p in [Vector3(-4.4,4.65,2.0),Vector3(4.4,4.65,-2.0)]:
		var light:=OmniLight3D.new()
		light.position=p
		light.omni_range=10.4
		light.light_energy=2.2
		light.light_color=Color("e1f1ff")
		add_child(light)
	var key:=SpotLight3D.new()
	key.position=Vector3(1.5,4.75,2.65)
	key.light_color=Color("fff0df")
	key.light_energy=3.0
	key.spot_range=11
	key.spot_angle=57
	key.shadow_enabled=not safe_mode
	add_child(key)
	key.look_at(to_global(Vector3(0,0.35,0)))
	var fill:=SpotLight3D.new()
	fill.position=Vector3(-3.2,4.65,-3.0)
	fill.light_color=Color("d3f0ff")
	fill.light_energy=2.1
	fill.spot_range=11
	fill.spot_angle=62
	add_child(fill)
	fill.look_at(to_global(Vector3(0,0.3,0)))
	if safe_mode:
		visible=false
		return
	reflection=ReflectionProbe.new()
	reflection.position=Vector3(0,2.5,0)
	reflection.size=Vector3(17.0,5.4,19.5)
	reflection.max_distance=20.0
	reflection.intensity=0.84
	reflection.cull_mask=1
	reflection.ambient_mode=ReflectionProbe.AMBIENT_DISABLED
	reflection.update_mode=ReflectionProbe.UPDATE_ONCE
	add_child(reflection)
	visible=false

func _box(p:Vector3,d:Vector3,mat:Material)->MeshInstance3D:
	var node:=MeshInstance3D.new()
	if safe_mode and mat is StandardMaterial3D and mat.uv1_world_triplanar:
		node.mesh=Pbr.box_uv_mesh([Transform3D(Basis.IDENTITY.scaled(d),Vector3.ZERO)])
		node.material_override=Pbr.planar_material(mat)
	else:
		var mesh:=BoxMesh.new()
		mesh.size=d
		node.mesh=mesh
		node.material_override=mat
	node.position=p
	add_child(node)
	return node



# Identical boxes, positions, shading and materials. Static garage props
# sharing a material are instanced together rather than submitted separately.
func _batch_fixture_boxes()->void:
	var batches:Dictionary={}
	for child in get_children():
		if child is MeshInstance3D and child.mesh is BoxMesh:
			var material:Material=child.material_override
			if not batches.has(material):
				batches[material]=[]
			batches[material].append(child)
	var unit:=BoxMesh.new()
	for material in batches:
		var instances:Array=batches[material]
		if instances.size()<3:
			continue
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.mesh=unit
		mm.instance_count=instances.size()
		for i in range(instances.size()):
			var child:MeshInstance3D=instances[i]
			var box:=child.mesh as BoxMesh
			mm.set_instance_transform(i,Transform3D(child.basis.scaled_local(box.size),child.position))
			child.hide()
			child.queue_free()
		var batch:=MultiMeshInstance3D.new()
		batch.multimesh=mm
		batch.material_override=material
		add_child(batch)
