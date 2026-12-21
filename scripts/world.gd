class_name HarborWorld
extends Node3D

var park_spots: Array[Vector3] = []
var road_points: Array[Vector3] = []

func build() -> void:
	_terrain()
	_water()
	_roads()
	_city(Vector3(0, 0, 0), "res://assets/city", 4)
	_city(Vector3(720, 0, -180), "res://assets/suburb", 5)
	_city(Vector3(-640, 0, 420), "res://assets/city", 3)
	_highway()
	_mountains()
	_trees()
	_parking()
	_props()

func height_at(x: float, z: float) -> float:
	var mountain := 0.0
	var d := Vector2(x, z).length()
	if d > 980.0:
		mountain = (d - 980.0) * 0.08
	var rolling := sin(x * 0.004) * 3.5 + cos(z * 0.0035) * 2.8
	if absf(x) < 220.0 and absf(z) < 220.0:
		return 0.0
	if absf(x - 720.0) < 180.0 and absf(z + 180.0) < 180.0:
		return 0.0
	if absf(x + 640.0) < 160.0 and absf(z - 420.0) < 160.0:
		return 0.0
	return rolling + mountain

func _terrain() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(2600, 2600)
	mesh.subdivide_width = 96
	mesh.subdivide_depth = 96
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = Pbr.material("grass")
	add_child(inst)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2600, 1, 2600)
	shape.shape = box
	shape.position.y = -0.5
	body.add_child(shape)
	add_child(body)

func _water() -> void:
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(900, 500)
	mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("1c5f78")
	mat.metallic = 0.65
	mat.roughness = 0.08
	mesh.material_override = mat
	mesh.position = Vector3(0, -0.4, 620)
	add_child(mesh)

func _roads() -> void:
	var asphalt := Pbr.material("asphalt")
	var road := Pbr.material("road")
	# Harbor grid
	for i in range(-3, 4):
		_road_box(Vector3(i * 48, 0.03, 0), Vector3(14, 0.06, 420), asphalt)
		_road_box(Vector3(0, 0.03, i * 48), Vector3(420, 0.06, 14), asphalt)
	# Connector to east town and west town
	_road_box(Vector3(360, 0.04, -90), Vector3(720, 0.06, 16), road)
	_road_box(Vector3(-320, 0.04, 210), Vector3(640, 0.06, 16), road)
	road_points = [Vector3(0, 0.2, 40), Vector3(180, 0.2, -90), Vector3(520, 0.2, -90), Vector3(720, 0.2, -180)]

func _road_box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	mesh.position = pos
	add_child(mesh)

func _city(origin: Vector3, folder: String, rings: int) -> void:
	var names := _models(folder, "building")
	if names.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(origin.x + origin.z + 17)
	var i := 0
	for x in range(-rings, rings + 1):
		for z in range(-rings, rings + 1):
			if abs(x) < 1 and abs(z) < 1:
				continue
			var path: String = names[i % names.size()]
			i += 1
			var node := _spawn(path, origin + Vector3(x * 28, 0, z * 28), rng.randf_range(0, TAU))
			if node:
				_static_box(node)

func _highway() -> void:
	var barrier := "res://assets/racing/barrierRed.gltf"
	if not ResourceLoader.exists(barrier):
		return
	for i in range(36):
		_spawn(barrier, Vector3(80 + i * 16, 0, -78), 0)
		_spawn(barrier, Vector3(80 + i * 16, 0, -102), 0)

func _mountains() -> void:
	var rock := Pbr.material("rock")
	for i in range(18):
		var a := float(i) / 18.0 * TAU
		var mesh := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 18
		cyl.bottom_radius = 70
		cyl.height = 80 + float(i % 5) * 16
		mesh.mesh = cyl
		mesh.material_override = rock
		mesh.position = Vector3(cos(a) * 1180, cyl.height * 0.35, sin(a) * 1180)
		add_child(mesh)
	var cliffs := _models("res://assets/nature", "cliff")
	for i in range(mini(24, cliffs.size() * 3)):
		if cliffs.is_empty():
			break
		var a := float(i) * 0.7
		_spawn(cliffs[i % cliffs.size()], Vector3(cos(a) * 860, 0, sin(a) * 860), a)

func _trees() -> void:
	var trees := _models("res://assets/nature", "tree")
	if trees.is_empty():
		trees = _models("res://assets/nature", "pine")
	if trees.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in range(80):
		var p := Vector3(rng.randf_range(-900, 900), 0, rng.randf_range(-900, 900))
		if absf(p.x) < 240 and absf(p.z) < 240:
			continue
		p.y = height_at(p.x, p.z)
		_spawn(trees[i % trees.size()], p, rng.randf() * TAU)

func _parking() -> void:
	park_spots = [Vector3(18, 0.05, 36), Vector3(66, 0.05, 36), Vector3(-30, 0.05, 84), Vector3(740, 0.05, -150)]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("d7f5ea")
	mat.emission_enabled = true
	mat.emission = Color("69f6d5")
	mat.emission_energy_multiplier = 0.4
	for spot in park_spots:
		for side in [-1.0, 1.0]:
			var line := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.12, 0.03, 5.6)
			line.mesh = box
			line.material_override = mat
			line.position = spot + Vector3(side * 1.5, 0.04, 0)
			add_child(line)

func _props() -> void:
	var cone := "res://assets/vehicles/kenney/cone.glb"
	if ResourceLoader.exists(cone):
		for i in range(8):
			_spawn(cone, Vector3(14 + i * 1.2, 0, 30), 0)

func _spawn(path: String, pos: Vector3, yaw: float) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var packed = load(path)
	if packed == null:
		return null
	var node: Node3D = packed.instantiate()
	add_child(node)
	_ensure_colormap(node, path.get_base_dir() + "/Textures/colormap.png")
	node.rotation.y = yaw
	var tall := _height(node)
	var want := 1.0
	if "building" in path:
		want = 12.0 / maxf(tall, 0.2)
	elif "tree" in path or "pine" in path:
		want = 7.0 / maxf(tall, 0.2)
	elif "cliff" in path:
		want = 8.0 / maxf(tall, 0.2)
	node.scale = Vector3.ONE * want
	node.position = pos
	return node

func _ensure_colormap(node: Node, path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path)
	var stack: Array = [node]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var mat := mi.get_active_material(0)
			if mat is StandardMaterial3D and (mat as StandardMaterial3D).albedo_texture == null:
				var copy: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
				copy.albedo_texture = tex
				mi.material_override = copy
		for c in n.get_children():
			stack.append(c)

func _height(node: Node) -> float:
	var top := 0.0
	var stack: Array = [node]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var box: AABB = (n as MeshInstance3D).get_aabb()
			top = maxf(top, box.position.y + box.size.y)
		for c in n.get_children():
			stack.append(c)
	return top

func _static_box(node: Node3D) -> void:
	var aabb := _world_aabb(node)
	if aabb.size.length() < 0.5:
		return
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = aabb.size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = aabb.get_center()

func _world_aabb(node: Node) -> AABB:
	var merged := AABB()
	var first := true
	var stack: Array = [node]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var local: AABB = (n as MeshInstance3D).global_transform * (n as MeshInstance3D).get_aabb()
			merged = local if first else merged.merge(local)
			first = false
		for c in n.get_children():
			stack.append(c)
	return merged

func _models(folder: String, needle: String) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(folder)
	if dir == null:
		return out
	dir.list_dir_begin()
	var file := dir.get_next()
	while file != "":
		if not dir.current_is_dir() and needle in file.to_lower() and (file.ends_with(".glb") or file.ends_with(".gltf")):
			out.append(folder + "/" + file)
		file = dir.get_next()
	return out
