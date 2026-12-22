extends RefCounted

var graph:=AStar2D.new()
var cells:={}
var route:=PackedVector2Array()
var goal:Variant=null
var last:=Vector2.INF
var remaining:=0.0
var instruction:=""
var world_mode:=false
var world_graph:=AStar3D.new()
var world_cells:Dictionary={}
var endpoint_cells:Dictionary={}
var elevation:=0.0
var goal_elevation:=NAN
const NAV_CELL:=64.0
const JOIN_CELL:=4.0

func build(lines:Array,tree:SceneTree=null)->void:
	world_mode=false
	graph.clear()
	cells.clear()
	for k in range(lines.size()):
		var path:PackedVector2Array=lines[k]
		var prev:=-1
		for i in range(1,path.size()):
			var n:=maxi(1,ceili(path[i-1].distance_to(path[i])/3.0))
			for j in range(0 if i==1 else 1,n+1):
				var p:=path[i-1].lerp(path[i],float(j)/n)
				var id:=graph.get_point_count()
				graph.add_point(id,p)
				if prev>=0:
					graph.connect_points(prev,id)
				prev=id
				var cell:=Vector2i((p/4.0).floor())
				for dx in range(-1,2):
					for dy in range(-1,2):
						for item in cells.get(cell+Vector2i(dx,dy),[]):
							if item.y!=k and graph.get_point_position(item.x).distance_squared_to(p)<10.24:
								graph.connect_points(id,item.x)
				if not cells.has(cell):
					cells[cell]=[]
				cells[cell].append(Vector2i(id,k))
		if tree!=null and k%4==0:
			await tree.process_frame
	cells.clear()

func update(p:Vector2,target:Vector2,heading:float,force:=false)->void:
	if not force and goal==target and p.distance_squared_to(last)<(900.0 if world_mode else 6.25):
		return
	last=p
	goal=target
	if world_mode:
		var a:=_nearest_world(p,elevation)
		var b:=_nearest_world(target,goal_elevation)
		route.clear()
		if a>=0 and b>=0:
			for v in world_graph.get_point_path(a,b):
				route.append(Vector2(v.x,v.z))
	else:
		var a:=graph.get_closest_point(p)
		var b:=graph.get_closest_point(target)
		route=graph.get_point_path(a,b)
	remaining=0.0
	instruction="Keine Verbindung"
	if route.is_empty():
		return
	remaining=p.distance_to(route[0])+route[route.size()-1].distance_to(target)
	var turn:=""
	var at:=0.0
	for i in range(1,route.size()):
		remaining+=route[i-1].distance_to(route[i])
		if turn!="" or i<4 or i+4>=route.size():
			continue
		var incoming:=route[i]-route[i-4]
		var outgoing:=route[i+4]-route[i]
		var angle:=incoming.angle_to(outgoing)
		if absf(angle)>1.03:
			turn="Rechts" if angle>0 else "Links"
			at=remaining
	instruction="Geradeaus"
	if turn!="" and at<260:
		instruction="%s in %d m"%[turn,roundi(at)]
	if remaining<30:
		instruction="Ziel voraus"
	elif p.distance_to(route[0])>13:
		instruction="Zur Straße"
	elif route.size()>5 and (route[5]-route[0]).normalized().dot(Vector2(sin(heading),cos(heading)))< -0.65:
		instruction="Wenden"


## Imported roads are 3-D topology segments, not arbitrary 2-D intersections.
## Retain corners and endpoints while reducing straight samples to about 12 m.
func build_world(roads:Array[PackedVector3Array],tree:SceneTree=null)->void:
	world_mode=true
	world_graph.clear()
	world_cells.clear()
	endpoint_cells.clear()
	route.clear()
	goal=null
	last=Vector2.INF
	for k in range(roads.size()):
		var road:=roads[k]
		if road.size()<2:
			continue
		var chosen:=PackedVector3Array()
		var accumulated:=0.0
		for i in range(road.size()):
			if i>0:
				accumulated+=road[i].distance_to(road[i-1])
			var endpoint:=i==0 or i==road.size()-1
			var corner:=false
			if not endpoint:
				var a:Vector3=(road[i]-road[i-1]).normalized()
				var b:Vector3=(road[i+1]-road[i]).normalized()
				corner=a.dot(b)<0.98
			if not endpoint and not corner and accumulated<12.0:
				continue
			chosen.append(road[i])
			accumulated=0.0
		# Also support sparse export polylines. A straight 2 km road
		# must be snappable along its length, not only at its endpoints.
		var samples:=PackedVector3Array([chosen[0]])
		for i in range(1,chosen.size()):
			var n:=maxi(1,ceili(chosen[i-1].distance_to(chosen[i])/12.0))
			for j in range(1,n+1):
				samples.append(chosen[i-1].lerp(chosen[i],float(j)/n))
		var prev:=-1
		for i in range(samples.size()):
			var endpoint:=i==0 or i==samples.size()-1
			var id:=world_graph.get_available_point_id()
			var point:Vector3=samples[i]
			world_graph.add_point(id,point)
			var spatial:=Vector2i((Vector2(point.x,point.z)/NAV_CELL).floor())
			if not world_cells.has(spatial):
				world_cells[spatial]=[]
			world_cells[spatial].append(id)
			if prev>=0:
				world_graph.connect_points(prev,id)
			prev=id
			accumulated=0.0
			if endpoint:
				var cell:=Vector3i((point/JOIN_CELL).floor())
				for x in range(-1,2):
					for y in range(-1,2):
						for z in range(-1,2):
							for other in endpoint_cells.get(cell+Vector3i(x,y,z),[]):
								if world_graph.get_point_position(other).distance_squared_to(point)<=4.0 and not world_graph.are_points_connected(id,other):
									world_graph.connect_points(id,other)
				if not endpoint_cells.has(cell):
					endpoint_cells[cell]=[]
				endpoint_cells[cell].append(id)
		if tree!=null and k%64==0:
			await tree.process_frame
	endpoint_cells.clear()

func _nearest_world(p:Vector2,height:=NAN)->int:
	var closest:=-1
	var best:=INF
	var cell:=Vector2i((p/NAV_CELL).floor())
	# Four rings cover normal road/landmark selection. Fallback only for
	# clicks far away from all mapped roads, not for normal driving.
	for radius in range(5):
		for x in range(-radius,radius+1):
			for y in range(-radius,radius+1):
				if maxi(absi(x),absi(y))!=radius:
					continue
				for id in world_cells.get(cell+Vector2i(x,y),[]):
					var v:=world_graph.get_point_position(id)
					var diff:=p.distance_squared_to(Vector2(v.x,v.z))
					if is_finite(height):
						diff+=pow(v.y-height,2)
					if diff<best:
						best=diff
						closest=id
		if closest>=0 and best<pow(maxf(0.0,float(radius)*NAV_CELL),2):
			return closest
	if closest>=0:
		return closest
	if world_graph.get_point_count()==0:
		return -1
	if is_finite(height):
		return world_graph.get_closest_point(Vector3(p.x,height,p.y))
	# A far-away map click is rare. Compare horizontal distances without
	# introducing a bias toward sea level.
	for id in world_graph.get_point_ids():
		var v:=world_graph.get_point_position(id)
		var diff:=p.distance_squared_to(Vector2(v.x,v.z))
		if diff<best:
			best=diff
			closest=id
	return closest

func snap_point(p:Vector2)->Vector2:
	if not world_mode:
		var id:=graph.get_closest_point(p)
		return graph.get_point_position(id) if id>=0 else p
	var id:=_nearest_world(p)
	if id<0:
		return p
	var v:=world_graph.get_point_position(id)
	goal_elevation=v.y
	return Vector2(v.x,v.z)
