extends RefCounted
## Local, original driving festival. No physics bodies or per-event processing
## while idle. Scores depend on measured vehicle movement, never pedal input.
const SAVE_PATH := "user://hafen_festival.json"
var save_path:=SAVE_PATH
var entries:Array[Dictionary]=[]
var records:Dictionary={}
var credits:=0
var completed:=0
var active:Dictionary={}
var state:="idle"
var checkpoint:=0
var elapsed:=0.0
var score:=0.0
var hold:=0.0
var previous:=Vector2(INF,INF)
var result:Dictionary={}
var result_time:=0.0

func configure(world:HarborWorld)->void:
	entries.clear()
	if world.atlas==null:
		return
	var routes:=world.atlas.route_lines
	_sprint("north","Nordpass Challenge", "Bergstraße",routes[1],0.04,0.96,85)
	_sprint("west","Westkai Bergsprint","Landstraße",routes[2],0.05,0.94,70)
	_sprint("coast","Küstenexpress","Küstenstraße",routes[4],0.06,0.92,100)
	_sprint("yard","Werft-Rundfahrt","Werftstraße",routes[5],0.05,0.90,95)
	_sprint("panorama","Panorama Grand Tour","Panorama-Ring",routes[0],0.08,0.91,220)
	_add("city","Nordhafen Stadtlauf","Innenstadt","sprint", PackedVector2Array([Vector2(0,-144),Vector2(0,-96),Vector2(0,-48),Vector2(48,-48),Vector2(96,-48),Vector2(96,0),Vector2(96,48),Vector2(48,48),Vector2(0,48)]),90,0)
	_add("drag","200-m-Beschleunigung","Flugplatz","drag",PackedVector2Array([Vector2(950,-145),Vector2(950,-45),Vector2(950,55)]),35,0)
	_add("speed","Flugplatz Speedtest","Flugplatz","speed",PackedVector2Array([Vector2(950,-145),Vector2(950,72)]),45,80)
	_add("drift","Hafenwerk Drift-Cup","Driftpark","drift",PackedVector2Array([Vector2(-935,-165),Vector2(-916,-99)]),60,2000)
	_add("precision","Rückwärts einparken","Nordhafen","park",PackedVector2Array([Vector2(24,16),Vector2(24,24)]),45,0)
	_add("precision_east","Präzision am Ostkai","Ostkai","park",PackedVector2Array([Vector2(504,16),Vector2(504,24)]),45,0)

func _sprint(id:String,title:String,region:String,line:PackedVector2Array,start_fraction:float,end_fraction:float,seconds:float)->void:
	# Baked road samples keep the checkpoints on the true road geometry.
	var start:=roundi(start_fraction*(line.size()-1))
	var finish:=roundi(end_fraction*(line.size()-1))
	var points:=PackedVector2Array([line[start]])
	var distance:=0.0
	for i in range(start+1,finish):
		distance+=line[i].distance_to(line[i-1])
		if distance>=55:
			points.append(line[i])
			distance=0.0
	points.append(line[finish])
	_add(id,title,region,"sprint",points,seconds,0)

func _add(id:String,title:String,region:String,kind:String,points:PackedVector2Array,seconds:float,target:float)->void:
	var length:=0.0
	for i in range(1,points.size()):
		length+=points[i].distance_to(points[i-1])
	var gold:=maxf(8.0,length/(12.5 if id=="city" else 21.0))
	if kind=="drag":
		gold=11.5
	elif kind=="park":
		gold=16.0
	entries.append({"id":id,"title":title,"region":region,"kind":kind,"points":points,"seconds":seconds,"target":target,"gold":gold})

func type_name(kind:String)->String:
	return str({"sprint":"Zeitrennen","drag":"Drag","speed":"Speedtrap","drift":"Drift","park":"Parkprüfung"}.get(kind,kind))

func rule(event:Dictionary)->String:
	match event.kind:
		"speed": return "Mindestens %d km/h an der Messlinie" % int(event.target)
		"drift": return "%d Driftpunkte in %d s" % [int(event.target),int(event.seconds)]
		"park": return "Rückwärts in die Bucht, 2 s stehen" if event.id=="precision" else "Gerade in die Bucht, 2 s stehen"
		"drag": return "200 m aus dem Stand, unter %d s" % int(event.seconds)
		_: return "%d Tore · unter %d s" % [event.points.size()-1,int(event.seconds)]

func select(index:int)->bool:
	if index<0 or index>=entries.size():
		return false
	active=entries[index]
	state="approach"
	checkpoint=0
	elapsed=0.0
	score=0.0
	hold=0.0
	previous=Vector2(INF,INF)
	result.clear()
	return true

func cancel()->void:
	state="idle"
	active={}
	previous=Vector2(INF,INF)
	result.clear()

func target_point()->Variant:
	if state not in ["approach","running"]:
		return null
	return active.points[checkpoint]

func step(dt:float,p:Vector2,velocity:Vector2,forward:Vector2,grounded:bool,reverse:bool)->void:
	if state=="result":
		result_time-=dt
		if result_time<=0:
			cancel()
		return
	if state not in ["approach","running"]:
		return
	var old:=previous
	previous=p
	var kmh:=velocity.length()*3.6
	var point:Vector2=target_point()
	var kind:String=active.kind
	if state=="approach":
		# Standing start for drag and reverse parking; rolling start for sprints.
		var standing:=kind in ["drag","park"]
		if grounded and p.distance_to(point)<(5.0 if standing else 8.0) and (not standing or kmh<3.0):
			state="running"
			checkpoint=1
			elapsed=0.0
			hold=0.0
		return
	elapsed+=dt
	if elapsed>float(active.seconds):
		_finish(kind=="drift" and score>=float(active.target))
		return
	if kind=="drift":
		if grounded and p.distance_to(point)<34 and kmh>=18 and kmh<=115 and not reverse:
			var angle:=absf(forward.angle_to(velocity))
			if angle>0.20 and angle<1.10:
				score+=dt*kmh*angle*3.4
		return
	if kind=="park":
		var aligned:=absf(forward.normalized().dot(Vector2.DOWN))>0.96
		if grounded and aligned and p.distance_to(point)<1.15 and kmh<2.0 and (active.id!="precision" or hold>0 or reverse):
			hold+=dt
			if hold>=2.0:
				_finish(true)
		else:
			hold=0.0
		return
	# Segment test catches fast cars between physics ticks. Reject jumps (reset
	# and quick travel explicitly cancel events) and require road contact.
	var crossed:=p.distance_to(point)<(9.0 if kind=="sprint" else 6.0)
	if old.is_finite() and old.distance_to(p)<12.0 and old.distance_squared_to(p)>0.0001:
		crossed=crossed or Geometry2D.get_closest_point_to_segment(point,old,p).distance_to(point)<(9.0 if kind=="sprint" else 6.0)
	if not grounded or not crossed:
		return
	if kind=="speed":
		score=kmh
		_finish(score>=float(active.target))
	elif checkpoint+1>=active.points.size():
		_finish(true)
	else:
		checkpoint+=1

func _finish(success:bool)->void:
	var kind:String=active.kind
	var value:=score if kind in ["speed","drift"] else elapsed
	var id:String=active.id
	var previous_best:float=float(records.get(id,0))
	var higher:=kind in ["speed","drift"]
	var best:=success and (previous_best<=0 or (value>previous_best if higher else value<previous_best))
	var medal:=0
	var reward:=0
	if success:
		var ratio:=value/float(active.target) if higher else float(active.gold)/maxf(value,0.1)
		medal=(3 if ratio>=1.55 else (2 if ratio>=1.2 else 1)) if higher else (3 if ratio>=1.0 else (2 if ratio>=0.72 else 1))
		reward=150*medal+(250 if best else 0)
		credits+=reward
		completed+=1
		if best:
			records[id]=value
		save_progress()
	result={"success":success,"value":value,"medal":medal,"reward":reward,"best":best}
	state="result"
	result_time=8.0

func format_value(kind:String,value:float)->String:
	if kind=="speed":
		return "%d km/h"%roundi(value)
	if kind=="drift":
		return "%d Pkt."%roundi(value)
	return "%.1f s"%value

func readout(p:Vector2)->String:
	match state:
		"approach":
			return "Zum Start · %d m"%roundi(p.distance_to(active.points[0]))
		"running":
			var remaining:=maxf(0.0,float(active.seconds)-elapsed)
			match active.kind:
				"drift": return "%d / %d Pkt.     %.1f s"%[roundi(score),int(active.target),remaining]
				"park": return "Stillstand %.1f / 2 s     %.1f s"%[hold,remaining]
				_: return "Tor %d/%d     %.1f s     %d m"%[checkpoint,active.points.size()-1,remaining,roundi(p.distance_to(target_point()))]
		"result":
			return ("%s · %s · +%d Cr"%[["","Bronze","Silber","Gold"][int(result.medal)],format_value(active.kind,float(result.value)),int(result.reward)] if result.success else "Versuch beendet · erneut im Event-Menü starten")
	return ""

func load_progress()->void:
	if not FileAccess.file_exists(save_path):
		return
	var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not parsed is Dictionary:
		return
	credits=clampi(int(parsed.get("credits",0)) if parsed.get("credits",0) is float or parsed.get("credits",0) is int else 0,0,2000000000)
	completed=clampi(int(parsed.get("completed",0)) if parsed.get("completed",0) is float or parsed.get("completed",0) is int else 0,0,2000000)
	if parsed.get("records") is Dictionary:
		for id in parsed.records:
			var value:Variant=parsed.records[id]
			if (value is float or value is int) and is_finite(float(value)) and float(value)>0:
				records[str(id)]=float(value)

func save_progress()->void:
	var file:=FileAccess.open(save_path+".tmp",FileAccess.WRITE)
	if file==null:
		return
	file.store_string(JSON.stringify({"version":1,"credits":credits,"completed":completed,"records":records}))
	file.flush()
	file.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(save_path+".tmp"),ProjectSettings.globalize_path(save_path))
