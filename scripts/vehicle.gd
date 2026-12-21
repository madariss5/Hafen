class_name DriveVehicle
extends VehicleBody3D

var spec: Dictionary
var tune := {"engine":0, "brakes":0, "suspension":0, "turbo":0, "spoiler":0, "kit":0, "rim":0, "vinyl":0, "paint": Color("c43b2b")}
var steer_in := 0.0
var throttle_in := 0.0
var brake_in := 0.0
var handbrake := false
var reverse := false
var signal_dir := 0
var lights_on := false
var model: Node3D
var cockpit: Camera3D
var blink_l: MeshInstance3D
var blink_r: MeshInstance3D
var front_blink_l:MeshInstance3D
var front_blink_r:MeshInstance3D
var head_l: SpotLight3D
var head_r: SpotLight3D
var motor: AudioStreamPlayer
var road_sound: AudioStreamPlayer
var layers:Array[AudioStreamPlayer]=[]
var rev := 1.0
var wheel_nodes: Array[VehicleWheel3D] = []
var wheel_visuals: Array[Node3D] = []
# The physics wheel's axle/up/forward basis is reflected on some Godot backends.
# Keep the visual rig in the chassis's space with a proper rotation instead.
var wheel_rigs: Array[Node3D] = []
var wheel_from: Array[Transform3D] = []
var wheel_to: Array[Transform3D] = []
var visual_physics_frame := -1
var premium := false
var spoiler_level := -1
var body_bounds := AABB(Vector3(-0.9,0,-2.1),Vector3(1.8,1.3,4.2))

func setup(car_spec: Dictionary, saved: Dictionary) -> void:
	spec = car_spec
	premium = bool(spec.get("premium", false))
	if saved.size() > 0:
		for k in saved.keys():
			tune[k] = saved[k]
	mass = float(spec.mass)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.12, 0.04)
	_load_model()
	_build_collision()
	_build_wheels()
	if spec.get("real",false):
		_style_real_model()
	_build_lights()
	_build_interior()
	_build_audio()
	_build_shadow()
	apply_tune()
	if tune.has("painted") and bool(tune.painted):
		_paint_model()

func apply_tune() -> void:
	var engine_mul := 1.0 + 0.08 * int(tune.engine) + 0.12 * int(tune.turbo)
	var susp := 0.12 + 0.025 * int(tune.suspension)
	for w in wheel_nodes:
		w.suspension_travel = susp
		w.wheel_friction_slip = 2.5 + float(tune.suspension) * 0.22
		w.suspension_stiffness = 43.0 + float(tune.suspension) * 4.0
	set_meta("power", float(spec.power) * engine_mul)
	_fit_spoiler()
	_update_rims()

var gear_index:=0
var rpm:=850.0
var shift_time:=0.0
var load_level:=0.0
var tails:Array[MeshInstance3D]=[]
var skid:AudioStreamPlayer
const RATIOS:=[3.56,2.24,1.56,1.19,0.94,0.76]

var shadow_patch:MeshInstance3D
func _build_shadow()->void:
	var gradient:=Gradient.new()
	gradient.offsets=PackedFloat32Array([0.0,0.42,0.78,1.0])
	gradient.colors=PackedColorArray([Color(0.01,0.013,0.02,0.83),Color(0.012,0.014,0.021,0.71),Color(0.012,0.014,0.021,0.26),Color(0,0,0,0)])
	var tex:=GradientTexture2D.new()
	tex.gradient=gradient
	tex.fill=GradientTexture2D.FILL_RADIAL
	tex.fill_from=Vector2(0.5,0.5)
	tex.fill_to=Vector2(1.0,0.5)
	var shade:=StandardMaterial3D.new()
	shade.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_texture=tex
	var plane:=PlaneMesh.new()
	plane.size=Vector2(body_bounds.size.x*1.52,body_bounds.size.z*1.33)
	plane.material=shade
	shadow_patch=MeshInstance3D.new()
	shadow_patch.mesh=plane
	shadow_patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shadow_patch)
	shadow_patch.top_level=true

func _ground_shadow()->void:
	var ground:=0.0
	var count:=0
	var normal:=Vector3.ZERO
	for wheel in wheel_nodes:
		if wheel.is_in_contact():
			count+=1
			ground+=wheel.get_contact_point().y
			normal+=wheel.get_contact_normal()
	shadow_patch.visible=count>=3
	if count>=3:
		var up:=normal.normalized()
		var right:=up.cross(global_basis.z).normalized()
		if right.length_squared()<0.8:
			return
		var point:=Vector3(position.x,ground/count+0.009,position.z)
		shadow_patch.global_transform=Transform3D(Basis(right,up,right.cross(up)),point)

func drive(dt: float) -> void:
	var spd:=linear_velocity.length()
	var speed:=absf(linear_velocity.dot(global_basis.z))
	var aim:=0.59/(1+speed*speed*0.009)*steer_in*(0.68+0.32*absf(steer_in))
	steering=move_toward(steering,aim,dt*(2.45 if absf(aim)<absf(steering) else 1.65))
	load_level=move_toward(load_level,0.0 if handbrake or brake_in>0.04 else throttle_in,dt*4.8)
	shift_time=maxf(0,shift_time-dt)
	var axle:=speed*104.0
	if reverse or speed<1:
		gear_index=0
	elif shift_time<=0:
		var old:=gear_index
		var engine:=axle*float(RATIOS[gear_index])
		if engine>3300+3200*load_level and gear_index<5:
			gear_index+=1
		elif engine<1380+1040*load_level and gear_index>0:
			gear_index-=1
		if old!=gear_index:
			shift_time=0.23
	var ratio:=float(RATIOS[gear_index])
	rpm=lerpf(rpm,clampf(maxf(850+load_level*1570,axle*ratio),850,6900),1-exp(-dt*12))
	var force:=minf(float(get_meta("power"))*2.35,mass*9.3)
	var push:=force*load_level*pow(ratio/3.56,0.83)*(0.26 if shift_time>0.08 else 1.0)
	if reverse:
		push*=-0.52*clampf((11-speed)/2,0,1)
	engine_force=0.0 if handbrake or brake_in>0.04 else push*0.25
	brake=brake_in*float(spec.brake)*(1.0+0.1*int(tune.brakes))*1.45
	if handbrake:
		brake=float(spec.brake)*1.75
	if spd>0.15:
		apply_central_force(-linear_velocity.normalized()*(mass*0.13+0.42*spd*spd+mass*0.37*(1-load_level)))
	if global_basis.y.y>0.6:
		apply_torque(global_basis.z*mass*(-global_basis.x.y*5.5-angular_velocity.dot(global_basis.z)*1.6))
	_ground_shadow()
	_capture_wheel_poses()
	_update_lights()
	_update_audio()

func _build_collision() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var size := body_bounds.size
	box.size = Vector3(maxf(size.x*0.83,0.8),maxf(size.y*0.62,0.55),maxf(size.z*0.92,1.9))
	shape.shape = box
	shape.position = Vector3(0,box.size.y*0.5+0.29,0)
	add_child(shape)

func _load_model() -> void:
	if spec.has("coach"):
		model=preload("res://scripts/coachwork.gd").new().make(spec.coach=="wagon")
		add_child(model)
		body_bounds=AABB(Vector3(-0.967,0,-2.31),Vector3(1.934,1.54 if spec.coach=="wagon" else 1.43,4.62))
		return
	var path: String = spec.path
	if not ResourceLoader.exists(path):
		push_error("Missing car: " + path)
		path = str(Catalog.CARS[0].path)
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("Cannot instantiate car " + path)
		return
	model = packed.instantiate() as Node3D
	add_child(model)
	_ensure_colormap(model, path.get_base_dir()+"/Textures/colormap.png")
	var bounds := _aabb(model)
	if bounds.size.x > bounds.size.z*1.15:
		model.rotation.y = PI*0.5
	bounds = _aabb(model)
	var target := float(spec.get("length",4.5))
	if spec.id == "rgs_bus":
		target = 12.0
	elif spec.id in ["fire","rgs_fire","rgs_truck","truck","garbage","rgs_ptruck"]:
		target = 8.2
	elif spec.id=="kart":
		target = 2.2
	model.scale = Vector3.ONE*(target/maxf(bounds.size.z,0.2))*float(spec.scale)
	bounds = _aabb(model)
	model.position = Vector3(-bounds.get_center().x,-bounds.position.y,-bounds.get_center().z)
	body_bounds = _aabb(model)
	if premium:
		# Four separate detailed wheel groups, with the original geometry.
		for child in model.find_children("*","AnimationPlayer",true,false):
			(child as AnimationPlayer).stop()
		var animators := model.find_children("*","AnimationPlayer",true,false)
		for a in animators:
			a.queue_free()

func _new_wheel(center: Vector3, radius: float, front: bool) -> VehicleWheel3D:
	var wheel := VehicleWheel3D.new()
	# Subtract static spring compression from the mount. Raising the mount lowers the chassis.
	wheel.position = center+Vector3.UP*(0.24-9.81/(4.0*(43.0+4.0*int(tune.suspension)))-0.012)
	wheel.use_as_traction = true
	wheel.use_as_steering = front
	wheel.wheel_radius = radius + 0.035
	wheel.wheel_rest_length = 0.24
	wheel.suspension_travel = 0.20
	wheel.suspension_stiffness = 32.0
	wheel.suspension_max_force = mass*9.81
	wheel.damping_compression = 3.6
	wheel.damping_relaxation = 5.2
	wheel.wheel_friction_slip = 2.7
	wheel.wheel_roll_influence = 0.065
	add_child(wheel)
	wheel_nodes.append(wheel)
	return wheel

func _build_wheels() -> void:
	if premium and model:
		var names := ["WheelFrontL","WheelFrontR","WheelRearL","WheelRearR"]
		var found: Array[Node3D] = []
		for n in names:
			var node := model.find_child(n,true,false) as Node3D
			if node != null:
				found.append(node)
		if found.size() == 4:
			# The GT ships with turned and rotated wheel groups. A transformed
			# bounding box includes empty corners and overstates tyre radius.
			if spec.id=="harbor_gt" or spec.get("refined",false):
				var pivot:=to_local(found[0].global_position)
				var radius_y:=0.0
				for part in found[0].find_children("*","MeshInstance3D",true,false):
					var mi:=part as MeshInstance3D
					if not mi.mesh:
						continue
					var xf:=global_transform.affine_inverse()*mi.global_transform
					for i in range(mi.mesh.get_surface_count()):
						var points:PackedVector3Array=mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
						for p in points:
							radius_y=maxf(radius_y,absf((xf*p).y-pivot.y))
				if radius_y>0.20 and radius_y<0.7:
					model.position.y+=radius_y-pivot.y
				print("GT wheel radius=",radius_y," original pivot=",pivot.y)
			for i in range(4):
				var visual := found[i]
				var relative := global_transform.affine_inverse() * visual.global_transform
				var center := relative.origin
				# Documented wheel centers are already proper pivots in the source.
				var radius := clampf(center.y,0.24,0.7)
				var wheel := _new_wheel(center,radius,i<2)
				if spec.get("real",false):
					# Visible tires must not inherit the VehicleWheel3D reflection/scaling.
					var rig := Node3D.new()
					rig.name = names[i]+"VisualPivot"
					add_child(rig)
					rig.position=center
					visual.reparent(rig,false)
					visual.transform=Transform3D(relative.basis,Vector3.ZERO)
					wheel_rigs.append(rig)
					wheel_from.append(rig.transform)
					wheel_to.append(rig.transform)
				else:
					var correction := atan2(relative.basis.x.z,relative.basis.x.x)
					visual.reparent(wheel,false)
					visual.transform = Transform3D(Basis(Vector3.UP,correction)*relative.basis,Vector3.ZERO)
				wheel_visuals.append(visual)
			return
	var hx := clampf(body_bounds.size.x*0.40,0.45,1.4)
	var radius := clampf(body_bounds.size.y*0.22,0.27,0.50)
	var front := body_bounds.position.z+body_bounds.size.z*0.78
	var rear := body_bounds.position.z+body_bounds.size.z*0.22
	for z in [front,rear]:
		for side in [-1,1]:
			var center := Vector3(side*hx,radius,z)
			var wheel := _new_wheel(center,radius,z==front)
			var path := "res://assets/vehicles/kenney/wheel-default.glb"
			if not spec.get("district",false) and ResourceLoader.exists(path):
				var vis := (load(path) as PackedScene).instantiate() as Node3D
				wheel.add_child(vis)
				var b := _node_bounds(vis)
				vis.scale = Vector3.ONE*(radius*2.0/maxf(maxf(b.size.y,b.size.z),0.1))
				if side>0:
					vis.rotation.y=PI
				wheel_visuals.append(vis)


# Preserve the physics axle and roll, but reconstruct the third axis using a
# cross product so the mesh transform has determinant +1 even during steering.
func _wheel_pose(wheel:VehicleWheel3D)->Transform3D:
	var raw:=wheel.transform
	var axle:=raw.basis.x.normalized()
	var up:=(raw.basis.y-axle*axle.dot(raw.basis.y)).normalized()
	if axle.length_squared()<0.9 or up.length_squared()<0.9:
		return Transform3D(Basis.IDENTITY,raw.origin)
	return Transform3D(Basis(axle,up,axle.cross(up).normalized()),raw.origin)

func reset_wheel_visuals()->void:
	visual_physics_frame=-1

func _capture_wheel_poses()->void:
	if wheel_rigs.is_empty():
		return
	var frame:=Engine.get_physics_frames()
	if frame==visual_physics_frame:
		return
	for i in range(wheel_rigs.size()):
		var next:=_wheel_pose(wheel_nodes[i])
		wheel_from[i]=next if visual_physics_frame<0 else wheel_to[i]
		wheel_to[i]=next
	visual_physics_frame=frame

func _process(_dt:float)->void:
	if wheel_rigs.is_empty():
		return
	_capture_wheel_poses()
	var fraction:=clampf(Engine.get_physics_interpolation_fraction(),0.0,1.0)
	for i in range(wheel_rigs.size()):
		wheel_rigs[i].transform=wheel_from[i].interpolate_with(wheel_to[i],fraction)

func _style_real_model()->void:
	var parts:=model.find_children("*","MeshInstance3D",true,false)
	for rig in wheel_rigs:
		parts.append_array(rig.find_children("*","MeshInstance3D",true,false))
	for n in parts:
		var mesh:=n as MeshInstance3D
		if not mesh.mesh:
			continue
		# Only the player model receives this close-up LOD bias.
		mesh.lod_bias=8.0
		for i in range(mesh.mesh.get_surface_count()):
			var src:=mesh.get_active_material(i) as StandardMaterial3D
			if not src:
				continue
			var mat:=src.duplicate() as StandardMaterial3D
			mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			var key:=mat.resource_name.to_lower()
			if "paint 1" in key or "paint_1" in key:
				mat.metallic=0.46
				mat.roughness=0.24
				mat.clearcoat_enabled=true
				mat.clearcoat=0.9
				mat.clearcoat_roughness=0.12
			elif "tire rubber" in key or (spec.id=="nissan_gtr" and key=="material__6"):
				mat.metallic=0.0
				mat.roughness=0.82
			mesh.set_surface_override_material(i,mat)

func _node_bounds(node: Node3D) -> AABB:
	var inverse := node.global_transform.affine_inverse()
	var boxes: Array[AABB] = []
	for n in node.find_children("*","MeshInstance3D",true,false):
		var mi := n as MeshInstance3D
		boxes.append(inverse * mi.global_transform * mi.get_aabb())
	if boxes.is_empty():
		return AABB(Vector3.ZERO,Vector3.ONE)
	var result := boxes[0]
	for b in boxes:
		result=result.merge(b)
	return result

var rear_leds:Array[StandardMaterial3D]=[]
var reverse_leds:Array[StandardMaterial3D]=[]
var head_positions:Array[Vector3]=[]
var front_leds:Array[StandardMaterial3D]=[]
var indicator_left:Array[StandardMaterial3D]=[]
var indicator_right:Array[StandardMaterial3D]=[]
var rear_turn_left:Array[StandardMaterial3D]=[]
var rear_turn_right:Array[StandardMaterial3D]=[]
var signal_click:AudioStreamPlayer
var blink_was_on:=false
var sample_rpms:Array=[]
var sound_mix:Array[float]=[]
var shift_sound:AudioStreamPlayer
var last_audio_gear:=0

func _bind_lenses()->void:
	for child in model.find_children("*","MeshInstance3D",true,false):
		var mi:=child as MeshInstance3D
		if not mi.mesh:
			continue
		for i in range(mi.mesh.get_surface_count()):
			var mat:=mi.get_active_material(i) as StandardMaterial3D
			if not mat:
				continue
			var key:=mat.resource_name.to_lower()
			if "brakelight" in key or "headlight" in key or "indicatorl" in key or "indicatorr" in key or "reverselight" in key:
				var lens:=mat.duplicate() as StandardMaterial3D
				lens.emission_enabled=true
				if "indicatorl" in key or "indicatorr" in key:
					lens.emission=Color("ff9c18")
					lens.emission_energy_multiplier=0.0
					if "indicatorl" in key:
						indicator_left.append(lens)
					else:
						indicator_right.append(lens)
				elif "reverselight" in key:
					lens.emission=Color("f7f6ec")
					reverse_leds.append(lens)
				elif "brakelight" in key:
					lens.emission=Color("ff1606")
					rear_leds.append(lens)
					if "turnl" in key:
						rear_turn_left.append(lens)
					elif "turnr" in key:
						rear_turn_right.append(lens)
				else:
					lens.emission=Color("d9efff")
					front_leds.append(lens)
					var vertices:PackedVector3Array=mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
					var sum_l:=Vector3.ZERO
					var sum_r:=Vector3.ZERO
					var num_l:=0
					var num_r:=0
					for v in vertices:
						var at:=to_local(mi.to_global(v))
						if at.z<0:
							continue
						if at.x>0:
							sum_l+=at
							num_l+=1
						else:
							sum_r+=at
							num_r+=1
					if num_l>0:
						head_positions.append(sum_l/num_l)
					if num_r>0:
						head_positions.append(sum_r/num_r)
				mi.set_surface_override_material(i,lens)
	print("Lens groups ",rear_leds.size()," / ",front_leds.size())

func _build_lights() -> void:
	var rear := body_bounds.position.z
	var front := body_bounds.end.z
	var side := body_bounds.size.x*0.34
	var lens_y:=body_bounds.size.y*0.49
	blink_l = _lamp(Vector3(side,lens_y,rear-0.019),Color("b66b13"))
	blink_r = _lamp(Vector3(-side,lens_y,rear-0.019),Color("b66b13"))
	for lamp in [blink_l,blink_r]:
		lamp.scale=Vector3(0.66,0.29,0.45)
	if not spec.get("refined",false):
		front_blink_l=_lamp(Vector3(side,lens_y,front+0.013),Color("b66b13"))
		front_blink_r=_lamp(Vector3(-side,lens_y,front+0.013),Color("b66b13"))
		for lamp in [front_blink_l,front_blink_r]:
			lamp.scale=Vector3(0.66,0.29,0.45)
	if premium:
		_bind_lenses()
	if spec.get("refined",false):
		# No floating marker boxes on the detailed cars. Bind their own lenses.
		blink_l.visible=false
		blink_r.visible=false
	for sign_x in [-1,1]:
		if not rear_leds.is_empty():
			break
		var light:=_lamp(Vector3(sign_x*side*0.85,body_bounds.size.y*0.47,rear-0.014),Color("e1110e"))
		light.scale=Vector3(body_bounds.size.x*0.72,0.47,0.55)
		var bezel:=_lamp(light.position+Vector3.BACK*0.015,Color("270f14"))
		bezel.scale=Vector3(light.scale.x+0.28,1.32,0.42)
		var strip:=_lamp(light.position+Vector3.UP*0.036,Color("ff3731"))
		strip.scale=Vector3(light.scale.x,0.13,0.51)
		tails.append(strip)
		tails.append(light)
	if not spec.get("real",false):
		_build_generic_plate(rear)
	# The original vehicle carries its own plate housing, no floating blocks.
	_build_headlight_projectors(side,front)
	skid=AudioStreamPlayer.new()
	skid.stream=AudioBank.stream("skid")
	skid.volume_db=-70
	add_child(skid)
	skid.play()


func _build_generic_plate(rear:float)->void:
	var plate:=Label3D.new()
	plate.text="HH • %04d"%(1000+absi(str(spec.id).hash())%8999)
	plate.rotation.y=PI
	plate.position=Vector3(0,body_bounds.size.y*0.36,rear-0.026)
	if spec.has("coach"):
		plate.position=Vector3(0,0.555,rear-0.077)
		var mount:=_lamp(plate.position+Vector3.BACK*0.043,Color("111820"))
		mount.scale=Vector3(2.62,1.98,1.7)
		for edge in [-1,1]:
			var screw:=_lamp(plate.position+Vector3(0.196*edge,0,-0.002),Color("2a3339"))
			screw.scale=Vector3(0.035,0.092,0.05)
	if spec.get("refined",false):
		plate.position=Vector3(0,0.49,rear-0.037)
	plate.font_size=42
	plate.pixel_size=0.00214
	plate.outline_size=0
	plate.modulate=Color("111820")
	var base:=_lamp(plate.position+Vector3.BACK*0.012,Color("d4dbdf"))
	base.scale=Vector3(2.42,1.63,0.38)
	var band:=_lamp(plate.position+Vector3(0.237,0,0.001),Color("133775"))
	band.scale=Vector3(0.22,1.60,0.11)
	add_child(plate)

func _build_headlight_projectors(side:float,front:float)->void:
	head_l = SpotLight3D.new()
	head_r = SpotLight3D.new()
	for pair in [[head_l,side],[head_r,-side]]:
		var lamp: SpotLight3D = pair[0]
		lamp.position = Vector3(pair[1],0.66,front+0.025)
		for point in head_positions:
			if signf(point.x)==signf(float(pair[1])):
				lamp.position=point+Vector3(0,0,0.12)
				break
		lamp.rotation_degrees = Vector3(-6,180,0)
		lamp.spot_range = 42.0
		lamp.spot_angle = 33.0
		lamp.light_energy = 0.0
		lamp.light_color = Color("fff1dc")
		add_child(lamp)

func _lamp(pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.22, 0.08, 0.04)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.2
	mesh.material_override = mat
	mesh.position = pos
	add_child(mesh)
	return mesh

func _build_interior() -> void:
	if spec.get("district",false) or spec.has("coach"):
		cockpit=Camera3D.new()
		cockpit.position=Vector3(0,body_bounds.size.y+0.12,0.3)
		cockpit.rotation.y=PI
		add_child(cockpit)
		return
	if premium:
		cockpit = Camera3D.new()
		cockpit.position = Vector3(0.39,1.07,0.13)
		cockpit.rotation.y = PI
		cockpit.fov = 77.0
		add_child(cockpit)
		return
	var cabin := Node3D.new()
	cabin.name = "Interior"
	add_child(cabin)
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color("2a2420")
	leather.roughness = 0.7
	var dash := MeshInstance3D.new()
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(1.35, 0.28, 0.42)
	dash.mesh = dash_mesh
	dash.material_override = leather
	dash.position = Vector3(0, 0.78, 0.55)
	cabin.add_child(dash)
	var wheel := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.13
	torus.outer_radius = 0.18
	wheel.mesh = torus
	wheel.material_override = leather
	wheel.position = Vector3(-0.32, 0.92, 0.38)
	wheel.rotation_degrees = Vector3(68, 0, 0)
	cabin.add_child(wheel)
	for x in [-0.32, 0.32]:
		var seat := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.46, 0.16, 0.48)
		seat.mesh = sm
		seat.material_override = leather
		seat.position = Vector3(x, 0.48, -0.05)
		cabin.add_child(seat)
		var back := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.46, 0.52, 0.12)
		back.mesh = bm
		back.material_override = leather
		back.position = Vector3(x, 0.78, -0.28)
		cabin.add_child(back)
	cockpit = Camera3D.new()
	cockpit.position = Vector3(-0.32, 1.12, 0.12)
	cockpit.rotation.y = PI
	cockpit.fov = 68.0
	cockpit.current = false
	add_child(cockpit)

func _build_audio() -> void:
	var bank:String = str({"v8":"v8","v6":"six","diesel":"diesel","i4t":"four","i4":"four","rotary":"four","i6":"six"}.get(spec.sound,"six"))
	sample_rpms=[800.0,1000.0,2000.0,3000.0,4000.0,5000.0] if bank=="diesel" else [1000.0,2000.0,3000.0,4000.0,5000.0,6000.0]
	for i in range(6):
		var player:=AudioStreamPlayer.new()
		var wav:=load("res://assets/audio/engines/%s_%d.wav"%[bank,i]) as AudioStreamWAV
		wav.loop_mode=AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin=0
		wav.loop_end=roundi(wav.get_length()*wav.mix_rate)
		player.stream=wav
		player.volume_db=-65
		add_child(player)
		player.play()
		layers.append(player)
		sound_mix.append(0.0)
	motor=layers[0]
	road_sound=AudioStreamPlayer.new()
	road_sound.stream=AudioBank.stream("road")
	road_sound.volume_db=-65
	add_child(road_sound)
	road_sound.play()
	signal_click=AudioStreamPlayer.new()
	signal_click.stream=AudioBank.stream("click")
	signal_click.volume_db=-19
	add_child(signal_click)
	shift_sound=AudioStreamPlayer.new()
	shift_sound.stream=AudioBank.stream("shift")
	shift_sound.volume_db=-21
	add_child(shift_sound)

func _ensure_colormap(node: Node, path: String) -> void:
	if not ResourceLoader.exists(path):
		return
	var tex: Texture2D = load(path)
	var stack: Array = [node]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var mat := mi.get_active_material(0)
			if mat is StandardMaterial3D and (mat as StandardMaterial3D).albedo_texture == null:
				var copy: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
				copy.albedo_texture = tex
				mi.material_override = copy
		for c in n.get_children():
			stack.append(c)

func _paint_model() -> void:
	if model == null:
		return
	var paint: Color = tune.paint if tune.paint is Color else Color.from_string(str(tune.paint),Color("c43b2b"))
	_paint_recursive(model, paint)

func _paint_recursive(node: Node, paint: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			for i in range(mi.mesh.get_surface_count()):
				var src := mi.get_active_material(i) as StandardMaterial3D
				if src == null:
					continue
				var n := (str(mi.name)+" "+src.resource_name).to_lower()
				var is_paint := ("paint 1" in n or "paint_1" in n) if premium else not ("wheel" in n or "tire" in n or "glass" in n or "window" in n or "light" in n)
				if is_paint:
					var mat := src.duplicate() as StandardMaterial3D
					mat.albedo_color=paint
					mat.metallic=0.48
					mat.roughness=0.26
					mat.clearcoat_enabled=true
					mat.clearcoat=0.92
					mat.clearcoat_roughness=0.14
					mi.set_surface_override_material(i,mat)
	for child in node.get_children():
		_paint_recursive(child,paint)

func _update_rims() -> void:
	if not premium:
		return
	var level := int(tune.rim)
	var colors := [Color("c5c6c7"),Color("20242a"),Color("b19a67"),Color("747e89")]
	for wheel in wheel_visuals:
		for n in wheel.find_children("*","MeshInstance3D",true,false):
			var mi := n as MeshInstance3D
			if mi.mesh==null:
				continue
			for i in range(mi.mesh.get_surface_count()):
				var source := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if source and ("rim" in source.resource_name.to_lower() or "rim" in str(mi.name).to_lower()):
					if level==0:
						if spec.get("real",false):
							var original := source.duplicate() as StandardMaterial3D
							original.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
							mi.set_surface_override_material(i,original)
						else:
							mi.set_surface_override_material(i,null)
						continue
					var mat := source.duplicate() as StandardMaterial3D
					mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					mat.albedo_color=colors[clampi(level,0,3)]
					mat.metallic=0.87
					mat.roughness=0.25
					mi.set_surface_override_material(i,mat)

func _fit_spoiler() -> void:
	var level := int(tune.spoiler)
	if spoiler_level==level:
		return
	spoiler_level=level
	var existing := get_node_or_null("Spoiler")
	if existing:
		remove_child(existing)
		existing.queue_free()
	if level<=0 or spec.get("real",false):
		return
	var spoiler := Node3D.new()
	spoiler.name="Spoiler"
	add_child(spoiler)
	var y := body_bounds.size.y*0.74
	var z := body_bounds.position.z+0.27
	spoiler.position=Vector3(0,y,z)
	var mat := StandardMaterial3D.new()
	mat.albedo_color=Color("20282d")
	mat.metallic=0.65
	mat.roughness=0.3
	var width := body_bounds.size.x*0.8
	for side in [-1,1]:
		_spoiler_piece(spoiler,Vector3(side*width*0.32,0.11+0.035*level,0),Vector3(0.07,0.22+0.07*level,0.29),mat)
		_spoiler_piece(spoiler,Vector3(side*width*0.52,0.30+0.07*level,0),Vector3(0.04,0.22,0.44),mat)
	var blade := _spoiler_piece(spoiler,Vector3(0,0.25+0.07*level,0),Vector3(width,0.055,0.43),mat)
	blade.rotation.x=-0.13

func _spoiler_piece(parent: Node3D,pos: Vector3,size: Vector3,mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size=size
	mi.mesh=mesh
	mi.material_override=mat
	parent.add_child(mi)
	mi.position=pos
	return mi

func _update_lights() -> void:
	for lens in rear_leds:
		lens.emission_energy_multiplier=5.5 if brake_in>0.04 or handbrake else (1.95 if lights_on else 0.79)
	for lens in reverse_leds:
		lens.emission_energy_multiplier=3.0 if reverse else 0.0
	for lens in front_leds:
		lens.emission_energy_multiplier=5.8 if lights_on else 0.58
	for lamp in tails:
		(lamp.material_override as StandardMaterial3D).emission_energy_multiplier=4.0 if brake_in>0.04 or handbrake else (1.1 if lights_on else 0.28)
	var blink := Time.get_ticks_msec() % 800 < 400
	var left_on:=signal_dir<0 and blink
	var right_on:=signal_dir>0 and blink
	if front_blink_l:
		_set_blink(front_blink_l,left_on)
		_set_blink(front_blink_r,right_on)
	if indicator_left.is_empty() and not spec.get("refined",false):
		_set_blink(blink_l,left_on)
	if indicator_right.is_empty() and not spec.get("refined",false):
		_set_blink(blink_r,right_on)
	for lens in indicator_left:
		lens.emission_energy_multiplier=4.2 if left_on else 0.04
	for lens in indicator_right:
		lens.emission_energy_multiplier=4.2 if right_on else 0.04
	if signal_dir<0:
		for lens in rear_turn_left:
			lens.emission_energy_multiplier=5.0 if left_on else 0.05
	if signal_dir>0:
		for lens in rear_turn_right:
			lens.emission_energy_multiplier=5.0 if right_on else 0.05
	var active:=left_on or right_on
	if signal_dir!=0 and blink!=blink_was_on and signal_click:
		signal_click.pitch_scale=1.10 if active else 0.86
		signal_click.play()
	blink_was_on=blink
	var energy := 4.5 if lights_on else 0.0
	head_l.light_energy = energy
	head_r.light_energy = energy

func _set_blink(mesh: MeshInstance3D, on: bool) -> void:
	mesh.visible=on
	var mat := mesh.material_override as StandardMaterial3D
	mat.emission_energy_multiplier = 3.8 if on else 0.02

func _update_audio() -> void:
	if motor == null:
		return
	var spd := linear_velocity.length()
	var target:=maxf(790.0,rpm)
	if str(spec.sound)=="diesel":
		target=clampf(800+(rpm-850)*0.66,800,5100)
	var low:=0
	while low<4 and target>float(sample_rpms[low+1]):
		low+=1
	var upper:=low+1
	var blend:=clampf(inverse_lerp(sample_rpms[low],sample_rpms[upper],target),0,1)
	var gain:=(0.24+0.74*pow(load_level,0.7))*(0.46 if shift_time>0.09 else 1.0)
	for i in range(layers.size()):
		var weight:float=0.0
		if i==low:
			weight=cos(blend*PI*0.5)
		elif i==upper:
			weight=sin(blend*PI*0.5)
		sound_mix[i]=lerpf(sound_mix[i],weight*gain,0.24)
		layers[i].pitch_scale=clampf(target/sample_rpms[i],0.66,1.56)
		layers[i].volume_db=linear_to_db(maxf(0.0001,sound_mix[i]))
	if last_audio_gear!=gear_index:
		if spd>2 and shift_sound:
			shift_sound.play()
		last_audio_gear=gear_index
	var strain:=maxf(absf(linear_velocity.dot(global_basis.x))*0.32,absf(angular_velocity.y)*spd/13.0)
	skid.volume_db=linear_to_db(maxf(0.0002,clampf(strain-0.61,0,1)*0.26))
	skid.pitch_scale=0.88+minf(spd,40)*0.009
	road_sound.pitch_scale=clampf(0.64+spd*0.019,0.7,1.6)
	road_sound.volume_db=lerpf(-56,-22,clampf(spd/30,0,1))

func _aabb(node: Node) -> AABB:
	var boxes: Array[AABB] = []
	_collect(node, Transform3D.IDENTITY, boxes)
	if boxes.is_empty():
		return AABB(Vector3(-1, 0, -2), Vector3(2, 1.4, 4))
	var merged := boxes[0]
	for i in range(1, boxes.size()):
		merged = merged.merge(boxes[i])
	return merged

func _collect(node: Node, xf: Transform3D, boxes: Array[AABB]) -> void:
	var next := xf
	if node is Node3D and node != model:
		next = xf * (node as Node3D).transform
	elif node == model:
		next = (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		boxes.append(next * (node as MeshInstance3D).get_aabb())
	for child in node.get_children():
		_collect(child, next, boxes)

func _exit_tree()->void:
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()
			child.stream=null
	layers.clear()

