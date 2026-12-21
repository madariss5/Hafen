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
	game._select_car(15)
	if game.car.spec.id!="district14":
		_fail("vehicle selection")
		return
	await physics_frame
	game._select_car(-15)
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
	var initial: Vector3=game.car.global_position
	if initial.y < -0.5 or initial.y>2.0:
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
