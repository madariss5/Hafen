extends SceneTree
func _initialize()->void:
	call_deferred("_capture")

func _capture()->void:
	var game=load("res://main.tscn").instantiate()
	game.car_index=0
	root.add_child(game)
	root.msaa_3d=Viewport.MSAA_2X
	game.chase.far=210.0
	game.sun.directional_shadow_max_distance=45.0
	for k in range(Catalog.CARS.size()):
		game._show_home()
		game.orbit=0
		await _shot(str(game.car.spec.id))
		game._start(false)
		game.car.lights_on=true
		game.car.signal_dir=-1
		await _shot(str(game.car.spec.id)+"_rear")
		if k==0:
			game.look_held=true
			game.look_yaw=PI*0.52
			await _shot("bmw_m4_side")
			game.look_yaw=PI
			await _shot("bmw_m4_front")
			game._reset_look()
		game._select_car(1)
	game.time_of_day=21.5
	game.car.lights_on=true
	await _shot("night")
	game.set_process(false)
	game.set_physics_process(false)
	game.queue_free()
	await process_frame
	await process_frame
	AudioBank.loops.clear()
	Pbr._cache.clear()
	quit()

func _shot(name:String)->void:
	for i in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	var shot:=root.get_texture().get_image()
	shot.resize(960,480,Image.INTERPOLATE_LANCZOS)
	print("Saving ",name)
	DirAccess.make_dir_recursive_absolute("/tmp/hafen-previews")
	shot.save_jpg("/tmp/hafen-previews/"+name+".jpg",0.9)
