extends SceneTree

func _initialize()->void:
	call_deferred("go")

func fail(reason:String)->void:
	printerr("WORKSHOP TEST FAILED: ",reason)
	quit(1)

func go()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	var startup_frames:=0
	while (game.car==null or game.world==null or game.hud==null or not game.hud.menu_open) and startup_frames<1800:
		await process_frame
		startup_frames+=1
	if game.car==null or game.world==null or game.hud==null or not game.hud.menu_open:
		fail("game startup incomplete")
		return
	var spawn:Vector3=game.car.position
	game._open_garage()
	await process_frame
	if not game.garage_open or not game.car.showcase or not game.car.freeze or not game.garage_panel.visible or game.world.visible:
		fail("garage scene state")
		return
	if game.car.position.distance_to(WorkshopStage.ORIGIN)>0.2 or game.chase.position.distance_to(game.car.position)>9:
		fail("camera or preview position")
		return
	var angle:float=game.garage_angle
	game.garage_panel.orbit_dragged.emit(Vector2(230,40))
	if absf(game.garage_angle-angle)<0.2 or game.garage_pitch<0.03:
		fail("orbit gesture")
		return
	# Exercise the UI control signal rather than only modifying test data.
	game.garage_panel._set_section("Räder")
	var selector:OptionButton=game.garage_panel.options["wheel_style"]
	selector.select(3)
	selector.item_selected.emit(3)
	if game.car.tune.wheel_style!=3 or game.car.custom_wheels.size()!=4:
		fail("native option control")
		return
	game.garage_panel._set_section("Lack & Folie")
	game.garage_panel.paint_changed.emit("345678",true)
	if str(game.car.tune.paint)!="345678" or not game.car.tune.painted:
		fail("paint control")
		return
	game.garage_panel.reset_requested.emit()
	# All selections update the same actual vehicle model. Test each car,
	# including its original lighting, and the wheel/part geometry.
	for k in range(Catalog.CARS.size()):
		var car:DriveVehicle=game.car
		var stock:Dictionary=car.performance.duplicate()
		car.tune=TuningData.DEFAULTS.duplicate(true)
		for p in [["front",2],["rear",3],["skirts",2],["fenders",1],["spoiler",2],["exhaust_tip",3],["wheel_style",4],["rim",2],["rim_diameter",2],["caliper",2],["tire_width",1],["finish",1],["vinyl",1],["swap",4],["engine",2],["turbo",2],["ecu",2],["intake",1],["fuel",1],["exhaust",2],["ride",1],["brakes",3],["suspension",2],["weight",2],["tires",3],["drive",1],["gearbox",2],["ratio",1]]:
			car.tune[p[0]]=p[1]
		car.tune.paint="265378"
		car.tune.painted=true
		car.apply_tune()
		if car.spec.get("real",false):
			var expected_length:=float(car.spec.get("length",4.5))*float(car.spec.get("scale",1.0))
			if absf(car.body_bounds.size.z-expected_length)>0.15:
				fail("real car body scale "+str(car.spec.id)+" length="+str(car.body_bounds.size.z)+" expected="+str(expected_length))
				return
			if car.front_leds.is_empty():
				fail("original headlamp surface not bound "+str(car.spec.id))
				return
			if car.head_l!=null and (not car.body_bounds.grow(0.20).has_point(car.head_l.position) or not car.body_bounds.grow(0.20).has_point(car.head_r.position)):
				fail("headlight projector detached from body "+str(car.spec.id))
				return
			var animated_lenses:Array=[]
			var animated_roles:Array[String]=[]
			var lens_groups:Array=[car.front_leds,car.rear_leds,car.reverse_leds,car.indicator_left,car.indicator_right,car.rear_turn_left,car.rear_turn_right]
			var role_names:Array[String]=["headlamp","brake_tail","reverse","indicator_left","indicator_right","rear_turn_left","rear_turn_right"]
			for group_index in range(lens_groups.size()):
				for lens in lens_groups[group_index]:
					animated_lenses.append(lens)
					animated_roles.append(role_names[group_index])
			for lens_index in range(animated_lenses.size()):
				var lens=animated_lenses[lens_index]
				var uses:=0
				var found_surfaces:Array[String]=[]
				for mesh_node in car.model.find_children("*","MeshInstance3D",true,false):
					var mesh_instance:=mesh_node as MeshInstance3D
					if not mesh_instance.mesh:
						continue
					for surface_index in range(mesh_instance.mesh.get_surface_count()):
						var surface_name:=str(mesh_instance.mesh.surface_get_name(surface_index)).to_lower()
						var mesh_name:=mesh_instance.name.to_lower()
						if mesh_instance.get_active_material(surface_index)==lens:
							uses+=1
							found_surfaces.append(mesh_name+"/"+surface_name)
							var authored_name:=surface_name+" "+mesh_name
							if "window" in authored_name or "windshield" in authored_name or "interiorglass" in authored_name:
								fail("glass surface bound as animated light "+str(car.spec.id)+" "+authored_name)
								return
				if uses!=1:
					fail("animated light not isolated "+str(car.spec.id)+" role="+animated_roles[lens_index]+" material="+str(lens.resource_name)+" uses="+str(uses)+" surfaces="+str(found_surfaces))
					return
		if car.custom_wheels.size()!=4 or car.brake_frames.size()!=4 or not is_instance_valid(car.parts_root) or car.parts_root.get_child_count()<12:
			fail("part geometry "+str(car.spec.id))
			return
		for i in range(4):
			if car.wheel_visuals[i].visible or car.custom_wheels[i].get_parent()!=car.wheel_rigs[i]:
				fail("wheel visibility or rig "+str(car.spec.id))
				return
			var shape:MeshInstance3D=car.custom_wheels[i].get_child(0)
			var b:=shape.get_aabb()
			if absf(b.size.y-2*car.wheel_radii[i])>0.02 or absf(b.size.z-2*car.wheel_radii[i])>0.02:
				fail("round tyre geometry "+str(car.spec.id)+" "+str(b))
				return
		if car.mass>=float(car.spec.mass) or float(car.performance.power)<=float(car.spec.power) or car.wheel_nodes[0].use_as_traction or not car.wheel_nodes[2].use_as_traction or absf(car.wheel_nodes[0].wheel_rest_length-0.215)>0.001:
			fail("actual powertrain/ride values "+str(car.spec.id)+" "+str(stock))
			return
		var had_paint:=false
		for n in car.model.find_children("*","MeshInstance3D",true,false):
			for i in range(n.mesh.get_surface_count()):
				var m:=n.get_active_material(i) as StandardMaterial3D
				if not m:
					continue
				var key:=m.resource_name.to_lower()
				var surface_key:String=str(n.mesh.surface_get_name(i)).to_lower()
				var mesh_key:=n.name.to_lower()
				var normalized:String=(key+" "+surface_key+" "+mesh_key).replace("_","").replace(" ","").replace("-","")
				var is_paint:bool=normalized.contains("body") or normalized.contains("paint")
				if is_paint and m.next_pass!=null:
					had_paint=true
		if not had_paint:
			fail("paint/foil applied "+str(car.spec.id))
			return
		print("TUNING GEOMETRY OK ",car.spec.id," components=",car.parts_root.get_child_count()," ps=",car.performance.ps," wheels=",car.custom_wheels.size())
		# Save, load and verify setup without touching another car's selection.
		game._profile_action(0,true)
		var old:=car.tune.duplicate(true)
		game._change_tune("wheel_style",1)
		game._profile_action(0,false)
		if car.tune!=old:
			fail("preset round-trip "+str(car.spec.id))
			return
		# Back on the road: physical ride height, traction, four contacts and
		# rolling wheel rig after the tuning selections.
		game._close_garage(false)
		for i in range(100):
			await physics_frame
		if car.position.y< -0.035 or car.position.y>0.24:
			fail("tuned ground height "+str(car.spec.id)+" "+str(car.position))
			return
		for w in car.wheel_nodes:
			if not w.is_in_contact():
				fail("tuned wheel contact "+str(car.spec.id))
				return
		game.set_physics_process(false)
		var initial:=car.position
		car.steer_in=0.4
		car.throttle_in=0.65
		car.handbrake=false
		car.brake_in=0
		for i in range(70):
			await physics_frame
			car.drive(1.0/60)
		if car.position.distance_to(initial)<0.5 or absf(car.wheel_rigs[0].basis.determinant()-1)>0.02:
			fail("modified driving "+str(car.spec.id))
			return
		print("TUNED ROAD OK ",car.spec.id," travel=",car.position.distance_to(initial))
		game.set_physics_process(true)
		game._reset_car()
		game._open_garage()
		# Reset to original: aftermarket wheels and parts removed cleanly.
		game.garage_panel.reset_requested.emit()
		if car.custom_wheels.size()!=0 or not car.wheel_visuals[0].visible or is_instance_valid(car.parts_root):
			fail("restore stock "+str(car.spec.id))
			return
		await game._select_car(1)
	await process_frame
	game._close_garage(true)
	if not game.hud.menu_open or game.garage_open or not game.car.showcase or game.world.visible or game.car.position.distance_to(spawn)>1.0:
		fail("garage return")
		return
	var data=JSON.parse_string(FileAccess.get_file_as_string("user://hafen_tune.json"))
	if not data is Dictionary or not data.has("_profiles") or data["_profiles"].size()!=Catalog.CARS.size():
		fail("save format")
		return
	var malformed:=TuningData.normalize({"engine":1000,"rim":-1,"drive":"invalid","paint":"efefef","painted":true})
	if malformed.engine!=3 or malformed.rim!=0 or malformed.drive!=0 or not malformed.painted:
		fail("old malformed save normalization")
		return
	print("WORKSHOP ALL OK, whole fleet, original and tuned road tests, profiles and showroom")
	game.queue_free()
	await process_frame
	await process_frame
	AudioBank.loops.clear()
	Pbr._cache.clear()
	quit()
