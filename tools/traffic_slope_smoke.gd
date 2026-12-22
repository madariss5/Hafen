extends SceneTree

const Traffic=preload("res://scripts/street_traffic.gd")

func _initialize()->void:
	call_deferred("_run")

func _fail(reason:String)->void:
	printerr("TRAFFIC SLOPE FAILED: ",reason)
	quit(1)

func _run()->void:
	var world:=HarborWorld.new()
	root.add_child(world)
	var max_error:=0.0
	var tested:=0
	var initial_max:=0.0
	for route:int in range(CoastalExpansion.ROUTES.size()):
		var points:Array=CoastalExpansion.ROUTES[route].points
		var curve:=Curve3D.new()
		curve.bake_interval=3.0
		for i:int in range(points.size()):
			var p:Vector2=points[i]
			var prev:Vector2=points[maxi(i-1,0)]
			var next:Vector2=points[mini(i+1,points.size()-1)]
			var tangent:Vector2=(next-prev)*0.13
			curve.add_point(Vector3(p.x,0,p.y),Vector3(-tangent.x,0,-tangent.y),Vector3(tangent.x,0,tangent.y))
		var line:=curve.get_baked_points()
		var lengths:=float(line.size()-1)
		for step in range(0,(line.size()-1)*2):
			var progress:=float(step)+0.4
			var forward:=1.0 if progress<lengths else -1.0
			var index:=clampf(progress if forward>0 else lengths*2.0-progress,0,lengths-0.001)
			var a:=clampi(floori(index),0,line.size()-2)
			var start:=Vector2(line[a].x,line[a].z)
			var end:=Vector2(line[a+1].x,line[a+1].z)
			var direction:Vector2=(end-start).normalized()*forward
			var point:=start.lerp(end,index-a)+Vector2(-direction.y,direction.x)*2.7
			var pose:=Traffic.surface_pose(point,direction,world.terrain_surface)
			if not pose.is_finite() or absf(pose.basis.determinant()-1.0)>0.001:
				_fail("invalid orientation")
				return
			if absf(pose.origin.y-world.terrain_surface(point.x,point.y)-0.126)>0.001:
				_fail("center not on road")
				return
			for offset in [Vector3(0,0,-1.3),Vector3(0,0,1.3),Vector3(-0.8,0,0),Vector3(0.8,0,0)]:
				var p:Vector3=pose*offset
				var error:=absf(p.y-world.terrain_surface(p.x,p.z)-0.126)
				max_error=maxf(max_error,error)
			tested+=1
		# Initial desktop traffic positions, same route setup as game.gd.
		var progress:=fposmod(float(route+10)*105.0/3.0,lengths*2.0)
		var forward:=1.0 if progress<lengths else -1.0
		var index:=clampf(progress if forward>0 else lengths*2.0-progress,0,lengths-0.001)
		var a:=clampi(floori(index),0,line.size()-2)
		var start:=Vector2(line[a].x,line[a].z)
		var end:=Vector2(line[a+1].x,line[a+1].z)
		var direction:Vector2=(end-start).normalized()*forward
		var point:=start.lerp(end,index-a)+Vector2(-direction.y,direction.x)*2.7
		var pose:=Traffic.surface_pose(point,direction,world.terrain_surface)
		for offset in [Vector3(0,0,-1.3),Vector3(0,0,1.3)]:
			var p:Vector3=pose*offset
			initial_max=maxf(initial_max,absf(p.y-world.terrain_surface(p.x,p.z)-0.126))
	if initial_max>0.20 or max_error>0.40:
		_fail("contact deviation initial %.3f max %.3f"%[initial_max,max_error])
		return
	print("TRAFFIC SLOPE ALL OK ",tested," poses, initial max ",initial_max,", all-road max ",max_error)
	world.queue_free()
	await process_frame
	quit(0)
