extends SceneTree
const Towns:=preload("res://scripts/regional_towns.gd")

func _initialize()->void:
	call_deferred("_run")

func fail(message:String)->void:
	printerr("REGIONAL FAILED: ",message)
	quit(1)

func _run()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await game._start(false)
	await physics_frame
	if not game.world_built or game.world.landmarks.size()!=12 or game.world.atlas.route_lines.size()!=13 or game.world.atlas.total_length<8500:
		fail("regional towns not built")
		return
	var nav=game.hud.nav
	var count:=0
	for a in game.world.landmarks:
		for b in game.world.landmarks:
			if a==b:
				continue
			nav.update(a.point,b.point,0.0,true)
			if nav.route.is_empty() or nav.remaining+0.1<a.point.distance_to(b.point):
				fail("no connection "+str(a.name)+" → "+str(b.name))
				return
			count+=1
	print("REGIONAL NAVIGATION OK ",count," routes")
	var space=game.world.get_world_3d().direct_space_state
	var road_checks:=0
	var town_count:=0
	for line in game.world.map_lines:
		if line.size()!=2:
			continue
		var middle:Vector2=(line[0]+line[1])*0.5
		if not Towns.in_settlement(middle):
			continue
		town_count+=1
		var across:Vector2=(line[1]-line[0]).normalized().orthogonal()
		for j in range(1,20):
			var p:Vector2=line[0].lerp(line[1],j/20.0)
			for offset in [-2.7,0.0,2.7]:
				var q:Vector2=p+across*offset
				var at:=Vector3(q.x,game.world.terrain_surface(q.x,q.y),q.y)
				var hit:Dictionary=space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*2,at-Vector3.UP,1,[game.car.get_rid()]))
				var obstacle:Dictionary=space.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*2,at-Vector3.UP,HarborWorld.PROP_LAYER))
				if hit.is_empty() or absf(hit.position.y-at.y)>0.42 or not obstacle.is_empty():
					fail("town road blocked "+str(at))
					return
				road_checks+=1
	if town_count!=31:
		fail("missing town streets "+str(town_count))
		return
	print("REGIONAL STREETS OK ",road_checks," lane samples on ",town_count," streets")
	# Quick travel must land on the newly graded pavement with suspension contact.
	for i in range(8,12):
		game._travel(i)
		for frame in range(80):
			await physics_frame
		var p:Vector2=game.world.landmarks[i].point
		var contacts:=0
		for wheel in game.car.wheel_nodes:
			if wheel.is_in_contact():
				contacts+=1
		if contacts<3 or Vector2(game.car.position.x,game.car.position.z).distance_to(p)>7:
			fail("destination touchdown "+str(game.world.landmarks[i].name))
			return
		print("REGIONAL DESTINATION OK ",game.world.landmarks[i].name," ",contacts," wheels")
	var hud=game.hud
	for size in [Vector2(1280,640),Vector2(1386,640),Vector2(1560,640)]:
		hud.root.size=size
		var rects:Array[Rect2]=hud._areas()
		rects.append_array([hud._map_rect(),hud._route_rect(),hud._events_button(),hud._photo_button(),hud._instrument_rect(),hud._event_status_rect()])
		for i in range(rects.size()):
			if not Rect2(Vector2.ZERO,size).encloses(rects[i]):
				fail("HUD outside viewport "+str(i)+" "+str(size))
				return
			for j in range(i+1,rects.size()):
				if rects[i].intersects(rects[j]):
					fail("HUD overlap "+str(i)+" / "+str(j)+" "+str(size))
					return
	hud.root.size=Vector2(1386,640)
	# List paging, selecting a new town and wayfinding button.
	hud.map_open=true
	hud.place_page=0
	hud._map_press(Vector2(hud.root.size.x-90,hud.root.size.y-137))
	if hud.place_page!=1:
		fail("map second page unreachable")
		return
	hud._map_press(Vector2(hud.root.size.x-230,140))
	if hud.map_selected!=hud._place_rows():
		fail("new destination row")
		return
	hud._map_press(Vector2(hud.root.size.x-190,hud.root.size.y-106))
	if hud.map_open or hud.waypoint!=game.world.landmarks[hud.map_selected].point or hud.nav.route.is_empty():
		fail("town GPS")
		return
	# Existing three-finger input with the new touch surfaces.
	hud._press(1,hud._areas()[0].get_center()+Vector2.UP*96)
	hud._drag(1,hud._areas()[0].get_center()+Vector2.RIGHT*96)
	hud._press(2,hud._areas()[2].get_center())
	hud._press(3,Vector2(hud.root.size.x*0.52,hud.root.size.y*0.31))
	hud._process(0.1)
	if hud.gas<0.4 or absf(hud.steer)<0.25 or not game.look_held:
		fail("three-finger input")
		return
	hud.cancel_touches()
	print("REGIONAL ALL OK: 4 towns, 132 routes, collision, destinations, adaptive HUD, map paging and multi-touch")
	game.queue_free()
	await process_frame
	quit(0)
