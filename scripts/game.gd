extends Node3D

const StreetTraffic = preload("res://scripts/street_traffic.gd")
const RegionalTowns = preload("res://scripts/regional_towns.gd")
const StagedLoad = preload("res://scripts/staged_load.gd")
const DriveEvents = preload("res://scripts/drive_events.gd")
const EventGate = preload("res://scripts/event_gate.gd")
const TireTrails = preload("res://scripts/tire_trails.gd")
var tire_trails:MultiMeshInstance3D
var festival:=DriveEvents.new()
var event_gate:Node3D
var event_tick:=0.0
var photo_return_view:=0
var car_switching:=false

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
var cockpit_seat:=Vector3.ZERO
var camera_distance:=0.0
var camera_reset:=true
var tune := {}
var traffic: Array[Node3D] = []
var regional_traffic_clock:=0.0
# Offscreen agents use bounded accumulated time steps; visible traffic and
# its collision response stay at the original 60-Hz physics cadence.
var traffic_steps_near:=0
var traffic_steps_far:=0
var park_hold := 0.0
var park_index := 0
var garage_open := false
var parked_gear:=false
var home:Panel
var orbit:=0.0
var selected_label:Label
var garage_panel: WorkshopUI
var garage_stage:WorkshopStage
var garage_return_pose:=Transform3D.IDENTITY
var garage_angle:=0.86
var garage_pitch:=0.22
var garage_zoom:=6.3
var showroom_active:=false
var day_sky: Sky
var night_sky: Sky
var last_day := true
var safe_mode:=OS.has_feature("android") or "--safe-mode" in OS.get_cmdline_user_args()
var world_built:=false
var loading_world:=false
var sky_timer:=0.0
var sample_start_ms:=0
var sample_frames:=0
var camera_anchor:=Vector3.ZERO
var camera_speed_filtered:=0.0
var nav_timer:=0.0
var nav_last_target:=Vector2(INF,INF)
var imported:ImportedWorld
var pack_notice:=""
var relocating:=false
var stream_waiting:=false
var wait_at:=Vector2.ZERO
var last_safe_pose:=Transform3D.IDENTITY

func _ready() -> void:
	print("HAFEN_START safe=",safe_mode," renderer=",RenderingServer.get_current_rendering_method())
	_set_frame_budget(60)
	if safe_mode:
		get_viewport().msaa_3d=Viewport.MSAA_DISABLED
		get_viewport().scaling_3d_scale=1.0
	AudioBank.ensure()
	_load_save()
	festival.load_progress()
	_setup_world()
	_spawn_car()
	_setup_camera()
	_setup_hud()
	event_gate=EventGate.new()
	world.add_child(event_gate)
	tire_trails=TireTrails.new()
	world.add_child(tire_trails)
	if world_built:
		festival.configure(world)
	if not safe_mode:
		_spawn_traffic()
	_setup_garage()
	_build_home()
	_show_home()
	print("HAFEN_MENU_READY world=",world_built)
	if not pack_notice.is_empty():
		_notify_world_error.call_deferred(pack_notice)

# Retain a paced 60 Hz showroom; driving always requests up to 120 Hz.
# The operating system/thermal policy can still choose a lower display mode.
func _set_frame_budget(target:int)->void:
	Engine.max_fps=target
	sample_start_ms=Time.get_ticks_msec()
	sample_frames=0
	if DisplayServer.get_name()!="headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if safe_mode or target==120 else DisplayServer.VSYNC_ENABLED)
		print("HAFEN_FRAME_BUDGET target=",target," refresh=",DisplayServer.screen_get_refresh_rate()," vsync=",DisplayServer.window_get_vsync_mode()," viewport=",get_viewport().get_visible_rect().size," window=",DisplayServer.window_get_size())

func _setup_world() -> void:
	var holder := WorldEnvironment.new()
	env = Environment.new()
	holder.environment = env
	add_child(holder)
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.radiance_size=Sky.RADIANCE_SIZE_64 if safe_mode else Sky.RADIANCE_SIZE_128
	sky.process_mode=Sky.PROCESS_MODE_INCREMENTAL if safe_mode else Sky.PROCESS_MODE_AUTOMATIC
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color=Color("427eae")
	sky_mat.sky_horizon_color=Color("b8c8d7")
	sky_mat.ground_horizon_color=Color("aeb8b6")
	sky.sky_material = sky_mat
	day_sky=sky
	for path in ["res://assets/sky/coast.hdr","res://assets/sky/coast.exr"]:
		if not safe_mode and ResourceLoader.exists(path):
			var panorama := PanoramaSkyMaterial.new()
			panorama.panorama=load(path) as Texture2D
			day_sky=Sky.new()
			day_sky.sky_material=panorama
			break
	night_sky=Sky.new()
	night_sky.radiance_size=Sky.RADIANCE_SIZE_64 if safe_mode else Sky.RADIANCE_SIZE_128
	night_sky.process_mode=Sky.PROCESS_MODE_INCREMENTAL if safe_mode else Sky.PROCESS_MODE_AUTOMATIC
	var night:=ProceduralSkyMaterial.new()
	night.sky_top_color=Color("081a32")
	night.sky_horizon_color=Color("334253")
	night.ground_horizon_color=Color("23313d")
	night_sky.sky_material=night
	env.sky=day_sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution=0.48
	env.ambient_light_color=Color("cadbec")
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = not safe_mode
	env.glow_intensity = 0.23
	env.ssr_enabled = false
	env.fog_enabled = not safe_mode
	env.fog_density = 0.00063
	env.fog_sky_affect=0.18
	env.tonemap_exposure=0.93
	env.tonemap_white=4.2
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 82.0
	sun.directional_shadow_blend_splits=true
	sun.shadow_normal_bias=1.1
	sun.shadow_opacity=0.87
	sun.shadow_blur=1.28
	sun.light_angular_distance=0.42
	add_child(sun)
	if FileAccess.file_exists(ImportedWorld.PACK_PATH):
		var candidate:=ImportedWorld.new()
		if candidate.prepare_from_file():
			imported=candidate
			world=imported
		else:
			pack_notice="Neues Kartenpaket nicht verwendbar: "+candidate.load_error
			candidate.free()
	if world==null:
		world=HarborWorld.new()
	add_child(world)
	# Static terrain and frame-animated scenery do not need physics interpolation.
	world.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.safe_mode=safe_mode
	# Imported collision is staged asynchronously from the showroom.
	if not safe_mode and imported==null:
		world.build()
		world_built=true
	if safe_mode:
		sun.directional_shadow_max_distance=58
		sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_blend_splits=false
		sun.light_angular_distance=0.0
		sun.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		return
	probe=ReflectionProbe.new()
	probe.size=Vector3(105,34,105)
	probe.max_distance=98.0
	probe.cull_mask=1
	probe.intensity=0.76
	probe.ambient_mode=ReflectionProbe.AMBIENT_DISABLED
	probe.position=Vector3(-3.2,2,-72)
	probe.update_mode=ReflectionProbe.UPDATE_ONCE
	add_child(probe)

func _spawn_car(prepared:PackedScene=null) -> void:
	if car:
		car.collision_layer=0
		car.collision_mask=0
		car.freeze=true
		car.hide()
		# Let the engine retire rendering resources at the end of the frame.
		car.queue_free()

	var spec: Dictionary = Catalog.CARS[car_index]
	car = DriveVehicle.new()
	add_child(car)
	var saved: Dictionary = tune.get(spec.id, {})
	car.setup(spec, saved, prepared)
	cockpit_seat=car.cockpit.position
	car.cockpit.top_level=true
	car.cockpit.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	if safe_mode:
		car.cockpit.far=1050.0
	for part in car.find_children("*","VisualInstance3D",true,false):
		part.layers=2
	car.global_position = Vector3(-3.2,0.24,-72.0)
	car.rotation = Vector3.ZERO
	car.reset_physics_interpolation()
	if showroom_active:
		car.enter_showcase(WorkshopStage.ORIGIN)
	_reset_look()

func _setup_camera() -> void:
	chase = Camera3D.new()
	chase.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	chase.fov = 54
	chase.near=0.08
	chase.far = 1050.0 if safe_mode else 1450.0
	chase.current = true
	add_child(chase)
	chase.global_position = car.to_global(Vector3(0,1.85,-4.7))
	chase.look_at(car.global_position+Vector3(0,0.85,0.9))

func _setup_hud() -> void:
	hud = DriveHud.new()
	add_child(hud)
	hud.activity=festival
	hud.activity_selected.connect(_select_event)
	hud.activity_cancelled.connect(_cancel_event)
	hud.photo_toggled.connect(_toggle_photo)
	hud.menu_requested.connect(_show_home)
	hud.map_routes=world.map_lines
	if world_built:
		hud.nav.build(world.map_lines)
		hud.configure_region_map(world.map_lines,RegionalTowns.BOUNDS)
	hud.places=world.landmarks
	hud.travel_requested.connect(_travel)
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

func _spawn_traffic(stream:=false) -> void:
	# Legacy NPC routes do not belong on imported roads. Lane-level AI
	# will be enabled after verified OpenDRIVE lane metadata is supplied.
	if imported!=null:
		return
	for i in range(8 if safe_mode else 18):
		# All five existing licensed street LOD models, no extra moving vehicles.
		var path:String=Catalog.CARS[i%Catalog.CARS.size()].traffic
		if not ResourceLoader.exists(path):
			continue
		var node:=Node3D.new()
		add_child(node)
		var packed:=world.city_scene(path)
		if packed==null:
			node.queue_free()
			continue
		var mesh:Node3D=packed.instantiate()
		node.add_child(mesh)
		# Moving traffic does not contribute to baked global illumination.
		for child in mesh.find_children("*","MeshInstance3D",true,false):
			var visual:=child as MeshInstance3D
			visual.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
			if safe_mode:
				visual.lod_bias=0.65
				visual.visibility_range_end=155.0
		var box:=world._bounds(mesh)
		if box.size.x>box.size.z:
			mesh.rotation.y+=PI/2
			box=world._bounds(mesh)
		var factor:=1.0
		mesh.scale*=factor
		mesh.position-=Vector3(box.get_center().x,box.position.y,box.get_center().z)*factor
		node.set_meta("lane",i)
		var cruise:=9.6+float((i*7)%5)*0.82
		node.set_meta("cruise_speed",cruise)
		node.set_meta("signal_speed",cruise)
		node.set_meta("visual",StreetTraffic.configure_visual(mesh,i+2))
		var urban_count:=5 if safe_mode else 10
		if i>=urban_count and world.atlas and not world.atlas.route_lines.is_empty():
			node.set_meta("atlas_route",(i-urban_count)%world.atlas.route_lines.size())
			node.set_meta("home_atlas_route",int(node.get_meta("atlas_route")))
			node.set_meta("t",float(i)*105.0)
		else:
			var route:=StreetTraffic.route_for(i)
			var start:=float(route.length)*(0.12+float(i%5)*0.13)
			# Keep the initial driving spawn clear.
			var spawn:=Vector2(-3.2,-72.0)
			var sample:Vector2=StreetTraffic.sample(route,start).point
			if sample.distance_to(spawn)<22.0:
				start+=42.0
			node.set_meta("city_route",route)
			node.set_meta("t",start)
		_position_traffic(node,float(node.get_meta("t")))
		node.reset_physics_interpolation()
		# Low-cost moving vehicle collider attached to the street LOD.
		var collider:=AnimatableBody3D.new()
		collider.sync_to_physics=false
		var shape:=CollisionShape3D.new()
		var bounds:=BoxShape3D.new()
		bounds.size=box.size*Vector3(0.88,0.83,0.92)
		shape.shape=bounds
		shape.position=Vector3(0,box.size.y*0.49,0)
		collider.add_child(shape)
		node.add_child(collider)
		traffic.append(node)
		if stream:
			node.hide()
			await get_tree().process_frame

func _physics_process(dt: float) -> void:
	if car == null or showroom_active or relocating:
		return
	if imported!=null and not _imported_drive_ready():
		return
	car.steer_in = -hud.steer
	car.throttle_in = 0.0 if garage_open or hud.menu_open or hud.map_open or hud.events_open or hud.photo_open or parked_gear else hud.gas
	car.brake_in = 1.0 if garage_open or hud.map_open or hud.events_open or hud.photo_open else hud.brake
	car.handbrake = hud.menu_open or hud.map_open or hud.events_open or hud.photo_open or parked_gear or hud.hand or garage_open or Input.is_key_pressed(KEY_SPACE)
	car.drive(dt)
	if not (hud.menu_open or hud.events_open or hud.map_open or hud.photo_open):
		tire_trails.sample(car,dt)
	else:
		tire_trails.break_trail()
	_traffic(dt)
	if festival.state!="idle" and not (hud.menu_open or hud.map_open or hud.events_open or hud.photo_open or garage_open):
		var before:Variant=festival.target_point()
		var contacts:=0
		for wheel in car.wheel_nodes:
			if wheel.is_in_contact():
				contacts+=1
		var forward:=Vector2(car.global_basis.z.x,car.global_basis.z.z)
		var velocity:=Vector2(car.linear_velocity.x,car.linear_velocity.z)
		festival.step(dt,Vector2(car.position.x,car.position.z),velocity,forward,contacts>=3,car.reverse)
		var next:Variant=festival.target_point()
		if before!=next:
			_set_event_waypoint(next)
	if hud.parking_mode and not hud.menu_open:
		_parking(dt)
	if imported!=null:
		# Save a recovery pose only on actual, upright wheel contact.
		var contacts:=0
		for wheel in car.wheel_nodes:
			if wheel.is_in_contact():
				contacts+=1
		if contacts>=3 and car.global_basis.y.y>0.85:
			last_safe_pose=Transform3D(Basis(Vector3.UP,car.rotation.y),car.global_position+Vector3.UP*0.25)
		if imported.outside(car.global_position) or car.global_position.y<last_safe_pose.origin.y-24.0:
			_reset_car()
	elif car.global_position.y < -2.0 or not RegionalTowns.BOUNDS.grow(-25.0).has_point(Vector2(car.global_position.x,car.global_position.z)):
		_reset_car()

func _process(dt: float) -> void:
	if loading_world or car_switching:
		sample_start_ms=Time.get_ticks_msec()
		sample_frames=0
	elif OS.has_feature("android"):
		sample_frames+=1
		var now:=Time.get_ticks_msec()
		var elapsed:=now-sample_start_ms
		if elapsed>=5000:
			print("HAFEN_RENDER scene=", "garage" if showroom_active else "drive",
				" fps=",roundi(1000.0*sample_frames/elapsed)," target=",Engine.max_fps,
				" hz=",DisplayServer.screen_get_refresh_rate(),
				" draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				" primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			sample_frames=0
			sample_start_ms=now
	# The map and festival list cover the entire screen. Do not spend GPU
	# time rendering the invisible 3D world behind these opaque overlays.
	var hide_scene:bool=not showroom_active and not relocating and not hud.menu_open and not hud.workshop_open and not hud.photo_open and (hud.map_open or hud.events_open)
	if get_viewport().disable_3d!=hide_scene:
		get_viewport().disable_3d=hide_scene
		hud.root.queue_redraw()
	if showroom_active:
		_camera(dt)
		return
	if relocating:
		_camera(dt)
		hud.set_readout(0.0,"Kartenkacheln werden geladen …","P")
		return
	var wanted_fps:=60 if hud.events_open or hud.map_open or hud.photo_open else 120
	if Engine.max_fps!=wanted_fps:
		_set_frame_budget(wanted_fps)
	if safe_mode or imported!=null:
		world.stream_tick(car.position,dt)
	if is_instance_valid(probe) and probe.position.distance_to(car.position)>39:
		probe.position=car.position+Vector3.UP*2
	time_of_day = fmod(time_of_day + dt * 0.005, 24.0)
	sky_timer+=dt
	if sky_timer>=0.75 or not safe_mode:
		sky_timer=0
		_apply_day()
	_camera(dt)
	nav_timer+=dt
	if car and hud:
		var kmh := car.linear_velocity.length() * 3.6
		var spot:Vector3=world.park_spots[park_index] if not world.park_spots.is_empty() else car.global_position
		var dist := car.global_position.distance_to(spot)
		hud.rpm=car.rpm
		hud.rpm_limit=car.engine_limit
		if festival.state!="idle":
			event_tick+=dt
			if event_tick>=0.1:
				event_tick=0.0
				if hud.photo_open:
					event_gate.hide()
				else:
					event_gate.update_marker(festival,world,car.position)
		hud.current_ratio=car.gear_index+1
		hud.signal_dir=car.signal_dir
		hud.headlights_on=car.lights_on
		hud.map_pos=car.position
		hud.nav.elevation=car.position.y
		hud.heading=car.rotation.y
		hud.destination=spot
		var description: String="%s  ·  Parken %d  ·  %d m" % [car.spec.name, park_index + 1, roundi(dist)] if hud.parking_mode else str(car.spec.name)+"   /   Freie Fahrt"
		if not hud.parking_mode and hud.waypoint==null and imported==null:
			var region_index:=RegionalTowns.closest_region(Vector2(car.position.x,car.position.z),145.0)
			if region_index>=0:
				description=str(car.spec.name)+"  ·  "+str(RegionalTowns.TOWNS[region_index].name)
		if not hud.parking_mode and hud.waypoint is Vector2:
			var distance:=Vector2(car.position.x,car.position.z).distance_to(hud.waypoint as Vector2)
			if nav_timer>=0.15 or nav_last_target!=hud.waypoint:
				nav_timer=0.0
				nav_last_target=hud.waypoint
				hud.nav.update(Vector2(car.position.x,car.position.z),hud.waypoint,hud.heading)
			description="%s  ·  %d m"%[hud.nav.instruction,roundi(hud.nav.remaining)]
			if distance<12 and festival.target_point()==null:
				hud.waypoint=null
		else:
			nav_last_target=Vector2(INF,INF)
		hud.set_readout(kmh,description,"P" if parked_gear else ("R" if car.reverse else "D"))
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
		follow_angle=atan2(car.global_basis.z.x,car.global_basis.z.z)
		camera_height=car.global_position.y

func _camera(dt: float) -> void:
	if car == null:
		return
	if showroom_active:
		chase.current=true
		chase.fov=39.0 if garage_open else 37.0
		chase.far=45.0
		var radius:float=(garage_zoom if garage_open else 6.9)*clampf(car.body_bounds.size.z/4.7,0.90,1.10)
		chase.h_offset=0.36 if garage_open else -radius*0.19
		var at:=car.global_position+Vector3.UP*car.body_bounds.size.y*0.49
		orbit+=dt*0.12
		var a:=garage_angle if garage_open else 0.86+sin(orbit)*0.27
		var pitch:=garage_pitch if garage_open else 0.22
		var direction:=Vector3(sin(a)*cos(pitch),sin(pitch),cos(a)*cos(pitch))
		chase.global_position=at+direction*radius
		chase.look_at(at,Vector3.UP)
		return
	chase.far=1050.0 if safe_mode else 1450.0
	if hud.menu_open:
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
	var pose:=car.get_global_transform_interpolated()
	var speed:=car.linear_velocity.length()
	camera_speed_filtered=speed if camera_reset else lerpf(camera_speed_filtered,speed,1.0-exp(-dt*3.0))
	if not look_held:
		look_hold_time=maxf(0.0,look_hold_time-dt)
		# At a standstill the last viewpoint stays put for inspecting the car.
		# When driving, return smoothly to the rear after releasing the gesture.
		if speed>1.0 and look_hold_time<=0:
			look_yaw=lerp_angle(look_yaw,0.0,1.0-exp(-dt*3.6))
			look_pitch=lerpf(look_pitch,0.0,1.0-exp(-dt*3.6))
	if view == 2:
		var local_view:=Basis.from_euler(Vector3(clampf(-look_pitch,-0.63,0.43),PI+clampf(look_yaw,-2.5,2.5),0))
		car.cockpit.global_transform=pose*Transform3D(local_view,cockpit_seat)
		return
	var car_length:float=car.body_bounds.size.z
	var car_height:float=car.body_bounds.size.y
	var close:=view==0
	var wanted_distance:=maxf(4.30,car_length*1.04) if close else maxf(6.2,car_length*1.42)
	wanted_distance+=minf(camera_speed_filtered*0.012,0.45)
	if hud.photo_open:
		wanted_distance*=hud.photo_zoom
	var target_fov:= (52.0 if close else 57.0)+minf(camera_speed_filtered*0.16,6.0)
	var yaw:=atan2(pose.basis.z.x,pose.basis.z.z)
	if camera_reset or camera_anchor.distance_to(pose.origin)>12.0:
		follow_angle=yaw
		camera_height=pose.origin.y
		camera_anchor=pose.origin
		camera_distance=wanted_distance
		chase.fov=target_fov
	else:
		# Follow the exact render pose horizontally: the car stays centered
		# during tight corners and high-speed changes in direction.
		camera_anchor=pose.origin
		var turning:=absf(car.angular_velocity.dot(Vector3.UP))
		follow_angle=lerp_angle(follow_angle,yaw,1-exp(-dt*(9.0+minf(turning*2.0,9.0))))
		var delta_yaw:=wrapf(yaw-follow_angle,-PI,PI)
		follow_angle=yaw-clampf(delta_yaw,-0.26,0.26)
		camera_height=lerpf(camera_height,pose.origin.y,1-exp(-dt*12.0))
		camera_height=clampf(camera_height,pose.origin.y-0.18,pose.origin.y+0.18)
		chase.fov=lerpf(chase.fov,target_fov,1-exp(-dt*5.0))
	var angle:=follow_angle+look_yaw
	var direction:=Vector3(sin(angle),0,cos(angle))
	var pitch:=clampf((0.28 if close else 0.48)+look_pitch,0.12,1.05)
	var pivot:=Vector3(camera_anchor.x,camera_height+car_height*0.74,camera_anchor.z)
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
	chase.look_at(pose.origin+Vector3.UP*(car_height*0.72+0.14)+direction*(0.55 if close else 0.65),Vector3.UP)
	camera_reset=false

func _apply_day() -> void:
	var ang := (time_of_day / 24.0) * TAU - PI * 0.5
	var solar_elevation:=sin(ang)
	var day:=smoothstep(-0.15,0.28,solar_elevation)
	var solar_pitch:=-solar_elevation*67.0
	# Avoid tiny direction changes that destabilize the shadow projection.
	var stable_pitch:=snappedf(solar_pitch,0.1)
	if absf(sun.rotation_degrees.x-stable_pitch)>0.05 or absf(sun.rotation_degrees.y-35.0)>0.05:
		sun.rotation_degrees=Vector3(stable_pitch,35.0,0)
	# Twilight gradually loses direct sunlight. Night no longer has a bright
	# sun casting daytime shadows; atmospheric/sky lighting remains.
	sun.light_energy=day*(0.50+maxf(0.0,solar_elevation)*1.12)
	var cast_sun_shadows:=solar_elevation>0.025
	if sun.shadow_enabled!=cast_sun_shadows:
		sun.shadow_enabled=cast_sun_shadows
	sun.light_color=Color("ffb07a").lerp(Color("fff3e5"),smoothstep(0.02,0.72,solar_elevation))
	env.fog_sun_scatter=0.24*day
	env.ambient_light_color=Color("8da5d2").lerp(Color("cadbec"),day)
	env.ambient_light_energy=0.26+day*0.58
	world.lights(car.position,day<0.39)
	var is_day:=day>0.30
	if is_day!=last_day:
		env.sky=day_sky if is_day else night_sky
		last_day=is_day
	env.fog_light_color = Color("1a2230").lerp(Color("c5d5e4"), day)
	if car and day < 0.38:
		car.lights_on = true

# Reuse two outlying cars as local traffic when approaching a new town.
# No added moving meshes, no new audio voices, no per-frame route allocation.
func _regional_traffic_tick(dt:float)->void:
	if imported!=null or traffic.size()<3 or not is_instance_valid(car):
		return
	regional_traffic_clock+=dt
	if regional_traffic_clock<0.7:
		return
	regional_traffic_clock=0.0
	var p:=Vector2(car.position.x,car.position.z)
	var region:=RegionalTowns.closest_region(p,330.0)
	for slot in range(traffic.size()-2,traffic.size()):
		var node:=traffic[slot]
		if not node.has_meta("home_atlas_route") or int(node.get_meta("regional_index",-1))==region:
			continue
		if node.position.distance_squared_to(car.position)<190.0*190.0:
			continue
		if region>=0:
			var route:=RegionalTowns.traffic_loop(region,slot%2==0)
			var farthest:=-1.0
			var start:=0.0
			for i in range(16):
				var t:=float(route.length)*(float(i)+float(slot%2)*0.35)/16.0
				var sample:Vector2=StreetTraffic.sample(route,t).point
				var distance:=p.distance_squared_to(sample)
				if distance>farthest:
					farthest=distance
					start=t
			# Mobile car models are culled at 155 m. Do not pop a reused
			# agent into sight while approaching a town on the road.
			if farthest<160.0*160.0:
				continue
			node.set_meta("city_route",route)
			node.set_meta("regional_index",region)
			node.set_meta("regional_height",float(RegionalTowns.TOWNS[region].height))
			node.remove_meta("atlas_route")
			node.set_meta("t",start)
		else:
			var previous:=int(node.get_meta("home_atlas_route"))
			node.remove_meta("city_route")
			node.remove_meta("regional_height")
			node.remove_meta("regional_index")
			node.set_meta("atlas_route",previous)
			node.set_meta("t",float(slot)*105.0)
		node.set_meta("far_dt",0.0)
		_position_traffic(node,float(node.get_meta("t")))
		node.reset_physics_interpolation()

func _traffic(dt: float) -> void:
	_regional_traffic_tick(dt)
	world.tick_signals(dt)
	for node in traffic:
		var step_dt:=dt
		if safe_mode and is_instance_valid(car):
			var distance_sq:=node.position.distance_squared_to(car.position)
			var accumulated:=float(node.get_meta("far_dt",0.0))+dt
			# Keep 90 m of safety margin outside the 155 m traffic LOD.
			if distance_sq>245.0*245.0 and accumulated<0.124:
				node.set_meta("far_dt",accumulated)
				continue
			step_dt=accumulated
			node.set_meta("far_dt",0.0)
			if distance_sq>245.0*245.0:
				traffic_steps_far+=1
			else:
				traffic_steps_near+=1
		var previous:=float(node.get_meta("t"))
		var direction_now:=Vector3(sin(node.rotation.y),0,cos(node.rotation.y))
		var cruise:=float(node.get_meta("cruise_speed",11.0))
		var current_speed:=float(node.get_meta("signal_speed",cruise))
		var target_speed:=world.traffic_speed_limit(node.position,direction_now,cruise)
		if node.has_meta("city_route"):
			target_speed=minf(target_speed,StreetTraffic.corner_speed(node.get_meta("city_route"),previous,cruise))
		var emergency:=false
		# Follow vehicles in the same lane, including queues at signals.
		for other in traffic:
			if other==node:
				continue
			var separation:Vector3=other.position-node.position
			var ahead:=separation.dot(direction_now)
			if ahead<=0.0 or ahead>35.0 or absf(separation.y)>2.0:
				continue
			var lateral:Vector3=separation-direction_now*ahead
			if lateral.length()>1.9:
				continue
			var other_direction:=Vector3(sin(other.rotation.y),0,cos(other.rotation.y))
			if direction_now.dot(other_direction)<0.8:
				continue
			var lead_speed:=float(other.get_meta("signal_speed",0.0))
			var following_speed:=clampf(lead_speed+(ahead-6.0-current_speed*0.55)*0.65,0.0,cruise)
			var safe_speed:=sqrt(lead_speed*lead_speed+2.0*4.8*maxf(0.0,ahead-6.0))
			target_speed=minf(target_speed,minf(following_speed,safe_speed))
			if ahead<7.5:
				emergency=true
		# The real player participates in traffic. Stop for a parked or slow
		# car ahead, including one crossing the lane.
		if is_instance_valid(car) and not showroom_active:
			var to_player:=car.position-node.position
			var gap:=to_player.dot(direction_now)
			var side_gap:=to_player-direction_now*gap
			if gap>0.0 and gap<35.0 and absf(to_player.y)<2.0 and Vector2(side_gap.x,side_gap.z).length()<2.3:
				var player_speed:=maxf(0.0,car.linear_velocity.dot(direction_now))
				var safe_gap:=maxf(5.7,car.body_bounds.size.z*0.5+3.0)
				var safe_speed:=sqrt(player_speed*player_speed+2.0*4.8*maxf(0.0,gap-safe_gap))
				target_speed=minf(target_speed,minf(safe_speed,clampf(player_speed+(gap-safe_gap-current_speed*0.48)*0.7,0.0,cruise)))
				if gap<safe_gap+1.5:
					emergency=true
		var braking:=target_speed<current_speed-0.18 or (target_speed<0.25 and current_speed<1.0)
		var rate:=7.4 if emergency else (4.8 if target_speed<current_speed else 2.2)
		current_speed=move_toward(current_speed,target_speed,step_dt*rate)
		node.set_meta("signal_speed",current_speed)
		var t:=previous+step_dt*current_speed
		node.set_meta("t",t)
		var old_yaw:=node.rotation.y
		_position_traffic(node,t)
		var turn:=clampf(wrapf(node.rotation.y-old_yaw,-PI,PI)*6.0,-0.36,0.36)
		if node.has_meta("city_route"):
			var direction:Vector2=StreetTraffic.sample(node.get_meta("city_route"),t+4.0).direction
			turn=clampf(wrapf(atan2(direction.x,direction.y)-node.rotation.y,-PI,PI),-0.36,0.36)
		var nearby:=is_instance_valid(car) and node.position.distance_squared_to(car.position)<130.0*130.0
		StreetTraffic.update_visual(node.get_meta("visual"),step_dt,current_speed,turn,braking,world.night_active,nearby)

func _position_traffic(node:Node3D,distance:float)->void:
	if node.has_meta("city_route"):
		var route:Dictionary=node.get_meta("city_route")
		var sample:=StreetTraffic.sample(route,distance)
		var point:Vector2=sample.point
		var direction:Vector2=sample.direction
		node.position=Vector3(point.x,float(node.get_meta("regional_height",0.0))+HarborWorld.ROAD_TOP+0.006,point.y)
		node.rotation=Vector3(0,atan2(direction.x,direction.y),0)
		return
	if node.has_meta("atlas_route"):
		var line:PackedVector2Array=world.atlas.route_lines[int(node.get_meta("atlas_route"))]
		if line.size()<2:
			return
		var length:=float(line.size()-1)
		var progress:=fposmod(distance/3.0,length*2.0)
		var forward:=1.0 if progress<length else -1.0
		var index:=clampf(progress if forward>0 else length*2.0-progress,0,length-0.001)
		var a:=clampi(floori(index),0,line.size()-2)
		var direction:Vector2=(line[a+1]-line[a]).normalized()*forward
		var point:=line[a].lerp(line[a+1],index-a)+Vector2(-direction.y,direction.x)*2.7
		node.transform=StreetTraffic.surface_pose(point,direction,world.terrain_surface)

func _parking(dt: float) -> void:
	if world.park_spots.is_empty():
		hud.parking_mode=false
		return
	var spot: Vector3 = world.park_spots[park_index]
	var flat := Vector2(car.global_position.x - spot.x, car.global_position.z - spot.z).length()
	if flat < 2.2 and car.linear_velocity.length() < 0.6:
		park_hold += dt
		if park_hold > 1.2:
			park_index = (park_index + 1) % world.park_spots.size()
			park_hold = 0.0
	else:
		park_hold = 0.0

func _toggle_photo(active:bool)->void:
	if active:
		event_gate.hide()
		photo_return_view=view
		view=1
		_set_frame_budget(60)
		look_yaw=0.9
		look_pitch=0.12
		camera_reset=true
	else:
		view=photo_return_view
		_set_frame_budget(120)
		_reset_look()

func _set_event_waypoint(point:Variant)->void:
	hud.waypoint=point
	nav_last_target=Vector2(INF,INF)
	if point==null:
		hud.nav.goal=null
		hud.nav.route.clear()

func _cancel_event()->void:
	if festival.state!="idle":
		festival.cancel()
		_set_event_waypoint(null)
		event_gate.hide()

func _select_event(index:int)->void:
	if not world_built or imported!=null or not festival.select(index):
		return
	hud.parking_mode=false
	hud.map_open=false
	hud.events_open=false
	hud.cancel_touches()
	_set_event_waypoint(festival.target_point())
	event_gate.update_marker(festival,world,car.position)

func _open_events_from_home()->void:
	await _start(false)
	if world_built and not showroom_active and imported==null:
		hud.events_open=true
		hud.cancel_touches()

func _travel(index:int)->void:
	if index<0 or index>=world.landmarks.size() or showroom_active or relocating:
		return
	if imported!=null:
		_begin_relocation()
		var result:Dictionary=await imported.prepare_destination(index,[car.get_rid()])
		await _finish_relocation(result)
		return
	_cancel_event()
	tire_trails.clear_trails()
	var place:Dictionary=world.landmarks[index]
	var p:Vector2=place.point
	car.linear_velocity=Vector3.ZERO
	car.angular_velocity=Vector3.ZERO
	car.rotation=Vector3(0,float(place.yaw),0)
	car.global_position=Vector3(p.x,world.terrain_surface(p.x,p.y)+0.40,p.y)
	car.reverse=false
	parked_gear=false
	hud.parking_mode=false
	hud.waypoint=null
	hud.cancel_touches()
	car.reset_wheel_visuals()
	_reset_look()

func _reset_car() -> void:
	_cancel_event()
	tire_trails.clear_trails()
	if imported!=null:
		if relocating:
			return
		_begin_relocation()
		var result:Dictionary=await imported.prepare_location(last_safe_pose,[car.get_rid()])
		if not result.get("ok",false):
			result=await imported.prepare_destination(0,[car.get_rid()])
		await _finish_relocation(result)
		return
	car.global_position = Vector3(-3.2,0.24,-72.0)
	car.reverse=false
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.rotation = Vector3.ZERO
	car.reset_wheel_visuals()
	_reset_look()

func _notify_world_error(message:String)->void:
	var dialog:=AcceptDialog.new()
	dialog.title="Kartenpaket"
	dialog.dialog_text=message
	add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()

func _begin_relocation()->void:
	tire_trails.clear_trails()
	relocating=true
	stream_waiting=false
	car.freeze=true
	car.linear_velocity=Vector3.ZERO
	car.angular_velocity=Vector3.ZERO
	hud.cancel_touches()

func _finish_relocation(result:Dictionary)->void:
	if not result.get("ok",false):
		# A failed target load may have evicted the old road. Restore a
		# verified recovery point before ever releasing the vehicle.
		var reason:String=str(result.get("error","Ziel nicht verfügbar"))
		result=await imported.prepare_location(last_safe_pose,[car.get_rid()])
		if not result.get("ok",false):
			result=await imported.prepare_destination(0,[car.get_rid()])
		_notify_world_error(reason)
	if not result.get("ok",false):
		relocating=false
		stream_waiting=true
		wait_at=Vector2(INF,INF)
		# Never allow a fall into unloaded geometry. Reset stays available.
		return
	car.global_transform=result.pose
	last_safe_pose=result.pose
	car.linear_velocity=Vector3.ZERO
	car.angular_velocity=Vector3.ZERO
	car.reverse=false
	parked_gear=false
	hud.parking_mode=false
	hud.waypoint=null
	hud.nav.goal=null
	hud.cancel_touches()
	car.reset_wheel_visuals()
	car.freeze=false
	relocating=false
	stream_waiting=false
	_reset_look()

func _imported_drive_ready()->bool:
	var p:=car.global_position
	var at:=Vector2(p.x,p.z)
	if not imported.streamer.contains(at):
		_reset_car()
		return false
	if stream_waiting:
		if wait_at.is_finite() and imported.streamer.failed_at(wait_at):
			_reset_car()
			return false
		if not wait_at.is_finite() or not imported.streamer.ready_at(wait_at):
			return false
		stream_waiting=false
		car.freeze=false
	# Look ahead far enough for the current velocity. The streamer loads
	# much farther than this guard; it only triggers on late/missing IO.
	var future:=p+car.linear_velocity*0.45
	var ahead:=Vector2(future.x,future.z)
	if not imported.streamer.ready_at(at) or (imported.streamer.contains(ahead) and not imported.streamer.ready_at(ahead)):
		wait_at=at if not imported.streamer.ready_at(at) else ahead
		stream_waiting=true
		car.linear_velocity=Vector3.ZERO
		car.angular_velocity=Vector3.ZERO
		car.freeze=true
		return false
	return true

func _toggle_garage() -> void:
	if relocating:
		return
	if garage_open:
		_close_garage(false)
	else:
		_open_garage()

func _enter_showroom()->void:
	if showroom_active:
		return
	garage_return_pose=car.global_transform
	if imported!=null and stream_waiting:
		garage_return_pose=last_safe_pose
	stream_waiting=false
	showroom_active=true
	tire_trails.break_trail()
	if safe_mode:
		_set_frame_budget(60)
	world.hide()
	if safe_mode:
		env.fog_enabled=false
	for npc in traffic:
		npc.hide()
	sun.hide()
	if is_instance_valid(probe):
		probe.hide()
	env.ambient_light_color=Color("d9e3ed")
	env.ambient_light_energy=0.64
	garage_stage.show()
	car.enter_showcase(WorkshopStage.ORIGIN)

func _leave_showroom()->void:
	if not showroom_active:
		return
	showroom_active=false
	_set_frame_budget(120)
	garage_stage.hide()
	env.fog_enabled=true
	world.show()
	for npc in traffic:
		npc.show()
	sun.show()
	if is_instance_valid(probe):
		probe.show()
	car.leave_showcase(garage_return_pose)
	env.ambient_light_color=Color("cadbec")
	chase.far=1050.0 if safe_mode else 1450.0
	chase.h_offset=0
	_reset_look()

func _open_garage()->void:
	if loading_world or garage_open or relocating or car_switching:
		return
	_cancel_event()
	_enter_showroom()
	garage_open=true
	home.hide()
	hud.cancel_touches()
	hud.workshop_open=true
	hud.menu_open=false
	hud.controls_enabled=false
	garage_angle=0.86
	garage_pitch=0.22
	garage_zoom=6.6
	garage_panel.show()
	_refresh()
	_camera(0.0)

func _close_garage(to_home:bool)->void:
	if car_switching:
		return
	if not to_home and not world_built:
		_start(false)
		return
	if not garage_open:
		return
	garage_open=false
	garage_panel.hide()
	if not to_home:
		_leave_showroom()
	hud.workshop_open=false
	hud.cancel_touches()
	hud.menu_open=to_home
	hud.controls_enabled=not to_home
	if to_home:
		home.show()
	_reset_look()
	_refresh()
	_camera(0.0)

func _setup_garage() -> void:
	garage_stage=WorkshopStage.new()
	add_child(garage_stage)
	garage_stage.safe_mode=safe_mode
	garage_stage.build()
	garage_panel=WorkshopUI.new()
	garage_panel.surface_available=world_built and not world.street_choices().is_empty()
	hud.root.add_child(garage_panel)
	garage_panel.hide()
	garage_panel.close_requested.connect(func():_close_garage(false))
	garage_panel.menu_requested.connect(func():_close_garage(true))
	garage_panel.car_step.connect(_select_car)
	garage_panel.tune_changed.connect(_change_tune)
	garage_panel.setup_requested.connect(_change_setup)
	garage_panel.paint_changed.connect(func(hex:String,painted:bool):
		car.tune.paint=hex
		car.tune.painted=painted
		_commit_tune()
	)
	garage_panel.camera_set.connect(func(angle:float):garage_angle=angle)
	garage_panel.zoom_changed.connect(func(step:float):garage_zoom=clampf(garage_zoom+step,4.7,8.2))
	garage_panel.orbit_dragged.connect(func(delta:Vector2):
		garage_angle=wrapf(garage_angle-delta.x*0.0065,-PI,PI)
		garage_pitch=clampf(garage_pitch-delta.y*0.0040,0.04,0.63)
	)
	garage_panel.dyno_requested.connect(func():car.run_dyno())
	garage_panel.lights_requested.connect(func():
		car.lights_on=not car.lights_on
		car._update_lights()
	)
	garage_panel.reset_requested.connect(func():
		car.tune=TuningData.DEFAULTS.duplicate(true)
		_commit_tune()
	)
	garage_panel.profile_requested.connect(_profile_action)
	garage_panel.surface_requested.connect(world.change_surface)

func _change_tune(key:String,value:Variant)->void:
	if not TuningData.LIMITS.has(key):
		return
	car.tune[key]=value
	_commit_tune()
	if key in ["rear","exhaust_tip","spoiler"]:
		garage_angle=PI+0.74
	elif key in ["kit","front","canards","tow_hook","plate","headlights"]:
		garage_angle=0.86
	elif key in ["wheel_style","rim","rim_diameter","tire_width","caliper","skirts","fenders","ride","camber_front","camber_rear"]:
		garage_angle=PI*0.5

func _change_setup(values:Dictionary)->void:
	for key in values:
		if TuningData.LIMITS.has(key) and str(key).begins_with("fine_"):
			car.tune[key]=values[key]
	_commit_tune()

func _commit_tune()->void:
	car.apply_tune()
	tune[car.spec.id]=car.tune.duplicate(true)
	_save()
	_refresh()

func _profile_action(slot:int,save_slot:bool)->void:
	if not is_instance_valid(car):
		return
	var profiles:Dictionary=tune.get("_profiles",{}) if tune.get("_profiles",{}) is Dictionary else {}
	var stored:Dictionary=profiles.get(str(car.spec.id),{}) if profiles.get(str(car.spec.id),{}) is Dictionary else {}
	if slot>=0 and slot<3:
		if save_slot:
			stored[str(slot)]=car.tune.duplicate(true)
			profiles[str(car.spec.id)]=stored
			tune["_profiles"]=profiles
			_save()
		elif stored.get(str(slot)) is Dictionary:
			car.tune=TuningData.normalize(stored[str(slot)])
			_commit_tune()
	var occupied:Array[bool]=[]
	for i in range(3):
		occupied.append(stored.get(str(i)) is Dictionary)
	garage_panel.set_profile_status(occupied)

func _load_save() -> void:
	if not FileAccess.file_exists("user://hafen_tune.json"):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("user://hafen_tune.json"))
	if typeof(parsed) == TYPE_DICTIONARY:
		# Keep old per-car keys while ignoring malformed values.
		for key in parsed:
			if parsed[key] is Dictionary:
				tune[key]=parsed[key]

func _save() -> void:
	var f := FileAccess.open("user://hafen_tune.json.tmp", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(tune))
		f.flush()
		f.close()
		var dir:=DirAccess.open("user://")
		if dir:
			dir.rename("hafen_tune.json.tmp","hafen_tune.json")

func _show_home()->void:
	if relocating or car_switching:
		return
	if garage_open:
		_close_garage(true)
		return
	hud.map_open=false
	hud.events_open=false
	_cancel_event()
	_enter_showroom()
	home.show()
	hud.cancel_touches()
	_reset_look()
	hud.menu_open=true
	hud.controls_enabled=false
	garage_panel.hide()
	hud.workshop_open=false
	garage_open=false
	_refresh()

func _start(parking:bool)->void:
	if loading_world or relocating or car_switching:
		return
	if imported!=null and parking and world.park_spots.is_empty():
		_notify_world_error("Dieses Kartenpaket enthält noch keine geprüften Parkplätze.")
		return
	if not world_built:
		loading_world=true
		var overlay:=Panel.new()
		overlay.mouse_filter=Control.MOUSE_FILTER_STOP
		hud.root.add_child(overlay)
		overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var style:=StyleBoxFlat.new()
		style.bg_color=Color("08131d")
		overlay.add_theme_stylebox_override("panel",style)
		var label:=Label.new()
		var region_name:="Open World" if imported!=null else "Nordhafen"
		label.text=region_name+" wird geladen …"
		label.add_theme_font_size_override("font_size",32)
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		overlay.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# Let the player see the loading screen before expensive imports.
		await get_tree().process_frame
		await get_tree().process_frame
		print("HAFEN_WORLD_LOADING")
		var old_mask:=chase.cull_mask
		chase.cull_mask=0
		await world.build(true,func(phase): 
			label.text=region_name+" · "+phase+" …"
			print("HAFEN_LOAD ",phase))
		if imported!=null and not imported.loaded:
			chase.cull_mask=old_mask
			overlay.queue_free()
			loading_world=false
			_notify_world_error(imported.load_error)
			return
		world_built=true
		if imported!=null:
			garage_return_pose=imported.initial_pose
			last_safe_pose=imported.initial_pose
		label.text=region_name+" · Navigation …"
		print("HAFEN_LOAD navigation")
		await get_tree().process_frame
		hud.map_routes=world.map_lines
		if imported!=null:
			await hud.nav.build_world(imported.roads,get_tree())
			await hud.configure_imported_map(world.map_lines,imported.map_bounds,get_tree())
		else:
			await hud.nav.build(world.map_lines,get_tree())
			await hud.configure_region_map(world.map_lines,RegionalTowns.BOUNDS,false,get_tree())
		hud.places=world.landmarks
		festival.configure(world)
		label.text=region_name+" · Verkehr …"
		print("HAFEN_LOAD traffic")
		await get_tree().process_frame
		await _spawn_traffic(true)
		_traffic(0.0)
		for npc in traffic:
			npc.hide()
		print("HAFEN_LOAD sky")
		# Restore the detailed day sky after the heavy map construction.
		for path in ["res://assets/sky/coast.hdr","res://assets/sky/coast.exr"]:
			if ResourceLoader.exists(path):
				var panorama:=PanoramaSkyMaterial.new()
				panorama.panorama=await StagedLoad.resource(get_tree(),path,"Texture2D") as Texture2D
				if panorama.panorama==null:
					continue
				day_sky=Sky.new()
				day_sky.radiance_size=Sky.RADIANCE_SIZE_64 if safe_mode else Sky.RADIANCE_SIZE_128
				day_sky.process_mode=Sky.PROCESS_MODE_INCREMENTAL if safe_mode else Sky.PROCESS_MODE_AUTOMATIC
				day_sky.sky_material=panorama
				if last_day:
					env.sky=day_sky
				break
		sun.directional_shadow_max_distance=58.0 if safe_mode else 82.0
		await get_tree().process_frame
		garage_panel.surface_available=world_built and not world.street_choices().is_empty()
		chase.cull_mask=old_mask
		overlay.queue_free()
		loading_world=false
		print("HAFEN_WORLD_READY")
	if garage_open:
		_close_garage(false)
	_leave_showroom()
	home.hide()
	_reset_look()
	chase.fov=52
	hud.menu_open=false
	hud.controls_enabled=true
	hud.parking_mode=parking
	if parking:
		_cancel_event()
	chase.h_offset=0
	chase.position=car.to_global(Vector3(0,1.85,-4.7))
	print("HAFEN_GAMEPLAY_ENTER fps=",Engine.max_fps)

func _select_car(delta_index:int)->void:
	if loading_world or car_switching or relocating:
		return
	var next_index:=posmod(car_index+delta_index,Catalog.CARS.size())
	if not safe_mode:
		car_index=next_index
		_spawn_car()
		_refresh()
		return
	car_switching=true
	var spec:Dictionary=Catalog.CARS[next_index]
	# Keep the current car alive until the replacement was loaded. The
	# overlay blocks repeated taps and exposes the actual progress phase.
	var panel:=Panel.new()
	hud.root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter=Control.MOUSE_FILTER_STOP
	var style:=StyleBoxFlat.new()
	style.bg_color=Color("08131df0")
	panel.add_theme_stylebox_override("panel",style)
	var label:=Label.new()
	panel.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.text=str(spec.name)+" wird geladen …"
	label.add_theme_font_size_override("font_size",28)
	await get_tree().process_frame
	await get_tree().process_frame
	print("HAFEN_CAR_LOAD ",spec.id)
	var packed:=await StagedLoad.resource(get_tree(),spec.path,"PackedScene") as PackedScene
	if packed==null:
		panel.queue_free()
		car_switching=false
		_notify_world_error("Fahrzeug konnte nicht geladen werden: "+str(spec.name))
		return
	label.text="Fahrzeug vorbereiten …"
	await get_tree().process_frame
	car_index=next_index
	_spawn_car(packed)
	await get_tree().process_frame
	_refresh()
	panel.queue_free()
	car_switching=false
	print("HAFEN_CAR_READY ",spec.id)


func _menu_button(parent:Control,title:String,action:Callable,primary:bool=false)->Button:
	var b:=Button.new()
	b.text=title
	b.custom_minimum_size=Vector2(0,56)
	b.add_theme_font_size_override("font_size",21)
	for state in ["normal","hover","pressed","focus"]:
		var style:=StyleBoxFlat.new()
		style.set_corner_radius_all(7)
		style.bg_color=Color("73d6c6") if primary else Color("20333cf2")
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
	stats.text="%02d / %02d       %d PS*   •   %d kg"%[car_index+1,Catalog.CARS.size(),int(car.performance.ps),int(car.mass)]
	if is_instance_valid(garage_panel):
		garage_panel.bind_car(car)
		if garage_open:
			_profile_action(-1,false)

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
	column.position=Vector2(38,28)
	column.size=Vector2(352,584)
	column.add_theme_constant_override("separation",8)
	_caption(column,"H A F E N K U R V E",16,Color("73d6c6"))
	_caption(column,"Open World" if imported!=null else "Nordhafen",44,Color.WHITE)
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
	if imported==null:
		_menu_button(column,"Fahrfestival  ·  11 Events",_open_events_from_home)
	_menu_button(column,"Parktraining",_start.bind(true))
	_menu_button(column,"Hafenwerk  ·  3D-Tuning",_open_garage)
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


