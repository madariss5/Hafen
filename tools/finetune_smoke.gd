extends SceneTree

func _initialize()->void:
	call_deferred("_run")

func fail(message:String)->void:
	printerr("FINE SETUP FAILED: ",message)
	quit(1)

func _run()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._open_garage()
	await process_frame
	var car:DriveVehicle=game.car
	game.garage_panel.reset_requested.emit()
	var standard:Dictionary=car.performance.duplicate()
	var spring:=car.wheel_nodes[0].suspension_stiffness
	var steer:=car.steering_target(1,0)
	var ratio:=float(car.ratios[0])
	game.garage_panel._set_section("Feinsetup")
	var fine=game.garage_panel.fine_sliders
	if fine.size()!=18 or car.tune.fine_final!=10:
		fail("controls / stock")
		return
	game.garage_panel.setup_requested.emit(TuningData.fine_preset("Rundkurs"))
	if car.performance.final_ratio<=standard.final_ratio or car.performance.brake<=standard.brake or car.wheel_nodes[0].suspension_stiffness<=spring or car.performance.brake_balance<=standard.brake_balance:
		fail("track setup does not alter physics")
		return
	game.garage_panel.setup_requested.emit(TuningData.fine_preset("Drift"))
	if car.steering_target(1,0)<=steer:
		fail("steering adjustment")
		return
	game.garage_panel.tune_changed.emit("fine_gear_1",20)
	if float(car.ratios[0])<=ratio:
		fail("gear adjustment")
		return
	for i in range(1,car.ratios.size()):
		if car.ratios[i]>=car.ratios[i-1]:
			fail("ascending gears")
			return
	game._profile_action(0,true)
	var saved:=car.tune.duplicate(true)
	game.garage_panel._reset_section()
	if car.tune.fine_final!=10 or car.performance.final_ratio!=standard.final_ratio or car.wheel_nodes[0].suspension_stiffness!=spring or car.ratios[0]!=ratio:
		fail("reset")
		return
	game._profile_action(0,false)
	if car.tune!=saved:
		fail("save/load")
		return
	var legacy:=TuningData.normalize({"engine":2,"fine_spring_front":100,"fine_brake_balance":-1})
	if legacy.fine_final!=10 or legacy.fine_spring_front!=20 or legacy.fine_brake_balance!=0 or legacy.engine!=2:
		fail("old save or limits")
		return
	print("FINE SETUP ALL OK: 18 settings, three presets, actual physics, save/load, old saves")
	game.queue_free()
	await process_frame
	quit(0)
