extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _fail(reason: String) -> void:
	printerr("SMOKE FAILED: "+reason)
	quit(1)

func _run() -> void:
	if not ResourceLoader.exists("res://assets/vehicles/premium/harbor_gt.glb"):
		_fail("HD vehicle absent")
		return
	var scene := load("res://main.tscn") as PackedScene
	if scene==null:
		_fail("main scene absent")
		return
	var game = scene.instantiate()
	game.car_index=0
	root.add_child(game)
	await process_frame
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
		var low:float=game.world._bounds(npc).position.y
		if absf(low-HarborWorld.ROAD_TOP)>0.022:
			_fail("traffic height "+str(low))
			return
	print("TRAFFIC HEIGHT OK ",game.traffic.size())
	for k in range(2):
		game._select_car(1)
		for frame in range(70):
			await physics_frame
		print("COACH ",game.car.spec.id," height=",game.car.position.y)
		for wheel in game.car.wheel_nodes:
			var bottom:float=wheel.global_position.y-0.348
			print("TYRE GROUND delta=",bottom-0.046)
			if not wheel.is_in_contact() or absf(bottom-0.046)>0.05:
				_fail("tyre height test")
				return
		if game.car.wheel_visuals.size()!=4 or game.car.position.y<0.022 or game.car.position.y>0.17:
			_fail("coach wheel contact")
			return
	for k in range(2):
		game._select_car(1)
		for frame in range(90):
			await physics_frame
		if game.car.wheel_visuals.size()!=4 or game.car.position.y<0.015 or game.car.position.y>0.18:
			_fail("refined wheel grounding")
			return
		if game.car.indicator_left.is_empty() or game.car.indicator_right.is_empty() or game.car.rear_leds.is_empty():
			_fail("refined lens groups")
			return
		for wheel in game.car.wheel_nodes:
			if not wheel.is_in_contact():
				_fail("refined contact")
				return
		print("REFINED OK ",game.car.spec.id," lenses ",game.car.indicator_left.size(),"/",game.car.indicator_right.size())
	game._select_car(15)
	if game.car.spec.id!="district14":
		_fail("vehicle selection")
		return
	await physics_frame
	game._select_car(-19)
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
	if not game.car.motor.playing or game.car.motor.stream.loop_end < 24000 or game.car.motor.stream.data.size()<48000:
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

