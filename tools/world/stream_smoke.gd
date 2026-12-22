extends SceneTree

const Stream=preload("res://scripts/world_tile_stream.gd")

func _initialize()->void:
	call_deferred("_run")

func _fail(reason:String)->void:
	printerr("WORLD STREAM FAILED: ",reason)
	quit(1)

func _run()->void:
	var streamer:=Stream.new()
	root.add_child(streamer)
	var records:Array=[]
	for i in range(3):
		var x:=float(i)*1000.0
		records.append({"id":str(i),"scene":"res://tools/world/fixtures/%s.tscn"%["a","b","c"][i],
			"origin":[x,0,0],"bounds":[x-100,-100,x+100,100],"yaw_deg":0})
	if streamer.configure({"version":1,"tiles":[records[0],records[0]]}):
		_fail("duplicate tile silently accepted")
		return
	if not streamer.configure({"version":1,"tiles":records}):
		_fail("valid pack rejected")
		return
	if streamer.warm_start(Vector2(5000,0)) or not streamer.warm_start(Vector2.ZERO):
		_fail("spawn coverage")
		return
	if not streamer.ready_at(Vector2.ZERO) or streamer.active.size()!=1:
		_fail("spawn must load only nearby scenes")
		return
	await physics_frame
	await physics_frame
	var q:=PhysicsRayQueryParameters3D.create(Vector3(0,10,0),Vector3(0,-10,0))
	if streamer.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		_fail("spawn collision missing")
		return
	for destination in [Vector2(1000,0),Vector2(2000,0)]:
		for i in range(240):
			streamer.tick(destination,0.12)
			await process_frame
			if streamer.ready_at(destination):
				break
		if not streamer.ready_at(destination) or streamer.active.size()!=1:
			_fail("load/evict "+str(destination))
			return
		await physics_frame
		await physics_frame
		q=PhysicsRayQueryParameters3D.create(Vector3(destination.x,10,destination.y),Vector3(destination.x,-10,destination.y))
		if streamer.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			_fail("streamed road collision missing")
			return
	if not streamer.warm_start(Vector2.ZERO) or streamer.active.size()!=1 or not streamer.ready_at(Vector2.ZERO):
		_fail("return travel")
		return
	print("WORLD STREAM ALL OK: spawn, threaded tile load, eviction, physics contact, return")
	streamer.queue_free()
	await process_frame
	quit(0)
