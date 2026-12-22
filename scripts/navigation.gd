extends RefCounted

var graph:=AStar2D.new()
var cells:={}
var route:=PackedVector2Array()
var goal:Variant=null
var last:=Vector2.INF
var remaining:=0.0
var instruction:=""

func build(lines:Array,tree:SceneTree=null)->void:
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
	if not force and goal==target and p.distance_squared_to(last)<6.25:
		return
	last=p
	goal=target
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
