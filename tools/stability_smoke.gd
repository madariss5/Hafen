extends SceneTree

func _initialize()->void:
	call_deferred("go")

func fail(reason:String)->void:
	printerr("STABILITY FAILED ",reason)
	quit(1)

func go()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	var startup_frames:=0
	while (game.hud==null or not game.hud.menu_open or game.garage_stage==null) and startup_frames<1800:
		await process_frame
		startup_frames+=1
	if game.hud==null or not game.hud.menu_open:
		fail("safe menu startup incomplete")
		return
	if not game.safe_mode or game.world_built or not game.traffic.is_empty() or is_instance_valid(game.probe) or is_instance_valid(game.garage_stage.reflection):
		fail("menu must not allocate city or probes")
		return
	if Engine.max_fps!=30 or not game.car.showcase:
		fail("menu fps or pose")
		return
	var initial_buses:=AudioServer.bus_count
	for i in range(10):
		await game._select_car(1)
		await process_frame
		if not game.car.showcase or AudioServer.bus_count!=initial_buses:
			fail("model switching or audio buses")
			return
		for layer in game.car.layers:
			if not layer.stream_paused:
				fail("idle audio running")
				return
		game._open_garage()
		game.garage_panel._set_section("Karosserie")
		game.garage_panel.options.kit.item_selected.emit(2)
		if game.car.tune.kit!=2:
			fail("kit in garage")
			return
		game._close_garage(true)
		await process_frame
	for i in range(45):
		await process_frame
	print("STABLE MENU AND 10 SWITCHES OK")
	var first_frame:=Engine.get_process_frames()
	await game._start(false)
	if Engine.get_process_frames()-first_frame<90:
		fail("world was not staged")
		return
	await physics_frame
	if not game.world_built or game.traffic.size()!=8 or Engine.max_fps!=120 or game.car.showcase:
		fail("first road load")
		return
	for i in range(80):
		await physics_frame
	for wheel_index in range(game.car.wheel_nodes.size()):
		var wheel:VehicleWheel3D=game.car.wheel_nodes[wheel_index]
		if not wheel.is_in_contact():
			printerr("ROAD CONTACT DEBUG car_id=",game.car.spec.id," body_bounds=",game.car.body_bounds," model_scale=",game.car.model.scale," index=",wheel_index,
				" car_pos=",game.car.global_position,
				" wheel_pos=",wheel.global_position,
				" center=",game.car.wheel_centers[wheel_index] if wheel_index<game.car.wheel_centers.size() else Vector3.INF,
				" radius=",wheel.wheel_radius,
				" linear_velocity=",game.car.linear_velocity,
				" contact=",wheel.is_in_contact())
			fail("road contact wheel "+str(wheel_index))
			return
	game.hud.waypoint=game.world.landmarks[4].point
	game.hud.nav.update(Vector2(game.car.position.x,game.car.position.z),game.hud.waypoint,0,true)
	if game.hud.nav.route.is_empty():
		fail("gps after lazy load")
		return
	game._show_home()
	game._open_garage()
	game.car.run_dyno()
	for i in range(35):
		await physics_frame
	if not game.car.layers.is_empty() and game.car.layers[0].stream_paused:
		fail("dyno")
		return
	game._close_garage(false)
	await process_frame
	if game.car.showcase or (not game.car.layers.is_empty() and game.car.layers[0].stream_paused) or not game.world_built:
		fail("return from garage")
		return
	# CI uses the real city assets. Local headless runs can use an imported
	# traffic scene as a streaming fixture without affecting the delivered city.
	if game.world.street_stream.is_empty():
		game.world._queue_street(Catalog.CARS[2].traffic,Vector3(-24,0,-72),26,24,3)
	game.set_process(false)
	game.set_physics_process(false)
	game.world.show()
	var anchor:Vector3=game.world.street_stream[0].center
	var started:=Time.get_ticks_msec()
	var loaded:=false
	while Time.get_ticks_msec()-started<12000:
		game.world.stream_tick(anchor,0.25)
		await process_frame
		for record in game.world.street_stream:
			if is_instance_valid(record.model):
				loaded=true
				break
		if loaded:
			break
	if not loaded:
		fail("nearby street model never streamed")
		return
	var unload_started:=Time.get_ticks_msec()
	while game.world.stream_pending>=0 and Time.get_ticks_msec()-unload_started<12000:
		game.world.stream_tick(Vector3(9000,0,9000),0.25)
		await process_frame
	game.world.stream_tick(Vector3(9000,0,9000),0.25)
	await process_frame
	for record in game.world.street_stream:
		if is_instance_valid(record.model):
			fail("distant model not unloaded")
			return
	print("STABILITY ALL OK")
	game.queue_free()
	await process_frame
	AudioBank.loops.clear()
	Pbr._cache.clear()
	quit()
