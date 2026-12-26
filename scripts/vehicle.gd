class_name DriveVehicle
extends VehicleBody3D

var spec: Dictionary
var tune := TuningData.DEFAULTS.duplicate(true)
var performance:Dictionary={}
var active_audio_bank:=""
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
var wheel_centers:Array[Vector3]=[]
var wheel_radii:Array[float]=[]
var wheel_widths:Array[float]=[]
var custom_wheels:Array[Node3D]=[]
var brake_frames:Array[Node3D]=[]
var parts_root:Node3D
var appearance_signature:=""
var wheel_signature:=""
var aero_signature:=""
var front_profile:Array=[]
var rear_profile:Array=[]
var rear_deck_y:=0.8
var showcase:=false
var dyno_time:=0.0
var dyno_enabled:=false
var showcase_floor:=Vector3.ZERO
var premium := false
var spoiler_level := -1
var body_bounds := AABB(Vector3(-0.9,0,-2.1),Vector3(1.8,1.3,4.2))

func setup(car_spec: Dictionary, saved: Dictionary) -> void:
	spec = car_spec
	premium = bool(spec.get("premium", false))
	tune=TuningData.normalize(saved)
	performance=TuningData.performance(spec,tune)
	mass = float(spec.mass)
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.12, 0.04)
	_load_model()
	_build_collision()
	_build_wheels()
	if wheel_nodes.size()==4:
		wheelbase=maxf(1.0,absf(wheel_nodes[0].position.z-wheel_nodes[2].position.z))
	if spec.get("real",false):
		_style_real_model()
	_build_lights()
	_build_interior()
	_build_audio()
	_build_shadow()
	apply_tune()
	if not spec.get("real",false) and tune.painted:
		_paint_model()

func apply_tune() -> void:
	last_light_state=-1
	tune=TuningData.normalize(tune)
	performance=TuningData.performance(spec,tune)
	mass=performance.mass
	drive_layout=int(spec.get("stock_drive",3)) if int(tune.drive)==0 else int(tune.drive)
	ratios=spec.get("gear_ratios",RATIOS)
	axle_ratio=float(spec.get("axle_ratio",3.5))
	engine_limit=float(spec.get("rpm_limit",6900.0))
	if int(tune.swap)>0:
		engine_limit=[6900.0,6900.0,7200.0,7100.0,7600.0,6800.0][int(tune.swap)]
	gear_index=clampi(gear_index,0,ratios.size()-1)
	center_of_mass=Vector3(0,0.12-0.008*int(tune.weight),0.04)
	var susp:=0.12+0.025*int(tune.suspension)
	for i in range(wheel_nodes.size()):
		var w:=wheel_nodes[i]
		w.suspension_travel=susp
		w.wheel_friction_slip=performance.friction
		w.suspension_stiffness=(43.0+float(tune.suspension)*4.0)*([1.0,1.11,0.91][int(tune.spring_bias)] if i<2 else [1.0,0.91,1.11][int(tune.spring_bias)])
		w.wheel_roll_influence=[0.065,0.047,0.032,0.115][int(tune.antiroll)]
		w.damping_relaxation=[5.2,6.1,7.0,4.7][int(tune.damping)]
		w.damping_compression=[3.6,4.2,4.9,3.0][int(tune.damping)]
		w.wheel_rest_length=performance.rest
		w.suspension_max_force=mass*9.81
		w.use_as_traction=drive_layout==3 or (i>=2 if drive_layout==1 else i<2)
	set_meta("power",performance.power)
	_switch_engine_bank()
	if spec.get("real",false):
		_apply_real_tuning()
	else:
		_fit_spoiler()
		_update_rims()
	if showcase:
		_set_showcase_pose()

var gear_index:=0
var ratios:Array=RATIOS
var drive_layout:=3
var engine_limit:=6900.0
var axle_ratio:=3.5
var clutch_rpm:=850.0
var wheel_slip:=0.0
var wheelbase:=2.7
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

func _ground_shadow(count:int,ground:float,normal:Vector3)->void:
	var supported:=count>=3
	if shadow_patch.visible!=supported:
		shadow_patch.visible=supported
	if supported:
		var up:=normal.normalized()
		var right:=up.cross(global_basis.z).normalized()
		if right.length_squared()<0.8:
			return
		var point:=Vector3(position.x,ground/count+0.009,position.z)
		var pose:=Transform3D(Basis(right,up,right.cross(up)),point)
		if shadow_patch.global_transform!=pose:
			shadow_patch.global_transform=pose

func drive(dt: float) -> void:
	var velocity:=linear_velocity
	var chassis_basis:=global_basis
	var spd:=velocity.length()
	var speed:=absf(velocity.dot(chassis_basis.z))
	# Read the actual suspension contacts once per physics step. The default
	# surface remains asphalt; grass/curbs supply lower grip and rolling drag.
	var grounded:=0
	var ground_height:=0.0
	var ground_normal:=Vector3.ZERO
	var grip_sum:=0.0
	var rolling_sum:=0.0
	var spinning:=0.0
	var count:=0
	var friction:=float(performance.friction)
	for i in range(wheel_nodes.size()):
		var wheel:=wheel_nodes[i]
		var grip:=1.0
		var rolling:=0.13
		if wheel.is_in_contact():
			var surface:=wheel.get_contact_body()
			if is_instance_valid(surface):
				grip=clampf(float(surface.get_meta("tire_grip",1.0)),0.35,1.0)
				rolling=clampf(float(surface.get_meta("rolling_resistance",0.13)),0.0,1.5)
			if wheel.use_as_traction:
				spinning+=absf(wheel.get_rpm())*TAU*(wheel.wheel_radius-0.035)/60.0
				count+=1
			grounded+=1
			ground_height+=wheel.get_contact_point().y
			ground_normal+=wheel.get_contact_normal()
			grip_sum+=grip
			rolling_sum+=rolling
		# Rear wheels lose lateral grip under a moving handbrake lock.
		var lock_factor:=0.72 if handbrake and i>=2 and speed>3.0 else 1.0
		var target_grip:=friction*grip*lock_factor
		wheel.wheel_friction_slip=move_toward(wheel.wheel_friction_slip,target_grip,dt*9.0)
	var surface_grip:=grip_sum/float(grounded) if grounded>0 else 1.0
	var rolling_drag:=rolling_sum/float(grounded) if grounded>0 else 0.0
	# Consistent arcade steering lock at all speeds; tire grip still limits cornering.
	var low_lock:=0.59+0.075*int(tune.steer_lock)
	var aim:=low_lock*clampf(steer_in,-1.0,1.0)
	steering=move_toward(steering,aim,dt*(4.2 if absf(aim)<absf(steering) else 3.2))
	load_level=move_toward(load_level,0.0 if handbrake or brake_in>0.04 else throttle_in,dt*4.8)
	shift_time=maxf(0,shift_time-dt)
	# Wheel radius, real per-model gear ratios, final drive and a slipping
	# launch clutch establish audible RPM without a fixed speed multiplier.
	var radius:=wheel_radii[0] if not wheel_radii.is_empty() else 0.34
	var axle:=speed*60.0/(TAU*radius)*axle_ratio*float(performance.final_ratio)
	var idle:=870.0
	if reverse or speed<0.7:
		gear_index=0
	elif shift_time<=0:
		var old:=gear_index
		var engine:=axle*float(ratios[gear_index])
		var shift_up:=lerpf(2900.0,engine_limit*0.94,load_level)
		var shift_down:=lerpf(1450.0,engine_limit*0.42,load_level)
		if engine>shift_up and gear_index<ratios.size()-1:
			gear_index+=1
		elif engine<shift_down and gear_index>0 and axle*float(ratios[gear_index-1])<engine_limit*0.90:
			gear_index-=1
		if old!=gear_index:
			shift_time=float(performance.get("shift_seconds",0.23))
	var ratio:=float(ratios[gear_index])
	var coupled_rpm:=axle*ratio
	var launch_rpm:=idle+load_level*(1550.0+350.0*int(tune.turbo))
	clutch_rpm=lerpf(clutch_rpm,maxf(launch_rpm,coupled_rpm),1.0-exp(-dt*(9.0 if shift_time<=0 else 6.0)))
	rpm=lerpf(rpm,clampf(clutch_rpm,idle,engine_limit),1-exp(-dt*12.0))
	# Low gears are traction limited; in higher gears extra engine power
	# actually increases acceleration rather than being clipped before gearing.
	var tractive_limit:=mass*(9.3+2.6*maxf(0.0,friction-2.5))*surface_grip
	var throttle_curve:float=[1.0,1.28,0.78][int(tune.throttle_map)]
	var peak:=float(spec.get("torque_peak",3500.0))
	if int(tune.swap)>0:
		peak=engine_limit*0.48
	var torque_curve:=clampf(1.0-0.31*pow((rpm-peak)/maxf(peak,engine_limit-peak),2.0),0.61,1.0)
	var raw_push:=float(get_meta("power"))*2.55*pow(load_level,throttle_curve)*pow(ratio/float(ratios[0]),0.83)*float(performance.final_ratio)*torque_curve
	# Predict tire slip from the driven wheel rotational speed. Ease torque
	# smoothly rather than instantly removing all throttle at a loss of grip.
	var reference:=spinning/float(maxi(1,count))
	var target_slip:=maxf(0.0,(reference-speed)/maxf(4.0,speed)) if count>0 else 0.0
	wheel_slip=lerpf(wheel_slip,clampf(target_slip,0.0,2.0),1.0-exp(-dt*10.0))
	if drive_layout==3 or int(tune.differential) in [1,2]:
		raw_push*=1.0-clampf((wheel_slip-0.20)*0.43,0.0,0.35)
	# Differential aid acts only along the lateral axis and is bounded.
	var lateral:=velocity.dot(chassis_basis.x)
	if int(tune.differential)>0 and spd>1.0:
		apply_central_force(-chassis_basis.x*lateral*mass*[0.0,0.34,0.70,0.13][int(tune.differential)])
	if int(tune.aero_balance)>0:
		apply_central_force(-chassis_basis.y*minf(spd*spd*[0.0,0.38,0.67,1.0][int(tune.aero_balance)],mass*2.8))
	var redline:=1.0-clampf((coupled_rpm-engine_limit*0.96)/(engine_limit*0.1),0.0,1.0)
	var push:=minf(raw_push,tractive_limit)*redline*(0.26 if shift_time>0.055 else 1.0)
	if reverse:
		push*=-0.52*clampf((11-speed)/2,0,1)
	engine_force=0.0 if handbrake or brake_in>0.04 else push*(0.5 if drive_layout in [1,2] else 0.25)
	brake=brake_in*float(performance.brake)*1.45
	if handbrake:
		brake=float(performance.brake)*1.15
		for i in range(wheel_nodes.size()):
			wheel_nodes[i].brake=float(performance.brake)*(1.95 if i>=2 else 0.35)
	else:
		for i in range(wheel_nodes.size()):
			wheel_nodes[i].brake=brake*(1.12 if i<2 else 0.88)
	# Aero drag remains even when airborne; tire and engine drag require
	# surface contact. Fade rolling resistance at walking pace to avoid jitter.
	var planar_velocity:=Vector3(velocity.x,0,velocity.z)
	var planar_speed:=planar_velocity.length()
	if planar_speed>0.15:
		var drag_force:=float(spec.get("drag",0.42))*planar_speed*planar_speed
		if grounded>0:
			var gear_drag:=clampf(0.24*ratio/float(ratios[0]),0.06,0.24)
			var rolling_force:=mass*(rolling_drag+(0.10+gear_drag)*(1.0-load_level))*float(grounded)/4.0
			drag_force+=rolling_force*smoothstep(0.15,1.0,planar_speed)
		apply_central_force(-planar_velocity/planar_speed*minf(drag_force,mass*planar_speed/maxf(dt,0.001)))
	if chassis_basis.y.y>0.6:
		apply_torque(chassis_basis.z*mass*(-chassis_basis.x.y*5.5-angular_velocity.dot(chassis_basis.z)*1.6))
	# Damp suspension pitch oscillation only while supported by the road.
	# Do not force a horizontal chassis on hills or suppress airborne rotation.
	if grounded>=3 and chassis_basis.y.y>0.6:
		var pitch_axis:=chassis_basis.x.normalized()
		var pitch_rate:=angular_velocity.dot(pitch_axis)
		apply_torque(-pitch_axis*mass*pitch_rate*1.35)
	_ground_shadow(grounded,ground_height,ground_normal)
	_capture_wheel_poses()
	_update_lights()
	_tick_audio(dt)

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
	if model == null:
		push_error("Car scene root is not Node3D: " + path)
		return
	# Some imported GLBs contain empty mesh nodes. Remove those before they enter
	# the renderer; they otherwise produce invalid dummy-renderer instances.
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_child := child as MeshInstance3D
		if mesh_child.mesh == null or mesh_child.mesh.get_surface_count() == 0:
			mesh_child.free()
			continue
		# Several marketplace GLBs bundle a large ground card with the car.
		# It is not part of the vehicle, but including it in _aabb() shrinks the
		# entire car to a fraction of its intended size (E36 and E46 GTR).
		# Remove only meshes whose every surface is explicitly tagged as a
		# ground/shadow helper; keep all authored body, glass and lamp geometry.
		var helper_only := true
		for surface_index in range(mesh_child.mesh.get_surface_count()):
			var surface_material := mesh_child.get_active_material(surface_index)
			var material_name := surface_material.resource_name.to_lower() if surface_material else ""
			var surface_name := _surface_name(mesh_child.mesh,surface_index).to_lower()
			if material_name not in ["scene", "floor", "carshadow", "groundplane", "shadowplane"] and surface_name not in ["scene", "floor", "carshadow", "groundplane", "shadowplane"]:
				helper_only = false
				break
		if helper_only:
			print("HAFEN_MODEL_HELPER_REMOVED ", spec.id, " node=", mesh_child.name)
			mesh_child.free()
	add_child(model)
	_ensure_colormap(model, path.get_base_dir()+"/Textures/colormap.png")
	var bounds := _aabb(model)
	if bounds.size.x > bounds.size.z:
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
	print("HAFEN_MODEL_BOUNDS ",spec.id," bounds=",body_bounds," target_length=",target," source_path=",path)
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

# E34 source stores both wheels of each axle in one assembly.
func _split_axle_wheels(axle_names:Array[String])->bool:
	var axles:Array[Node3D]=[]
	for name in axle_names:
		var axle:=model.find_child(name,true,false) as Node3D
		if axle==null:
			return false
		axles.append(axle)
	var groups:Array[Node3D]=[]
	for axle in axles:
		var halves:Array[Node3D]=[]
		for side in range(2):
			var group:=Node3D.new()
			model.add_child(group)
			halves.append(group)
		var mesh_nodes:Array[Node]=axle.find_children("*","MeshInstance3D",true,false)
		if axle is MeshInstance3D:
			mesh_nodes.push_front(axle)
		for child in mesh_nodes:
			var mi:=child as MeshInstance3D
			if not mi.mesh:
				continue
			for side in range(2):
				var mesh:=ArrayMesh.new()
				for surface in range(mi.mesh.get_surface_count()):
					var arrays:=mi.mesh.surface_get_arrays(surface)
					var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
					var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
					if indices.is_empty():
						indices.resize(vertices.size())
						for k in range(vertices.size()):
							indices[k]=k
					var kept:=PackedInt32Array()
					for k in range(0,indices.size()-2,3):
						var x:float=(to_local(mi.to_global(vertices[indices[k]])).x+to_local(mi.to_global(vertices[indices[k+1]])).x+to_local(mi.to_global(vertices[indices[k+2]])).x)/3.0
						if (x>=0.0)==(side==0):
							kept.append(indices[k])
							kept.append(indices[k+1])
							kept.append(indices[k+2])
					if kept.is_empty():
						continue
					# SurfaceTool compacts unused vertices so bounds reflect only this wheel.
					arrays[Mesh.ARRAY_INDEX]=kept
					var temp:=ArrayMesh.new()
					temp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
					var st:=SurfaceTool.new()
					st.create_from(temp,0)
					st.deindex()
					st.index()
					st.set_material(mi.get_active_material(surface))
					st.commit(mesh)
				if mesh.get_surface_count()>0:
					var part:=MeshInstance3D.new()
					part.mesh=mesh
					halves[side].add_child(part)
					part.global_transform=mi.global_transform
		for group in halves:
			if group.get_child_count()==0:
				for g in groups:
					if is_instance_valid(g):
						g.free()
				for g in halves:
					if is_instance_valid(g):
						g.free()
				return false
			var center:=group.to_global(_node_bounds(group).get_center())
			var poses:Array[Transform3D]=[]
			for child in group.get_children():
				poses.append(child.global_transform)
			group.global_position=center
			for i in range(group.get_child_count()):
				group.get_child(i).global_transform=poses[i]
			groups.append(group)
	groups.sort_custom(func(a:Node3D,b:Node3D)->bool: return to_local(a.global_position).z>to_local(b.global_position).z)
	for i in range(0,4,2):
		if to_local(groups[i].global_position).x<to_local(groups[i+1].global_position).x:
			var swap:=groups[i]
			groups[i]=groups[i+1]
			groups[i+1]=swap
	var names:=["WheelFrontL","WheelFrontR","WheelRearL","WheelRearR"]
	for i in range(4):
		groups[i].name=names[i]
	for axle in axles:
		axle.free()
	return true

func _split_combined_wheels(mesh_names:Array[String])->bool:
	var candidates:Array[MeshInstance3D]=[]
	for mesh_name in mesh_names:
		var candidate:=model.find_child(mesh_name,true,false) as MeshInstance3D
		if candidate==null or candidate.mesh==null:
			return false
		candidates.append(candidate)
	var names:Array[String]=["WheelFrontL","WheelFrontR","WheelRearL","WheelRearR"]
	var groups:Array[Node3D]=[]
	for i in range(4):
		var group:=Node3D.new()
		model.add_child(group)
		groups.append(group)
	var center_x:=body_bounds.get_center().x
	var center_z:=body_bounds.get_center().z
	for mi in candidates:
		for group_index in range(4):
			var split_mesh:=ArrayMesh.new()
			for surface in range(mi.mesh.get_surface_count()):
				var arrays:=mi.mesh.surface_get_arrays(surface)
				var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
				var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
				if indices.is_empty():
					indices.resize(vertices.size())
					for k in range(vertices.size()):
						indices[k]=k
				var kept:=PackedInt32Array()
				for k in range(0,indices.size()-2,3):
					var a:=to_local(mi.to_global(vertices[indices[k]]))
					var b:=to_local(mi.to_global(vertices[indices[k+1]]))
					var c:=to_local(mi.to_global(vertices[indices[k+2]]))
					var triangle_center:Vector3=(a+b+c)/3.0
					var target:=0
					if triangle_center.z<center_z:
						target+=2
					if triangle_center.x<center_x:
						target+=1
					if target==group_index:
						kept.append(indices[k])
						kept.append(indices[k+1])
						kept.append(indices[k+2])
				if kept.is_empty():
					continue
				arrays[Mesh.ARRAY_INDEX]=kept
				var temp:=ArrayMesh.new()
				temp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
				var st:=SurfaceTool.new()
				st.create_from(temp,0)
				st.deindex()
				st.index()
				st.set_material(mi.get_active_material(surface))
				st.commit(split_mesh)
			if split_mesh.get_surface_count()>0:
				var part:=MeshInstance3D.new()
				part.mesh=split_mesh
				groups[group_index].add_child(part)
				part.global_transform=mi.global_transform
	for i in range(4):
		var group:=groups[i]
		if group.get_child_count()==0:
			for existing in groups:
				if is_instance_valid(existing):
					existing.free()
			return false
		var center:=group.to_global(_node_bounds(group).get_center())
		var children:Array[Node3D]=[]
		var poses:Array[Transform3D]=[]
		for child in group.get_children():
			var child_3d:=child as Node3D
			children.append(child_3d)
			poses.append(child_3d.global_transform)
		group.global_position=center
		for j in range(children.size()):
			children[j].global_transform=poses[j]
		group.name=names[i]
	for mi in candidates:
		mi.free()
	return true

func _ensure_skyline_wheel_resources()->void:
	if not skyline_wheel_resources.is_empty():
		return
	var tire_mesh:=TorusMesh.new()
	tire_mesh.inner_radius=0.24
	tire_mesh.outer_radius=0.37
	tire_mesh.rings=64
	tire_mesh.ring_segments=16
	var rim_mesh:=CylinderMesh.new()
	rim_mesh.top_radius=0.25
	rim_mesh.bottom_radius=0.25
	rim_mesh.height=0.14
	rim_mesh.radial_segments=48
	var disc_mesh:=CylinderMesh.new()
	disc_mesh.top_radius=0.21
	disc_mesh.bottom_radius=0.21
	disc_mesh.height=0.02
	disc_mesh.radial_segments=48
	var hub_mesh:=CylinderMesh.new()
	hub_mesh.top_radius=0.075
	hub_mesh.bottom_radius=0.075
	hub_mesh.height=0.055
	hub_mesh.radial_segments=32
	var lip_mesh:=TorusMesh.new()
	lip_mesh.inner_radius=0.236
	lip_mesh.outer_radius=0.252
	lip_mesh.rings=48
	lip_mesh.ring_segments=8
	var spoke_mesh:=BoxMesh.new()
	spoke_mesh.size=Vector3(0.045,0.22,0.055)
	var bolt_mesh:=CylinderMesh.new()
	bolt_mesh.top_radius=0.012
	bolt_mesh.bottom_radius=0.012
	bolt_mesh.height=0.016
	bolt_mesh.radial_segments=12
	var caliper_mesh:=BoxMesh.new()
	caliper_mesh.size=Vector3(0.065,0.14,0.075)
	var tire_mat:=StandardMaterial3D.new()
	tire_mat.albedo_color=Color("17191b")
	tire_mat.roughness=0.94
	var rim_mat:=StandardMaterial3D.new()
	rim_mat.albedo_color=Color("929ba3")
	rim_mat.metallic=0.92
	rim_mat.roughness=0.23
	var disc_mat:=StandardMaterial3D.new()
	disc_mat.albedo_color=Color("42484e")
	disc_mat.metallic=0.82
	disc_mat.roughness=0.38
	var hub_mat:=StandardMaterial3D.new()
	hub_mat.albedo_color=Color("68727a")
	hub_mat.metallic=0.9
	hub_mat.roughness=0.25
	var bolt_mat:=StandardMaterial3D.new()
	bolt_mat.albedo_color=Color("d0d5d9")
	bolt_mat.metallic=0.95
	bolt_mat.roughness=0.2
	var caliper_mat:=StandardMaterial3D.new()
	caliper_mat.albedo_color=Color("a91f19")
	caliper_mat.metallic=0.5
	caliper_mat.roughness=0.3
	var spokes:=MultiMesh.new()
	spokes.transform_format=MultiMesh.TRANSFORM_3D
	spokes.mesh=spoke_mesh
	spokes.instance_count=20
	for face in range(2):
		var face_x:=0.072 if face==0 else -0.072
		for i in range(10):
			var angle:=TAU*float(i)/10.0
			var basis:=Basis(Vector3.RIGHT,angle)
			var pos:=Vector3(face_x,sin(angle)*0.135,cos(angle)*0.135)
			spokes.set_instance_transform(face*10+i,Transform3D(basis,pos))
	var bolts:=MultiMesh.new()
	bolts.transform_format=MultiMesh.TRANSFORM_3D
	bolts.mesh=bolt_mesh
	bolts.instance_count=10
	var bolt_axis:=Basis(Vector3.BACK,PI/2.0)
	for face in range(2):
		var face_x:=0.105 if face==0 else -0.105
		for i in range(5):
			var angle:=TAU*float(i)/5.0
			var basis:=bolt_axis*Basis(Vector3.RIGHT,angle)
			var pos:=Vector3(face_x,sin(angle)*0.055,cos(angle)*0.055)
			bolts.set_instance_transform(face*5+i,Transform3D(basis,pos))
	skyline_wheel_resources={
		"tire_mesh":tire_mesh,"rim_mesh":rim_mesh,"disc_mesh":disc_mesh,
		"hub_mesh":hub_mesh,"lip_mesh":lip_mesh,"caliper_mesh":caliper_mesh,
		"spokes":spokes,"bolts":bolts,
		"tire_mat":tire_mat,"rim_mat":rim_mat,"disc_mat":disc_mat,
		"hub_mat":hub_mat,"bolt_mat":bolt_mat,"caliper_mat":caliper_mat
	}

func _add_skyline_wheel_part(parent:Node3D,mesh:Mesh,mat:Material,pos:Vector3,rot:Vector3=Vector3.ZERO)->MeshInstance3D:
	var part:=MeshInstance3D.new()
	part.mesh=mesh
	part.material_override=mat
	parent.add_child(part)
	part.position=pos
	part.rotation=rot
	return part

func _build_skyline_wheel_groups()->void:
	_ensure_skyline_wheel_resources()
	var names:Array[String]=["WheelFrontL","WheelFrontR","WheelRearL","WheelRearR"]
	var radius:=0.36
	var track:=clampf(body_bounds.size.x*0.39,0.48,0.84)
	var front_z:=body_bounds.position.z+body_bounds.size.z*0.78
	var rear_z:=body_bounds.position.z+body_bounds.size.z*0.22
	var centers:Array[Vector3]=[
		Vector3(track,radius,front_z),Vector3(-track,radius,front_z),
		Vector3(track,radius,rear_z),Vector3(-track,radius,rear_z)
	]
	var axle_rotation:=Vector3(0,0,PI/2.0)
	for i in range(4):
		var group:=Node3D.new()
		group.name=names[i]
		# body_bounds and VehicleWheel3D centers are in chassis space.
		# Parenting below the scaled GLB applies its scale a second time.
		add_child(group)
		group.position=centers[i]
		_add_skyline_wheel_part(group,skyline_wheel_resources["tire_mesh"],skyline_wheel_resources["tire_mat"],Vector3.ZERO,axle_rotation)
		_add_skyline_wheel_part(group,skyline_wheel_resources["rim_mesh"],skyline_wheel_resources["rim_mat"],Vector3.ZERO,axle_rotation)
		_add_skyline_wheel_part(group,skyline_wheel_resources["disc_mesh"],skyline_wheel_resources["disc_mat"],Vector3(0.025,0,0),axle_rotation)
		_add_skyline_wheel_part(group,skyline_wheel_resources["lip_mesh"],skyline_wheel_resources["rim_mat"],Vector3(0.075,0,0),axle_rotation)
		_add_skyline_wheel_part(group,skyline_wheel_resources["hub_mesh"],skyline_wheel_resources["hub_mat"],Vector3(0.085,0,0),axle_rotation)
		var spokes:=MultiMeshInstance3D.new()
		spokes.multimesh=skyline_wheel_resources["spokes"]
		spokes.material_override=skyline_wheel_resources["rim_mat"]
		group.add_child(spokes)
		var bolts:=MultiMeshInstance3D.new()
		bolts.multimesh=skyline_wheel_resources["bolts"]
		bolts.material_override=skyline_wheel_resources["bolt_mat"]
		group.add_child(bolts)
		_add_skyline_wheel_part(group,skyline_wheel_resources["caliper_mesh"],skyline_wheel_resources["caliper_mat"],Vector3(0.025,-0.135,0.055),Vector3(0.15,0,0))

func _prepare_uploaded_wheels()->void:
	if not str(spec.path).begins_with("res://assets/new_cars/"):
		return
	if spec.id=="bmw_e34":
		_split_axle_wheels(["bmw_m5_95_lod0_wheel_rim_","bmw_m5_95_lod0_wheel_rim_001"])
		return
	if spec.id=="bmw_e36":
		_split_combined_wheels(["Object_6"])
		return
	if spec.id=="bmw_e46_gtr":
		_split_combined_wheels(["Object_46","Object_54","Object_55"])
		return
	if spec.id=="nissan_r34":
		_build_skyline_wheel_groups()
		return
	if spec.id=="nissan_r32":
		_split_combined_wheels(["Object_23","Object_24"])
		return
	if spec.id=="toyota_supra":
		_split_combined_wheels(["Object_120","Object_122","Object_149","Object_151"])
		return
	if spec.id=="bmw_e39":
		_split_axle_wheels(["bmw_m5e39_03_lod0_wheel_rim_","bmw_m5e39_03_lod0_wheel_rim_001"])
		return
	if spec.id=="bmw_e46":
		_split_axle_wheels(["bmw_e46m3_05_lod0_wheel_rim_","bmw_e46m3_05_lod0_wheel_rim_001"])
		return
	var groups: Array[Node3D]=[]
	var prefixes: Array[String]=[]
	if spec.id=="bmw_e34_stance":
		prefixes.assign(["wheel FL","wheel FR","wheel RL","wheel RR"])
	elif spec.id=="bmw_e36_coupe":
		prefixes.assign(["wheel_FL_mesh","wheel_FR_mesh","wheel_RL_mesh","wheel_RR_mesh"])
	elif spec.id=="bmw_e30":
		prefixes.assign(["BMW_E30_M3_RIM_1","BMW_E30_M3_RIM.002_6","BMW_E30_M3_RIM.001_11","BMW_E30_M3_RIM.003_16"])
	elif spec.id=="bmw_e60":
		prefixes.assign(["bmw_m5_09_wheel_wheel_tire_","bmw_m5_09_wheel_wheel_tire_001","bmw_m5_09_wheel_wheel_tire_002","bmw_m5_09_wheel_wheel_tire_003"])
	else:
		# Accept explicitly named wheel assemblies, never guess from body meshes.
		var aliases:Array=[["wheelfl","wheelfrontleft","frontleftwheel","wheel_lf"],["wheelfr","wheelfrontright","frontrightwheel","wheel_rf"],["wheelrl","wheelrearleft","rearleftwheel","wheel_lr"],["wheelrr","wheelrearright","rearrightwheel","wheel_rr"]]
		for names in aliases:
			var matches:Array[Node3D]=[]
			for child in model.find_children("*","Node3D",true,false):
				var key:=str(child.name).to_lower().replace("_","").replace(" ","").replace("-","")
				for alias in names:
					if key==str(alias).replace("_",""):
						matches.append(child)
						break
			if matches.size()!=1:
				return
			prefixes.append(str(matches[0].name))
	var all:=model.find_children("*","Node3D",true,false)
	var selections:Array=[]
	for prefix in prefixes:
		var parts: Array[Node3D]=[]
		for node in all:
			var n:=node as Node3D
			if spec.id=="bmw_e36_coupe":
				if str(n.name).begins_with(prefix) and not n is MeshInstance3D:
					parts.append(n)
			elif str(n.name)==prefix.replace(".","_") or str(n.name)==prefix:
				parts.append(n)
		if spec.id=="bmw_e30":
			var tire_names:=["BMW_E30_M3_TIRE_2","BMW_E30_M3_TIRE.002_7","BMW_E30_M3_TIRE.001_12","BMW_E30_M3_TIRE.003_17"]
			var tire_name:String=tire_names[prefixes.find(prefix)]
			for node in all:
				if str(node.name)==tire_name or str(node.name)==tire_name.replace(".","_"):
					parts.append(node)
		if parts.is_empty():
			return
		var roots:Array[Node3D]=[]
		for part in parts:
			var nested:=false
			for other in parts:
				if other!=part and other.is_ancestor_of(part):
					nested=true
					break
			if not nested:
				roots.append(part)
		for part in roots:
			for previous in selections:
				for other in previous:
					if other==part or other.is_ancestor_of(part) or part.is_ancestor_of(other):
						return
		selections.append(roots)
	for parts in selections:
		var group:=Node3D.new()
		model.add_child(group)
		for part in parts:
			part.reparent(group,true)
		var bounds:=_node_bounds(group)
		var center:=group.to_global(bounds.get_center())
		var children:=group.get_children()
		var transforms:Array[Transform3D]=[]
		for child in children:
			transforms.append(child.global_transform)
		group.global_position=center
		for i in range(children.size()):
			children[i].global_transform=transforms[i]
		groups.append(group)
	if groups.size()!=4:
		return
	groups.sort_custom(func(a:Node3D,b:Node3D)->bool: return to_local(a.global_position).z>to_local(b.global_position).z)
	var names:=["WheelFrontL","WheelFrontR","WheelRearL","WheelRearR"]
	for axle in range(2):
		var first:=groups[axle*2]
		var second:=groups[axle*2+1]
		if to_local(first.global_position).x<to_local(second.global_position).x:
			groups[axle*2]=second
			groups[axle*2+1]=first
	for i in range(4):
		groups[i].name=names[i]

func _build_wheels() -> void:
	_prepare_uploaded_wheels()
	if premium and model:
		var names := ["WheelFrontL","WheelFrontR","WheelRearL","WheelRearR"]
		# The R34 source GLB has no separate named wheel nodes. Its four
		# already-created wheel assemblies live in chassis space beside the
		# scaled imported model; attach those assemblies to the four physics
		# wheel pivots instead of falling through to generic placeholder wheels.
		if spec.id=="nissan_r34":
			for i in range(4):
				var visual:=get_node_or_null(names[i]) as Node3D
				if visual==null:
					push_error("R34 wheel assembly missing: "+names[i])
					return
				var center:=visual.position
				var radius:=0.36
				var wheel:=_new_wheel(center,radius,i<2)
				var rig:=Node3D.new()
				rig.name=names[i]+"VisualPivot"
				add_child(rig)
				rig.position=center
				visual.reparent(rig,true)
				visual.position=Vector3.ZERO
				wheel_visuals.append(visual)
				wheel_rigs.append(rig)
				wheel_centers.append(center)
				wheel_radii.append(radius)
				wheel_widths.append(0.24)
				wheel_from.append(rig.transform)
				wheel_to.append(rig.transform)
			return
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
			var chassis_inverse:=global_transform.affine_inverse()
			for i in range(4):
				var visual := found[i]
				var relative := chassis_inverse * visual.global_transform
				var center := relative.origin
				# Documented wheel centers are already proper pivots in the source.
				var radius := clampf(center.y,0.24,0.7)
				var min_y:=INF
				var max_y:=-INF
				var measured_radius:=0.0
				for part in visual.find_children("*","MeshInstance3D",true,false):
					var mi:=part as MeshInstance3D
					mi.lod_bias=8.0
					if not mi.mesh:
						continue
					var xf:=chassis_inverse*mi.global_transform
					for surface in range(mi.mesh.get_surface_count()):
						var vertices:PackedVector3Array=mi.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
						for vertex in vertices:
							var offset:Vector3=xf*vertex-center
							measured_radius=maxf(measured_radius,offset.y*offset.y+offset.z*offset.z)
							min_y=minf(min_y,offset.y)
							max_y=maxf(max_y,offset.y)
				measured_radius=sqrt(measured_radius)
				if measured_radius>=0.24 and measured_radius<=0.7:
					radius=measured_radius
				# M2 front meshes may include longitudinal protrusions; use vertical tire diameter.
				if ((spec.id=="bmw_m2" and i<2) or str(spec.path).begins_with("res://assets/new_cars/")) and max_y>min_y:
					var vertical_radius:=(max_y-min_y)*0.5
					if vertical_radius>=0.24 and vertical_radius<=0.7:
						radius=vertical_radius
				var wheel := _new_wheel(center,radius,i<2)
				# Visible tires must not inherit the VehicleWheel3D reflection/scaling.
				var rig := Node3D.new()
				rig.name = names[i]+"VisualPivot"
				add_child(rig)
				rig.position=center
				visual.reparent(rig,false)
				visual.transform=Transform3D(relative.basis,Vector3.ZERO)
				wheel_visuals.append(visual)
				wheel_rigs.append(rig)
				wheel_centers.append(center)
				wheel_radii.append(radius)
				# Measure the installed wheel in chassis coordinates, including authored rotation.
				var installed_bounds:=_node_bounds(rig)
				wheel_widths.append(clampf(installed_bounds.size.x,0.18,0.38))
				wheel_from.append(rig.transform)
				wheel_to.append(rig.transform)

			if spec.id=="bmw_e36_coupe":
				print("E36_WHEEL_LAYOUT body_bounds=",body_bounds," model_scale=",model.scale," model_position=",model.position)
				for wi in range(wheel_centers.size()):
					print("E36_WHEEL_LAYOUT index=",wi," name=",names[wi]," center=",wheel_centers[wi]," radius=",wheel_radii[wi])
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
			if not str(spec.path).begins_with("res://assets/new_cars/") and not spec.get("district",false) and ResourceLoader.exists(path):
				var vis := (load(path) as PackedScene).instantiate() as Node3D
				wheel.add_child(vis)
				var b := _node_bounds(vis)
				vis.scale = Vector3.ONE*(radius*2.0/maxf(maxf(b.size.y,b.size.z),0.1))
				if side>0:
					vis.rotation.y=PI
				wheel_visuals.append(vis)


# Preserve the physics axle and roll, but reconstruct the third axis using a
# cross product so the mesh transform has determinant +1 even during steering.
func _wheel_pose(wheel:VehicleWheel3D,index:int)->Transform3D:
	var raw:=wheel.transform
	var axle:=raw.basis.x.normalized()
	# Keep the visual axle in the chassis plane; apply configured camber below.
	var flat_axle:=Vector3(axle.x,0.0,axle.z)
	if flat_axle.length_squared()>0.5:
		axle=flat_axle.normalized()
	var up:=(raw.basis.y-axle*axle.dot(raw.basis.y)).normalized()
	if axle.length_squared()<0.9 or up.length_squared()<0.9:
		var fallback_index:=index
		if fallback_index>=0 and fallback_index<wheel_rigs.size():
			return wheel_rigs[fallback_index].transform
		return Transform3D(Basis.IDENTITY,raw.origin)
	var basis:=Basis(axle,up,axle.cross(up).normalized())
	if index>=0 and index<wheel_centers.size():
		var camber:float=float(tune.camber_front if index<2 else tune.camber_rear)*0.024
		var forward:=axle.cross(Vector3.UP).normalized()
		if forward.length_squared()>0.9:
			basis=Basis(forward,camber*signf(wheel_centers[index].x))*basis
	var origin:=raw.origin
	if index>=0 and index<wheel_centers.size():
		var center:=wheel_centers[index]
		origin.x=center.x
		origin.z=center.z
		origin.y=clampf(origin.y,center.y-0.20,center.y+0.20)
	return Transform3D(basis,origin)

func reset_wheel_visuals()->void:
	visual_physics_frame=-1

func _capture_wheel_poses()->void:
	if wheel_rigs.is_empty():
		return
	var frame:=Engine.get_physics_frames()
	if frame==visual_physics_frame:
		return
	for i in range(wheel_rigs.size()):
		var next:=_wheel_pose(wheel_nodes[i],i)
		# Recover from invalid physics transforms without snapping the rim to identity.
		if not next.is_finite():
			continue
		wheel_from[i]=next if visual_physics_frame<0 else wheel_to[i]
		wheel_to[i]=next
		if wheel_rigs[i].transform!=next:
			wheel_rigs[i].transform=next
		if visual_physics_frame<0:
			wheel_rigs[i].reset_physics_interpolation()
		if i<brake_frames.size():
			var axle:=next.basis.x.normalized()
			var up:=(Vector3.UP-axle*axle.dot(Vector3.UP)).normalized()
			if up.length_squared()>0.5:
				var brake_pose:=Transform3D(Basis(axle,up,axle.cross(up).normalized()),next.origin)
				if brake_frames[i].transform!=brake_pose:
					brake_frames[i].transform=brake_pose
				if visual_physics_frame<0:
					brake_frames[i].reset_physics_interpolation()
	visual_physics_frame=frame

func _process(_dt:float)->void:
	if showcase:
		if dyno_enabled:
			dyno_time+=_dt
			load_level=0.25+0.68*sin(minf(dyno_time/3.5,1.0)*PI)
			rpm=lerpf(rpm,950+5250*pow(maxf(0.0,sin(minf(dyno_time/3.5,1.0)*PI)),1.6),1-exp(-_dt*8.0))
			_tick_audio(_dt)
			if dyno_time>4.1:
				stop_dyno()
		return
	if wheel_rigs.is_empty():
		return


func run_dyno()->void:
	if not showcase:
		return
	dyno_enabled=true
	for player in layers:
		player.stream_paused=false
	dyno_time=0.0
	rpm=950.0

func stop_dyno()->void:
	dyno_enabled=false
	rpm=850.0
	load_level=0.0
	for i in range(layers.size()):
		layers[i].volume_db=-65
		layers[i].stream_paused=showcase
		sound_mix[i]=0.0

func enter_showcase(floor_at:Vector3)->void:
	showcase=true
	showcase_floor=floor_at
	freeze=true
	linear_velocity=Vector3.ZERO
	angular_velocity=Vector3.ZERO
	steering=0.0
	steer_in=0.0
	throttle_in=0.0
	brake_in=0.0
	load_level=0.0
	for player in layers:
		player.volume_db=-65
		player.stream_paused=true
	if is_instance_valid(road_sound):
		road_sound.stream_paused=true
	if is_instance_valid(skid):
		skid.stream_paused=true
	_set_showcase_pose()

func _set_showcase_pose()->void:
	if not showcase:
		return
	var height:=0.055+float(performance.get("rest",0.24))-0.24
	global_transform=Transform3D(Basis.IDENTITY,showcase_floor+Vector3.UP*height)
	for i in range(wheel_rigs.size()):
		var center:=wheel_centers[i]
		center.y=wheel_radii[i]-height
		var camber:float=float(tune.camber_front if i<2 else tune.camber_rear)*0.024
		wheel_rigs[i].transform=Transform3D(Basis(Vector3.BACK,camber*signf(center.x)),center)
		if i<brake_frames.size():
			brake_frames[i].transform=wheel_rigs[i].transform
	if shadow_patch:
		shadow_patch.visible=true
		shadow_patch.global_transform=Transform3D(Basis.IDENTITY,showcase_floor+Vector3.UP*0.009)

func leave_showcase(pose:Transform3D)->void:
	stop_dyno()
	showcase=false
	for player in layers:
		player.stream_paused=false
	if is_instance_valid(road_sound):
		road_sound.stream_paused=false
	if is_instance_valid(skid):
		skid.stream_paused=false
	global_transform=pose
	linear_velocity=Vector3.ZERO
	angular_velocity=Vector3.ZERO
	freeze=false
	reset_wheel_visuals()

func _surface_name(source_mesh:Mesh,surface_index:int)->String:
	# PrimitiveMesh types (for example TorusMesh) do not expose imported
	# surface names. Only ArrayMesh stores authored surface names.
	if source_mesh is ArrayMesh and surface_index>=0 and surface_index<source_mesh.get_surface_count():
		return (source_mesh as ArrayMesh).surface_get_name(surface_index)
	return ""

func _style_real_model()->void:
	var parts:=model.find_children("*","MeshInstance3D",true,false)
	for rig in wheel_rigs:
		parts.append_array(rig.find_children("*","MeshInstance3D",true,false))
	var shared_static_materials:Dictionary={}
	for n in parts:
		var mesh:=n as MeshInstance3D
		if not mesh.mesh or mesh.mesh.get_surface_count() == 0:
			continue
		# Only the player model receives this close-up LOD bias.
		mesh.lod_bias=2.0 if OS.has_feature("android") else 8.0
		if OS.has_feature("android") and str(spec.path).begins_with("res://assets/new_cars/"):
			mesh.lod_bias=1.0
			mesh.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		for i in range(mesh.mesh.get_surface_count()):
			var src:=mesh.get_active_material(i) as StandardMaterial3D
			if not src:
				continue
			var source_key:=src.resource_name.to_lower()
			var surface_key:=_surface_name(mesh.mesh,i).to_lower()
			var node_key:=str(mesh.name).to_lower()
			var material_context: String=(source_key+" "+surface_key+" "+node_key).replace("_","").replace("-","").replace(" ","")
			var is_glass:bool=("glass" in material_context or "window" in material_context or "windshield" in material_context or "windscreen" in material_context)
			var is_rubber:bool=("tire" in material_context or "tyre" in material_context or "rubber" in material_context)
			var is_chrome:bool=("chrome" in material_context or "polishedmetal" in material_context or "brightmetal" in material_context)
			var is_lamp:bool=("headlight" in material_context or "taillight" in material_context or "brakelight" in material_context or "indicator" in material_context or "turnsignal" in material_context or "lampglass" in material_context)
			var is_trim:bool=("trim" in material_context or "plastic" in material_context or "carbon" in material_context or "decal" in material_context or "badge" in material_context or "interior" in material_context)
			var is_body_paint:bool=("paint1" in material_context or "paint" in material_context or "body" in material_context) and not is_glass and not is_rubber and not is_chrome and not is_lamp and not is_trim
			# Keep imported new-car surfaces independent. Several GLBs reuse one
			# generic material across headlamps and cabin glass; sharing that material
			# makes the windows glow when the actual headlamp is switched on.
			var shareable:=not str(spec.path).begins_with("res://assets/new_cars/") and not ("paint" in source_key or "glass" in source_key or "window" in source_key or "light" in source_key or src.emission_enabled)
			if shareable and shared_static_materials.has(src):
				mesh.set_surface_override_material(i,shared_static_materials[src])
				continue
			var mat:=src.duplicate() as StandardMaterial3D
			mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			var key:=mat.resource_name.to_lower()
			if is_body_paint or "paint 1" in key or "paint_1" in key:
				# Automotive basecoat + clearcoat response: preserve source textures,
				# but prevent flat/chalky paint on GLBs with generic material names.
				mat.metallic=clampf(mat.metallic,0.22,0.48)
				mat.roughness=clampf(mat.roughness,0.17,0.29)
				mat.clearcoat_enabled=true
				mat.clearcoat=0.90
				mat.clearcoat_roughness=0.12
			elif is_glass:
				mat.roughness=minf(mat.roughness,0.16)
				mat.metallic=minf(mat.metallic,0.12)
				mat.clearcoat_enabled=true
				mat.clearcoat=0.92
				mat.clearcoat_roughness=0.06
			elif is_chrome:
				mat.metallic=0.92
				mat.roughness=clampf(mat.roughness,0.12,0.24)
			elif is_rubber or "tire rubber" in key or (spec.id=="nissan_gtr" and key=="material__6"):
				mat.metallic=0.0
				mat.roughness=maxf(mat.roughness,0.82)
			if shareable:
				shared_static_materials[src]=mat
			mesh.set_surface_override_material(i,mat)

func _apply_real_tuning()->void:
	var appearance:=str([tune.painted,tune.paint,tune.finish,tune.vinyl,tune.stripe_color,tune.tint])
	if appearance!=appearance_signature:
		appearance_signature=appearance
		_apply_real_paint()
	var wheels:=str([tune.wheel_style,tune.rim,tune.rim_diameter,tune.tire_width,tune.caliper])
	if wheels!=wheel_signature:
		wheel_signature=wheels
		_rebuild_custom_wheels()
	var aero:=str([tune.kit,tune.front,tune.rear,tune.skirts,tune.fenders,tune.spoiler,tune.exhaust_tip,tune.canards,tune.tow_hook,tune.plate,tune.underglow])
	if aero!=aero_signature:
		aero_signature=aero
		_rebuild_aero()

func _apply_real_paint()->void:
	var paint:=Color.from_string(str(tune.paint),Color("c43b2b"))
	var paint_materials:Dictionary={}
	# Preserve the exact material instances controlled by the live light arrays.
	# Generic imported lamp lenses can be named "clear_glass"; treating those as
	# ordinary window glass here replaces the animated material and disconnects
	# headlights/indicators after the first tuning change.
	var animated_lens_materials:Dictionary={}
	for lens_group in [front_leds,rear_leds,reverse_leds,indicator_left,indicator_right,rear_turn_left,rear_turn_right]:
		for animated_lens in lens_group:
			if is_instance_valid(animated_lens):
				animated_lens_materials[animated_lens]=true
	for n in model.find_children("*","MeshInstance3D",true,false):
		var mi:=n as MeshInstance3D
		if not mi.mesh or mi.mesh.get_surface_count() == 0:
			continue
		for i in range(mi.mesh.get_surface_count()):
			var surface_arrays: Array = mi.mesh.surface_get_arrays(i)
			if surface_arrays.is_empty() or surface_arrays[Mesh.ARRAY_VERTEX] == null:
				continue
			var surface_vertices:PackedVector3Array=surface_arrays[Mesh.ARRAY_VERTEX]
			if surface_vertices.is_empty():
				continue
			var src:=mi.get_active_material(i) as StandardMaterial3D
			if not src:
				continue
			if animated_lens_materials.has(src):
				continue
			var key:=src.resource_name.to_lower()
			var surface_key:String=_surface_name(mi.mesh,i).to_lower()
			var mesh_key:String=mi.name.to_lower()
			var material_key:String=key+" "+surface_key+" "+mesh_key
			var is_paint:bool="paint 1" in material_key or "paint_1" in material_key or (spec.id=="nissan_r34" and key=="material.001")
			if str(spec.path).begins_with("res://assets/new_cars/"):
				var normalized:String=material_key.replace("_","").replace(" ","").replace("-","")
				is_paint=is_paint or normalized.contains("body") or normalized.contains("paint")
			var normalized_lamp_key:=material_key.to_lower().replace("_","").replace(" ","").replace("-","")
			# Lamp lenses are authored glass too. Do not let the generic glass-tint
			# pass replace a material already bound by _bind_lenses(); doing so
			# disconnects the animated material arrays and makes the actual lamp
			# segments stop responding to switches.
			var is_lamp_surface:bool=("headlight" in normalized_lamp_key or "headlamp" in normalized_lamp_key or "taillight" in normalized_lamp_key or "rearlight" in normalized_lamp_key or "brakelight" in normalized_lamp_key or "stoplight" in normalized_lamp_key or "indicator" in normalized_lamp_key or "turnsignal" in normalized_lamp_key or "reverselight" in normalized_lamp_key or "backuplight" in normalized_lamp_key or "lightglass" in normalized_lamp_key or "lightsglass" in normalized_lamp_key or "detailglass" in normalized_lamp_key or "texturedreflector" in normalized_lamp_key)
			var is_window:bool=not is_lamp_surface and ("windows" in key or key=="window" or (spec.id=="mazda_rx7" and key in ["glass.001","glass.002"]) or "glass" in material_key or "windshield" in material_key)
			# A generic mesh node named "body" must never turn its glass surfaces
			# into painted panels just because the node name is part of the key.
			if is_window:
				is_paint=false
			if not is_paint and not is_window:
				continue
			if paint_materials.has(src):
				mi.set_surface_override_material(i,paint_materials[src])
				continue
			var mat:=src.duplicate() as StandardMaterial3D
			mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			if is_paint:
				if spec.id=="nissan_r34":
					mat.resource_name="Paint 1"
				if str(spec.path).begins_with("res://assets/new_cars/") and not tune.painted and int(tune.finish)==0 and int(tune.vinyl)==0:
					mi.set_surface_override_material(i,src)
					continue
				if tune.painted:
					mat.albedo_color=paint
				mat.metallic=[0.32,0.65,0.20,0.04][int(tune.finish)]
				mat.roughness=[0.20,0.17,0.42,0.75][int(tune.finish)]
				mat.clearcoat_enabled=int(tune.finish)<2
				mat.clearcoat=0.90
				mat.clearcoat_roughness=0.13
				if int(tune.vinyl)>0:
					var vinyl:=ShaderMaterial.new()
					vinyl.shader=preload("res://shaders/tuning_vinyl.gdshader")
					vinyl.set_shader_parameter("pattern",int(tune.vinyl))
					vinyl.set_shader_parameter("stripe_color",Color(TuningData.STRIPE_COLORS[int(tune.stripe_color)]))
					mat.next_pass=vinyl
				else:
					mat.next_pass=null
			else:
				var tint:=clampf(1.0-0.18*int(tune.tint),0.40,1.0)
				var c:=mat.albedo_color
				mat.albedo_color=Color(c.r*tint,c.g*tint,c.b*tint,c.a)
			paint_materials[src]=mat
			mi.set_surface_override_material(i,mat)

func _clear_parts(list:Array[Node3D])->void:
	for item in list:
		if is_instance_valid(item):
			item.get_parent().remove_child(item)
			item.queue_free()
	list.clear()

func _layer_parts(node:Node3D)->void:
	for v in node.find_children("*","VisualInstance3D",true,false):
		v.layers=2

func _rebuild_custom_wheels()->void:
	_clear_parts(custom_wheels)
	_clear_parts(brake_frames)
	var custom:bool=wheel_rigs.size()==4 and wheel_widths.size()==4 and wheel_centers.size()==4 and wheel_radii.size()==4 and (int(tune.wheel_style)>0 or int(tune.rim_diameter)>0 or int(tune.tire_width)>0 or int(tune.caliper)>0 or (spec.id in ["mazda_rx7","bmw_m2"] and int(tune.rim)>0))
	for v in wheel_visuals:
		v.visible=not custom
	if not custom:
		_update_rims()
		return
	for i in range(wheel_rigs.size()):
		var width:float=wheel_widths[i]*(1.0+0.05*int(tune.tire_width))
		var side:=signf(wheel_centers[i].x)
		var custom_wheel:=TuningMesh.wheel(wheel_rigs[i],wheel_radii[i],width,maxi(1,int(tune.wheel_style)),int(tune.rim_diameter),int(tune.rim),side)
		custom_wheels.append(custom_wheel)
		_layer_parts(custom_wheel)
		var holder:=Node3D.new()
		holder.name="CaliperSteeringFrame"
		add_child(holder)
		holder.position=wheel_rigs[i].position
		brake_frames.append(holder)
		TuningMesh.brake_caliper(holder,wheel_radii[i],width,side,int(tune.caliper),int(tune.rim_diameter))
		_layer_parts(holder)

static var aero_measure_cache:Dictionary={}

func _measure_aero()->void:
	if not front_profile.is_empty():
		return
	var cache_key:=str([spec.id,body_bounds,wheel_centers,wheel_widths])
	if aero_measure_cache.has(cache_key):
		var cached:Dictionary=aero_measure_cache[cache_key]
		front_profile=cached.front.duplicate()
		rear_profile=cached.rear.duplicate()
		rear_deck_y=cached.deck
		return
	var count:=15
	var half:=minf(body_bounds.size.x*0.43,absf(wheel_centers[0].x)+wheel_widths[0]*0.26)
	for i in range(count):
		var x:=lerpf(-half,half,float(i)/(count-1))
		front_profile.append(Vector3(x,0.18,-100.0))
		rear_profile.append(Vector3(x,0.19,100.0))
	var rear_edge:=body_bounds.position.z
	var front_edge:=body_bounds.end.z
	rear_deck_y=0.52
	for n in model.find_children("*","MeshInstance3D",true,false):
		var mi:=n as MeshInstance3D
		if not mi.mesh or mi.mesh.get_surface_count() == 0:
			continue
		var xf:=global_transform.affine_inverse()*mi.global_transform
		var source_mesh:Mesh=mi.mesh
		for k in range(source_mesh.get_surface_count()):
			var arrays: Array = source_mesh.surface_get_arrays(k)
			if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
				continue
			var pts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			for vertex in pts:
				var p:=xf*vertex
				if p.z<rear_edge+0.55 and absf(p.x)<half*0.80 and p.y<body_bounds.size.y*0.79:
					rear_deck_y=maxf(rear_deck_y,p.y)
				if absf(p.x)>half+0.09 or p.y<0.08 or p.y>0.43:
					continue
				var i:=clampi(roundi((p.x+half)/(half*2.0)*(count-1)),0,count-1)
				if p.z>front_edge-0.65:
					var f:Vector3=front_profile[i]
					if p.z>f.z+0.075:
						f.y=p.y
						f.z=p.z
					elif p.z>f.z-0.075:
						f.y=minf(f.y,p.y)
						f.z=maxf(f.z,p.z)
					front_profile[i]=f
				if p.z<rear_edge+0.65:
					var r:Vector3=rear_profile[i]
					if p.z<r.z-0.075:
						r.y=p.y
						r.z=p.z
					elif p.z<r.z+0.075:
						r.y=minf(r.y,p.y)
						r.z=minf(r.z,p.z)
					rear_profile[i]=r
	for i in range(count):
		var f:Vector3=front_profile[i]
		var r:Vector3=rear_profile[i]
		var frac:=absf(float(i)/(count-1)*2.0-1.0)
		if f.z<-90:
			f.z=front_edge-0.06-0.15*frac*frac
		if r.z>90:
			r.z=rear_edge+0.06+0.15*frac*frac
		f.y=clampf(f.y,0.10,0.36)
		r.y=clampf(r.y,0.11,0.35)
		front_profile[i]=f
		rear_profile[i]=r
	# Smooth adjacent cross sections, removing tiny discontinuities in scan
	# vertex distribution while retaining the actual vehicle outline.
	for pass_index in range(2):
		var ff:=front_profile.duplicate()
		var rr:=rear_profile.duplicate()
		for i in range(1,count-1):
			ff[i]=(front_profile[i-1]+front_profile[i]*2.0+front_profile[i+1])*0.25
			rr[i]=(rear_profile[i-1]+rear_profile[i]*2.0+rear_profile[i+1])*0.25
		front_profile=ff
		rear_profile=rr
	if aero_measure_cache.size()>=16:
		aero_measure_cache.erase(aero_measure_cache.keys()[0])
	aero_measure_cache[cache_key]={"front":front_profile.duplicate(),"rear":rear_profile.duplicate(),"deck":rear_deck_y}

var hidden_factory_panels:Array[MeshInstance3D]=[]

func _restore_factory_panels()->void:
	for panel in hidden_factory_panels:
		if is_instance_valid(panel):
			panel.show()
	hidden_factory_panels.clear()

func _install_replacement_panels()->bool:
	if int(tune.kit)==0 or not is_instance_valid(model):
		return false
	var path:="res://assets/bodykits/%s/kit_%d.tscn"%[spec.id,int(tune.kit)]
	if not ResourceLoader.exists(path,"PackedScene"):
		return false
	var packed:=ResourceLoader.load(path,"PackedScene") as PackedScene
	if packed==null:
		return false
	var replacement:=packed.instantiate() as Node3D
	if replacement==null:
		return false
	var panels:Variant=replacement.get_meta("replace_panels",[])
	if not panels is Array or panels.is_empty():
		replacement.free()
		return false
	var targets:Array[MeshInstance3D]=[]
	for panel_path in panels:
		var panel:=model.get_node_or_null(NodePath(str(panel_path))) as MeshInstance3D
		if panel==null or not panel.visible:
			replacement.free()
			return false
		targets.append(panel)
	parts_root.add_child(replacement)
	for panel in targets:
		panel.hide()
		hidden_factory_panels.append(panel)
	return true

func _rebuild_aero()->void:
	_restore_factory_panels()
	if is_instance_valid(parts_root):
		remove_child(parts_root)
		parts_root.queue_free()
		parts_root=null
	if int(tune.kit)+int(tune.front)+int(tune.rear)+int(tune.skirts)+int(tune.fenders)+int(tune.spoiler)+int(tune.exhaust_tip)+int(tune.canards)+int(tune.tow_hook)+int(tune.plate)+int(tune.underglow)==0:
		return
	if wheel_centers.size()!=4 or wheel_widths.size()!=4 or wheel_radii.size()!=4:
		return
	_measure_aero()
	parts_root=Node3D.new()
	parts_root.name="FittedAero"
	add_child(parts_root)
	var replaced:=_install_replacement_panels()
	if tune.kit>0 and not replaced:
		TuningMesh.fitted(parts_root,spec.id,front_profile,rear_profile,wheel_centers,wheel_radii,wheel_widths,tune.kit)
	elif not replaced:
		TuningMesh.lip(parts_root,front_profile,true,int(tune.front))
		TuningMesh.lip(parts_root,rear_profile,false,int(tune.rear))
		TuningMesh.skirts(parts_root,wheel_centers,wheel_radii[0],int(tune.skirts))
	TuningMesh.arches(parts_root,wheel_centers,wheel_radii,wheel_widths,int(tune.fenders))
	TuningMesh.wing(parts_root,Vector3(0,rear_deck_y+0.018,body_bounds.position.z+0.40),body_bounds.size.x,int(tune.spoiler))
	var mid:Vector3=rear_profile[rear_profile.size()/2]
	TuningMesh.exhaust(parts_root,Vector3(0,clampf(mid.y,0.18,0.29),mid.z-0.015),body_bounds.size.x,int(tune.exhaust_tip))
	TuningMesh.canards(parts_root,front_profile,int(tune.canards))
	TuningMesh.tow_ring(parts_root,front_profile,int(tune.tow_hook))
	TuningMesh.plate(parts_root,front_profile,rear_profile,int(tune.plate),body_bounds.size.y)
	TuningMesh.underglow(parts_root,body_bounds,int(tune.underglow))
	# Preserve individual aero parts for workshop inspection and replacement.
	_layer_parts(parts_root)

func _node_bounds(node: Node3D) -> AABB:
	var inverse := node.global_transform.affine_inverse()
	var result:=AABB(Vector3.ZERO,Vector3.ONE)
	var found:=false
	var meshes:=node.find_children("*","MeshInstance3D",true,false)
	if node is MeshInstance3D:
		meshes.push_front(node)
	for n in meshes:
		var mi:=n as MeshInstance3D
		var bounds:=inverse * mi.global_transform * mi.get_aabb()
		result=result.merge(bounds) if found else bounds
		found=true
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
static var skyline_wheel_resources:Dictionary={}


func _split_lamp_surface_by_side(mi:MeshInstance3D,surface_index:int,left_mat:StandardMaterial3D,right_mat:StandardMaterial3D,front_only:bool=false,record_front_positions:bool=false,front_positive:bool=false)->bool:
	var source:=mi.mesh
	var rebuilt:=ArrayMesh.new()
	var left_surface:=-1
	var right_surface:=-1
	var side_sum:=[Vector3.ZERO,Vector3.ZERO]
	var side_count:=[0,0]
	for surface in range(source.get_surface_count()):
		var arrays:=source.surface_get_arrays(surface)
		if surface!=surface_index:
			var new_index:=rebuilt.get_surface_count()
			rebuilt.add_surface_from_arrays(source.surface_get_primitive_type(surface),arrays)
			var original:=mi.get_active_material(surface)
			if original:
				rebuilt.surface_set_material(new_index,original)
			continue
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
		var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty():
			indices.resize(vertices.size())
			for k in range(vertices.size()):
				indices[k]=k
		var kept_by_side:Array=[PackedInt32Array(),PackedInt32Array()]
		var remainder:=PackedInt32Array()
		for k in range(0,indices.size()-2,3):
			var a:=to_local(mi.to_global(vertices[indices[k]]))
			var b:=to_local(mi.to_global(vertices[indices[k+1]]))
			var c:=to_local(mi.to_global(vertices[indices[k+2]]))
			var center:Vector3=(a+b+c)/3.0
			# The R32 GLB is authored with its nose on the negative local-Z end.
			# The old positive-end test selected the rear indicator cluster and
			# excluded the actual front clear-glass headlamp triangles.
			var front_limit:=body_bounds.position.z+body_bounds.size.z*(0.82 if front_positive else 0.18)
			var in_front_corner:=(center.z>=front_limit if front_positive else center.z<=front_limit) and absf(center.x)>=body_bounds.size.x*0.16
			if front_only and not in_front_corner:
				remainder.append(indices[k])
				remainder.append(indices[k+1])
				remainder.append(indices[k+2])
				continue
			var side:=0 if center.x>=0.0 else 1
			kept_by_side[side].append(indices[k])
			kept_by_side[side].append(indices[k+1])
			kept_by_side[side].append(indices[k+2])
			if record_front_positions:
				side_sum[side]+=center
				side_count[side]+=1
		if front_only and not remainder.is_empty():
			var rest_arrays:=arrays.duplicate()
			rest_arrays[Mesh.ARRAY_INDEX]=remainder
			var rest_index:=rebuilt.get_surface_count()
			rebuilt.add_surface_from_arrays(source.surface_get_primitive_type(surface),rest_arrays)
			var rest_material:=mi.get_active_material(surface)
			if rest_material:
				rebuilt.surface_set_material(rest_index,rest_material)
		for side in range(2):
			if kept_by_side[side].is_empty():
				continue
			var side_arrays:=arrays.duplicate()
			side_arrays[Mesh.ARRAY_INDEX]=kept_by_side[side]
			var new_index:=rebuilt.get_surface_count()
			rebuilt.add_surface_from_arrays(source.surface_get_primitive_type(surface),side_arrays)
			rebuilt.surface_set_material(new_index,left_mat if side==0 else right_mat)
			if side==0:
				left_surface=new_index
			else:
				right_surface=new_index
	if left_surface<0 or right_surface<0:
		return false
	mi.mesh=rebuilt
	mi.set_surface_override_material(left_surface,left_mat)
	mi.set_surface_override_material(right_surface,right_mat)
	if record_front_positions:
		for side in range(2):
			if side_count[side]>0:
				head_positions.append(side_sum[side]/float(side_count[side]))
	return true

func _bind_lenses()->void:
	for child in model.find_children("*","MeshInstance3D",true,false):
		var mi:=child as MeshInstance3D
		if not mi.mesh or mi.mesh.get_surface_count() == 0:
			continue
		var source_mesh:Mesh=mi.mesh
		for i in range(source_mesh.get_surface_count()):
			if mi.mesh == null or i >= mi.mesh.get_surface_count():
				break
			var mat:=mi.get_active_material(i) as StandardMaterial3D
			if not mat:
				continue
			var key:=mat.resource_name.to_lower()
			var node_key:=mi.name.to_lower()
			var surface_key:=str(mi.mesh.surface_get_name(i)).to_lower()
			var lamp_key:=(key+" "+surface_key+" "+node_key).to_lower()
			var lamp_compact:=lamp_key.replace("_","").replace(" ","").replace("-","")
			# Never animate a windshield, side window, rear glass or cabin glazing,
			# even if an imported GLB reuses a generic lamp-like material name.
			var is_window_surface:bool=("window" in lamp_compact or "windshield" in lamp_compact or "interiorglass" in lamp_compact)
			if is_window_surface:
				continue
			# E30 uses explicitly named reflector/lens materials rather than generic
			# brake/headlight names. Bind the original imported surfaces, preserving
			# the authored meshes and splitting the shared lens by vehicle side.
			if spec.id=="bmw_e30":
				if key=="bmw_e30_m3_taillight_reflector":
					key+="brakelight"
				elif key=="bmw_e30_m3_headlight_reflector":
					key+="headlight"
				elif key=="bmw_e30_m3_lens":
					var left_e30_turn:=mat.duplicate() as StandardMaterial3D
					var right_e30_turn:=mat.duplicate() as StandardMaterial3D
					for turn_mat in [left_e30_turn,right_e30_turn]:
						turn_mat.emission_enabled=true
						turn_mat.emission=Color("ff9c18")
						turn_mat.emission_energy_multiplier=0.0
					var e30_split_ok:=_split_lamp_surface_by_side(mi,i,left_e30_turn,right_e30_turn)
					print("E30 LENS GEOMETRY node=",mi.name," bounds=",mi.mesh.get_aabb()," primitive=",mi.mesh.surface_get_primitive_type(i)," vertices=",mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX].size()," split=",e30_split_ok)
					if e30_split_ok:
						indicator_left.append(left_e30_turn)
						indicator_right.append(right_e30_turn)
						continue
			if str(spec.path).begins_with("res://assets/new_cars/"):
				key=key.replace("_","").replace(" ","").replace("-","")
				if "taillight" in key or "rearlight" in key or "stoplight" in key:
					key+="brakelight"
				elif "backuplight" in key or "reverselamp" in key or "reverselight" in key:
					key+="reverselight"
				elif "headlamp" in key or "frontlight" in key:
					key+="headlight"
				elif "leftindicator" in key or "turnsignalleft" in key:
					key+="indicatorl"
				elif "rightindicator" in key or "turnsignalright" in key:
					key+="indicatorr"
			# The E34's amber rear indicator lenses use the original textured_reflector
			# material inside separate left/right taillight assemblies, not named
			# indicator materials. Bind those authored surfaces independently.
			var e34_indicator:bool=spec.id in ["bmw_e34","bmw_e39","bmw_e46","bmw_e60"] and "texturedreflector" in key and ("taillightl" in node_key or "taillightr" in node_key)
			if e34_indicator:
				var turn_lens:=mat.duplicate() as StandardMaterial3D
				turn_lens.emission_enabled=true
				turn_lens.emission=Color("ff9c18")
				turn_lens.emission_energy_multiplier=0.0
				if "taillightl" in node_key:
					indicator_left.append(turn_lens)
				else:
					indicator_right.append(turn_lens)
				mi.set_surface_override_material(i,turn_lens)
				continue
			var e36_rear_turn:bool=spec.id=="bmw_e36_coupe" and "taillighttypeaopaque" in key
			if e36_rear_turn:
				var left_tail:=mat.duplicate() as StandardMaterial3D
				var right_tail:=mat.duplicate() as StandardMaterial3D
				for tail_mat in [left_tail,right_tail]:
					tail_mat.emission_enabled=true
					tail_mat.emission=Color("ff1606")
					tail_mat.emission_energy_multiplier=0.0
				if _split_lamp_surface_by_side(mi,i,left_tail,right_tail):
					rear_leds.append(left_tail)
					rear_leds.append(right_tail)
					rear_turn_left.append(left_tail)
					rear_turn_right.append(right_tail)
					continue
			var e60_front_turn:bool=spec.id=="bmw_e60" and "detailglassamber" in key
			if e60_front_turn:
				var left_turn:=mat.duplicate() as StandardMaterial3D
				var right_turn:=mat.duplicate() as StandardMaterial3D
				for turn_mat in [left_turn,right_turn]:
					turn_mat.emission_enabled=true
					turn_mat.emission=Color("ff9c18")
					turn_mat.emission_energy_multiplier=0.0
				if _split_lamp_surface_by_side(mi,i,left_turn,right_turn):
					indicator_left.append(left_turn)
					indicator_right.append(right_turn)
					continue
			var e36_front_turn:bool=spec.id=="bmw_e36_coupe" and "glassheadlighttint" in key and ("headlights_left" in node_key or "headlights_right" in node_key)
			var e36_m3_turn:bool=spec.id=="bmw_e36" and key=="light"
			var stance_turn:bool=spec.id=="bmw_e34_stance" and "headlightsignallights" in lamp_compact
			# The M3 E36's authored "light" surface spans both front corners.
			# Split its original triangles by vehicle side so each indicator has
			# an independent material and the inactive side cannot overwrite it.
			if e36_m3_turn:
				var left_turn:=mat.duplicate() as StandardMaterial3D
				var right_turn:=mat.duplicate() as StandardMaterial3D
				for turn_mat in [left_turn,right_turn]:
					turn_mat.emission_enabled=true
					turn_mat.emission=Color("ff9c18")
					turn_mat.emission_energy_multiplier=0.0
				if _split_lamp_surface_by_side(mi,i,left_turn,right_turn):
					indicator_left.append(left_turn)
					indicator_right.append(right_turn)
					continue
			if stance_turn:
				var left_turn:=mat.duplicate() as StandardMaterial3D
				var right_turn:=mat.duplicate() as StandardMaterial3D
				for turn_mat in [left_turn,right_turn]:
					turn_mat.emission_enabled=true
					turn_mat.emission=Color("ff9c18")
					turn_mat.emission_energy_multiplier=0.0
				if _split_lamp_surface_by_side(mi,i,left_turn,right_turn):
					indicator_left.append(left_turn)
					indicator_right.append(right_turn)
					continue
			var gtr_turn_left:bool=spec.id=="bmw_e46_gtr" and "sideturn1" in lamp_compact
			var gtr_turn_right:bool=spec.id=="bmw_e46_gtr" and "sideturn2" in lamp_compact
			# The GTR GLB exports sideturn1 and sideturn2 as separately named
			# authored indicator surfaces. Bind each surface to exactly one
			# side; splitting each surface into both sides can yield empty groups
			# when its triangles occupy only one corner.
			if gtr_turn_left or gtr_turn_right:
				var gtr_turn_mat:=mat.duplicate() as StandardMaterial3D
				gtr_turn_mat.emission_enabled=true
				gtr_turn_mat.emission=Color("ff9c18")
				gtr_turn_mat.emission_energy_multiplier=0.0
				mi.set_surface_override_material(i,gtr_turn_mat)
				if gtr_turn_left:
					indicator_left.append(gtr_turn_mat)
				else:
					indicator_right.append(gtr_turn_mat)
				continue
			var r32_turn:bool=spec.id=="nissan_r32" and "orangeglass" in lamp_compact
			# The imported orange-glass mesh also contains non-lamp geometry. Only
			# animate triangles at the front corners; keep all remaining glass intact.
			if r32_turn:
				var left_r32_turn:=mat.duplicate() as StandardMaterial3D
				var right_r32_turn:=mat.duplicate() as StandardMaterial3D
				for turn_mat in [left_r32_turn,right_r32_turn]:
					turn_mat.emission_enabled=true
					turn_mat.emission=Color("ff9c18")
					turn_mat.emission_energy_multiplier=0.0
				if _split_lamp_surface_by_side(mi,i,left_r32_turn,right_r32_turn,true,false,true):
					indicator_left.append(left_r32_turn)
					indicator_right.append(right_r32_turn)
					continue
			var r32_front_lamp:bool=spec.id=="nissan_r32" and "clearglass" in lamp_compact
			if r32_front_lamp:
				var left_r32_head:=mat.duplicate() as StandardMaterial3D
				var right_r32_head:=mat.duplicate() as StandardMaterial3D
				for head_mat in [left_r32_head,right_r32_head]:
					head_mat.emission_enabled=true
					head_mat.emission=Color("d9efff")
					head_mat.emission_energy_multiplier=0.0
				if _split_lamp_surface_by_side(mi,i,left_r32_head,right_r32_head,true,true,true):
					front_leds.append(left_r32_head)
					front_leds.append(right_r32_head)
					continue
			var supra_turn:bool=spec.id=="toyota_supra" and key in ["orangelight","orange"]
			# The Supra's orange lens material is shared across both front corners.
			# Split the original surface triangles by chassis side so each signal
			# has an independent material, preventing the inactive side overwriting it.
			if supra_turn:
				var left_supra_turn:=mat.duplicate() as StandardMaterial3D
				var right_supra_turn:=mat.duplicate() as StandardMaterial3D
				for turn_mat in [left_supra_turn,right_supra_turn]:
					turn_mat.emission_enabled=true
					turn_mat.emission=Color("ff9c18")
					turn_mat.emission_energy_multiplier=0.0
				if _split_lamp_surface_by_side(mi,i,left_supra_turn,right_supra_turn):
					indicator_left.append(left_supra_turn)
					indicator_right.append(right_supra_turn)
					continue
			if e36_front_turn or e36_m3_turn or stance_turn or r32_turn or supra_turn:
				var turn_lens:=mat.duplicate() as StandardMaterial3D
				turn_lens.emission_enabled=true
				turn_lens.emission=Color("ff9c18")
				turn_lens.emission_energy_multiplier=0.0
				var center:=to_local(mi.global_transform*mi.get_aabb().get_center())
				if "headlights_left" in node_key or "taillightl" in node_key or "headlightl" in node_key:
					indicator_left.append(turn_lens)
				elif "headlights_right" in node_key or "taillightr" in node_key or "headlightr" in node_key:
					indicator_right.append(turn_lens)
				elif center.x>0.08:
					indicator_left.append(turn_lens)
				elif center.x< -0.08:
					indicator_right.append(turn_lens)
				else:
					indicator_left.append(turn_lens)
					indicator_right.append(turn_lens)
				mi.set_surface_override_material(i,turn_lens)
				continue
			# The E34 Stance GLB exports its two rear lamp lenses with generic
			# material names (material_47 and .001). Their paired mirrored
			# assemblies are the authored tail lamps, not body glass.
			if spec.id=="bmw_e34_stance" and key in ["material_47",".001"]:
				key+="brakelight"
				lamp_key=(key+" "+surface_key+" "+node_key).to_lower()
				lamp_compact=lamp_key.replace("_","").replace(" ","").replace("-","")
			if spec.id=="nissan_r32":
				if key in ["redglass","darkredglass","backlight"] or ("nissan_r32"==spec.id and ("redglass" in lamp_compact or "darkredglass" in lamp_compact or "backlight" in lamp_compact)):
					key+="brakelight"
				elif key=="clearglass" or ("nissan_r32"==spec.id and "clearglass" in lamp_compact):
					key+="headlight"
				# Rebuild the classifier after adding semantic aliases. Without this,
				# the R32's imported red_glass/backlight surfaces never reached the
				# generic rear-lamp binder because lamp_compact stayed stale.
				lamp_key=(key+" "+surface_key+" "+node_key).to_lower()
				lamp_compact=lamp_key.replace("_","").replace(" ","").replace("-","")
			if spec.id=="nissan_r34":
				# Bind the two original small side-indicator lens surfaces from the R34 GLB.
				if key in ["material.013","material.015"]:
					var r34_turn:=mat.duplicate() as StandardMaterial3D
					r34_turn.emission_enabled=true
					r34_turn.emission=Color("ff9c18")
					r34_turn.emission_energy_multiplier=0.0
					mi.set_surface_override_material(i,r34_turn)
					if key=="material.013":
						indicator_left.append(r34_turn)
					else:
						indicator_right.append(r34_turn)
					continue
				if key=="material.009":
					key+="brakelight"
				elif key=="material.008":
					key+="headlight"
				# Rebuild the normalized classifier after resolving the imported
				# generic material IDs. Previously lamp_compact still contained only
				# "material.008", so the authored R34 headlamp was never bound.
				lamp_key=(key+" "+surface_key+" "+node_key).to_lower()
				lamp_compact=lamp_key.replace("_","").replace(" ","").replace("-","")
			if spec.id=="toyota_supra":
				if key in ["brightredlight","trunkstoplight"]:
					key+="brakelight"
				elif key in ["brightwhitelight","headlightbackface"]:
					key+="headlight"
			# Resolve imported generic material names through the authored mesh and
			# surface names as well. This binds the real headlamp lenses instead of
			# creating replacement lights in front of the vehicle.
			# Ignore the outer transparent cover; only the real inner lamp insert
			# is allowed to receive headlight emission.
			var is_headlamp_cover:bool=("headlightglass" in lamp_compact or "headlampglass" in lamp_compact or "headlightcover" in lamp_compact)
			var named_front_lamp:bool=("headlight" in lamp_compact or "headlamp" in lamp_compact or "frontlight" in lamp_compact or "lowbeam" in lamp_compact or "highbeam" in lamp_compact) and not is_headlamp_cover
			var named_rear_lamp:bool=("brakelight" in lamp_compact or "taillight" in lamp_compact or "rearlight" in lamp_compact or "stoplight" in lamp_compact)
			var named_reverse_lamp:bool=("reverselight" in lamp_compact or "backuplight" in lamp_compact or "reverselamp" in lamp_compact)
			var named_indicator:bool=("indicatorl" in lamp_compact or "indicatorr" in lamp_compact or "turnsignal" in lamp_compact or "signallamp" in lamp_compact)
			if is_window_surface:
				named_front_lamp=false
				named_rear_lamp=false
				named_indicator=false
				named_reverse_lamp=false
			if named_rear_lamp or named_front_lamp or named_indicator or named_reverse_lamp:
				var lens:=mat.duplicate() as StandardMaterial3D
				lens.emission_enabled=true
				if "indicatorl" in lamp_compact or "indicatorr" in lamp_compact or "turnsignal" in lamp_compact or "signallamp" in lamp_compact:
					lens.emission=Color("ff9c18")
					lens.emission_energy_multiplier=0.0
					if "indicatorl" in lamp_compact or ("turnsignal" in lamp_compact and "left" in lamp_compact) or ("signallamp" in lamp_compact and "left" in lamp_compact):
						indicator_left.append(lens)
					else:
						indicator_right.append(lens)
				elif named_reverse_lamp:
					lens.emission=Color("f7f6ec")
					lens.emission_energy_multiplier=0.0
					reverse_leds.append(lens)
				elif named_rear_lamp or "brakelight" in lamp_compact:
					lens.emission=Color("ff1606")
					lens.emission_energy_multiplier=0.0
					rear_leds.append(lens)
					if "turnl" in key:
						rear_turn_left.append(lens)
					elif "turnr" in key:
						rear_turn_right.append(lens)
				else:
					lens.emission=Color("d9efff")
					lens.emission_energy_multiplier=0.0
					front_leds.append(lens)
					var surface_arrays:Array=mi.mesh.surface_get_arrays(i) if mi.mesh != null and i < mi.mesh.get_surface_count() else []
					if surface_arrays.is_empty() or surface_arrays[Mesh.ARRAY_VERTEX] == null:
						continue
					var vertices:PackedVector3Array=surface_arrays[Mesh.ARRAY_VERTEX]
					var sum_l:=Vector3.ZERO
					var sum_r:=Vector3.ZERO
					var num_l:=0
					var num_r:=0
					var lens_transform:=global_transform.affine_inverse()*mi.global_transform
					for v in vertices:
						var at:=lens_transform*v
						# This branch only runs for a surface already classified as an
						# authored headlamp. Do not discard it by assuming every imported
						# car has its front on positive local Z (the E34 Stance is reversed).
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
	# Keep authored lens textures as the emission mask. This preserves amber/red/clear
	# sections inside shared reflector materials instead of tinting the whole lamp orange.
	# Keep the authored albedo as a spatial emission mask, but never replace
	# the amber signal tint with white. White here made every indicator glow white.
	for turn_lens in indicator_left+indicator_right:
		if turn_lens.albedo_texture:
			turn_lens.emission_texture=turn_lens.albedo_texture
		turn_lens.emission=Color("ff9c18")
	for turn_lens in rear_turn_left+rear_turn_right:
		if turn_lens.albedo_texture:
			turn_lens.emission_texture=turn_lens.albedo_texture
		turn_lens.emission=Color("ff1606")
	# Audit the exact imported surface assigned to each light role. The fleet
	# smoke test can then distinguish a working material toggle from a correctly
	# isolated lamp segment; counts alone are not proof of correct geometry.
	for child in model.find_children("*","MeshInstance3D",true,false):
		var audit_mesh:=child as MeshInstance3D
		if not audit_mesh.mesh:
			continue
		for surface_index in range(audit_mesh.mesh.get_surface_count()):
			var active:=audit_mesh.get_active_material(surface_index) as StandardMaterial3D
			if not active:
				continue
			var roles:Array[String]=[]
			if front_leds.has(active):
				roles.append("headlamp")
			if rear_leds.has(active):
				roles.append("brake_tail")
			if reverse_leds.has(active):
				roles.append("reverse")
			if indicator_left.has(active):
				roles.append("indicator_left")
			if indicator_right.has(active):
				roles.append("indicator_right")
			if rear_turn_left.has(active):
				roles.append("rear_turn_left")
			if rear_turn_right.has(active):
				roles.append("rear_turn_right")
			if roles.is_empty():
				continue
			var arrays:Array=audit_mesh.mesh.surface_get_arrays(surface_index)
			if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX]==null:
				continue
			var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var local_xform:=global_transform.affine_inverse()*audit_mesh.global_transform
			var surface_bounds:=AABB()
			var has_vertex:=false
			for vertex in vertices:
				var point:Vector3=local_xform*vertex
				if not has_vertex:
					surface_bounds=AABB(point,Vector3.ZERO)
					has_vertex=true
				else:
					surface_bounds=surface_bounds.expand(point)
			print("LAMP AUDIT car=",spec.id," node=",audit_mesh.name," surface=",audit_mesh.mesh.surface_get_name(surface_index)," material=",active.resource_name," roles=",roles," bounds=",surface_bounds," vertices=",vertices.size())
	print("Lens groups ",rear_leds.size()," / ",front_leds.size())

func _lamp_triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3)->void:
	st.set_uv(Vector2(0,0))
	st.add_vertex(a)
	st.set_uv(Vector2(1,0))
	st.add_vertex(b)
	st.set_uv(Vector2(0.5,1))
	st.add_vertex(c)

func _lamp_prism(size:Vector2,depth:float,mat:StandardMaterial3D)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	var bevel:=minf(size.x,size.y)*0.13
	var outline:PackedVector2Array=PackedVector2Array([
		Vector2(-size.x*0.5+bevel,-size.y*0.5),
		Vector2(size.x*0.5-bevel,-size.y*0.5),
		Vector2(size.x*0.5,-size.y*0.5+bevel),
		Vector2(size.x*0.5,size.y*0.5-bevel),
		Vector2(size.x*0.5-bevel,size.y*0.5),
		Vector2(-size.x*0.5+bevel,size.y*0.5),
		Vector2(-size.x*0.5,size.y*0.5-bevel),
		Vector2(-size.x*0.5,-size.y*0.5+bevel)
	])
	for i in range(outline.size()):
		var next:Vector2=outline[(i+1)%outline.size()]
		var a:=Vector3(outline[i].x,outline[i].y,0)
		var b:=Vector3(next.x,next.y,0)
		var back_a:=a+Vector3(0,0,depth)
		var back_b:=b+Vector3(0,0,depth)
		_lamp_triangle(st,Vector3.ZERO,a,b)
		_lamp_triangle(st,Vector3(0,0,depth),back_b,back_a)
		_lamp_triangle(st,a,b,back_b)
		_lamp_triangle(st,a,back_b,back_a)
	st.generate_normals()
	return st.commit()

func _build_lights() -> void:
	var rear := body_bounds.position.z
	var front := body_bounds.end.z
	var side := body_bounds.size.x*0.34
	var lens_y:=body_bounds.size.y*0.49
	# Real GLB cars must animate their authored lenses, not substitute marker cubes.
	if not spec.get("real",false):
		blink_l = _lamp(Vector3(side,lens_y,rear-0.019),Color("b66b13"))
		blink_r = _lamp(Vector3(-side,lens_y,rear-0.019),Color("b66b13"))
		for lamp in [blink_l,blink_r]:
			lamp.scale=Vector3(0.66,0.29,0.45)
		if not spec.get("refined",false):
			front_blink_l=_lamp(Vector3(side,lens_y,front+0.013),Color("b66b13"))
			front_blink_r=_lamp(Vector3(-side,lens_y,front+0.013),Color("b66b13"))
			for lamp in [front_blink_l,front_blink_r]:
				lamp.scale=Vector3(0.66,0.29,0.45)
	# Every imported real vehicle must bind its authored lamp surfaces;
	# premium controls cockpit/features, not whether real lights function.
	if premium or spec.get("real",false):
		_bind_lenses()
	if spec.get("refined",false):
		# No floating marker boxes on the detailed cars. Bind their own lenses.
		if blink_l:
			blink_l.visible=false
		if blink_r:
			blink_r.visible=false
	if not spec.get("real",false):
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
	if not OS.has_feature("android"):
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
	if spec.get("real",false) and head_positions.size()<2:
		# Do not put fallback spotlights at the front edge: without detected
		# original headlamp geometry they appear detached from the body.
		return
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
		lamp.spot_angle = 29.0
		lamp.spot_angle_attenuation=1.6
		lamp.shadow_enabled=false
		lamp.light_energy = 0.0
		lamp.visible=false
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

func _sound_bank(kind:String)->String:
	var recording:String=str(spec.get("recording",spec.id)) if int(tune.swap)==0 else str({"v8":"v8","v6":"nissan_gtr","i6":"bmw_m4","i4t":"four","i4":"four","rotary":"mazda_rx7"}.get(kind,"bmw_m4"))
	var complete:=true
	for i in range(6):
		if not ResourceLoader.exists("res://assets/audio/engines/rec_%s_%d.wav"%[recording,i],"AudioStreamWAV"):
			complete=false
			break
	if complete:
		return "rec_"+recording
	return str({"v8":"v8","v6":"six","diesel":"diesel","i4t":"four","i4":"four","rotary":"four","i6":"six"}.get(kind,"six"))

func _set_sample_rpms(bank:String)->void:
	sample_rpms=[950.0,1750.0,2700.0,3700.0,4850.0,6250.0] if bank.begins_with("rec_") else ([800.0,1000.0,2000.0,3000.0,4000.0,5000.0] if bank=="diesel" else [1000.0,2000.0,3000.0,4000.0,5000.0,6000.0])

static var engine_wave_cache:Dictionary={}

func _loop_wave(bank:String,i:int)->AudioStreamWAV:
	var wave_path:="res://assets/audio/engines/%s_%d.wav"%[bank,i]
	if engine_wave_cache.has(wave_path):
		return engine_wave_cache[wave_path] as AudioStreamWAV
	var wav:AudioStreamWAV=null
	if ResourceLoader.exists(wave_path,"AudioStreamWAV"):
		wav=ResourceLoader.load(wave_path,"AudioStreamWAV") as AudioStreamWAV
	if wav==null or wav.get_length()<=0.0 or wav.mix_rate<=0:
		return AudioBank.stream(str(performance.get("sound",spec.sound)))
	wav=wav.duplicate() as AudioStreamWAV
	wav.loop_mode=AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin=0
	wav.loop_end=roundi(wav.get_length()*wav.mix_rate)
	engine_wave_cache[wave_path]=wav
	return wav

func _switch_engine_bank()->void:
	var bank:=_sound_bank(str(performance.get("sound",spec.sound)))
	if layers.is_empty() or active_audio_bank==bank:
		return
	active_audio_bank=bank
	_set_sample_rpms(bank)
	for i in range(layers.size()):
		layers[i].stream=_loop_wave(bank,i)
		layers[i].volume_db=-65
		sound_mix[i]=0.0
		layers[i].play()
		layers[i].stream_paused=showcase and not dyno_enabled

func _build_audio() -> void:
	if OS.has_feature("android"):
		# Opt-in recovery path; keep the known-safe default until device testing.
		if not bool(ProjectSettings.get_setting("hafenkurve/audio/android_engine_enabled",false)):
			return
		print("HAFEN_AUDIO_SAFE: validated engine playback enabled")
	var bank:=_sound_bank(str(performance.get("sound",spec.sound)))
	active_audio_bank=bank
	_set_sample_rpms(bank)
	for i in range(6):
		var player:=AudioStreamPlayer.new()
		player.stream=_loop_wave(bank,i)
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
	var colors := TuningData.RIM_COLORS
	for wheel in wheel_visuals:
		for n in wheel.find_children("*","MeshInstance3D",true,false):
			var mi := n as MeshInstance3D
			if mi.mesh==null:
				continue
			for i in range(mi.mesh.get_surface_count()):
				var source := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if not source:
					continue
				var material_key:=source.resource_name.to_lower()
				var mesh_key:=str(mi.name).to_lower()
				var rim_surface:bool="rim" in material_key or "rim" in mesh_key or "alloy" in material_key or "wheelmetal" in material_key.replace("_","")
				var rubber_surface:bool="tire" in material_key or "tyre" in material_key or "rubber" in material_key
				if rim_surface and not rubber_surface:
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
					mat.albedo_color=Color(colors[clampi(level,0,colors.size()-1)])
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

var last_light_state:int=-1
func set_hazard_lights(enabled:bool)->void:
	signal_dir=2 if enabled else 0
	last_light_state=-1


func _update_lights() -> void:
	var phase:=Time.get_ticks_msec()%800<400
	var braking:=brake_in>0.04 or handbrake
	var state:=int(braking) | (int(reverse)<<1) | (int(lights_on)<<2) | ((signal_dir+1)<<3) | (int(phase and signal_dir!=0)<<5) | (int(tune.headlights)<<6)
	if state==last_light_state:
		return
	last_light_state=state
	for lens in rear_leds:
		lens.emission_energy_multiplier=7.0 if braking else (1.65 if lights_on else 0.0)
	for lens in reverse_leds:
		lens.emission_energy_multiplier=4.5 if reverse else 0.0
	for lens in front_leds:
		lens.emission_energy_multiplier=6.2 if lights_on else 0.35
	for lamp in tails:
		(lamp.material_override as StandardMaterial3D).emission_energy_multiplier=5.5 if braking else (1.1 if lights_on else 0.0)
	var blink := phase
	var left_on:=(signal_dir<0 or signal_dir==2) and blink
	var right_on:=(signal_dir>0 or signal_dir==2) and blink
	if front_blink_l:
		_set_blink(front_blink_l,left_on)
		_set_blink(front_blink_r,right_on)
	if indicator_left.is_empty() and not spec.get("real",false) and not spec.get("refined",false):
		_set_blink(blink_l,left_on)
	if indicator_right.is_empty() and not spec.get("real",false) and not spec.get("refined",false):
		_set_blink(blink_r,right_on)
	for lens in indicator_left:
		lens.emission_energy_multiplier=1.8 if left_on else 0.0
	for lens in indicator_right:
		lens.emission_energy_multiplier=1.8 if right_on else 0.0
	for lens in rear_turn_left:
		lens.emission=Color("ff9c18") if left_on else Color("ff1606")
		lens.emission_energy_multiplier=2.2 if left_on else (3.2 if braking else (0.8 if lights_on else 0.0))
	for lens in rear_turn_right:
		lens.emission=Color("ff9c18") if right_on else Color("ff1606")
		lens.emission_energy_multiplier=2.2 if right_on else (3.2 if braking else (0.8 if lights_on else 0.0))
	var active:=left_on or right_on
	if signal_dir!=0 and blink!=blink_was_on and signal_click:
		signal_click.pitch_scale=1.10 if active else 0.86
		signal_click.play()
	blink_was_on=blink
	var energy := 4.5 if lights_on else 0.0
	var lamp_color:Color=[Color("fff1dc"),Color("e7f2ff"),Color("cddfff")][int(tune.headlights)]
	for lens in front_leds:
		lens.emission=lamp_color
	if is_instance_valid(head_l) and is_instance_valid(head_r):
		head_l.light_color=lamp_color
		head_r.light_color=lamp_color
		head_l.light_energy = energy
		head_r.light_energy = energy
		head_l.visible=lights_on
		head_r.visible=lights_on

func _set_blink(mesh: MeshInstance3D, on: bool) -> void:
	mesh.visible=on
	var mat := mesh.material_override as StandardMaterial3D
	mat.emission_energy_multiplier = 3.8 if on else 0.02

var audio_tick_accumulator:=0.0

func _tick_audio(delta:float)->void:
	if motor==null:
		return
	audio_tick_accumulator+=delta
	if audio_tick_accumulator<1.0/60.0:
		return
	audio_tick_accumulator=fmod(audio_tick_accumulator,1.0/60.0)
	_update_audio()

func _update_audio() -> void:
	if not is_instance_valid(motor) or sample_rpms.size()<6 or layers.size()!=sample_rpms.size() or sound_mix.size()!=layers.size():
		return
	var spd := linear_velocity.length()
	var target:=maxf(790.0,rpm)
	if str(performance.get("sound",spec.sound))=="diesel":
		target=clampf(800+(rpm-850)*0.66,800,5100)
	var low:=0
	while low<4 and target>float(sample_rpms[low+1]):
		low+=1
	var upper:=low+1
	var blend:=clampf(inverse_lerp(sample_rpms[low],sample_rpms[upper],target),0,1)
	var low_weight:=cos(blend*PI*0.5)
	var high_weight:=sin(blend*PI*0.5)
	var gain:=(0.34+0.60*pow(load_level,0.65))*(0.42 if shift_time>0.09 else 1.0)*(1.0+0.09*int(tune.exhaust))
	for i in range(layers.size()):
		var weight:float=0.0
		if i==low:
			weight=low_weight
		elif i==upper:
			weight=high_weight
		sound_mix[i]=lerpf(sound_mix[i],weight*gain,0.19)
		if not is_instance_valid(layers[i]) or sample_rpms[i]<=0.0:
			continue
		var pitch:=clampf(target/sample_rpms[i],0.66,1.56)
		var volume:=linear_to_db(maxf(0.0001,sound_mix[i]))
		if absf(layers[i].pitch_scale-pitch)>0.002:
			layers[i].pitch_scale=pitch
		if absf(layers[i].volume_db-volume)>0.05:
			layers[i].volume_db=volume
	if last_audio_gear!=gear_index:
		if spd>2 and shift_sound:
			shift_sound.play()
		last_audio_gear=gear_index
	var strain:=maxf(absf(linear_velocity.dot(global_basis.x))*0.32,absf(angular_velocity.y)*spd/13.0)
	if is_instance_valid(skid):
		skid.volume_db=linear_to_db(maxf(0.0002,clampf(strain-0.61,0,1)*0.26))
		skid.pitch_scale=0.88+minf(spd,40)*0.009
	if is_instance_valid(road_sound):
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

