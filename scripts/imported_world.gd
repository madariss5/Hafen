class_name ImportedWorld
extends HarborWorld
## Adapter for actual verified tile packs. No invented city geometry.

const PACK_PATH:="res://assets/world/combined/manifest.json"
const REQUIRED_REGIONS:=["Town01","Town02","Town03","Town04","Town05","Town06",
	"Town07","Town10","Town12","Town13","Town15"]
var streamer:WorldTileStream
var roads:Array[PackedVector3Array]=[]
var map_bounds:=Rect2()
var initial_pose:=Transform3D.IDENTITY
var loaded:=false
var load_error:=""
var minimum_elevation:=0.0

func prepare_from_file(path:String=PACK_PATH,strict:=true)->bool:
	if not FileAccess.file_exists(path):
		load_error="Kartenpaket fehlt"
		return false
	var raw:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not raw is Dictionary:
		load_error="Kartenmanifest ungültig"
		return false
	return prepare(raw,strict)

func _vec(value:Variant)->Vector3:
	if not value is Array or value.size()!=3:
		return Vector3.INF
	for v in value:
		if not (v is float or v is int) or not is_finite(float(v)):
			return Vector3.INF
	return Vector3(float(value[0]),float(value[1]),float(value[2]))

func prepare(pack:Dictionary,strict:=true)->bool:
	if streamer!=null:
		return false
	if not pack.get("provenance") is Array or not pack.get("roads") is Array or not pack.get("landmarks") is Array:
		load_error="Straßen, Ziele oder Herkunft fehlen"
		return false
	var regions:Dictionary={}
	for value in pack.provenance:
		if not value is Dictionary or str(value.get("id","")).is_empty() or str(value.get("license","")).is_empty() or str(value.get("source_url","")).is_empty() or str(value.get("credit","")).is_empty():
			load_error="Fehlende Herkunftsangaben"
			return false
		regions[str(value.id)]=true
	if strict:
		for id in REQUIRED_REGIONS:
			if not regions.has(id):
				load_error="Fehlende Stadt: "+id
				return false
	var road_regions:Dictionary={}
	var place_regions:Dictionary={}
	var parsed_roads:Array[PackedVector3Array]=[]
	var parsed_map:Array[PackedVector2Array]=[]
	var low:=INF
	for value in pack.roads:
		if not value is Dictionary or not value.get("points") is Array or value.points.size()<2:
			load_error="Ungültige Straße"
			return false
		var points:=PackedVector3Array()
		var line:=PackedVector2Array()
		for coord in value.points:
			var p:=_vec(coord)
			if not p.is_finite():
				load_error="Ungültige Straßenkoordinate"
				return false
			if not points.is_empty() and points[-1].distance_squared_to(p)<0.0001:
				continue
			points.append(p)
			line.append(Vector2(p.x,p.z))
			low=minf(low,p.y)
		if points.size()<2:
			continue
		parsed_roads.append(points)
		parsed_map.append(line)
		road_regions[str(value.get("region",""))]=true
	if parsed_roads.is_empty():
		load_error="Straßennetz leer"
		return false
	var parsed_places:Array[Dictionary]=[]
	for value in pack.landmarks:
		if not value is Dictionary:
			load_error="Ungültiges Ziel"
			return false
		var p:=_vec(value.get("position"))
		var name_:String=str(value.get("name",""))
		var yaw:=deg_to_rad(float(value.get("yaw_deg",0)))
		if not p.is_finite() or name_.is_empty() or not is_finite(yaw):
			load_error="Ungültiger Zielpunkt"
			return false
		parsed_places.append({"name":name_,"point":Vector2(p.x,p.z),"yaw":yaw,"position":p})
		place_regions[str(value.get("region",""))]=true
		low=minf(low,p.y)
	if parsed_places.is_empty():
		load_error="Kein Startpunkt"
		return false
	var candidate:=WorldTileStream.new()
	if not candidate.configure(pack):
		candidate.free()
		load_error="Kartenteile fehlen oder sind ungültig"
		return false
	if strict:
		var tile_regions:Dictionary={}
		for t in candidate.tiles:
			tile_regions[str(t.id).get_slice("/",0)]=true
		for id in REQUIRED_REGIONS:
			if not tile_regions.has(id) or not road_regions.has(id) or not place_regions.has(id):
				candidate.free()
				load_error="Unvollständige Stadt: "+id
				return false
	for place in parsed_places:
		if not candidate.contains(place.point):
			candidate.free()
			load_error="Ziel liegt außerhalb der Karte"
			return false
	var bounds:Rect2=candidate.tiles[0].rect
	for t in candidate.tiles:
		bounds=bounds.merge(t.rect)
	streamer=candidate
	add_child(streamer)
	roads=parsed_roads
	map_lines=parsed_map
	landmarks=parsed_places
	map_bounds=bounds
	minimum_elevation=low
	# Parking goals are separate from a road spawn. Do not invent parking bays.
	park_spots.clear()
	for value in pack.get("parking_spots",[]):
		var p:=_vec(value)
		if p.is_finite() and streamer.contains(Vector2(p.x,p.z)):
			park_spots.append(p)
	return true

func build(stream:=false,progress:=Callable())->void:
	if loaded:
		return
	if streamer==null:
		load_error="Kartenpaket nicht vorbereitet"
		return
	if progress.is_valid():
		progress.call("Kartenkacheln")
	var result:Dictionary=await prepare_destination(0)
	if not result.get("ok",false):
		load_error=str(result.get("error","Startpunkt nicht verfügbar"))
		return
	initial_pose=result.pose
	loaded=true

func prepare_destination(index:int,exclude:Array[RID]=[])->Dictionary:
	if index<0 or index>=landmarks.size():
		return {"ok":false,"error":"Ziel unbekannt"}
	var info:Dictionary=landmarks[index]
	if not await streamer.warm_start_async(info.point):
		return {"ok":false,"error":"Kartenteile konnten nicht geladen werden"}
	return await _ground_pose(info.position,float(info.yaw),exclude)

func prepare_location(pose:Transform3D,exclude:Array[RID]=[])->Dictionary:
	var p:=pose.origin
	if not await streamer.warm_start_async(Vector2(p.x,p.z)):
		return {"ok":false,"error":"Kartenteile konnten nicht geladen werden"}
	return await _ground_pose(p,pose.basis.get_euler().y,exclude)

func _ground_pose(p:Vector3,yaw:float,exclude:Array[RID])->Dictionary:
	# Two simulation frames make newly added collision shapes queryable.
	await get_tree().physics_frame
	await get_tree().physics_frame
	var query:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*2.0,p-Vector3.UP*3.0,1,exclude)
	var hit:=get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not hit.collider is StaticBody3D or not streamer.is_ancestor_of(hit.collider) or hit.normal.y<0.65:
		return {"ok":false,"error":"Keine befahrbare Kollision am Ziel"}
	return {"ok":true,"pose":Transform3D(Basis(Vector3.UP,yaw),Vector3(p.x,hit.position.y+0.40,p.z))}

func stream_tick(anchor:Vector3,dt:float)->void:
	if loaded:
		streamer.tick(Vector2(anchor.x,anchor.z),dt)

func outside(p:Vector3)->bool:
	return p.y<minimum_elevation-65.0 or not streamer.contains(Vector2(p.x,p.z))

func lights(anchor:Vector3,night:bool)->void:
	night_active=night

func tick_signals(dt:float)->void:
	pass

func street_choices()->Array:
	return []

func change_surface(kind:String,button:Button)->void:
	pass
