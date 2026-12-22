class_name WorldTileStream
extends Node3D
## Runtime for reviewed, pre-exported map tile scenes. No procedural substitute.
## Tiles are authored in metres, with collision already baked into each scene.

const MAX_PENDING:=2
const MAX_ACTIVE:=32
const LOAD_RADIUS:=550.0
const UNLOAD_RADIUS:=850.0
const PERIOD:=0.12

var tiles:Array[Dictionary]=[]
var active:Dictionary={}
var pending:Dictionary={}
var failed:Dictionary={}
var anchor:=Vector2.ZERO
var countdown:=0.0
var enabled:=false

func configure(pack:Dictionary)->bool:
	if enabled or not active.is_empty() or not pending.is_empty():
		return false
	if int(pack.get("version",0))!=1 or not pack.get("tiles") is Array:
		return false
	var seen:Dictionary={}
	var paths:Dictionary={}
	var checked:Array[Dictionary]=[]
	for value in pack.tiles:
		if not value is Dictionary:
			return false
		var t:Dictionary=value
		var id:String=str(t.get("id",""))
		var path:String=str(t.get("scene",""))
		var o:Variant=t.get("origin")
		var bounds:Variant=t.get("bounds")
		if id.is_empty() or seen.has(id) or paths.has(path) or not path.begins_with("res://") or not path.ends_with(".tscn"):
			return false
		if not ResourceLoader.exists(path,"PackedScene") or not o is Array or o.size()!=3 or not bounds is Array or bounds.size()!=4:
			return false
		var origin:=Vector3(float(o[0]),float(o[1]),float(o[2]))
		var rect:=Rect2(Vector2(float(bounds[0]),float(bounds[1])),Vector2(float(bounds[2])-float(bounds[0]),float(bounds[3])-float(bounds[1])))
		var yaw:=deg_to_rad(float(t.get("yaw_deg",0.0)))
		if not origin.is_finite() or not rect.is_finite() or rect.size.x<=0 or rect.size.y<=0 or not is_finite(yaw):
			return false
		seen[id]=true
		paths[path]=true
		checked.append({"id":id,"path":path,"origin":origin,"rect":rect,"yaw":yaw})
	if checked.is_empty():
		return false
	tiles=checked
	failed.clear()
	return true

func distance_to_tile(at:Vector2,t:Dictionary)->float:
	var rect:Rect2=t.rect
	return at.distance_to(at.clamp(rect.position,rect.end))

func _near(at:Vector2,radius:float)->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	for t in tiles:
		var distance:=distance_to_tile(at,t)
		if distance<=radius:
			result.append({"tile":t,"distance":distance})
	result.sort_custom(func(a,b):return a.distance<b.distance)
	return result

func contains(at:Vector2)->bool:
	for t in tiles:
		if distance_to_tile(at,t)<=0.01:
			return true
	return false

func _install(tile:Dictionary,scene:PackedScene)->bool:
	if scene==null:
		return false
	var raw:=scene.instantiate()
	var node:=raw as Node3D
	if node==null:
		raw.free()
		return false
	var collision:=false
	for body in node.find_children("*","StaticBody3D",true,false):
		for child in body.find_children("*","CollisionShape3D",true,false):
			var shape:=child as CollisionShape3D
			if shape.shape and not shape.disabled:
				collision=true
				break
		if collision:
			break
	if not collision:
		node.free()
		return false
	node.position=tile.origin
	node.rotation.y=tile.yaw
	add_child(node)
	active[tile.id]=node
	return true

## Called before releasing the player at a spawn/fast-travel position.
## Keep the vehicle frozen until this succeeds and a physics frame has elapsed.
func warm_start(at:Vector2)->bool:
	if not contains(at):
		return false
	var wanted:=_near(at,LOAD_RADIUS)
	if wanted.size()>MAX_ACTIVE:
		push_error("World pack has too many overlapping tiles at spawn")
		return false
	anchor=at
	# A fast-travel event must not carry distant collision into its new zone.
	var wanted_ids:Dictionary={}
	for entry in wanted:
		wanted_ids[entry.tile.id]=true
	for id in active.keys():
		if not wanted_ids.has(id):
			active[id].queue_free()
			active.erase(id)
	var ok:=true
	for entry in wanted:
		var tile:Dictionary=entry.tile
		if active.has(tile.id):
			continue
		var scene:PackedScene
		if pending.has(tile.id):
			scene=ResourceLoader.load_threaded_get(tile.path) as PackedScene
			pending.erase(tile.id)
		else:
			scene=ResourceLoader.load(tile.path,"PackedScene") as PackedScene
		if not _install(tile,scene):
			failed[tile.id]=true
			ok=false
	enabled=ok
	return ok

func tick(at:Vector2,dt:float)->void:
	if not enabled:
		return
	anchor=at
	# At most one scene is instantiated each update, even if IO finishes in a batch.
	for id in pending.keys():
		var tile:Dictionary=pending[id]
		var status:=ResourceLoader.load_threaded_get_status(tile.path)
		if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		pending.erase(id)
		if status==ResourceLoader.THREAD_LOAD_LOADED:
			var scene:=ResourceLoader.load_threaded_get(tile.path) as PackedScene
			if distance_to_tile(anchor,tile)<=UNLOAD_RADIUS and active.size()<MAX_ACTIVE:
				if not _install(tile,scene):
					failed[id]=true
		else:
			failed[id]=true
		break
	countdown-=dt
	if countdown>0:
		return
	countdown=PERIOD
	var candidates:=_near(anchor,LOAD_RADIUS)
	for t in tiles:
		if active.has(t.id) and distance_to_tile(anchor,t)>UNLOAD_RADIUS:
			active[t.id].queue_free()
			active.erase(t.id)
	for entry in candidates:
		if pending.size()>=MAX_PENDING or active.size()+pending.size()>=MAX_ACTIVE:
			break
		var tile:Dictionary=entry.tile
		if active.has(tile.id) or pending.has(tile.id) or failed.has(tile.id):
			continue
		var err:=ResourceLoader.load_threaded_request(tile.path,"PackedScene",false)
		if err==OK:
			pending[tile.id]=tile
		else:
			failed[tile.id]=true

func ready_at(at:Vector2)->bool:
	var found:=false
	for t in tiles:
		if distance_to_tile(at,t)<=0.01:
			found=true
			if not active.has(t.id):
				return false
	return found
