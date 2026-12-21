extends SceneTree
func _initialize()->void:
	call_deferred("_capture")

func _capture()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	root.msaa_3d=Viewport.MSAA_DISABLED
	game.chase.far=210.0
	game.sun.directional_shadow_max_distance=45.0
	for mode in ["menu","road","tuner"]:
		if mode=="road":
			game._start(false)
		elif mode=="tuner":
			game._select_car(15)
		for i in range(2):
			await process_frame
		await RenderingServer.frame_post_draw
		var shot:=root.get_texture().get_image()
		shot.resize(720,360,Image.INTERPOLATE_LANCZOS)
		print("Saving ",mode)
		shot.save_jpg("/tmp/"+mode+".jpg",0.82)
	quit()
