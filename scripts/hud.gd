class_name DriveHud
extends CanvasLayer

signal reset_pressed
signal camera_pressed
signal lights_pressed
signal garage_pressed
signal blink(dir: int)
signal shift
var buttons := true
var gas := 0.0
var brake := 0.0
var steer := 0.0
var root: Control
var speed := 0.0
var info := ""
var gear := "D"
var controls_enabled := true
var signal_dir := 0
var touches := {}
var positions := {}
var font := ThemeDB.fallback_font
var muted := Color("bdc9ce")
var accent := Color("85e1cf")
var background := Color("15212bea")

func _ready() -> void:
	root=Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	root.draw.connect(_draw_hud)

func set_readout(kmh: float, description: String, current_gear: String) -> void:
	speed=kmh
	info=description
	gear=current_gear

func _areas() -> Array[Rect2]:
	var s := root.size
	return [
		Rect2(30,s.y-104,270,72),
		Rect2(s.x-211,s.y-211,78,179),
		Rect2(s.x-111,s.y-254,81,222),
		Rect2(s.x-376,24,80,54),
		Rect2(s.x-286,24,80,54),
		Rect2(s.x-196,24,80,54),
		Rect2(s.x-106,24,80,54),
		Rect2(30,s.y-177,80,56),
		Rect2(124,s.y-177,80,56),
		Rect2(215,s.y-177,85,56),Rect2(s.x-208,s.y-287,76,62)
	]

func _input(e: InputEvent) -> void:
	if root==null:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_press(e.index,e.position)
		else:
			_release(e.index)
	elif e is InputEventScreenDrag:
		if touches.has(e.index):
			positions[e.index]=e.position
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press(-1,e.position)
		else:
			_release(-1)
	elif e is InputEventMouseMotion and touches.has(-1):
		positions[-1]=e.position

func _press(id: int,p: Vector2) -> void:
	var areas := _areas()
	if not controls_enabled:
		if areas[5].has_point(p):
			garage_pressed.emit()
		return
	for i in range(areas.size()):
		if not areas[i].has_point(p):
			continue
		if i<3:
			touches[id]=i
			positions[id]=p
		elif i==9:
			buttons=not buttons
		elif i==10:
			shift.emit()
		elif i==3:
			lights_pressed.emit()
		elif i==4:
			camera_pressed.emit()
		elif i==5:
			garage_pressed.emit()
		elif i==6:
			reset_pressed.emit()
		else:
			blink.emit(-1 if i==7 else 1)
		return

func _release(id: int) -> void:
	touches.erase(id)
	positions.erase(id)

func _process(dt: float) -> void:
	if root==null:
		return
	var areas := _areas()
	var g := 0.0
	var b := 0.0
	var st := 0.0
	if controls_enabled:
		for id in touches:
			var role: int=touches[id]
			var p: Vector2=positions[id]
			var r: Rect2=areas[role]
			if role==0:
				st=clampf((p.x-r.get_center().x)/(r.size.x*0.43),-1,1)
				if buttons:
					st=signf(st) if absf(st)>0.08 else 0.0
			elif role==1:
				b=maxf(b,clampf((r.end.y-p.y)/r.size.y+0.12,0.12,1))
			elif role==2:
				g=maxf(g,clampf((r.end.y-p.y)/r.size.y+0.12,0.12,1))
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			g=1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			b=1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			st=-1.0
		elif Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			st=1.0
	else:
		touches.clear()
		positions.clear()
	gas=move_toward(gas,g,dt*12.0)
	brake=move_toward(brake,b,dt*14.0)
	steer=move_toward(steer,st,dt*8.0)
	root.queue_redraw()

func _panel(r: Rect2,c: Color,radius: int=14) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color=c
	style.set_corner_radius_all(radius)
	style.border_color=Color("65778275")
	style.set_border_width_all(1)
	root.draw_style_box(style,r)

func _text(p: Vector2,t: String,size: int,color: Color=Color.WHITE) -> void:
	root.draw_string(font,p,t,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func _center(r: Rect2,t: String,size: int,color: Color=Color.WHITE) -> void:
	var width := font.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	_text(r.get_center()+Vector2(-width*0.5,float(size)*0.34),t,size,color)

func _draw_hud() -> void:
	var s:=root.size
	var areas:=_areas()
	_panel(Rect2(24,22,430,45),background,10)
	_text(Vector2(39,51),info,18,muted)
	var r:=Rect2(s.x*0.5-105,s.y-105,210,77)
	_panel(r,background,17)
	_text(r.position+Vector2(18,54),"%03d" % roundi(speed),43)
	_text(r.position+Vector2(116,34),"km/h",16,muted)
	_text(r.position+Vector2(119,57),gear,21,accent)
	for i in range(areas.size()):
		var a:=areas[i]
		var active:= i==1 and brake>0.01 or i==2 and gas>0.01 or i==7 and signal_dir<0 or i==8 and signal_dir>0
		_panel(a,Color("284f50ed") if active else background)
		if i==0 and buttons:
			for side in [-1,1]:
				var key:=Rect2(a.get_center()+Vector2(side*67-61,-32),Vector2(122,64))
				_panel(key,Color("236d65") if steer*side>0.1 else Color("27343f"))
				_center(key,"‹" if side<0 else "›",48)
		elif i==0:
			root.draw_line(a.position+Vector2(24,a.size.y*0.5),a.end-Vector2(24,a.size.y*0.5),Color("84979e"),3,true)
			root.draw_circle(a.get_center()+Vector2(steer*(a.size.x*0.41),0),25,accent)
			_center(Rect2(a.position,Vector2(42,a.size.y)),"‹",30)
			_center(Rect2(a.end-Vector2(42,a.size.y),Vector2(42,a.size.y)),"›",30)
		elif i in [1,2]:
			var amount:=gas if i==2 else brake
			var bar:=Rect2(a.position+Vector2(10,12),Vector2(6,a.size.y-25))
			root.draw_rect(bar,Color("74828a"))
			root.draw_rect(Rect2(Vector2(bar.position.x,bar.end.y-bar.size.y*amount),Vector2(bar.size.x,bar.size.y*amount)),accent)
			_center(a,"GAS" if i==2 else "STOP",19)
		else:
			_center(a,["LICHT","KAM","GARAGE","RESET","◀","▶","Slider" if buttons else "Tasten",gear][i-3],15 if i<7 or i==9 else 27)

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		touches.clear()
		positions.clear()
		gas=0
		brake=0
		steer=0
