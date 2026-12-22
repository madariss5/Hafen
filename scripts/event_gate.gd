extends Node3D
## One reusable event marker; the actual road stays traversable.
var label:Label3D
var bars:Array[MeshInstance3D]=[]
var old_target:=Vector2(INF,INF)
var old_kind:=""
var old_text:=""
var material:=StandardMaterial3D.new()

func _ready()->void:
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color=Color("78e8d2")
	for dims in [Vector3(0.13,3.8,0.13),Vector3(0.13,3.8,0.13),Vector3(10,0.12,0.13)]:
		var obj:=MeshInstance3D.new()
		var mesh:=BoxMesh.new()
		mesh.size=dims
		obj.mesh=mesh
		obj.material_override=material
		obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(obj)
		bars.append(obj)
	bars[0].position=Vector3(-5,1.9,0)
	bars[1].position=Vector3(5,1.9,0)
	bars[2].position=Vector3(0,3.8,0)
	label=Label3D.new()
	label.position=Vector3(0,4.35,0)
	label.font_size=42
	label.pixel_size=0.012
	label.modulate=Color("f1fff9")
	label.outline_size=5
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test=false
	add_child(label)
	hide()

func update_marker(event,world:HarborWorld,car_position:Vector3)->void:
	var target:Variant=event.target_point()
	if not target is Vector2:
		hide()
		return
	var p:Vector2=target
	var near:=p.distance_to(Vector2(car_position.x,car_position.z))<155
	visible=near
	if not near:
		return
	var kind:String=event.active.kind
	var caption:="START" if event.state=="approach" else ("DRIFTZONE" if kind=="drift" else ("PARKBUCHT" if kind=="park" else ("ZIEL" if event.checkpoint==event.active.points.size()-1 else "TOR %d"%event.checkpoint)))
	if p==old_target and kind==old_kind and caption==old_text:
		return
	old_target=p
	old_kind=kind
	old_text=caption
	position=Vector3(p.x,world.terrain_surface(p.x,p.y)+0.18,p.y)
	var points:PackedVector2Array=event.active.points
	var idx:int=event.checkpoint
	var direction:Vector2=points[mini(idx+1,points.size()-1)]-points[maxi(0,idx-1)]
	rotation.y=atan2(direction.x,direction.y)
	var half:=1.6 if kind=="park" and idx>0 else 5.0
	for i in range(2):
		bars[i].position.x=half*float(2*i-1)
	bars[2].scale.x=half/5.0
	material.albedo_color=Color("ffc171") if kind in ["speed","drag"] else (Color("df98f3") if kind=="drift" else Color("78e8d2"))
	label.text=caption
