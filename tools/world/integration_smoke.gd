extends SceneTree
# Test-only collision fixtures. They are never selected by the real game
# and are excluded from Android exports.
const Nav=preload("res://scripts/navigation.gd")
func _initialize()->void:
	call_deferred("_run")

func _fail(reason:String)->void:
	printerr("WORLD INTEGRATION FAILED: ",reason)
	quit(1)

func _run()->void:
	var pack:Dictionary={"version":1,"provenance":[{"id":"fixture","license":"test only","source_url":"https://example.invalid","credit":"test only"}],"tiles":[],"roads":[],"landmarks":[]}
	for i in range(3):
		var x:=float(i)*1500.0
		pack.tiles.append({"id":"fixture/"+str(i),"scene":"res://tools/world/fixtures/%s.tscn"%["a","b","c"][i],
			"origin":[x,0,0],"bounds":[x-100,-100,x+100,100],"yaw_deg":0})
		pack.landmarks.append({"name":"Fixture "+str(i),"position":[x,20 if i==2 else 0,0],"yaw_deg":0,"region":"fixture"})
	pack.roads=[{"region":"fixture","points":[[0,0,0],[1500,0,0]]},
		{"region":"fixture","points":[[1500,0,0],[3000,0,0]]},
		{"region":"fixture","points":[[750,12,-60],[750,12,60]]}]
	var invalid:=ImportedWorld.new()
	if invalid.prepare(pack,true):
		_fail("partial fixture accepted as production pack")
		return
	invalid.free()
	var world:=ImportedWorld.new()
	if not world.prepare(pack,false):
		_fail("fixture pack rejected: "+world.load_error)
		return
	root.add_child(world)
	await world.build(true)
	if not world.loaded or absf(world.initial_pose.origin.y-0.4)>0.01 or world.streamer.active.size()!=1:
		_fail("spawn collision validation")
		return
	var nav:=Nav.new()
	await nav.build_world(world.roads,self)
	nav.elevation=0
	nav.goal_elevation=0
	nav.update(Vector2.ZERO,Vector2(1500,0),PI*0.5,true)
	if nav.route.size()<100 or absf(nav.remaining-1500)>2:
		_fail("sparse road densification or joined route")
		return
	nav.goal_elevation=12
	nav.update(Vector2.ZERO,Vector2(750,0),PI*0.5,true)
	if not nav.route.is_empty():
		_fail("false connection to elevated crossing")
		return
	var middle:=nav.snap_point(Vector2(620,0))
	if absf(middle.x-620)>12:
		_fail("map point snap too far")
		return
	var hud:=DriveHud.new()
	root.add_child(hud)
	await hud.configure_imported_map(world.map_lines,world.map_bounds,self)
	hud.places=world.landmarks
	if not hud.imported_map or hud.map_grid.size()<2 or not hud._atlas_rect().has_point(hud._atlas_point(Vector2(3000,0))):
		_fail("large map bounds and spatial index")
		return
	hud.queue_free()
	var go:Dictionary=await world.prepare_destination(1)
	if not go.get("ok",false) or absf(go.pose.origin.x-1500)>0.01 or world.streamer.active.size()!=1:
		_fail("remote travel")
		return
	var bad:Dictionary=await world.prepare_destination(2)
	if bad.get("ok",false):
		_fail("airborne spawn accepted")
		return
	var recovery:Dictionary=await world.prepare_location(go.pose)
	if not recovery.get("ok",false) or not world.streamer.ready_at(Vector2(1500,0)):
		_fail("safe travel rollback")
		return
	if world.outside(Vector3(1500,0,0)) or not world.outside(Vector3(1200,0,1200)):
		_fail("map-specific world limits")
		return
	print("WORLD INTEGRATION ALL OK: strict gate, ground spawn, sparse 3D routing, no bridge shortcut, indexed map, fast travel, failed-spawn rollback")
	world.queue_free()
	await process_frame
	quit(0)
