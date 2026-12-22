extends SceneTree
# Import a reviewed visual scene and its separately simplified collision
# scene. Bake into a static Godot tile without copying its landscape into RAM
# all at once. Input assets must already be imported by the Godot editor.

func _initialize()->void:
	call_deferred("_run")

func _fail(reason:String)->void:
	printerr("WORLD TILE BAKE FAILED: ",reason)
	quit(1)

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3:
		_fail("usage: -- visual.glb collision.glb output.tscn")
		return
	for p in args:
		if not p.begins_with("res://assets/world/") or ".." in p:
			_fail("all files must remain under res://assets/world/")
			return
	var output:String=args[2]
	if not output.ends_with(".tscn") or FileAccess.file_exists(output):
		_fail("output must be a new .tscn")
		return
	var visual:=ResourceLoader.load(args[0],"PackedScene") as PackedScene
	var collision:=ResourceLoader.load(args[1],"PackedScene") as PackedScene
	if visual==null or collision==null:
		_fail("source scenes not imported")
		return
	var tile:=Node3D.new()
	tile.name="ReviewedWorldTile"
	var model:=visual.instantiate() as Node3D
	var source:=collision.instantiate() as Node3D
	if model==null or source==null:
		_fail("3D scenes required")
		return
	tile.add_child(model)
	model.owner=tile
	model.name="Visual"
	var body:=StaticBody3D.new()
	body.name="WorldCollision"
	tile.add_child(body)
	body.owner=tile
	_add_collision(source,Transform3D.IDENTITY,body,tile)
	source.free()
	if body.get_child_count()==0:
		tile.free()
		_fail("empty collision scene")
		return
	var packed:=PackedScene.new()
	var result:=packed.pack(tile)
	if result==OK:
		result=ResourceSaver.save(packed,output)
	var count:=body.get_child_count()
	tile.free()
	if result!=OK:
		_fail("save error "+str(result))
		return
	print("WORLD TILE BAKE OK: ",output," / ",count," collision meshes")
	quit(0)

func _add_collision(node:Node,previous:Transform3D,body:StaticBody3D,owner:Node3D)->void:
	var here:=previous
	if node is Node3D:
		here=previous*(node as Node3D).transform
	if node is MeshInstance3D:
		var mesh:Mesh=(node as MeshInstance3D).mesh
		if mesh and mesh.get_faces().size()>=3:
			var shape:=CollisionShape3D.new()
			shape.shape=mesh.create_trimesh_shape()
			if shape.shape:
				shape.transform=here
				body.add_child(shape)
				shape.owner=owner
			else:
				shape.free()
	for child in node.get_children():
		_add_collision(child,here,body,owner)
