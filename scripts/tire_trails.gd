extends MultiMeshInstance3D
## Bounded, contact-based tyre marks: one instanced draw, no particles, no
## transparent full-screen passes or object creation while driving.
const LIMIT:=384
var cursor:=0
var count:=0
var clock:=0.0
var last:Array[Vector3]=[Vector3.INF,Vector3.INF,Vector3.INF,Vector3.INF]

func _ready()->void:
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	var patch:=PlaneMesh.new()
	patch.size=Vector2.ONE
	mm.mesh=patch
	mm.instance_count=LIMIT
	mm.visible_instance_count=0
	multimesh=mm
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color("34383a")
	mat.roughness=0.98
	material_override=mat
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()

func break_trail()->void:
	for i in range(4):
		last[i]=Vector3.INF
	clock=0.0

func clear_trails()->void:
	cursor=0
	count=0
	multimesh.visible_instance_count=0
	hide()
	break_trail()

func sample(car:DriveVehicle,dt:float)->void:
	clock+=dt
	if clock<0.08:
		return
	clock=0.0
	var velocity:=car.linear_velocity
	var forward_speed:=absf(velocity.dot(car.global_basis.z))
	var sideways:=absf(velocity.dot(car.global_basis.x))
	var sliding:=sideways>maxf(1.7,forward_speed*0.18)
	if velocity.length()<3.8 or (not sliding and not car.handbrake and car.wheel_slip<0.30):
		break_trail()
		return
	for i in range(mini(4,car.wheel_nodes.size())):
		var wheel:=car.wheel_nodes[i]
		var mark:=wheel.is_in_contact() and (sliding or (car.handbrake and i>=2) or (wheel.use_as_traction and car.wheel_slip>0.30))
		if mark:
			var body:=wheel.get_contact_body()
			if is_instance_valid(body) and float(body.get_meta("tire_grip",1.0))<0.72:
				mark=false
		if not mark:
			last[i]=Vector3.INF
			continue
		var point:=wheel.get_contact_point()
		if last[i].is_finite():
			var width:=car.wheel_widths[i] if i<car.wheel_widths.size() else 0.22
			append_segment(last[i],point,wheel.get_contact_normal(),clampf(width*0.75,0.12,0.26))
		last[i]=point

func append_segment(a:Vector3,b:Vector3,normal:Vector3,width:float)->void:
	var direction:=b-a
	var distance:=direction.length()
	if distance<0.10 or distance>5.0 or normal.y<0.65:
		return
	var z:Vector3=(direction-normal*direction.dot(normal)).normalized()
	if z.length_squared()<0.5:
		return
	var x:=normal.cross(z).normalized()
	var basis:=Basis(x,normal,z).scaled_local(Vector3(width,1,distance+0.035))
	multimesh.set_instance_transform(cursor,Transform3D(basis,(a+b)*0.5+normal*0.015))
	cursor=(cursor+1)%LIMIT
	count=mini(count+1,LIMIT)
	multimesh.visible_instance_count=count
	show()
