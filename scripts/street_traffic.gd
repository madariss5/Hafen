extends RefCounted
# Original city loop geometry; right-hand traffic with continuous metre-based progress.
const LANE_OFFSET:=3.2
const CORNER_RADIUS:=4.0
const COLORS:=[Color("b8bcc0"),Color("26343d"),Color("eeeae3"),Color("243e65"),Color("94382e"),Color("393b40"),Color("777f72")]

static func route_for(index:int)->Dictionary:
	var points:PackedVector2Array
	match posmod(index,5):
		0: points=PackedVector2Array([Vector2(-96,-96),Vector2(0,-96),Vector2(0,0),Vector2(-96,0)])
		1: points=PackedVector2Array([Vector2(0,0),Vector2(96,0),Vector2(96,96),Vector2(0,96)])
		2: points=PackedVector2Array([Vector2(-528,-48),Vector2(-432,-48),Vector2(-432,48),Vector2(-528,48)])
		3: points=PackedVector2Array([Vector2(432,-48),Vector2(528,-48),Vector2(528,48),Vector2(432,48)])
		_: points=PackedVector2Array([Vector2(-480,0),Vector2(-480,-48),Vector2(-528,-48),Vector2(-528,0),Vector2(528,0),Vector2(528,48),Vector2(480,48),Vector2(480,0)])
	if index>=5:
		points.reverse()
	return build_route(points)

static func build_route(points:PackedVector2Array)->Dictionary:
	var result:=PackedVector2Array()
	for i in range(points.size()):
		var p:=points[i]
		var incoming:=(p-points[posmod(i-1,points.size())]).normalized()
		var outgoing:=(points[(i+1)%points.size()]-p).normalized()
		var right_in:=Vector2(-incoming.y,incoming.x)
		var right_out:=Vector2(-outgoing.y,outgoing.x)
		# The lane-centre lines intersect inside the roadway junction.
		var corner:=p+(right_in+right_out)*LANE_OFFSET
		var entry:=corner-incoming*CORNER_RADIUS
		var exit:=corner+outgoing*CORNER_RADIUS
		for k in range(9):
			var t:=float(k)/8.0
			result.append(entry.lerp(corner,t).lerp(corner.lerp(exit,t),t))
	result.append(result[0])
	var arc:=PackedFloat32Array([0.0])
	var distance:=0.0
	for i in range(1,result.size()):
		distance+=result[i-1].distance_to(result[i])
		arc.append(distance)
	var tangents:=PackedVector2Array()
	for i in range(result.size()-1):
		tangents.append((result[i+1]-result[i]).normalized())
	return {"points":result,"arc":arc,"length":distance,"tangents":tangents}

static func sample(route:Dictionary,distance:float,direction_only:bool=false)->Dictionary:
	var points:PackedVector2Array=route.points
	var arc:PackedFloat32Array=route.arc
	var along:=fposmod(distance,float(route.length))
	var low:=0
	var high:=arc.size()-1
	while high-low>1:
		var middle:=(low+high)/2
		if arc[middle]<=along:
			low=middle
		else:
			high=middle
	var fraction:=clampf((along-arc[low])/maxf(0.001,arc[high]-arc[low]),0.0,1.0)
	var tangents:PackedVector2Array=route.tangents
	var direction:=tangents[low]
	# Reuse precomputed segment directions for identical bend smoothing.
	var back:=tangents[posmod(low-1,tangents.size())]
	var ahead:=tangents[high%tangents.size()]
	direction=back.lerp(direction,0.5).lerp(direction.lerp(ahead,0.5),fraction).normalized()
	if direction_only:
		return {"direction":direction}
	return {"point":points[low].lerp(points[high],fraction),"direction":direction}

static func corner_speed(route:Dictionary,distance:float,cruise:float)->float:
	var a:Vector2=sample(route,distance,true).direction
	var b:Vector2=sample(route,distance+12.0,true).direction
	var angle:=absf(a.angle_to(b))
	return lerpf(cruise,4.7,smoothstep(0.12,1.15,angle))

# Fit a local driving plane to the road at axle and track offsets.
# The transform origin is at the normalized model's ground contact, not
# the lowest corner of a world-axis bounding box (which changes on hills).
static func surface_pose(point:Vector2,direction:Vector2,height:Callable,lift:=0.126)->Transform3D:
	var forward:=direction.normalized()
	if forward.is_zero_approx():
		forward=Vector2.DOWN
	var right:=Vector2(forward.y,-forward.x)
	var front:=point+forward*1.3
	var back:=point-forward*1.3
	var left:=point-right*0.8
	var side:=point+right*0.8
	var long_grade:=(float(height.call(front.x,front.y))-float(height.call(back.x,back.y)))/2.6
	var cross_grade:=(float(height.call(side.x,side.y))-float(height.call(left.x,left.y)))/1.6
	var z_axis:=Vector3(forward.x,long_grade,forward.y).normalized()
	var x_axis:=Vector3(right.x,cross_grade,right.y).normalized()
	var up:=z_axis.cross(x_axis).normalized()
	x_axis=up.cross(z_axis).normalized()
	return Transform3D(Basis(x_axis,up,z_axis),Vector3(point.x,float(height.call(point.x,point.y))+lift,point.y))

static func configure_visual(model:Node3D,variant:int)->Dictionary:
	var rear:Array[BaseMaterial3D]=[]
	var front:Array[BaseMaterial3D]=[]
	var wheels:Array[Dictionary]=[]
	var copies:Dictionary={}
	var shadow_meshes:Array[MeshInstance3D]=[]
	for child in model.find_children("*","MeshInstance3D",true,false):
		var mi:=child as MeshInstance3D
		if not mi.mesh:
			continue
		mi.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		if mi.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			shadow_meshes.append(mi)
		if OS.has_feature("android"):
			mi.lod_bias=0.65
		for surface in range(mi.mesh.get_surface_count()):
			var original:=mi.get_active_material(surface) as BaseMaterial3D
			if original==null:
				continue
			# Reuse already classified and duplicated surfaces on the same car.
			if copies.has(original):
				if copies[original]!=original:
					mi.set_surface_override_material(surface,copies[original])
				continue
			var key:=original.resource_name.to_lower()
			var normalized:=key.replace("_","").replace(" ","").replace("-","")
			var is_paint:bool=normalized in ["paint1","bodypaint","carpaint","paintbody","bodycolor","carpaintmaterial","paint"]
			var is_rear:bool="brakelight" in normalized or "taillight" in normalized or "rearlight" in normalized
			var is_front:bool="headlight" in normalized or "headlamp" in normalized
			if not (is_paint or is_rear or is_front):
				copies[original]=original
				continue
			if not copies.has(original):
				var mat:=original.duplicate() as BaseMaterial3D
				if is_paint:
					mat.albedo_color=COLORS[posmod(variant,COLORS.size())]
				if is_rear or is_front:
					mat.emission_enabled=true
					mat.emission=Color("ff1a11") if is_rear else Color("fff3dc")
					mat.emission_energy_multiplier=0.12 if is_rear else 0.02
					if is_rear:
						rear.append(mat)
					else:
						front.append(mat)
				copies[original]=mat
			mi.set_surface_override_material(surface,copies[original])
	for name in ["WheelFrontL","WheelFrontR","WheelRearL","WheelRearR"]:
		var wheel:=model.find_child(name,true,false) as Node3D
		if wheel:
			wheels.append({"node":wheel,"basis":wheel.basis,"front":"Front" in name})
	return {"rear":rear,"front":front,"wheels":wheels,"phase":0.0,"lights":-1,"shadow_meshes":shadow_meshes,"shadows_active":true}

static func update_visual(data:Dictionary,dt:float,speed:float,steer:float,braking:bool,night:bool,nearby:bool)->void:
	var phase:=fposmod(float(data.phase)+speed*dt/0.34,TAU)
	data.phase=phase
	if nearby and not data.wheels.is_empty():
		var roll_basis:=Basis(Vector3.RIGHT,phase)
		var steer_basis:=Basis(Vector3.UP,steer)
		for entry in data.wheels:
			var wheel:Node3D=entry.node
			var base:Basis=entry.basis
			wheel.basis=(steer_basis*base if entry.front else base)*roll_basis
	var state:=int(braking)+int(night)*2
	if int(data.lights)==state:
		return
	data.lights=state
	for material in data.rear:
		material.emission_energy_multiplier=4.2 if braking else (1.3 if night else 0.12)
	for material in data.front:
		material.emission_energy_multiplier=3.0 if night else 0.02


static func update_shadows(data:Dictionary,distance_sq:float)->void:
	var active:bool=data.get("shadows_active",true)
	var limit:=85.0 if active else 70.0
	var wanted:=distance_sq<limit*limit
	if wanted==active:
		return
	data.shadows_active=wanted
	for mesh in data.get("shadow_meshes",[]):
		if is_instance_valid(mesh):
			mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if wanted else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
