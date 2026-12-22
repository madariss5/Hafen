extends SceneTree

func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var world:=HarborWorld.new()
	root.add_child(world)
	world.asphalt=StandardMaterial3D.new()
	world.asphalt_ribbon=StandardMaterial3D.new()
	world.concrete=StandardMaterial3D.new()
	world.brick=StandardMaterial3D.new()
	var button:=Button.new()
	root.add_child(button)
	var choices:=world.street_choices()
	var checked:=0
	for kind in ["road","walk","wall"]:
		if not choices.any(func(entry):return entry[0]==kind):
			continue
		await world.change_surface(kind,button)
		var material: StandardMaterial3D=world.asphalt if kind=="road" else (world.concrete if kind=="walk" else world.brick)
		if world.pending or material.albedo_texture==null or material.normal_texture==null or material.roughness_texture==null:
			printerr("SURFACE FAILED ",kind,": ",button.text)
			quit(1)
			return
		if kind=="road" and world.asphalt_ribbon.albedo_texture!=material.albedo_texture:
			printerr("SURFACE FAILED material sharing")
			quit(1)
			return
		checked+=1
	print("SURFACE ALL OK ",checked," optional categories loaded (0 permitted if upstream unavailable)")
	quit(0)
