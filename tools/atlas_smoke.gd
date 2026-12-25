extends SceneTree

func _initialize()->void:
	call_deferred("go")

func fail(reason:String)->void:
	printerr("ATLAS TEST FAILED: ",reason)
	quit(1)

func go()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	var startup_frames:=0
	while (game.hud==null or not game.hud.menu_open or game.world==null) and startup_frames<1800:
		await process_frame
		startup_frames+=1
	if game.hud==null or not game.hud.menu_open or game.world==null:
		fail("game startup incomplete")
		return
	await game._start(false)
	if not game.world_built or game.world.atlas==null:
		fail("world/atlas did not finish loading")
		return
	if game.world.atlas.route_lines.size()!=8 or game.world.atlas.total_length<6000 or game.world.landmarks.size()!=8:
		fail("road network or destinations")
		return
	var space:PhysicsDirectSpaceState3D=game.world.get_world_3d().direct_space_state
	var nav=game.hud.nav
	for a in game.world.landmarks:
		for b in game.world.landmarks:
			if a==b:
				continue
			nav.update(a.point,b.point,0.0,true)
			if nav.route.is_empty() or nav.remaining<a.point.distance_to(b.point)-0.1:
				fail("route "+a.name+" to "+b.name)
				return
			for i in range(1,nav.route.size()):
				if nav.route[i].distance_to(nav.route[i-1])>3.3:
					fail("route gap")
					return
	nav.update(Vector2(0,-72),Vector2(950,-140),0,true)
	print("NAVIGATION OK 56 routes, airfield ",nav.remaining," ",nav.instruction)
	game.hud.map_open=true
	game.hud._map_press(game.hud._atlas_point(Vector2(144,144)))
	if not game.hud.waypoint is Vector2 or game.hud.waypoint.distance_to(Vector2(144,144))>4:
		fail("custom pin")
		return
	game.hud._map_press(Vector2(game.hud.root.size.x-260,36))
	if game.hud.waypoint!=null:
		fail("route cancellation")
		return
	game.hud.map_open=false
	var road_hits:=0
	for line in game.world.atlas.route_lines:
		for j in [0.2,0.5,0.8]:
			var p:Vector2=line[int((line.size()-1)*j)]
			var h:float=game.world.terrain_surface(p.x,p.y)
			var q:=PhysicsRayQueryParameters3D.create(Vector3(p.x,h+3,p.y),Vector3(p.x,h-2,p.y),1,[game.car.get_rid()])
			var hit:=space.intersect_ray(q)
			if hit.is_empty() or absf(hit.position.y-h)>0.42:
				fail("missing physical road "+str(p))
				return
			if hit.position.y>h+0.045:
				road_hits+=1
	if road_hits<20:
		fail("road ribbon mostly buried "+str(road_hits))
		return
	print("ATLAS ROAD COLLISION OK ",road_hits," of 24")
	for i in range(8):
		game._travel(i)
		for frame in range(80):
			await physics_frame
		var place:Vector2=game.world.landmarks[i].point
		var contacts:=0
		for wheel in game.car.wheel_nodes:
			if wheel.is_in_contact():
				contacts+=1
		var h:float=game.world.terrain_surface(game.car.position.x,game.car.position.z)
		print("ATLAS DESTINATION ",i," contacts=",contacts," elevation=",game.car.position.y-h)
		if contacts<3 or absf(game.car.position.y-h)>0.9 or Vector2(game.car.position.x,game.car.position.z).distance_to(place)>7:
			fail("destination touchdown "+str(i))
			return
	var car:DriveVehicle=game.car
	game._open_garage()
	game.garage_panel._set_section("Motor")
	game.garage_panel.dyno_requested.emit()
	for i in range(70):
		await process_frame
		await physics_frame
	if not car.dyno_enabled or car.rpm<1900 or not car.motor.playing:
		fail("recorded sound preview "+str(car.rpm))
		return
	car.stop_dyno()
	for i in range(Catalog.CARS.size()):
		car=game.car
		var expected_bank:String=car._sound_bank(str(car.performance.get("sound",car.spec.sound)))
		if not expected_bank.begins_with("rec_") or car.active_audio_bank!=expected_bank:
			fail("recorded source "+str(car.spec.id)+" expected="+expected_bank+" active="+car.active_audio_bank)
			return
		for j in range(6):
			var wave:AudioStreamWAV=car.layers[j].stream
			if not wave or wave.mix_rate!=48000 or wave.get_length()<1.0 or wave.loop_mode!=AudioStreamWAV.LOOP_FORWARD:
				fail("loop "+str(car.spec.id)+" "+str(j))
				return
		game.garage_panel._set_section("Karosserie")
		var selector:OptionButton=game.garage_panel.options.kit
		selector.item_selected.emit(1)
		if car.tune.kit!=1 or not game.garage_panel.options.front.disabled:
			fail("model package selection")
			return
		for level in [1,2]:
			car.tune.kit=level
			car.apply_tune()
			if not car.parts_root or car.parts_root.get_child_count()<8:
				fail("fitted kit "+str(car.spec.id))
				return
			for part in car.parts_root.get_children():
				var box:AABB=part.get_aabb()
				if not box.is_finite() or box.position.y<0.042 or box.end.y>0.65 or box.size.z>3.3:
					fail("part dimensions "+str(car.spec.id)+" "+part.name+" "+str(box))
					return
		car.tune.wheel_style=9
		car.tune.canards=2
		car.tune.plate=2
		car.tune.tow_hook=1
		car.tune.underglow=1
		car.tune.camber_front=2
		car.tune.damping=2
		car.tune.antiroll=2
		car.apply_tune()
		if car.custom_wheels.size()!=4 or not is_instance_valid(car.parts_root) or car.wheel_nodes[0].damping_relaxation<6.9:
			fail("new options "+str(car.spec.id))
			return
		print("ATLAS CAR AUDIO AND TUNING OK ",car.spec.id)
		game.garage_panel.reset_requested.emit()
		await game._select_car(1)
	print("ATLAS ALL OK")
	game.queue_free()
	await process_frame
	AudioBank.loops.clear()
	Pbr._cache.clear()
	quit(0)
