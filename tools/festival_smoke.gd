extends SceneTree
const Events:=preload("res://scripts/drive_events.gd")
const TEST_SAVE:="user://festival_smoke.json"

func _initialize()->void:
	call_deferred("_run")

func require(ok:bool,message:String)->bool:
	if not ok:
		printerr("FESTIVAL FAILED: ",message)
	return ok

func _run()->void:
	var game=load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await game._start(false)
	await physics_frame
	var event=game.festival
	event.save_path=TEST_SAVE
	event.records={}
	event.credits=0
	event.completed=0
	if not require(event.entries.size()==11,"catalog"):
		quit(1)
		return
	# All checkpoints must sit on the traversable map floor, not in solid props.
	var space=game.world.get_world_3d().direct_space_state
	var checks:=0
	for entry in event.entries:
		for point in entry.points:
			var p:=Vector3(point.x,game.world.terrain_surface(point.x,point.y),point.y)
			var floor_hit:Dictionary=space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p-Vector3.UP,1,[game.car.get_rid()]))
			var prop_hit:Dictionary=space.intersect_ray(PhysicsRayQueryParameters3D.create(p+Vector3.UP*2,p-Vector3.UP,HarborWorld.PROP_LAYER))
			if not require(not floor_hit.is_empty() and prop_hit.is_empty() and absf(floor_hit.position.y-p.y)<0.6,"checkpoint blocked "+entry.id+" at "+str(point)):
				quit(1)
				return
			checks+=1
	# Touch path, selection, route, photo, steering restoration.
	game.hud._press(0,game.hud._events_button().get_center())
	if not require(game.hud.events_open,"festival button"):
		quit(1)
		return
	game.hud._event_press(game.hud._event_card(0).get_center())
	if not require(event.state=="approach" and game.hud.waypoint==event.target_point() and not game.hud.events_open,"event navigation"):
		quit(1)
		return
	game.hud.speed=0
	game.hud._press(0,game.hud._photo_button().get_center())
	if not require(game.hud.photo_open and Engine.max_fps==60,"photo mode"):
		quit(1)
		return
	game.hud._press(4,Vector2(500,250))
	game.hud._drag(4,Vector2(550,250))
	if not require(game.look_held and game.look_yaw>0.1,"photo orbit input"):
		quit(1)
		return
	game.hud._press(0,Vector2(game.hud.root.size.x-90,44))
	if not require(not game.hud.photo_open and Engine.max_fps==120,"restore driving budget"):
		quit(1)
		return
	game._cancel_event()
	var trails=game.tire_trails
	for i in range(trails.LIMIT+20):
		trails.append_segment(Vector3(i*0.2,0,0),Vector3(i*0.2+0.2,0,0),Vector3.UP,0.2)
	if not require(trails.count==trails.LIMIT and trails.multimesh.visible_instance_count==trails.LIMIT,"bounded skidmarks"):
		quit(1)
		return
	trails.clear_trails()
	if not require(trails.count==0 and not trails.visible,"skidmark reset"):
		quit(1)
		return
	# Exercise each event using deterministic motion inputs.
	for i in range(event.entries.size()):
		event.select(i)
		var entry:Dictionary=event.active
		var points:PackedVector2Array=entry.points
		var kind:String=entry.kind
		event.step(0.1,points[0],Vector2.ZERO,Vector2.DOWN,true,false)
		if not require(event.state=="running","start "+entry.id):
			quit(1)
			return
		if kind=="drift":
			for j in range(600):
				event.step(0.1,points[1],Vector2(9,12),Vector2.DOWN,true,false)
			event.step(0.2,points[1],Vector2.ZERO,Vector2.DOWN,true,false)
		elif kind=="park":
			for j in range(21):
				event.step(0.1,points[1],Vector2.ZERO,Vector2.DOWN,true,true)
		else:
			for j in range(1,points.size()):
				# Checkpoint advancement only when grounded, and each gate in order.
				var a:Vector2=points[j-1]
				var b:Vector2=points[j]
				var travel:=a.distance_to(b)/33.0
				var steps:=maxi(1,ceili(travel/0.1))
				var direction:Vector2=(b-a).normalized()
				for k in range(1,steps+1):
					event.step(travel/steps,a.lerp(b,float(k)/steps),direction*33.0,direction,true,false)
					if event.state=="result":
						break
		if not require(event.state=="result" and event.result.success and event.records.has(entry.id),"finish "+entry.id):
			quit(1)
			return
		print("FESTIVAL EVENT OK ",entry.id," ",event.result)
	if not require(event.completed==11 and event.credits>0,"rewards"):
		quit(1)
		return
	var restored:=Events.new()
	restored.save_path=TEST_SAVE
	restored.load_progress()
	if not require(restored.completed==11 and restored.credits==event.credits and restored.records.size()==11,"saved records"):
		quit(1)
		return
	# Invalid/old file does not corrupt existing tune or initialize bogus progress.
	var file:=FileAccess.open(TEST_SAVE,FileAccess.WRITE)
	file.store_string('{"credits":"bad","records":{"one":null,"two":-1}}')
	file.close()
	var corrupt:=Events.new()
	corrupt.save_path=TEST_SAVE
	corrupt.load_progress()
	if not require(corrupt.credits==0 and corrupt.records.is_empty(),"malformed progress"):
		quit(1)
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))
	event.select(0)
	event.step(0.1,event.active.points[0],Vector2.ZERO,Vector2.DOWN,true,false)
	event.step(1000,event.active.points[0],Vector2.ZERO,Vector2.DOWN,true,false)
	if not require(event.state=="result" and not event.result.success and event.completed==11,"timeout without reward"):
		quit(1)
		return
	game._reset_car()
	if not require(event.state=="idle" and game.hud.waypoint==null and not game.event_gate.visible,"reset cancels"):
		quit(1)
		return
	print("FESTIVAL ALL OK: 11 scored activities, ",checks," road/parking checkpoints, credits, save, invalid save, timeout, touch, photo, capped tyre trails")
	game.queue_free()
	await process_frame
	quit(0)
