extends Node3D

var probe:ReflectionProbe
var world: HarborWorld
var car: DriveVehicle
var hud: DriveHud
var chase: Camera3D
var sun: DirectionalLight3D
var env: Environment
var car_index := 0
var view := 0
var time_of_day := 16.3
var stats:Label
var sliders:Dictionary={}
var car_list:ItemList
var follow_angle:=0.0
var look_yaw:=0.0
var look_pitch:=0.0
var look_held:=false
var look_hold_time:=0.0
var camera_height:=0.0
var camera_distance:=0.0
var camera_reset:=true
var tune := {}
var traffic: Array[Node3D] = []
var park_hold := 0.0
var park_index := 0
var garage_open := false
var parked_gear:=false
var home:Panel
var orbit:=0.0
var selected_label:Label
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
	_build_home()
	_show_home()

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
	env.fog_density = 0.00063
	env.fog_sky_affect=0.18
	env.tonemap_exposure=0.93
	env.tonemap_white=4.2
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 82.0
	sun.shadow_opacity=0.83
	sun.shadow_blur=1.28
	sun.light_angular_distance=0.42
	add_child(sun)
	world = HarborWorld.new()
	add_child(world)
	world.build()
	probe=ReflectionProbe.new()
	probe.size=Vector3(105,34,105)
	probe.max_distance=98.0
	probe.cull_mask=1
	probe.intensity=0.52
	probe.ambient_mode=ReflectionProbe.AMBIENT_DISABLED
	probe.position=Vector3(-3.2,2,-72)
	probe.update_mode=ReflectionProbe.UPDATE_ONCE
	add_child(probe)

func _spawn_car() -> void:
	if car:
		car.collision_layer=0
		car.collision_mask=0
		car.queue_free()
	var spec: Dictionary = Catalog.CARS[car_index]
	car = DriveVehicle.new()
	add_child(car)
	var saved: Dictionary = tune.get(spec.id, {})
	car.setup(spec, saved)
	for part in car.find_children("*","VisualInstance3D",true,false):
		part.layers=2
	car.global_position = Vector3(-3.2,0.24,-72.0)
	car.rotation = Vector3.ZERO
	_reset_look()

func _setup_camera() -> void:
	chase = Camera3D.new()
	chase.fov = 54
	chase.near=0.08
	chase.far = 1450
	chase.current = true
	add_child(chase)
	chase.global_position = car.to_global(Vector3(0,1.85,-4.7))
	chase.look_at(car.global_position+Vector3(0,0.85,0.9))

func _setup_hud() -> void:
	hud = DriveHud.new()
	add_child(hud)
	hud.menu_requested.connect(_show_home)
	hud.shift.connect(func(mode:String):
		if car.linear_velocity.length()<1.0:
			car.reverse=mode=="R"
			parked_gear=mode=="P"
	)
	hud.reset_pressed.connect(_reset_car)
	hud.camera_pressed.connect(func():
		view=(view+1)%3
		_reset_look()
	)
	hud.look_dragged.connect(_look_dragged)
	hud.look_active.connect(func(active:bool):
		look_held=active
		look_hold_time=1.5
	)
	hud.lights_pressed.connect(func(): car.lights_on = not car.lights_on)
	hud.garage_pressed.connect(_toggle_garage)
	hud.blink.connect(func(dir): car.signal_dir = 0 if car.signal_dir == dir else dir)

func _spawn_traffic() -> void:
	for i in range(10):
		var path: String = Catalog.CARS[i % Catalog.CARS.size()].traffic
		if not ResourceLoader.exists(path):
			continue
		var node:=Node3D.new()
		add_child(node)
		var mesh:Node3D=load(path).instantiate()
		node.add_child(mesh)
		var box:=world._bounds(mesh)
		if box.size.x>box.size.z:
			mesh.rotation.y+=PI/2
			box=world._bounds(mesh)
		var factor:=1.0
		mesh.scale*=factor
		mesh.position-=Vector3(box.get_center().x,box.position.y,box.get_center().z)*factor
		node.set_meta("lane", i)
		node.set_meta("t", float(i) * 105.0)
		traffic.append(node)

func _physics_process(dt: float) -> void:
	if car == null:
		return
	car.steer_in = -hud.steer
	car.throttle_in = 0.0 if garage_open or hud.menu_open or parked_gear else hud.gas
	car.brake_in = 1.0 if garage_open else hud.brake
	car.handbrake = hud.menu_open or parked_gear or hud.hand or garage_open or Input.is_key_pressed(KEY_SPACE)
	car.drive(dt)
	_traffic(dt)
	if hud.parking_mode and not hud.menu_open:
		_parking(dt)
	if car.global_position.y < -2.0 or absf(car.global_position.x)>1100 or absf(car.global_position.z)>850:
		_reset_car()

func _process(dt: float) -> void:
	if probe.position.distance_to(car.position)>39:
		probe.position=car.position+Vector3.UP*2
	time_of_day = fmod(time_of_day + dt * 0.005, 24.0)
	_apply_day()
	_camera(dt)
	if car and hud:
		var kmh := car.linear_velocity.length() * 3.6
		var spot: Vector3 = world.park_spots[park_index]
		var dist := car.global_position.distance_to(spot)
		hud.rpm=car.rpm
		hud.current_ratio=car.gear_index+1
		hud.signal_dir=car.signal_dir
		hud.map_pos=car.position
		hud.heading=car.rotation.y
		hud.destination=spot
		hud.set_readout(kmh, "%s  ·  Parken %d  ·  %d m" % [car.spec.name, park_index + 1, roundi(dist)] if hud.parking_mode else str(car.spec.name)+"   /   Freie Fahrt", "P" if parked_gear else ("R" if car.reverse else "D"))
	if Input.is_key_pressed(KEY_Z):
		pass

# Rear chase, higher chase and cockpit. An independent touch gesture looks
# around the car without consuming the steering or pedal fingers.
func _look_dragged(delta:Vector2)->void:
	look_yaw=wrapf(look_yaw-delta.x*0.0065,-PI,PI)
	look_pitch=clampf(look_pitch-delta.y*0.0043,-0.25,0.91)
	look_hold_time=1.5

func _reset_look()->void:
	look_yaw=0.0
	look_pitch=0.0
	look_held=false
	look_hold_time=0.0
	camera_reset=true
	if car:
		follow_angle=car.rotation.y
		camera_height=car.global_position.y

func _camera(dt: float) -> void:
	if car == null:
		return
	if hud.menu_open or garage_open:
		chase.current=true
		orbit+=dt*0.13
		var distance:=maxf(6.7,car.body_bounds.size.z*1.48)
		chase.fov=35
		var angle:=car.rotation.y+0.93+sin(orbit)*0.46
		chase.global_position=car.position+Vector3(sin(angle)*distance,distance*0.235,cos(angle)*distance)
		chase.look_at(car.position+Vector3.UP*car.body_bounds.size.y*0.52)
		chase.h_offset=-distance*(0.255 if garage_open else 0.213)
		camera_reset=true
		return
	chase.h_offset=0
	car.cockpit.current = view == 2
	chase.current = view != 2
	var speed:=car.linear_velocity.length()
	if not look_held:
		look_hold_time=maxf(0.0,look_hold_time-dt)
		# At a standstill the last viewpoint stays put for inspecting the car.
		# When driving, return smoothly to the rear after releasing the gesture.
		if speed>1.0 and look_hold_time<=0:
			look_yaw=lerp_angle(look_yaw,0.0,1.0-exp(-dt*3.6))
			look_pitch=lerpf(look_pitch,0.0,1.0-exp(-dt*3.6))
	if view == 2:
		car.cockpit.rotation=Vector3(clampf(-look_pitch,-0.63,0.43),PI+clampf(look_yaw,-2.5,2.5),0)
		return
	var car_length:float=car.body_bounds.size.z
	var car_height:float=car.body_bounds.size.y
	var close:=view==0
	var wanted_distance:=maxf(4.05,car_length*0.99) if close else maxf(6.2,car_length*1.42)
	wanted_distance+=minf(speed*0.018,0.65)
	var target_fov:= (52.0 if close else 57.0)+minf(speed*0.26,9.0)
	if camera_reset:
		follow_angle=car.rotation.y
		camera_height=car.global_position.y
		camera_distance=wanted_distance
		chase.fov=target_fov
	else:
		follow_angle=lerp_angle(follow_angle,car.rotation.y,1-exp(-dt*7.0))
		camera_height=lerpf(camera_height,car.global_position.y,1-exp(-dt*14.0))
		chase.fov=lerpf(chase.fov,target_fov,1-exp(-dt*5.0))
	var angle:=follow_angle+look_yaw
	var direction:=Vector3(sin(angle),0,cos(angle))
	var pitch:=clampf((0.20 if close else 0.48)+look_pitch,0.045,1.14)
	var pivot:=Vector3(car.global_position.x,camera_height+car_height*0.63,car.global_position.z)
	var offset:Vector3=(-direction*cos(pitch)+Vector3.UP*sin(pitch))
	# Pull in immediately at a wall and restore the usual distance gradually.
	# Only the world's physics colliders are queried, not the player chassis.
	var query:=PhysicsRayQueryParameters3D.create(pivot,pivot+offset*wanted_distance,1,[car.get_rid()])
	var hit:=get_world_3d().direct_space_state.intersect_ray(query)
	var available:=wanted_distance
	if not hit.is_empty():
		available=maxf(0.6,pivot.distance_to(hit.position)-0.25)
	if camera_reset or available<camera_distance:
		camera_distance=available
	else:
		camera_distance=lerpf(camera_distance,available,1-exp(-dt*5.0))
	chase.global_position=pivot+offset*camera_distance
	# A small look-ahead places the car low in frame, while orbiting still
	# keeps it in view from the side or front.
	chase.look_at(pivot+direction*(0.82 if close else 0.65),Vector3.UP)
	camera_reset=false

func _apply_day() -> void:
	var ang := (time_of_day / 24.0) * TAU - PI * 0.5
	sun.rotation_degrees = Vector3(-maxf(5.0, sin(ang)*67.0), 35.0, 0)
	var day := clampf(sin(ang) * 0.5 + 0.55, 0.05, 1.0)
	sun.light_energy = 0.15 + day * 1.33
	sun.light_color = Color("ffd2a1") if day < 0.45 else Color("ffe6cd")
	env.ambient_light_energy = 0.28 + day * 0.58
	world.lights(car.position,day<0.39)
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
		node.position = Vector3(x, HarborWorld.ROAD_TOP+0.006, -3.2 if lane%2==0 else 3.2)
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
	car.global_position = Vector3(-3.2,0.24,-72.0)
	car.reverse=false
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.rotation = Vector3.ZERO
	car.reset_wheel_visuals()
	_reset_look()

func _toggle_garage() -> void:
	garage_open = not garage_open
	garage_panel.visible = garage_open
	if garage_open:
		_refresh()
	else:
		_reset_look()
	hud.cancel_touches()
	hud.controls_enabled = not garage_open

func _setup_garage() -> void:
	garage_panel = Panel.new()
	garage_panel.visible = false
	garage_panel.custom_minimum_size = Vector2(520, 420)
	garage_panel.position = Vector2(28,48)
	garage_panel.size = Vector2(520,550)
	var frame:=StyleBoxFlat.new()
	frame.bg_color=Color("08131df5")
	frame.set_corner_radius_all(14)
	garage_panel.add_theme_stylebox_override("panel",frame)
	hud.root.add_child(garage_panel)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 16
	box.offset_top = 12
	box.offset_right = -16
	garage_panel.add_child(box)
	var title := Label.new()
	title.text = "WERKSTATT     /     Fahrzeug & Abstimmung"
	box.add_child(title)
	var list := ItemList.new()
	car_list=list
	list.custom_minimum_size = Vector2(480, 135)
	for spec in Catalog.CARS:
		list.add_item(spec.name)
	list.item_selected.connect(func(i):
		car_index = i
		_spawn_car()
		_refresh()
	)
	box.add_child(list)
	for pair in [["Motor", "engine"], ["Bremsen", "brakes"], ["Fahrwerk", "suspension"], ["Turbo", "turbo"], ["Felgen", "rim"]]:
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
		sliders[key]=slider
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
	credit.text = "Fahrzeugmodelle: SRT Performance (BMW), Tanvir.Ahmed (Nissan), Aditya Voxel (Audi), danok98 (Mazda). CC BY 4.0, bearbeitet.\nSound: CryHam / Stunt Rally 3, CC BY 4.0."
	credit.add_theme_font_size_override("font_size",12)
	credit.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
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

func _show_home()->void:
	home.show()
	hud.cancel_touches()
	_reset_look()
	hud.menu_open=true
	hud.controls_enabled=false
	garage_panel.hide()
	garage_open=false
	_refresh()

func _start(parking:bool)->void:
	home.hide()
	_reset_look()
	chase.fov=52
	hud.menu_open=false
	hud.controls_enabled=true
	hud.parking_mode=parking
	chase.h_offset=0
	chase.position=car.to_global(Vector3(0,1.85,-4.7))

func _select_car(delta_index:int)->void:
	car_index=posmod(car_index+delta_index,Catalog.CARS.size())
	_spawn_car()
	_refresh()

func _menu_button(parent:Control,title:String,action:Callable,primary:bool=false)->Button:
	var b:=Button.new()
	b.text=title
	b.custom_minimum_size=Vector2(0,56)
	b.add_theme_font_size_override("font_size",21)
	for state in ["normal","hover","pressed","focus"]:
		var style:=StyleBoxFlat.new()
		style.set_corner_radius_all(7)
		style.bg_color=Color("ffb74c") if primary else Color("20303ef2")
		if state=="pressed":
			style.bg_color=style.bg_color.lightened(0.18)
		b.add_theme_stylebox_override(state,style)
		b.add_theme_color_override("font_"+state+"_color",Color("10252a") if primary else Color.WHITE)
	b.add_theme_color_override("font_color",Color("10252a") if primary else Color.WHITE)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _refresh()->void:
	selected_label.text=str(car.spec.name)
	car_list.select(car_index)
	car_list.ensure_current_is_visible()
	stats.text="%02d / %02d      %s     •     %d kg"%[car_index+1,Catalog.CARS.size(),str(car.spec.sound).to_upper(),int(car.mass)]
	for key in sliders:
		sliders[key].set_value_no_signal(car.tune.get(key,0))

func _caption(parent:Control,caption:String,pt:int,tint:Color)->Label:
	var label:=Label.new()
	label.text=caption
	label.add_theme_font_size_override("font_size",pt)
	label.add_theme_color_override("font_color",tint)
	label.clip_text=true
	parent.add_child(label)
	return label

func _build_home()->void:
	home=Panel.new()
	hud.root.add_child(home)
	home.size=Vector2(428,hud.root.size.y)
	var panel:=StyleBoxFlat.new()
	panel.bg_color=Color("08131df5")
	panel.border_width_right=2
	panel.border_color=Color("ffffff25")
	home.add_theme_stylebox_override("panel",panel)
	var column:=VBoxContainer.new()
	home.add_child(column)
	column.position=Vector2(38,40)
	column.size=Vector2(352,540)
	column.add_theme_constant_override("separation",12)
	_caption(column,"H A F E N K U R V E     /     01",16,Color("ffbd61"))
	_caption(column,"Nordhafen",44,Color.WHITE)
	var rule:=HSeparator.new()
	column.add_child(rule)
	selected_label=_caption(column,"",26,Color.WHITE)
	stats=_caption(column,"",17,Color("a7bdcd"))
	var row:=HBoxContainer.new()
	column.add_child(row)
	for side in [-1,1]:
		var arrow:=_menu_button(row,"‹  Zurück" if side<0 else "Weiter  ›",_select_car.bind(side))
		arrow.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_menu_button(column,"Freie Fahrt starten   ›",_start.bind(false),true)
	_menu_button(column,"Parktraining",_start.bind(true))
	_menu_button(column,"Werkstatt",func():
		_start(false)
		_toggle_garage()
	)
	var options:=HBoxContainer.new()
	column.add_child(options)
	var sound:=_menu_button(options,"Ton an",func(): pass)
	sound.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sound.pressed.connect(func():
		var muted:=not AudioServer.is_bus_mute(0)
		AudioServer.set_bus_mute(0,muted)
		sound.text="Ton aus" if muted else "Ton an"
	)
	var light:=_menu_button(options,"Abend",func(): pass)
	light.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	light.pressed.connect(func():
		time_of_day=21.0 if light.text=="Abend" else (10.0 if light.text=="Nacht" else 16.3)
		light.text="Nacht" if time_of_day==21 else ("Morgen" if time_of_day==10 else "Abend")
		car.lights_on=time_of_day==21
	)

