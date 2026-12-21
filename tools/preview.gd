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
	for mode in ["menu","road","coupe","estate","spectral","spectral_rear","classic","classic_rear","tuner","night"]:
		if mode=="road":
			game._start(false)
		elif mode=="coupe":
			game._select_car(1)
			game._show_home()
			game.orbit=0
		elif mode=="estate":
			game._select_car(1)
			game._start(false)
		elif mode=="spectral":
			game._select_car(1)
			game._show_home()
			game.orbit=0
		elif mode=="spectral_rear":
			game._start(false)
			game.car.signal_dir=-1
		elif mode=="classic":
			game._select_car(1)
			game._show_home()
			game.orbit=0
		elif mode=="classic_rear":
			game._start(false)
			game.car.signal_dir=1
		elif mode=="tuner":
			game._select_car(15)
		elif mode=="night":
			game.time_of_day=21.5
			game.car.lights_on=true
		for i in range(3):
			await process_frame
		await RenderingServer.frame_post_draw
		var shot:=root.get_texture().get_image()
		shot.resize(960,480,Image.INTERPOLATE_LANCZOS)
		print("Saving ",mode)
		shot.save_jpg("/tmp/"+mode+".jpg",0.90)
	game.set_process(false)
	game.set_physics_process(false)
	game.queue_free()
	await process_frame
	await process_frame
	AudioBank.loops.clear()
	Pbr._cache.clear()
	quit()

