extends SceneTree

func _initialize()->void:
	call_deferred("_run")

func _fail(message:String)->void:
	printerr("MOBILE LOADING FAILED ",message)
	quit(1)

func _run()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	if not game.safe_mode or game.world_built or game.car.scan_geometry:
		_fail("mobile menu did not use baked setup")
		return
	if game.car.geometry.is_empty():
		_fail("missing baked geometry metadata")
		return
	var missing:=await preload("res://scripts/staged_load.gd").resource(self,"res://missing-hafen-test.glb","PackedScene",100)
	if missing!=null:
		_fail("missing resource returned a scene")
		return
	var before:=Engine.get_process_frames()
	for i in range(Catalog.CARS.size()*2):
		var expected:=posmod(game.car_index+1,Catalog.CARS.size())
		await game._select_car(1)
		if game.car_switching or game.car_index!=expected or not game.car.showcase or game.car.scan_geometry or game.car.geometry.is_empty() or game.car.wheel_nodes.size()!=4:
			_fail("vehicle swap or wheel metadata")
			return
	if Engine.get_process_frames()-before<20:
		_fail("switches did not yield")
		return
	var start:=Engine.get_process_frames()
	await game._start(false)
	if game.loading_world or not game.world_built or game.car.showcase or Engine.max_fps!=120 or Engine.get_process_frames()-start<90:
		_fail("world load did not complete")
		return
	print("MOBILE LOADING ALL OK: 10 staged switches, baked wheel geometry, city build, 120 fps target")
	game.queue_free()
	await process_frame
	quit(0)
