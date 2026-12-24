extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _fail(reason: String) -> void:
	printerr("SMOKE FAILED: "+reason)
	quit(1)

func _run() -> void:
	if not ResourceLoader.exists(Catalog.CARS[0].path):
		_fail("HD vehicle absent")
		return
	var scene := load("res://main.tscn") as PackedScene
	if scene==null:
		_fail("main scene absent")
		return
	var game = scene.instantiate()
	game.car_index=0
	root.add_child(game)
	# Game._ready awaits procedural world generation before spawning the car
	# and HUD. SceneTree.add_child() does not await that async startup, so a
	# single process_frame races the real initialization on slower CI runners.
	var startup_frames:=0
	while (game.car==null or game.world==null or game.hud==null or not game.hud.menu_open) and startup_frames<1800:
		await process_frame
		startup_frames+=1
	if game.car==null or game.world==null or game.hud==null:
		_fail("scene startup incomplete")
		return
	if not game.car.premium or game.car.wheel_nodes.size()!=4 or game.car.wheel_visuals.size()!=4:
		_fail("HD car wheels not present")
		return
	if game.world.park_spots.size()!=4:
		_fail("parking goals not present")
		return
	if not game.hud.menu_open or game.car.layers.size()!=6:
		_fail("title screen or RPM sample bank missing")
		return
	game._traffic(0.0)
	for npc in game.traffic:
		if npc.has_meta("atlas_route"):
			# Check the model in its own coordinates; a pitched car's global
			# AABB bottom is not its contact point on a sloped road.
			var local_low:=INF
			var inv:Transform3D=npc.global_transform.affine_inverse()
			for part in npc.find_children("*","MeshInstance3D",true,false):
				var mesh:=part as MeshInstance3D
				if mesh.mesh:
					var local_box:AABB=(inv*mesh.global_transform)*mesh.get_aabb()
					local_low=minf(local_low,local_box.position.y)
			var ground:Vector3=npc.to_global(Vector3(0,local_low,0))
			var expected:float=game.world.terrain_surface(ground.x,ground.z)+0.126
			if not is_finite(local_low) or absf(ground.y-expected)>0.045:
				_fail("sloped traffic contact "+str(ground)+" expected "+str(expected))
				return
			# At the two axle offsets, the pose must follow the actual terrain.
			for local_z in [-1.3,1.3]:
				var axle:Vector3=npc.to_global(Vector3(0,0,local_z))
				var road:float=game.world.terrain_surface(axle.x,axle.z)+0.126
				if absf(axle.y-road)>0.20:
					_fail("traffic axle slope "+str(axle)+" expected "+str(road))
					return
		else:
			var low:float=game.world._bounds(npc).position.y
			if absf(low-HarborWorld.ROAD_TOP)>0.024:
				_fail("flat traffic height "+str(low))
				return
	print("TRAFFIC HEIGHT OK ",game.traffic.size())
	for k in range(Catalog.CARS.size()):
		# Each showroom selection uses the real car, then test ground contact
		# on the city road, not the intentionally frozen tuning stage.
		if not game.car.showcase or not game.car.freeze:
			_fail("showroom pose")
			return
		game._start(false)
		for frame in range(90):
			await physics_frame
		if not game.car.spec.get("real",false) or game.car.wheel_visuals.size()!=4 or game.car.position.y<0.015 or game.car.position.y>0.20:
			_fail("real fleet wheel grounding "+game.car.spec.id)
			return
		if game.car.indicator_left.is_empty() or game.car.indicator_right.is_empty() or game.car.rear_leds.is_empty() or game.car.front_leds.is_empty():
			_fail("real fleet lens groups")
			return
		for wheel in game.car.wheel_nodes:
			if not wheel.is_in_contact():
				_fail("vehicle road contact "+game.car.spec.id)
				return
		print("CITY CAR OK ",game.car.spec.id," lenses ",game.car.indicator_left.size(),"/",game.car.indicator_right.size())
		game._show_home()
		await game._select_car(1)
	if game.car.spec.id!=Catalog.CARS[0].id:
		_fail("vehicle selection wrap")
		return
	await physics_frame
	game._start(true)
	game._toggle_garage()
	game._toggle_garage()
	game.hud._press(1,game.hud._areas()[0].get_center()+Vector2.UP*96)
	game.hud._drag(1,game.hud._areas()[0].get_center()+Vector2.RIGHT*96)
	game.hud._press(2,game.hud._areas()[2].get_center())
	game.hud._process(0.1)
	if game.hud.steer<0.25 or game.hud.gas<0.4:
		_fail("simultaneous pedal and wheel")
		return
	game.hud._release(1)
	game.hud._release(2)
	game.hud._process(1.0)
	print("WHEEL + PEDAL OK")
	game.set_physics_process(false)
	for i in range(90):
		await physics_frame
		game.car.handbrake=true
		game.car.brake_in=1
		game.car.drive(1.0/60)
	if not game.car.motor.playing or game.car.motor.stream.loop_end < 24000 or game.car.motor.stream.get_length()<1.0 or game.car.motor.stream.data.size()<8000:
		_fail("audio loop invalid")
		return
	print("ENGINE LOOP OK ",game.car.motor.stream.loop_end)
	for i in range(6):
		var wave:AudioStreamWAV=game.car.layers[i].stream
		if wave.mix_rate<40000 or wave.get_length()<1 or wave.loop_mode!=AudioStreamWAV.LOOP_FORWARD:
			_fail("HD engine bank")
			return
	print("HD ENGINE BANK OK six RPM loops")
	var initial: Vector3=game.car.global_position
	print("SETTLED HEIGHT ",initial.y)
	if initial.y < 0.025 or initial.y>0.18:
		_fail("vehicle not supported by terrain: "+str(initial))
		return
	for i in range(100):
		await physics_frame
		game.car.handbrake=false
		game.car.brake_in=0
		game.car.throttle_in=0.65
		game.car.drive(1.0/60)
	var moved: float=game.car.global_position.distance_to(initial)
	if moved<0.7:
		_fail("vehicle did not drive")
		return
	print("ROAD TEST rpm=",game.car.rpm," gear=",game.car.gear_index+1," kmh=",game.car.linear_velocity.length()*3.6)
	if game.car.rpm<1000 or game.car.global_basis.y.y<0.92:
		_fail("powertrain / stability")
		return
	print("HAFEN SMOKE OK movement=",moved," wheels=",game.car.wheel_nodes.size())
	game.queue_free()
	await process_frame
	await process_frame
	AudioBank.loops.clear()
	Pbr._cache.clear()
	await create_timer(0.25).timeout
	quit(0)


