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
var day_sky: Sky
var night_sky: Sky
var last_day := true

func _ready() -> void:
	Engine.max_fps = 120
	if DisplayServer.get_name() != "headless":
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
	sky_mat.sky_top_color=Color("427eae")
	sky_mat.sky_horizon_color=Color("b8c8d7")
	sky_mat.ground_horizon_color=Color("aeb8b6")
	sky.sky_material = sky_mat
	day_sky=sky
	for path in ["res://assets/sky/coast.hdr","res://assets/sky/coast.exr"]:
		if ResourceLoader.exists(path):
			var panorama := PanoramaSkyMaterial.new()
			panorama.panorama=load(path) as Texture2D
			day_sky=Sky.new()
			day_sky.sky_material=panorama
			break
	night_sky=Sky.new()
	var night:=ProceduralSkyMaterial.new()
	night.sky_top_color=Color("081a32")
	night.sky_horizon_color=Color("334253")
	night.ground_horizon_color=Color("23313d")
	night_sky.sky_material=night
	env.sky=day_sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("cadbec")
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.23
	env.ssr_enabled = false
	env.fog_enabled = true
	env.fog_density = 0.00065
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 95.0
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
	car.global_position = Vector3(-3.2,0.65,-72.0)
	car.rotation = Vector3.ZERO

func _setup_camera() -> void:
	chase = Camera3D.new()
	chase.fov = 64
	chase.far = 1450
	chase.current = true
	add_child(chase)
	chase.global_position = car.to_global(Vector3(0,2.7,-6.8))
	chase.look_at(car.global_position+Vector3(0,0.75,1.4))

func _setup_hud() -> void:
	hud = DriveHud.new()
	add_child(hud)
	hud.shift.connect(func():
		if car.linear_velocity.length()<1.0:
			car.reverse=not car.reverse
	)
	hud.reset_pressed.connect(_reset_car)
	hud.camera_pressed.connect(func(): view = (view + 1) % 3)
	hud.lights_pressed.connect(func(): car.lights_on = not car.lights_on)
	hud.garage_pressed.connect(_toggle_garage)
	hud.blink.connect(func(dir): car.signal_dir = 0 if car.signal_dir == dir else dir)

func _spawn_traffic() -> void:
	var paths := ["res://assets/district/black-sedan-car.glb","res://assets/district/blue-rally-hatchback.glb","res://assets/district/silver-luxury-suv.glb","res://assets/district/red-sports-car.glb","res://assets/district/black-city-taxi.glb","res://assets/district/blue-pickup-truck.glb","res://assets/district/1990s-tuner-coupe.glb","res://assets/district/1990s-supercar.glb"]
	for i in range(10):
		var path: String = paths[i % paths.size()]
		if not ResourceLoader.exists(path):
			continue
		var node: Node3D = load(path).instantiate()
		add_child(node)
		var extent:=0.0
		for item in node.find_children("*","MeshInstance3D",true,false):
			var mi:=item as MeshInstance3D
			if mi.mesh:
				var bounds:=mi.global_transform*mi.get_aabb()
				extent=maxf(extent,maxf(bounds.size.x,bounds.size.z))
		if extent>0.01:
			node.scale=Vector3.ONE*(4.4/extent)
		node.set_meta("lane", i)
		node.set_meta("t", float(i) * 105.0)
		traffic.append(node)

func _physics_process(dt: float) -> void:
	if car == null:
		return
	car.steer_in = -hud.steer
	car.throttle_in = 0.0 if garage_open else hud.gas
	car.brake_in = 1.0 if garage_open else hud.brake
	car.handbrake = garage_open or Input.is_key_pressed(KEY_SPACE)
	car.drive(dt)
	_traffic(dt)
	_parking(dt)
	if car.global_position.y < -2.0 or absf(car.global_position.x)>1100 or absf(car.global_position.z)>850:
		_reset_car()

func _process(dt: float) -> void:
	time_of_day = fmod(time_of_day + dt * 0.015, 24.0)
	_apply_day()
	_camera(dt)
	if car and hud:
		var kmh := car.linear_velocity.length() * 3.6
		var spot: Vector3 = world.park_spots[park_index]
		var dist := car.global_position.distance_to(spot)
		hud.signal_dir=car.signal_dir
		hud.set_readout(kmh, "%s  ·  Parken %d  ·  %d m" % [car.spec.name, park_index + 1, roundi(dist)], "R" if car.reverse else "D")
	if Input.is_key_pressed(KEY_Z):
		pass

func _camera(dt: float) -> void:
	if car == null:
		return
	car.cockpit.current = view == 2
	chase.current = view != 2
	if view == 2:
		return
	var back := Vector3(0, 2.7, -6.8) if view == 0 else Vector3(0, 5.2, -10.0)
	var target := car.to_global(back)
	chase.global_position = chase.global_position.lerp(target, 1.0 - exp(-dt * 6.0))
	chase.look_at(car.to_global(Vector3(0,0.85,1.25)),Vector3.UP)

func _apply_day() -> void:
	var ang := (time_of_day / 24.0) * TAU - PI * 0.5
	sun.rotation_degrees = Vector3(-maxf(5.0, sin(ang)*67.0), 35.0, 0)
	var day := clampf(sin(ang) * 0.5 + 0.55, 0.05, 1.0)
	sun.light_energy = 0.15 + day * 1.15
	sun.light_color = Color("ffd2a1") if day < 0.45 else Color("fff4e4")
	env.ambient_light_energy = 0.18 + day * 0.57
	var is_day:=day>0.30
	if is_day!=last_day:
		env.sky=day_sky if is_day else night_sky
		last_day=is_day
	env.fog_light_color = Color("1a2230").lerp(Color("c5d5e4"), day)
	if car and day < 0.38:
		car.lights_on = true

func _traffic(dt: float) -> void:
	for node in traffic:
		var t := float(node.get_meta("t")) + dt * 11.0
		node.set_meta("t", t)
		var lane := int(node.get_meta("lane"))
		var x := fmod(t, 1100.0) - 550.0
		if lane%2==1:
			x=-x
		node.position = Vector3(x, 0.05, -3.2 if lane%2==0 else 3.2)
		node.rotation.y = PI*0.5 if lane%2==0 else -PI*0.5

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
	car.global_position = Vector3(-3.2,0.65,-72.0)
	car.reverse=false
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.rotation = Vector3.ZERO

func _toggle_garage() -> void:
	garage_open = not garage_open
	garage_panel.visible = garage_open
	hud.controls_enabled = not garage_open

func _setup_garage() -> void:
	garage_panel = Panel.new()
	garage_panel.visible = false
	garage_panel.custom_minimum_size = Vector2(520, 420)
	garage_panel.position = Vector2((hud.root.size.x-520)*0.5,96)
	garage_panel.size = Vector2(520,510)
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
	list.custom_minimum_size = Vector2(480, 135)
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
			car.tune.paint = hex
			car.tune.painted = true
			car._paint_model()
			car.apply_tune()
			tune[car.spec.id] = car.tune.duplicate()
			_save()
		)
		paints.add_child(b)
	box.add_child(paints)
	var credit := Label.new()
	credit.text = "Harbor GT: Eric Chadwick / DGG (2024), CC BY 4.0, modifiziert.\nQuelle: KhronosGroup/glTF-Sample-Assets · CarConcept"
	credit.add_theme_font_size_override("font_size",12)
	box.add_child(credit)
	if not world.street_choices().is_empty():
		var options:=HBoxContainer.new()
		box.add_child(options)
		for pair in [["Straße 4K","road"],["Beton 4K","walk"],["Wand 4K","wall"]]:
			var button:=Button.new()
			button.text=pair[0]
			button.custom_minimum_size=Vector2(145,38)
			button.pressed.connect(world.change_surface.bind(pair[1],button))
			options.add_child(button)

func _load_save() -> void:
	if not FileAccess.file_exists("user://hafen_tune.json"):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("user://hafen_tune.json"))
	if typeof(parsed) == TYPE_DICTIONARY:
		tune = parsed

func _save() -> void:
	var f := FileAccess.open("user://hafen_tune.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(tune))
