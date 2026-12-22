extends SceneTree

func _initialize()->void:
	call_deferred("_run")

func _fail(message:String)->void:
	printerr("MOBILE LOADING FAILED ",message)
	quit(1)

func _run()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	if not game.safe_mode or game.world_built or game.car.scan_geometry or Engine.max_fps!=60:
		_fail("mobile menu did not use baked setup")
		return
	if game.car.geometry.is_empty():
		_fail("missing baked geometry metadata")
		return
	var missing:=await preload("res://scripts/staged_load.gd").resource(self,"res://missing-hafen-test.glb","PackedScene",100)
	if missing!=null:
		_fail("missing resource returned a scene")
		return
	var before:=Engine.get_process_frames()
	for i in range(Catalog.CARS.size()*2):
		var expected:=posmod(game.car_index+1,Catalog.CARS.size())
		await game._select_car(1)
		if game.car_switching or game.car_index!=expected or not game.car.showcase or game.car.scan_geometry or game.car.geometry.is_empty() or game.car.wheel_nodes.size()!=4:
			_fail("vehicle swap or wheel metadata")
			return
	if Engine.get_process_frames()-before<20:
		_fail("switches did not yield")
		return
	var start:=Engine.get_process_frames()
	await game._start(false)
	if game.loading_world or not game.world_built or game.car.showcase or Engine.max_fps!=120 or Engine.get_process_frames()-start<90:
		_fail("world load did not complete")
		return
	if not game.car.get_collision_mask_value(2) or not game.car.continuous_cd:
		_fail("chassis does not use obstacle collision")
		return
	await physics_frame
	if game.world.atlas!=null and not _check_lanes(game.world):
		_fail("road blocked by street furniture")
		return
	game.queue_free()
	await process_frame
	await physics_frame
	if not await _check_impacts():
		_fail("wheel contact or obstacle collision")
		return
	print("MOBILE LOADING ALL OK: %d staged switches, baked wheel geometry, city build, 120 fps target"%[Catalog.CARS.size()*2])
	quit(0)

func _check_lanes(world:HarborWorld)->bool:
	var space:=world.get_world_3d().direct_space_state
	var tested:=0
	for line in world.atlas.route_lines:
		for i in range(1,line.size()):
			var p:Vector2=line[i]
			var v:Vector2=(p-line[i-1]).normalized().orthogonal()
			for offset in [-2.7,0.0,2.7]:
				var at:Vector2=p+v*offset
				var pt:=Vector3(at.x,world.terrain_surface(at.x,at.y),at.y)
				var query:=PhysicsRayQueryParameters3D.create(pt+Vector3.UP*2,pt-Vector3.UP,HarborWorld.PROP_LAYER)
				if not space.intersect_ray(query).is_empty():
					printerr("Prop in road at ",pt)
					return false
				tested+=1
	print("PROP LANE CHECK OK ",tested)
	return tested>0

# Isolated test strip. Each run starts 8 m before a tree, street bench,
# lamppost, plaza bench, or the unobstructed control lane.
func _check_impacts()->bool:

	var world:=HarborWorld.new()
	root.add_child(world)
	world.metal=StandardMaterial3D.new()
	world.dark=world.metal
	world.grass=world.metal
	world.concrete=world.metal
	world.bulbs=world.metal
	world._solid(Vector3(0,-0.052,0),Vector3(120,0.2,120),world.concrete)
	world._tree(Vector3(0,0,0))
	world._furniture(Vector3(0,0,-6))
	world._lamp(Vector3(-16,0,0))
	world._public_square(Vector3(32,0,-8.6),false)
	await physics_frame
	await physics_frame
	for x:float in [0.0,16.0,-16.0,28.0,8.0]:
		var car:=DriveVehicle.new()
		root.add_child(car)
		car.setup(Catalog.CARS[4],{})
		car.position=Vector3(x,0.25,-8)
		for f in range(70):
			await physics_frame
			car.handbrake=true
			car.drive(1.0/60)
		var gap:=0.0
		for i in range(4):
			var w:=car.wheel_nodes[i]
			if not w.is_in_contact() or absf(w.wheel_radius-car.wheel_radii[i])>0.001:
				return false
			gap=maxf(gap,absf(car.wheel_rigs[i].global_position.y-car.wheel_radii[i]-w.get_contact_point().y))
		car.handbrake=false
		car.linear_velocity=Vector3(0,0,16.0)
		var most:=-10.0
		for f in range(45):
			await physics_frame
			car.drive(1.0/60)
			most=maxf(most,car.position.z)
		print("IMPACT x=",x," furthest=",most," final=",car.position," gap=",gap)
		if gap>0.025 or (x==8.0 and most<2.0) or (x!=8.0 and (most>0.0 or most< -4.5)):
			return false
		car.queue_free()
		await process_frame
	print("IMPACTS ALL OK")
	world.queue_free()
	await process_frame
	return true
