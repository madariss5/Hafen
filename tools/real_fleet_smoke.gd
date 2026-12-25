extends SceneTree
func _initialize()->void:
	call_deferred("go")
func fail(message:String)->void:
	printerr("REAL FLEET FAILED ",message)
	quit(1)
func go()->void:
	var ground:=StaticBody3D.new()
	root.add_child(ground)
	var c:=CollisionShape3D.new()
	c.shape=BoxShape3D.new()
	c.shape.size=Vector3(120,0.046,120)
	c.position.y=0.023
	ground.add_child(c)
	for spec in Catalog.CARS:
		print("REAL FLEET START ",spec.id)
		if not ResourceLoader.exists(spec.path) or not ResourceLoader.exists(spec.traffic):
			fail("missing car or street LOD "+spec.id)
			return
		var car:=DriveVehicle.new()
		root.add_child(car)
		car.setup(spec,{})
		car.position.y=0.24
		for i in range(55):
			await physics_frame
			car.handbrake=true
			car.drive(1.0/60)
		if car.wheel_visuals.size()!=4 or car.wheel_nodes.size()!=4 or car.wheel_rigs.size()!=4:
			fail("wheel rig "+spec.id)
			return
		for w in car.wheel_nodes:
			if not w.is_in_contact():
				fail("wheel not in road contact "+spec.id)
				return
		if car.indicator_left.is_empty() or car.indicator_right.is_empty() or car.front_leds.is_empty() or car.rear_leds.is_empty():
			fail("lamp meshes "+spec.id)
			return
		for signal_material in car.indicator_left+car.indicator_right:
			if signal_material.emission.r <= signal_material.emission.g*1.25 or signal_material.emission.g <= signal_material.emission.b*2.0:
				fail("indicator is not amber "+spec.id+" "+str(signal_material.emission))
				return
		if car.position.y < 0.015 or car.position.y>0.20:
			fail("grounded height "+spec.id+" "+str(car.position.y))
			return
		car.lights_on=true
		car.brake_in=1
		car.signal_dir=-1
		# Sample the actual on-phase rather than relying on a frame landing
		# inside a narrow edge of the 400 ms blink interval.
		var blink_deadline:=Time.get_ticks_msec()+800
		while Time.get_ticks_msec()<blink_deadline:
			car.last_light_state=-1
			car._update_lights()
			if car.indicator_left[0].emission_energy_multiplier>=1.0 and car.indicator_right[0].emission_energy_multiplier<=0.1:
				break
			await process_frame
		var head_energy:=maxf(car.head_l.light_energy if is_instance_valid(car.head_l) else 0.0,car.head_r.light_energy if is_instance_valid(car.head_r) else 0.0)
		var has_head_projector:=is_instance_valid(car.head_l) or is_instance_valid(car.head_r)
		print("LIGHT DEBUG ",spec.id," phase=",Time.get_ticks_msec()%800," signal=",car.signal_dir," left=",car.indicator_left[0].emission_energy_multiplier," right=",car.indicator_right[0].emission_energy_multiplier," head=",head_energy," projector=",has_head_projector," rear=",car.rear_leds[0].emission_energy_multiplier," front_count=",car.front_leds.size()," rear_count=",car.rear_leds.size()," left_count=",car.indicator_left.size()," right_count=",car.indicator_right.size())
		if car.indicator_left[0].emission_energy_multiplier<1.0 or car.indicator_right[0].emission_energy_multiplier>0.1 or (has_head_projector and head_energy<1.0) or car.rear_leds[0].emission_energy_multiplier<1:
			fail("left signal / brake / headlight "+spec.id)
			return
		car.signal_dir=1
		car._update_lights()
		if car.indicator_right[0].emission_energy_multiplier<1.0 or car.indicator_left[0].emission_energy_multiplier>0.1:
			fail("right signal "+spec.id)
			return
		var initial:=car.position
		car.handbrake=false
		car.brake_in=0.0
		car.throttle_in=0.65
		for i in range(55):
			await physics_frame
			car.drive(1.0/60)
		# Drive through a turn and assert the rendered wheel bases are proper
		# rotations at rest, while steering, and while rolling. The native
		# physics wheel can have det=-1; visible models must never inherit it.
		car.steer_in=0.8
		for i in range(45):
			await physics_frame
			car.drive(1.0/60)
			await process_frame
			for j in range(4):
				var r:Node3D=car.wheel_rigs[j]
				var b:=r.basis
				if absf(b.determinant()-1.0)>0.015 or absf(b.x.length()-1.0)>0.01 or absf(b.x.dot(b.y))>0.01 or car.wheel_visuals[j].get_parent()!=r or r.position.distance_to(car.wheel_nodes[j].position)>0.15:
					fail("wheel visual reflection/scale/position "+spec.id+" "+str(j))
					return
		if absf(car.steering)<0.05 or absf(car.wheel_nodes[0].get_rpm())<10:
			fail("roll and steer coverage "+spec.id)
			return
		print("WHEEL RIG OK ",spec.id," steer=",car.steering," rpm=",car.wheel_nodes[0].get_rpm())
		if car.position.distance_to(initial)<0.6:
			fail("drive test "+spec.id)
			return
		print("REAL FLEET OK ",spec.id," contact=4 lights=",car.front_leds.size(),"/",car.rear_leds.size()," indicators=",car.indicator_left.size(),"/",car.indicator_right.size()," travel=",car.position.distance_to(initial))
		car.queue_free()
		await process_frame
		await process_frame
	AudioBank.loops.clear()
	print("REAL FLEET ALL OK")
	quit(0)