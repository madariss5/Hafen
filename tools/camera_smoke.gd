extends SceneTree

func _initialize()->void:
	call_deferred("go")

func fail(reason:String)->void:
	printerr("CAMERA TEST FAILED ",reason)
	quit(1)

func go()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game._start(false)
	for i in range(80):
		await physics_frame
	await process_frame
	var car:DriveVehicle=game.car
	var hud:DriveHud=game.hud
	var initial:Vector3=game.chase.global_position-car.global_position
	if initial.length()>5.5 or initial.z>-3.9 or initial.y>2.65:
		fail("close chase geometry "+str(initial))
		return
	var areas:=hud._areas()
	var look_at:=Vector2(hud.root.size.x*0.52,hud.root.size.y*0.31)
	hud._press(10,areas[0].get_center()+Vector2.UP*96)
	hud._drag(10,areas[0].get_center()+Vector2.RIGHT*96)
	hud._press(11,areas[2].get_center())
	hud._press(12,look_at)
	hud._drag(12,look_at+Vector2(-225,0)*(hud.root.size.y/640.0))
	hud._process(0.1)
	game._camera(0.1)
	var side:Vector3=game.chase.global_position-car.global_position
	if hud.steer<0.25 or hud.gas<0.4 or not game.look_held or absf(side.x)<3.0:
		fail("three-finger orbit/steer/gas "+str(side))
		return
	# Turn from the quarter-turn input through further full rotations. The
	# steering wheel must keep accumulating across the angle wrap boundary.
	var center:Vector2=areas[0].get_center()
	for i in range(1,13):
		hud._drag(10,center+Vector2.RIGHT.rotated(i*PI/6)*96.0)
	hud._process(0.25)
	if absf(hud.steering_angle)<hud.WHEEL_MAX_ANGLE-0.02 or hud.steer<0.98:
		fail("extended steering lock")
		return
	var low:=absf(car.steering_target(1.0,4.0))
	var city:=absf(car.steering_target(1.0,11.0))
	var highway:=absf(car.steering_target(1.0,30.0))
	if low<deg_to_rad(40) or city<deg_to_rad(16) or highway>=city or absf(car.steering_target(-1.0,11.0)+city)>0.001:
		fail("steering envelope")
		return
	print("STEERING RANGE OK ",rad_to_deg(low)," / ",rad_to_deg(city)," / ",rad_to_deg(highway))
	print("CAMERA CLOSE OK ",initial," side orbit=",side," steering=",hud.steer," gas=",hud.gas)
	# Full orbit (front view) without changing the controls.
	hud._drag(12,look_at+Vector2(-480,0)*(hud.root.size.y/640.0))
	game._camera(0.1)
	var front:Vector3=game.chase.global_position-car.global_position
	if front.z<3.0:
		fail("front orbit "+str(front))
		return
	hud._release(12)
	if hud.touches.size()!=2 or game.look_held:
		fail("look release cleared other controls")
		return
	hud._release(10)
	hud._release(11)
	hud._process(1.0)
	# Drive after releasing the look: the view should return to rear.
	game.set_physics_process(false)
	game.set_process(false)
	car.linear_velocity=Vector3(0,0,9)
	for i in range(100):
		game._camera(0.05)
	if absf(game.look_yaw)>0.03 or absf(game.look_pitch)>0.03:
		fail("camera did not recenter")
		return
	# Camera button should clear orbit, and a focus loss clears all controls.
	hud.camera_pressed.emit()
	if game.view!=1 or absf(game.look_yaw)>0.001:
		fail("camera switch")
		return
	hud._press(13,look_at)
	hud._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	if game.look_held or not hud.touches.is_empty():
		fail("focus loss")
		return
	hud.camera_pressed.emit()
	game._camera(0.016)
	var pose:=car.get_global_transform_interpolated()
	if game.view!=2 or not car.cockpit.current or car.cockpit.global_position.distance_to(pose*game.cockpit_seat)>0.01:
		fail("interpolated cockpit pose")
		return
	hud.camera_pressed.emit()
	game._camera(0.016)
	if game.view!=0 or not game.chase.current:
		fail("return from cockpit")
		return
	print("CAMERA ORBIT ALL OK front=",front)
	game.queue_free()
	await process_frame
	AudioBank.loops.clear()
	Pbr._cache.clear()
	quit()

