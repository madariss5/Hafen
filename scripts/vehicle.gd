class_name DriveVehicle
extends VehicleBody3D

var spec: Dictionary
var tune := {"engine":0, "brakes":0, "suspension":0, "turbo":0, "spoiler":0, "kit":0, "rim":0, "vinyl":0, "paint": Color("c43b2b")}
var steer_in := 0.0
var throttle_in := 0.0
var brake_in := 0.0
var handbrake := false
var signal_dir := 0
var lights_on := false
var model: Node3D
var cockpit: Camera3D
var blink_l: MeshInstance3D
var blink_r: MeshInstance3D
var head_l: SpotLight3D
var head_r: SpotLight3D
var motor: AudioStreamPlayer3D
var wheel_nodes: Array[VehicleWheel3D] = []

func setup(car_spec: Dictionary, saved: Dictionary) -> void:
	spec = car_spec
	if saved.size() > 0:
		for k in saved.keys():
			tune[k] = saved[k]
	mass = float(spec.mass)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.35, 0.1)
	_load_model()
	_build_collision()
	_build_wheels()
	_build_lights()
	_build_interior()
	_build_audio()
	apply_tune()
	if tune.has("painted") and bool(tune.painted):
		_paint_model()

func apply_tune() -> void:
	var engine_mul := 1.0 + 0.08 * int(tune.engine) + 0.12 * int(tune.turbo)
	var brake_mul := 1.0 + 0.1 * int(tune.brakes)
	var susp := 0.12 + 0.03 * int(tune.suspension)
	for w in wheel_nodes:
		w.suspension_travel = susp
		w.brake = float(spec.brake) * brake_mul
	set_meta("power", float(spec.power) * engine_mul)
	_fit_spoiler()

func drive(dt: float) -> void:
	var power := float(get_meta("power", spec.power))
	var spd := linear_velocity.length()
	steering = move_toward(steering, steer_in * 0.48 / (1.0 + spd * 0.035), dt * 3.2)
	if brake_in > 0.05 and linear_velocity.dot(-global_transform.basis.z) < 0.4 and throttle_in < 0.05:
		engine_force = -brake_in * power * 0.45
		brake = 0.0
	else:
		engine_force = throttle_in * power
		brake = brake_in * float(spec.brake) * (1.0 + 0.1 * int(tune.brakes))
	if handbrake:
		brake = float(spec.brake) * 1.6
		engine_force = 0.0
	_update_lights()
	_update_audio()

func _build_collision() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var size := Vector3(1.7, 1.1, 4.2)
	if model:
		var fitted := _aabb(model)
		size = Vector3(maxf(fitted.size.x, 1.2), maxf(fitted.size.y, 0.8), maxf(fitted.size.z, 2.0))
	box.size = size
	shape.shape = box
	shape.position = Vector3(0, size.y * 0.5, 0)
	add_child(shape)

func _load_model() -> void:
	var packed = load(spec.path)
	if packed == null:
		push_error("Modell fehlt: " + str(spec.path))
		return
	model = packed.instantiate()
	add_child(model)
	_ensure_colormap(model, spec.path.get_base_dir() + "/Textures/colormap.png")
	# Fit the visual to a real car length and sit it on the wheels.
	var aabb := _aabb(model)
	var length := maxf(aabb.size.z, aabb.size.x)
	var target := 4.4
	if spec.id in ["rgs_bus"]:
		target = 12.0
	elif spec.id in ["fire", "rgs_fire", "rgs_truck", "truck", "garbage", "rgs_ptruck"]:
		target = 8.2
	elif spec.id == "kart":
		target = 2.2
	var s := 1.0
	if length < target * 0.85 or length > target * 1.25:
		s = target / maxf(length, 0.2)
	model.scale = Vector3.ONE * s * float(spec.scale)
	aabb = _aabb(model)
	model.position = Vector3(-aabb.get_center().x, -aabb.position.y + 0.28, -aabb.get_center().z)
	# Face -Z, Godot forward.
	if aabb.size.x > aabb.size.z * 1.15:
		model.rotation.y = PI * 0.5

func _build_wheels() -> void:
	var aabb := _aabb(model) if model else AABB(Vector3(-0.8, 0, -2), Vector3(1.6, 1.2, 4))
	var hx := clampf(aabb.size.x * 0.42, 0.55, 1.6)
	var front := aabb.position.z + aabb.size.z * 0.78
	var rear := aabb.position.z + aabb.size.z * 0.22
	var radius := clampf(aabb.size.y * 0.22, 0.28, 0.55)
	var spots := [
		[Vector3(-hx, radius, front), true],
		[Vector3(hx, radius, front), true],
		[Vector3(-hx, radius, rear), false],
		[Vector3(hx, radius, rear), false],
	]
	var wheel_mesh_path := "res://assets/vehicles/kenney/wheel-racing.glb" if int(tune.rim) > 0 else "res://assets/vehicles/kenney/wheel-default.glb"
	for spot in spots:
		var wheel := VehicleWheel3D.new()
		wheel.position = spot[0]
		wheel.use_as_traction = true
		wheel.use_as_steering = spot[1]
		wheel.wheel_radius = radius
		wheel.wheel_rest_length = 0.16
		wheel.suspension_travel = 0.18
		wheel.suspension_stiffness = 42.0
		wheel.damping_compression = 3.4
		wheel.damping_relaxation = 4.2
		wheel.wheel_friction_slip = 2.4
		add_child(wheel)
		wheel_nodes.append(wheel)
		if ResourceLoader.exists(wheel_mesh_path):
			var vis: Node3D = load(wheel_mesh_path).instantiate()
			wheel.add_child(vis)
			vis.scale = Vector3.ONE * 0.9
			if spot[0].x > 0.0:
				vis.rotation.y = PI

func _build_lights() -> void:
	blink_l = _lamp(Vector3(-0.7, 0.55, 2.05), Color("ff9a1f"))
	blink_r = _lamp(Vector3(0.7, 0.55, 2.05), Color("ff9a1f"))
	head_l = SpotLight3D.new()
	head_r = SpotLight3D.new()
	for pair in [[head_l, -0.55], [head_r, 0.55]]:
		var lamp: SpotLight3D = pair[0]
		lamp.position = Vector3(pair[1], 0.62, 2.1)
		lamp.rotation_degrees = Vector3(-8, 180, 0)
		lamp.spot_range = 42.0
		lamp.spot_angle = 32.0
		lamp.light_energy = 0.0
		lamp.light_color = Color("fff1cc")
		lamp.shadow_enabled = false
		add_child(lamp)

func _lamp(pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.22, 0.08, 0.04)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.2
	mesh.material_override = mat
	mesh.position = pos
	add_child(mesh)
	return mesh

func _build_interior() -> void:
	var cabin := Node3D.new()
	cabin.name = "Interior"
	add_child(cabin)
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color("2a2420")
	leather.roughness = 0.7
	var dash := MeshInstance3D.new()
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(1.35, 0.28, 0.42)
	dash.mesh = dash_mesh
	dash.material_override = leather
	dash.position = Vector3(0, 0.78, 0.55)
	cabin.add_child(dash)
	var wheel := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.13
	torus.outer_radius = 0.18
	wheel.mesh = torus
	wheel.material_override = leather
	wheel.position = Vector3(-0.32, 0.92, 0.38)
	wheel.rotation_degrees = Vector3(68, 0, 0)
	cabin.add_child(wheel)
	for x in [-0.32, 0.32]:
		var seat := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.46, 0.16, 0.48)
		seat.mesh = sm
		seat.material_override = leather
		seat.position = Vector3(x, 0.48, -0.05)
		cabin.add_child(seat)
		var back := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.46, 0.52, 0.12)
		back.mesh = bm
		back.material_override = leather
		back.position = Vector3(x, 0.78, -0.28)
		cabin.add_child(back)
	cockpit = Camera3D.new()
	cockpit.position = Vector3(-0.32, 1.12, 0.12)
	cockpit.fov = 68.0
	cockpit.current = false
	add_child(cockpit)

func _build_audio() -> void:
	motor = AudioStreamPlayer3D.new()
	motor.stream = AudioBank.stream(str(spec.sound))
	motor.max_distance = 80.0
	motor.unit_size = 8.0
	add_child(motor)
	if motor.stream:
		motor.play()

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

func _paint_model() -> void:
	if model == null:
		return
	var paint: Color = tune.paint if tune.paint is Color else Color(str(tune.paint))
	_paint_recursive(model, paint)

func _paint_recursive(node: Node, paint: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var src := mi.get_active_material(0)
		if src is StandardMaterial3D:
			var mat: StandardMaterial3D = src.duplicate()
			var n := mi.name.to_lower()
			if not ("wheel" in n or "tire" in n or "glass" in n or "window" in n or "light" in n):
				mat.albedo_color = paint
				mat.metallic = 0.55
				mat.roughness = 0.32
				mat.clearcoat_enabled = true
				mat.clearcoat = 0.7
			mi.material_override = mat
	for child in node.get_children():
		_paint_recursive(child, paint)

func _fit_spoiler() -> void:
	var existing := get_node_or_null("Spoiler")
	if existing:
		existing.queue_free()
	if int(tune.spoiler) <= 0:
		return
	var path := "res://assets/vehicles/kenney/debris-spoiler-a.glb" if int(tune.spoiler) == 1 else "res://assets/vehicles/kenney/debris-spoiler-b.glb"
	if not ResourceLoader.exists(path):
		return
	var spoiler: Node3D = load(path).instantiate()
	spoiler.name = "Spoiler"
	spoiler.position = Vector3(0, 1.05, -1.9)
	spoiler.scale = Vector3.ONE * 1.4
	add_child(spoiler)

func _update_lights() -> void:
	var blink := Time.get_ticks_msec() % 800 < 400
	_set_blink(blink_l, signal_dir < 0 and blink)
	_set_blink(blink_r, signal_dir > 0 and blink)
	var energy := 4.5 if lights_on else 0.0
	head_l.light_energy = energy
	head_r.light_energy = energy

func _set_blink(mesh: MeshInstance3D, on: bool) -> void:
	var mat := mesh.material_override as StandardMaterial3D
	mat.emission_energy_multiplier = 3.2 if on else 0.15

func _update_audio() -> void:
	if motor == null:
		return
	var spd := linear_velocity.length()
	motor.pitch_scale = clampf(0.7 + spd * 0.035 + throttle_in * 0.25, 0.6, 2.2)
	motor.volume_db = -8.0 + throttle_in * 4.0

func _aabb(node: Node) -> AABB:
	var boxes: Array[AABB] = []
	_collect(node, Transform3D.IDENTITY, boxes)
	if boxes.is_empty():
		return AABB(Vector3(-1, 0, -2), Vector3(2, 1.4, 4))
	var merged := boxes[0]
	for i in range(1, boxes.size()):
		merged = merged.merge(boxes[i])
	return merged

func _collect(node: Node, xf: Transform3D, boxes: Array[AABB]) -> void:
	var next := xf
	if node is Node3D and node != model:
		next = xf * (node as Node3D).transform
	elif node == model:
		next = (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		boxes.append(next * (node as MeshInstance3D).get_aabb())
	for child in node.get_children():
		_collect(child, next, boxes)
