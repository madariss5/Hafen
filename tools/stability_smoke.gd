extends SceneTree

func _initialize()->void:
	call_deferred("go")

func fail(reason:String)->void:
	printerr("STABILITY FAILED ",reason)
	quit(1)

func go()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	if not game.safe_mode or game.world_built or not game.traffic.is_empty() or is_instance_valid(game.probe) or is_instance_valid(game.garage_stage.reflection):
		fail("menu must not allocate city or probes")
		return
	if Engine.max_fps!=30 or not game.car.showcase:
		fail("menu fps or pose")
		return
	var initial_buses:=AudioServer.bus_count
	for i in range(10):
		game._select_car(1)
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
	await game._start(false)
	await physics_frame
	if not game.world_built or game.traffic.size()!=8 or Engine.max_fps!=60 or game.car.showcase:
		fail("first road load")
		return
	for i in range(80):
		await physics_frame
	for wheel in game.car.wheel_nodes:
		if not wheel.is_in_contact():
			fail("road contact")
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
	if game.car.layers[0].stream_paused:
		fail("dyno")
		return
	game._close_garage(false)
	await process_frame
	if game.car.showcase or game.car.layers[0].stream_paused or not game.world_built:
		fail("return from garage")
		return
	print("STABILITY ALL OK")
	game.queue_free()
	await process_frame
	AudioBank.loops.clear()
	Pbr._cache.clear()
	quit()
