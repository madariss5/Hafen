extends Node3D

var world: HarborWorld
var car: DriveVehicle
var hud: DriveHud
var chase: Camera3D
var sun: DirectionalLight3D
var env: Environment
var car_index := 0
var view := 0
var time_of_day := 9.5
var tune := {}
var traffic: Array[Node3D] = []
var park_hold := 0.0
var park_index := 0
var garage_open := false
var garage_panel: Panel

func _ready() -> void:
	Engine.max_fps = 120
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	AudioBank.ensure()
	_load_save()
	_setup_world()
	_spawn_car()
	_setup_camera()
	_setup_hud()
	_spawn_traffic()
	_setup_garage()

func _setup_world() -> void:
	var holder := WorldEnvironment.new()
	env = Environment.new()
	holder.environment = env
	add_child(holder)
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.ssr_enabled = false
	env.fog_enabled = true
	env.fog_density = 0.00045
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)
	world = HarborWorld.new()
	add_child(world)
	world.build()

func _spawn_car() -> void:
	if car:
		car.queue_free()
	var spec: Dictionary = Catalog.CARS[car_index]
	car = DriveVehicle.new()
	add_child(car)
	var saved: Dictionary = tune.get(spec.id, {})
	car.setup(spec, saved)
	car.global_position = Vector3(6, 1.1, 8)
	car.rotation = Vector3.ZERO

func _setup_camera() -> void:
	chase = Camera3D.new()
	chase.fov = 62
	chase.far = 1800
	chase.current = true
	add_child(chase)

func _setup_hud() -> void:
	hud = DriveHud.new()
	add_child(hud)
	hud.reset_pressed.connect(_reset_car)
	hud.camera_pressed.connect(func(): view = (view + 1) % 3)
	hud.lights_pressed.connect(func(): car.lights_on = not car.lights_on)
	hud.garage_pressed.connect(_toggle_garage)
	hud.blink.connect(func(dir): car.signal_dir = 0 if car.signal_dir == dir else dir)

func _spawn_traffic() -> void:
	var paths := [
		"res://assets/vehicles/kenney/sedan.glb",
		"res://assets/vehicles/kenney/taxi.glb",
		"res://assets/vehicles/kenney/van.glb",
		"res://assets/vehicles/kenney/suv.glb",
	]
	for i in range(10):
		var path: String = paths[i % paths.size()]
		if not ResourceLoader.exists(path):
			continue
		var node: Node3D = load(path).instantiate()
		add_child(node)
		node.set_meta("lane", i)
		node.set_meta("t", float(i) * 18.0)
		traffic.append(node)

func _physics_process(dt: float) -> void:
	if car == null:
		return
	car.steer_in = hud.steer
	car.throttle_in = hud.gas
	car.brake_in = hud.brake
	car.handbrake = Input.is_key_pressed(KEY_SPACE)
	car.drive(dt)
	_traffic(dt)
	_parking(dt)

func _process(dt: float) -> void:
	time_of_day = fmod(time_of_day + dt * 0.015, 24.0)
	_apply_day()
	_camera(dt)
	if car and hud:
		var kmh := car.linear_velocity.length() * 3.6
		var spot: Vector3 = world.park_spots[park_index]
		var dist := car.global_position.distance_to(spot)
		hud.set_readout(kmh, "%s   ·   Parkplatz %d   %d m" % [car.spec.name, park_index + 1, roundi(dist)], "D")
	if Input.is_key_pressed(KEY_Z):
		pass

func _camera(dt: float) -> void:
	if car == null:
		return
	car.cockpit.current = view == 2
	chase.current = view != 2
	if view == 2:
		return
	var back := Vector3(0, 2.4, 6.2) if view == 0 else Vector3(0, 6.5, 11.0)
	var target := car.to_global(back)
	chase.global_position = chase.global_position.lerp(target, 1.0 - exp(-dt * 6.0))
	chase.look_at(car.global_position + Vector3(0, 1.0, 0), Vector3.UP)

func _apply_day() -> void:
	var ang := (time_of_day / 24.0) * TAU - PI * 0.5
	sun.rotation_degrees = Vector3(rad_to_deg(sin(ang)) * -70.0 - 10.0, 35.0, 0)
	var day := clampf(sin(ang) * 0.5 + 0.55, 0.05, 1.0)
	sun.light_energy = 0.15 + day * 1.15
	sun.light_color = Color("ffd2a1") if day < 0.45 else Color("fff4e4")
	env.ambient_light_energy = 0.2 + day * 0.7
	env.fog_light_color = Color("1a2230").lerp(Color("c5d5e4"), day)
	if car and day < 0.38:
		car.lights_on = true

func _traffic(dt: float) -> void:
	for node in traffic:
		var t := float(node.get_meta("t")) + dt * 11.0
		node.set_meta("t", t)
		var lane := int(node.get_meta("lane"))
		var x := fmod(t, 420.0) - 210.0
		node.position = Vector3(x, 0.05, -90.0 + float(lane % 2) * 6.0)
		node.rotation.y = PI * 0.5

func _parking(dt: float) -> void:
	var spot: Vector3 = world.park_spots[park_index]
	var flat := Vector2(car.global_position.x - spot.x, car.global_position.z - spot.z).length()
	if flat < 2.2 and car.linear_velocity.length() < 0.6:
		park_hold += dt
		if park_hold > 1.2:
			park_index = (park_index + 1) % world.park_spots.size()
			park_hold = 0.0
	else:
		park_hold = 0.0

func _reset_car() -> void:
	car.global_position = Vector3(8, 1.4, 24)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.rotation = Vector3.ZERO

func _toggle_garage() -> void:
	garage_open = not garage_open
	garage_panel.visible = garage_open

func _setup_garage() -> void:
	garage_panel = Panel.new()
	garage_panel.visible = false
	garage_panel.set_anchors_preset(Control.PRESET_CENTER)
	garage_panel.custom_minimum_size = Vector2(520, 420)
	garage_panel.position = Vector2(380, 80)
	hud.root.add_child(garage_panel)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 16
	box.offset_top = 12
	box.offset_right = -16
	garage_panel.add_child(box)
	var title := Label.new()
	title.text = "Garage  ·  alle Wagen frei  ·  Geld unbegrenzt"
	box.add_child(title)
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(480, 180)
	for spec in Catalog.CARS:
		list.add_item(spec.name)
	list.item_selected.connect(func(i):
		car_index = i
		_spawn_car()
	)
	box.add_child(list)
	for pair in [["Motor", "engine"], ["Bremsen", "brakes"], ["Fahrwerk", "suspension"], ["Turbo", "turbo"], ["Spoiler", "spoiler"], ["Felgen", "rim"]]:
		var row := HBoxContainer.new()
		var lab := Label.new()
		lab.text = pair[0]
		lab.custom_minimum_size = Vector2(120, 28)
		row.add_child(lab)
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = 3
		slider.step = 1
		slider.custom_minimum_size = Vector2(280, 28)
		var key: String = pair[1]
		slider.value_changed.connect(func(v):
			if car == null:
				return
			car.tune[key] = int(v)
			car.apply_tune()
			tune[car.spec.id] = car.tune.duplicate()
			_save()
		)
		row.add_child(slider)
		box.add_child(row)
	var paints := HBoxContainer.new()
	for hex in ["c43b2b", "1d4e89", "e8e4dc", "1b1d22", "d4a017", "2f6b4f"]:
		var b := Button.new()
		b.custom_minimum_size = Vector2(48, 32)
		b.modulate = Color(hex)
		b.pressed.connect(func():
			car.tune.paint = Color(hex)
			car.tune.painted = true
			car._paint_model()
			car.apply_tune()
			tune[car.spec.id] = car.tune.duplicate()
			_save()
		)
		paints.add_child(b)
	box.add_child(paints)

func _load_save() -> void:
	if not FileAccess.file_exists("user://hafen_tune.json"):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("user://hafen_tune.json"))
	if typeof(parsed) == TYPE_DICTIONARY:
		tune = parsed

func _save() -> void:
	var f := FileAccess.open("user://hafen_tune.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(tune))
