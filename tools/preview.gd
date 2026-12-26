extends SceneTree
func _initialize()->void:
	call_deferred("_capture")

func _capture()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	root.msaa_3d=Viewport.MSAA_2X
	# Game startup is asynchronous: the world, player car and HUD are created
	# only after _setup_world() completes. Never capture or open the garage
	# against a partially initialized scene.
	var startup_frames:=0
	while (game.car==null or game.hud==null or not game.hud.menu_open) and startup_frames<2400:
		await process_frame
		startup_frames+=1
	if game.car==null or game.hud==null or not game.hud.menu_open:
		push_error("PREVIEW FAILED: game startup incomplete")
		quit(1)
		return
	await _shot("00_hafenwerk_hauptmenue")
	game._open_garage()
	for k in range(Catalog.CARS.size()):
		var car:DriveVehicle=game.car
		car.tune=TuningData.DEFAULTS.duplicate(true)
		car.tune.kit=2
		car.tune.front=2
		car.tune.rear=2
		car.tune.skirts=2
		car.tune.fenders=1
		car.tune.spoiler=1 if k==0 else 2
		car.tune.exhaust_tip=2
		car.tune.wheel_style=[4,2,3,5,8][k%5]
		car.tune.rim_diameter=2
		car.tune.rim=[2,1,0,3,4][k%5]
		car.tune.caliper=2
		car.tune.ride=1
		car.tune.paint=["286777","b12430","909da6","d3c3a2","374e72"][k]
		car.tune.painted=true
		car.tune.finish=1
		car.apply_tune()
		game.garage_panel.bind_car(car)
		game.garage_angle=0.96
		game.garage_panel._set_section("Karosserie")
		await _shot("01_"+str(car.spec.id)+"_body")
		# Capture real authored lamps from both ends with headlights and one
		# indicator active; these previews are used for visual QA, not just APK QA.
		car.lights_on=true
		car.signal_dir=-1
		car.last_light_state=-1
		game.garage_angle=0.0
		while Time.get_ticks_msec()%800>=400:
			car._update_lights()
			await process_frame
		car._update_lights()
		await _shot("04_"+str(car.spec.id)+"_front_lights")
		game.garage_angle=PI
		while Time.get_ticks_msec()%800>=400:
			car._update_lights()
			await process_frame
		car._update_lights()
		await _shot("05_"+str(car.spec.id)+"_rear_lights")
		car.signal_dir=0
		car.lights_on=false
		car.last_light_state=-1
		car._update_lights()
		game.garage_angle=0.96
		if k==0:
			game.garage_panel._set_section("Räder")
			game.garage_angle=PI*0.5
			await _shot("02_bmw_wheels")
			game.garage_panel._set_section("Motor")
			game.garage_angle=0.86
			await _shot("03_bmw_motor")
		await game._select_car(1)
	game._close_garage(false)
	game._reset_car()
	await _shot("04_freie_fahrt")
	game.hud.waypoint=Vector2(950,-140)
	game.hud.nav.update(Vector2(-3.2,-72),game.hud.waypoint,0,true)
	game.hud.map_open=true
	await _shot("05_atlas_karte")
	game.hud.map_open=false
	game._travel(4)
	for i in range(60):
		await physics_frame
	await _shot("06_flugplatz")
	game._travel(3)
	for i in range(60):
		await physics_frame
	await _shot("07_panoramapass")
	game.set_process(false)
	game.set_physics_process(false)
	game.queue_free()
	await process_frame
	await process_frame
	AudioBank.loops.clear()
	Pbr._cache.clear()
	quit()

func _shot(name:String)->void:
	for i in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	var shot:=root.get_texture().get_image()
	shot.resize(1280,640,Image.INTERPOLATE_LANCZOS)
	print("Saving ",name)
	DirAccess.make_dir_recursive_absolute("/tmp/hafen-previews")
	shot.save_jpg("/tmp/hafen-previews/"+name+".jpg",0.9)
