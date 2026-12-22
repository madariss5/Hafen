extends SceneTree
# Perform the exact tyre, body-kit and lamp mesh scans once on the build
# machine, not through the graphics driver on a user's phone.

func _initialize()->void:
	call_deferred("_run")

func _points(values:Array)->Array:
	var result:Array=[]
	for p in values:
		result.append([p.x,p.y,p.z])
	return result

func _run()->void:
	var records:Dictionary={}
	for spec in Catalog.CARS:
		if not ResourceLoader.exists(spec.path,"PackedScene"):
			printerr("GEOMETRY BAKE FAILED missing ",spec.id)
			quit(1)
			return
		var car:=DriveVehicle.new()
		root.add_child(car)
		car.spec=spec
		car.premium=bool(spec.get("premium",false))
		car.mass=float(spec.mass)
		car.scan_geometry=true
		car._load_model()
		car._build_wheels()
		car._style_real_model()
		car._bind_lenses()
		car._measure_aero()
		if car.wheel_radii.size()!=4 or car.front_profile.size()!=15 or car.rear_profile.size()!=15 or car.head_positions.is_empty():
			printerr("GEOMETRY BAKE FAILED incomplete ",spec.id)
			quit(1)
			return
		var radii:Array=[]
		for r in car.wheel_radii:
			radii.append(r)
		records[spec.id]={"wheel_lift":car.wheel_lift,"wheel_radii":radii,"head_positions":_points(car.head_positions),"front_profile":_points(car.front_profile),"rear_profile":_points(car.rear_profile),"rear_deck_y":car.rear_deck_y}
		car.queue_free()
		await process_frame
	var file:=FileAccess.open(DriveVehicle.GEOMETRY_PATH,FileAccess.WRITE)
	if file==null:
		printerr("GEOMETRY BAKE FAILED cannot write")
		quit(1)
		return
	file.store_string(JSON.stringify(records))
	file.close()
	print("GEOMETRY BAKE ALL OK ",records.size())
	quit()
