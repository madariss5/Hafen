extends SceneTree
func _initialize()->void:
	call_deferred("_capture")

func _capture()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	for mode in ["menu","road","tuner"]:
		if mode=="road":
			game._start(false)
		elif mode=="tuner":
			game._select_car(15)
		for i in range(5):
			await process_frame
		await RenderingServer.frame_post_draw
		var shot:=root.get_texture().get_image()
		shot.resize(720,360,Image.INTERPOLATE_LANCZOS)
		shot.save_jpg("/tmp/"+mode+".jpg",0.82)
	quit()
