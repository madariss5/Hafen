extends SceneTree

func _initialize()->void:
	call_deferred("go")

func frames(count:int)->void:
	for i in range(count):
		await process_frame
	await RenderingServer.frame_post_draw

func go()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	await frames(12)
	for i in range(2):
		game._select_car(1)
		await frames(4)
	game._open_garage()
	game.garage_panel._set_section("Karosserie")
	game.garage_panel.options.kit.item_selected.emit(2)
	await frames(8)
	game._close_garage(true)
	await frames(4)
	await game._start(false)
	await frames(15)
	game._show_home()
	await frames(8)
	var shot:=root.get_texture().get_image()
	if shot.is_empty() or shot.get_width()<100:
		printerr("RENDER STABILITY FAILED")
		quit(1)
		return
	print("RENDER STABILITY OK ",shot.get_size())
	game.queue_free()
	await process_frame
	quit(0)
