extends SceneTree
const Clearance=preload("res://scripts/road_clearance.gd")

func _initialize()->void:
	call_deferred("_run")

func fail(message:String)->void:
	printerr("ROAD NETWORK FAILED: ",message)
	quit(1)

func _run()->void:
	# Two crossing roads: a rail clear of its own road is not allowed across
	# a connecting carriageway. Exact OBB rotation and non-axis-aligned road.
	var clearance:=Clearance.new()
	clearance.register(PackedVector2Array([Vector2(-30,0),Vector2(30,0)]),5.0,"east-west")
	clearance.register(PackedVector2Array([Vector2(0,-30),Vector2(0,30)]),5.0,"north-south")
	if clearance.clear(Vector2(0,6.1),Vector2(6.1,0.16)) or not clearance.clear(Vector2(17,6.1),Vector2(6.1,0.16)):
		fail("crossing road clearance")
		return
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await game._start(false)
	await physics_frame
	await physics_frame
	var w:HarborWorld=game.world
	var space:=w.get_world_3d().direct_space_state
	var tested:=0
	var blocked:=0
	var ground_misses:=0
	# No active traffic or player chassis in the static lane audit.
	var exclude:Array[RID]=[game.car.get_rid()]
	for traffic in game.traffic:
		for node in traffic.find_children("*","CollisionObject3D",true,false):
			exclude.append(node.get_rid())
	for record in w.road_clearance.roads:
		var line:PackedVector2Array=record.line
		var half:float=record.half
		var lateral_count:=maxi(4,ceili(2.0*(half-0.70)/1.35))
		for i in range(line.size()-1):
			var a:Vector2=line[i]
			var b:Vector2=line[i+1]
			var n:Vector2=(b-a).normalized().orthogonal()
			var count:=maxi(1,ceili(a.distance_to(b)/1.45))
			for j in range(count):
				var center:=a.lerp(b,(j+0.5)/count)
				for k in range(lateral_count+1):
					var p:=center+n*lerpf(-half+0.70,half-0.70,float(k)/lateral_count)
					var floor_y:=w.terrain_surface(p.x,p.y)
					var query:=PhysicsRayQueryParameters3D.create(Vector3(p.x,floor_y+0.32,p.y),Vector3(p.x,floor_y+2.6,p.y),3,exclude)
					query.hit_from_inside=true
					var hit:=space.intersect_ray(query)
					tested+=1
					if not hit.is_empty():
						blocked+=1
						if blocked<12:
							printerr("Blocked ",record.tag," at ",p," by ",hit.collider.name)
					# Verify road support for each centreline sample, as well
					# as the obstacle-free clearance between bumper and roof.
					if k==lateral_count/2:
						var road:=space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,floor_y+0.30,p.y),Vector3(p.x,floor_y-0.65,p.y),1,exclude))
						if road.is_empty() or absf(road.position.y-floor_y)>0.31:
							ground_misses+=1
	if blocked!=0 or ground_misses!=0 or tested<100000:
		fail("blocked=%d support misses=%d samples=%d"%[blocked,ground_misses,tested])
		return
	print("ROAD CLEARANCE OK ",tested," full-width samples, ",w.road_clearance.roads.size()," roads and venues, 0 blocks")
	if w.atlas.render_source_triangles!=w.atlas.render_partition_triangles or w.atlas.render_source_triangles<=0:
		fail("road mesh triangle parity")
		return
	var tiles:=w.atlas.render_tiles.size()
	var unsplit:=0
	var split:=0
	var total_rendered:=0
	for tile in w.atlas.render_tiles:
		total_rendered+=int(tile.triangles)
	if total_rendered!=w.atlas.render_source_triangles:
		fail("uploaded road triangle parity")
		return
	# Structural workload proxy only: compare whole-route AABBs to chunk
	# AABBs in a 300m local square at each destination. Not a GPU benchmark.
	for place in w.landmarks:
		var p:Vector2=place.point
		var volume:=AABB(Vector3(p.x-150,-40,p.y-150),Vector3(300,120,300))
		for record in w.atlas.render_batches:
			if record.bounds.intersects(volume):
				unsplit+=int(record.triangles)
		for tile in w.atlas.render_tiles:
			if tile.bounds.intersects(volume):
				split+=int(tile.triangles)
	if split>=unsplit or tiles<=w.atlas.render_batches.size():
		fail("spatial mesh batches")
		return
	var shapes:=0
	for body in w.ground_cells.values():
		shapes+=body.get_shape_owners().size()
	if shapes<=w.ground_cells.size() or w.grid_heights.size()!=w.HEIGHT_NX*w.HEIGHT_NZ:
		fail("ground sharing/cache")
		return
	for p in [Vector2(-1142.13,-1031.18),Vector2(610.25,-277.75),Vector2(-1439.8,-1439.6),Vector2(1400.3,923.5)]:
		var ix:=floori(p.x/10.0)
		var iz:=floori(p.y/10.0)
		var u:float=(p.x-ix*10.0)/10.0
		var v:float=(p.y-iz*10.0)/10.0
		var a:=w.height_at(ix*10.0,iz*10.0)
		var c:=w.height_at((ix+1)*10.0,(iz+1)*10.0)
		var expected:float=a*(1-u)+w.height_at((ix+1)*10.0,iz*10.0)*(u-v)+c*v if u>=v else a*(1-v)+w.height_at(ix*10.0,(iz+1)*10.0)*(v-u)+c*u
		if absf(w.terrain_surface(p.x,p.y)-expected)>0.00001:
			fail("height cache parity")
			return
	print("ROAD MESH OK triangles=",w.atlas.render_source_triangles," batches=",w.atlas.render_batches.size()," -> ",tiles," local bounds candidate triangles=",unsplit," -> ",split)
	print("GROUND SHARING OK flat shapes=",shapes," compound bodies=",w.ground_cells.size()," cached height samples=",w.grid_heights.size())
	# A distant agent must advance, but not receive a full simulation step at
	# every physics tick. No change to a near car's 60 Hz update cadence.
	game.set_physics_process(false)
	var far:Node3D=null
	for agent in game.traffic:
		if agent.position.distance_squared_to(game.car.position)>280.0*280.0:
			far=agent
			break
	if far==null:
		fail("no distant traffic fixture")
		return
	var before:=float(far.get_meta("t"))
	var distant_steps:int=game.traffic_steps_far
	var near_steps:int=game.traffic_steps_near
	for i in range(60):
		game._traffic(1.0/60)
	var advanced:=float(far.get_meta("t"))-before
	var far_delta:int=game.traffic_steps_far-distant_steps
	var near_delta:int=game.traffic_steps_near-near_steps
	if advanced<=0.0 or far_delta>=game.traffic.size()*15 or near_delta<60:
		fail("traffic budget or movement")
		return
	print("TRAFFIC WORK OK near steps=",near_delta," distant steps=",far_delta," advanced=",advanced)
	# Fully covered menus avoid 3-D rendering. Driving and photo mode must
	# always restore the original 3-D viewport immediately on the next tick.
	game.hud.map_open=true
	game._process(0.0)
	if not root.disable_3d:
		fail("map rendered hidden 3D")
		return
	game.hud.map_open=false
	game.hud.events_open=true
	game._process(0.0)
	if not root.disable_3d:
		fail("festival rendered hidden 3D")
		return
	game.hud.events_open=false
	game._process(0.0)
	if root.disable_3d or Engine.max_fps!=120 or root.scaling_3d_scale!=1.0:
		fail("native driving rendering not restored")
		return
	print("ROAD NETWORK ALL OK")
	game.queue_free()
	await process_frame
	quit(0)
