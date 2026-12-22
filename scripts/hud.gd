class_name DriveHud
extends CanvasLayer

signal reset_pressed
signal camera_pressed
signal look_dragged(delta: Vector2)
signal look_active(active: bool)
signal lights_pressed
signal garage_pressed
signal blink(dir: int)
signal shift(mode: String)
signal menu_requested
signal travel_requested(index:int)
signal activity_selected(index:int)
signal activity_cancelled
signal photo_toggled(active:bool)
var photo_open:=false
var photo_zoom:=1.0
var activity:RefCounted
var events_open:=false
var rpm_limit:=7000.0
var nav:=preload("res://scripts/navigation.gd").new()
var map_open:=false
var map_selected:=0
var waypoint:Variant=null
var map_routes:Array[PackedVector2Array]=[]
var places:Array[Dictionary]=[]
var imported_map:=false
var atlas_bounds:=Rect2(Vector2(-1440,-1440),Vector2(2880,2300))
var place_page:=0
var map_grid:Dictionary={}
var atlas_lines:=PackedVector2Array()
var atlas_screen:=PackedVector2Array()
var atlas_cache_rect:=Rect2()
const MAP_CELL:=256.0
var menu_open:=false
var workshop_open:=false
var wheel_mode:=true
# 540 degrees lock-to-lock. A quarter turn is still useful at city
# speed while full circular gestures reach the mechanical steering stop.
const WHEEL_MAX_ANGLE:=TAU*0.75
const WHEEL_TOUCH_GAIN:=1.65
var steering_angle:=0.0
var map_pos:=Vector3.ZERO
var destination:=Vector3.ZERO
var heading:=0.0
var parking_mode:=false
var hand:=false
var buttons := true
var gas := 0.0
var brake := 0.0
var steer := 0.0
var root: Control
var wheel_visual:Node2D
var redraw_elapsed:=0.0
var redraw_in_menu:=false
var rpm:=0.0
var current_ratio:=1
var speed := 0.0
var info := ""
var gear := "D"
var controls_enabled := true
var signal_dir := 0
var headlights_on:=false
var touches := {}
var positions := {}
const LOOK_ROLE := 13
var font := ThemeDB.fallback_font
var muted := Color("bdc9ce")
var accent := Color("7fe3c7")
var background := Color("0d141bd9")

func _ready() -> void:
	root=Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	root.draw.connect(_draw_hud)
	wheel_visual=Node2D.new()
	wheel_visual.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(wheel_visual)
	wheel_visual.draw.connect(_draw_wheel_visual)
	wheel_visual.hide()

func set_readout(kmh: float, description: String, current_gear: String) -> void:
	speed=kmh
	info=description
	gear=current_gear

# Touch targets and the painted control surfaces share the same rectangles.
# The scene centre stays free for continuous camera orbit gestures.
func _areas() -> Array[Rect2]:
	var s:=root.size
	return [
		Rect2(24,s.y-256,232,232) if wheel_mode else Rect2(24,s.y-108,270,82),
		Rect2(s.x-177,s.y-193,73,166),
		Rect2(s.x-86,s.y-240,60,213),
		Rect2(s.x-192,24,52,52),
		Rect2(s.x-128,24,52,52),
		Rect2(s.x-256,24,52,52),
		Rect2(s.x-320,24,52,52),
		Rect2(26,s.y-316,65,48),
		Rect2(102,s.y-316,65,48),
		Rect2(178,s.y-316,78,48),
		Rect2(s.x-252,s.y-213,56,186),
		Rect2(s.x-64,24,52,52),
		Rect2(s.x-252,s.y-277,56,52)
	]

func _map_rect()->Rect2:
	return Rect2(24,22,186,164)

func _route_rect()->Rect2:
	return Rect2(root.size.x*0.5-220,24,440,48)

func _input(e: InputEvent) -> void:
	if e is InputEventMouse and DisplayServer.is_touchscreen_available():
		return
	if root==null or menu_open or workshop_open:
		return
	if events_open:
		if e is InputEventScreenTouch and e.pressed or e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
			_event_press(e.position)
		return
	if map_open:
		if e is InputEventScreenTouch and e.pressed or e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
			_map_press(e.position)
		return
	if e is InputEventScreenTouch:
		if e.pressed and not e.canceled:
			_press(e.index,e.position)
		else:
			_release(e.index)
	elif e is InputEventScreenDrag:
		if touches.has(e.index):
			_drag(e.index,e.position)
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if e.pressed:
			_press(-1,e.position)
		else:
			_release(-1)
	elif e is InputEventMouseMotion and touches.has(-1):
		_drag(-1,e.position)

func _drag(id:int,p:Vector2)->void:
	if not touches.has(id):
		return
	if touches[id]==LOOK_ROLE:
		var old:Vector2=positions[id]
		# Normalize screen differences to a 640-high logical viewport.
		look_dragged.emit((p-old)*(640.0/maxf(root.size.y,1.0)))
		positions[id]=p
		return
	if touches[id]==0 and wheel_mode:
		var center:=_areas()[0].get_center()
		var old:Vector2=positions[id]
		if old.distance_to(center)>22 and p.distance_to(center)>22:
			var change:float=(old-center).angle_to(p-center)
			# Crossing the dead zone does not snap to the opposite lock.
			if absf(change)<PI*0.85:
				steering_angle=clampf(steering_angle+change*WHEEL_TOUCH_GAIN,-WHEEL_MAX_ANGLE,WHEEL_MAX_ANGLE)
	positions[id]=p

func _press(id: int,p: Vector2) -> void:
	if photo_open:
		if Rect2(root.size.x-158,20,134,48).has_point(p):
			photo_open=false
			cancel_touches()
			photo_toggled.emit(false)
		elif Rect2(root.size.x-294,20,58,48).has_point(p):
			photo_zoom=clampf(photo_zoom-0.15,0.65,1.7)
		elif Rect2(root.size.x-226,20,58,48).has_point(p):
			photo_zoom=clampf(photo_zoom+0.15,0.65,1.7)
		elif not touches.values().has(LOOK_ROLE):
			touches[id]=LOOK_ROLE
			positions[id]=p
			look_active.emit(true)
		return
	if controls_enabled and speed<4.0 and _photo_button().has_point(p):
		cancel_touches()
		photo_zoom=1.0
		photo_open=true
		photo_toggled.emit(true)
		return
	var areas := _areas()
	if controls_enabled and activity!=null and not activity.entries.is_empty() and _events_button().has_point(p):
		events_open=true
		cancel_touches()
		return
	if _map_rect().has_point(p) and controls_enabled:
		map_open=true
		cancel_touches()
		return
	if not controls_enabled:
		if areas[5].has_point(p):
			garage_pressed.emit()
		return
	for i in range(areas.size()):
		if not areas[i].has_point(p):
			continue
		if i<3:
			# Each analog control owns at most one finger.
			if touches.values().has(i):
				return
			touches[id]=i
			positions[id]=p
		elif i==9:
			if wheel_mode:
				wheel_mode=false
				buttons=true
			elif buttons:
				buttons=false
			else:
				wheel_mode=true
			steering_angle=0
		elif i==10:
			shift.emit(["R","P","D"][clampi(int((p.y-areas[10].position.y)/62),0,2)])
		elif i==11:
			menu_requested.emit()
		elif i==12:
			touches[id]=12
			positions[id]=p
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
	# A free scene touch is distinct from every driving control. Starting on
	# a control owns that finger until release, even if it leaves its area.
	if touches.values().has(LOOK_ROLE):
		return
	if _map_rect().has_point(p) or _route_rect().has_point(p):
		return
	if _photo_button().has_point(p) or _events_button().has_point(p) or _instrument_rect().has_point(p) or (activity!=null and activity.state!="idle" and _event_status_rect().has_point(p)):
		return
	touches[id]=LOOK_ROLE
	positions[id]=p
	look_active.emit(true)

func _release(id: int) -> void:
	var was_look:bool=touches.get(id,-1)==LOOK_ROLE
	touches.erase(id)
	positions.erase(id)
	if was_look:
		look_active.emit(false)

func cancel_touches()->void:
	var had_look:=touches.values().has(LOOK_ROLE)
	touches.clear()
	positions.clear()
	if had_look:
		look_active.emit(false)
	steering_angle=0.0

func _process(dt: float) -> void:
	if root==null:
		return
	var areas := _areas()
	hand=touches.values().has(12)
	if not touches.values().has(0):
		steering_angle=move_toward(steering_angle,0,dt*13.0)
	var g := 0.0
	var b := 0.0
	var wheel_input:=clampf(steering_angle/WHEEL_MAX_ANGLE,-1.0,1.0)
	var st:=signf(wheel_input)*pow(absf(wheel_input),0.82) if wheel_mode else 0.0
	if controls_enabled and not map_open and not events_open and not photo_open:
		for id in touches:
			var role: int=touches[id]
			if role>=areas.size():
				continue
			var p: Vector2=positions[id]
			var r: Rect2=areas[role]
			if role==0 and not wheel_mode:
				st=clampf((p.x-r.get_center().x)/(r.size.x*0.43),-1,1)
				if buttons:
					st=signf(st) if absf(st)>0.08 else 0.0
			elif role==1:
				b=maxf(b,clampf((r.end.y-p.y)/(r.size.y*0.92),0,1))
			elif role==2:
				g=maxf(g,clampf((r.end.y-p.y)/(r.size.y*0.92),0,1))
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			g=1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			b=1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			st=-1.0
		elif Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			st=1.0
	elif not photo_open:
		cancel_touches()
	gas=move_toward(gas,g,dt*12.0)
	brake=move_toward(brake,b,dt*14.0)
	steer=move_toward(steer,st,dt*11.0)
	# The wheel is a retained CanvasItem. Keep exactly the same geometry;
	# rotate it directly at display rate instead of rebuilding its arcs.
	wheel_visual.visible=wheel_mode and controls_enabled and not (menu_open or workshop_open or map_open or events_open or photo_open)
	if wheel_visual.visible:
		wheel_visual.position=areas[0].get_center()
		wheel_visual.rotation=steering_angle
	# 120 Hz input and vehicle control, but regenerate HUD draw commands at
	# most 60 Hz. In the showroom the driving overlay is empty/static.
	redraw_elapsed+=dt
	var in_menu:=menu_open or workshop_open
	if in_menu!=redraw_in_menu or (not in_menu and redraw_elapsed>=1.0/60.0):
		redraw_elapsed=fmod(redraw_elapsed,1.0/60.0)
		redraw_in_menu=in_menu
		root.queue_redraw()

var panel_styles:Dictionary={}

func _panel(r: Rect2,c: Color,radius: int=14) -> void:
	var key:=Vector2i(c.to_rgba32(),radius)
	if not panel_styles.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color=c
		style.set_corner_radius_all(radius)
		style.border_color=Color("65778275")
		style.set_border_width_all(1)
		panel_styles[key]=style
	root.draw_style_box(panel_styles[key],r)

func _text(p: Vector2,t: String,size: int,color: Color=Color.WHITE) -> void:
	root.draw_string(font,p,t,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func _center(r: Rect2,t: String,size: int,color: Color=Color.WHITE) -> void:
	var width := font.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	_text(r.get_center()+Vector2(-width*0.5,float(size)*0.34),t,size,color)

func _draw_wheel_visual()->void:
	var c:=Vector2.ZERO
	# Sculpted rim, satin-metal spokes and a padded centre. Static retained
	# geometry only rotates, it is not rebuilt when the wheel angle changes.
	wheel_visual.draw_circle(c,109,Color("141a2188"))
	wheel_visual.draw_arc(c,98,0,TAU,92,Color("090e13eb"),26,true)
	wheel_visual.draw_arc(c,104,0,TAU,92,Color("333f48"),11,true)
	wheel_visual.draw_arc(c,110,0,TAU,92,Color("a5b1b8b0"),1.7,true)
	wheel_visual.draw_arc(c,87,0,TAU,76,Color("5a656b"),2,true)
	for angle in [0.0,PI,PI/2]:
		var dir:=Vector2.RIGHT.rotated(angle)
		var n:=dir.orthogonal()
		wheel_visual.draw_colored_polygon(PackedVector2Array([dir*20+n*15,dir*88+n*10,dir*88-n*10,dir*20-n*15]),Color("242e36"))
		wheel_visual.draw_line(dir*43,dir*83,Color("a3afb5"),4,true)
	wheel_visual.draw_circle(c,37,Color("101820"))
	wheel_visual.draw_arc(c,35,0,TAU,40,Color("637078"),1.8,true)
	wheel_visual.draw_colored_polygon(PackedVector2Array([Vector2(-13,-7),Vector2(13,-7),Vector2(9,8),Vector2(-9,8)]),Color("b8c2c5"))
	wheel_visual.draw_arc(c,98,-1.64,-1.50,10,accent,20,true)

# Both maps are rendered from the actual road network, including curved
# outer roads; no fictitious grid surrounds the vehicle.
func _clip_line(a:Vector2,b:Vector2,rect:Rect2)->PackedVector2Array:
	var delta:=b-a
	var lo:=0.0
	var hi:=1.0
	for k in range(4):
		var p:float=[-delta.x,delta.x,-delta.y,delta.y][k]
		var q:float=[a.x-rect.position.x,rect.end.x-a.x,a.y-rect.position.y,rect.end.y-a.y][k]
		if absf(p)<0.00001:
			if q<0:
				return PackedVector2Array()
		else:
			var ratio:=q/p
			if p<0:
				lo=maxf(lo,ratio)
			else:
				hi=minf(hi,ratio)
			if lo>hi:
				return PackedVector2Array()
	return PackedVector2Array([a+delta*lo,a+delta*hi])

## Index map segments in small cells, so the mini-map does not scan the
## entire 200+ km² road network each frame. Cache the whole-region overview.
func configure_imported_map(lines:Array[PackedVector2Array],bounds:Rect2,tree:SceneTree=null)->void:
	await configure_region_map(lines,bounds,true,tree)

func configure_region_map(lines:Array[PackedVector2Array],bounds:Rect2,is_imported:bool=false,tree:SceneTree=null)->void:
	imported_map=is_imported
	atlas_bounds=bounds.grow(40.0) if is_imported else bounds
	map_grid.clear()
	atlas_lines.clear()
	atlas_screen.clear()
	place_page=0
	for k in range(lines.size()):
		var path:=lines[k]
		if path.size()<2:
			continue
		var last_overview:=path[0]
		for i in range(1,path.size()):
			var a:=path[i-1]
			var b:=path[i]
			# Resample oversized source segments before indexing them.
			var count:=maxi(1,ceili(a.distance_to(b)/MAP_CELL))
			for j in range(count):
				var u:=a.lerp(b,float(j)/count)
				var v:=a.lerp(b,float(j+1)/count)
				var lo:=Vector2i((u.min(v)/MAP_CELL).floor())
				var hi:=Vector2i((u.max(v)/MAP_CELL).floor())
				for x in range(lo.x,hi.x+1):
					for y in range(lo.y,hi.y+1):
						var cell:=Vector2i(x,y)
						var bucket:PackedVector2Array=map_grid.get(cell,PackedVector2Array())
						bucket.append(u)
						bucket.append(v)
						map_grid[cell]=bucket
			if i==path.size()-1 or last_overview.distance_to(b)>=(50.0 if imported_map else 12.0):
				atlas_lines.append(last_overview)
				atlas_lines.append(b)
				last_overview=b
		if tree!=null and k%128==0:
			await tree.process_frame

func _draw_imported_routes(center:Vector2,origin:Vector2,scale_factor:float,rect:Rect2,width:float)->void:
	if map_open:
		if atlas_cache_rect!=rect or atlas_screen.is_empty():
			atlas_cache_rect=rect
			atlas_screen.clear()
			for p in atlas_lines:
				atlas_screen.append(center+(p-origin)*scale_factor)
		if atlas_screen.size()>=2:
			root.draw_multiline(atlas_screen,Color("82929d"),1.1 if imported_map else 2.5,true)
	else:
		var low:=origin+(rect.position-center)/scale_factor
		var high:=origin+(rect.end-center)/scale_factor
		var lo:=Vector2i((low/MAP_CELL).floor())
		var hi:=Vector2i((high/MAP_CELL).floor())
		var drawn:=PackedVector2Array()
		for x in range(lo.x,hi.x+1):
			for y in range(lo.y,hi.y+1):
				var bucket:PackedVector2Array=map_grid.get(Vector2i(x,y),PackedVector2Array())
				for i in range(0,bucket.size(),2):
					var a:=center+(bucket[i]-origin)*scale_factor
					var b:=center+(bucket[i+1]-origin)*scale_factor
					var part:=_clip_line(a,b,rect)
					if part.size()==2:
						drawn.append_array(part)
		if drawn.size()>=2:
			root.draw_multiline(drawn,Color("82929d"),width,true)
	_draw_route_overlay(center,origin,scale_factor,rect,width)

func _draw_routes(center:Vector2,origin:Vector2,scale_factor:float,rect:Rect2,width:float)->void:
	if not map_grid.is_empty():
		_draw_imported_routes(center,origin,scale_factor,rect,width)
		return
	var segments:=PackedVector2Array()
	for path in map_routes:
		if path.size()<2:
			continue
		# Simplify the baked 3m road to roughly 12m on map. Straight city
		# lines remain intact; curved roads are still accurately drawn.
		var step:=4 if path.size()>8 else 1
		var prev:=center+(path[0]-origin)*scale_factor
		for i in range(step,path.size()+step-1,step):
			var next:=center+(path[mini(i,path.size()-1)]-origin)*scale_factor
			if maxf(prev.x,next.x)>=rect.position.x and minf(prev.x,next.x)<=rect.end.x and maxf(prev.y,next.y)>=rect.position.y and minf(prev.y,next.y)<=rect.end.y:
				var p:=_clip_line(prev,next,rect)
				if p.size()==2:
					segments.append_array(p)
			prev=next
	if segments.size()>=2:
		root.draw_multiline(segments,Color("82929d"),width,true)
	_draw_route_overlay(center,origin,scale_factor,rect,width)

func _draw_route_overlay(center:Vector2,origin:Vector2,scale_factor:float,rect:Rect2,width:float)->void:
	if waypoint is Vector2 and nav.goal==waypoint:
		var line:=nav.route
		var limit:=mini(line.size(),240) if imported_map and not map_open else line.size()
		var step:=6 if imported_map and map_open else 2
		var segments:=PackedVector2Array()
		for i in range(1,limit,step):
			var a:=center+(line[i-1]-origin)*scale_factor
			var b:=center+(line[mini(i+step-1,limit-1)]-origin)*scale_factor
			if not Rect2(a,b-a).abs().grow(1).intersects(rect):
				continue
			var part:=_clip_line(a,b,rect)
			if part.size()==2:
				segments.append_array(part)
		if segments.size()>=2:
			root.draw_multiline(segments,Color("ffb446"),width+2.0,true)

func _arrow(c:Vector2)->void:
	var forward:=Vector2(sin(heading),cos(heading))
	root.draw_colored_polygon(PackedVector2Array([c+forward*13,c+forward.rotated(2.5)*10,c+forward.rotated(-2.5)*10]),accent)

func _map()->void:
	var r:=_map_rect()
	_panel(r,Color("10202ae0"),18)
	var c:=r.get_center()+Vector2(0,-7)
	var current:=Vector2(map_pos.x,map_pos.z)
	var clip:=Rect2(r.position+Vector2(8,8),r.size-Vector2(16,30))
	_draw_routes(c,current,0.72,clip,4)
	if parking_mode or waypoint is Vector2:
		var goal:Vector2=Vector2(destination.x,destination.z) if parking_mode else waypoint
		root.draw_circle(c+((goal-current)*0.72).limit_length(61),5,accent)
	root.draw_circle(c,17,Color("0c151caa"))
	_arrow(c)
	_text(r.position+Vector2(12,21),"N",13,Color("b6c8cf"))
	_text(r.position+Vector2(12,r.size.y-8),"KARTE",13,Color("c5d5db"))
	_text(r.end-Vector2(27,8),"↗",17,Color("c5d5db"))

func _atlas_rect()->Rect2:
	return Rect2(24,76,root.size.x-322,root.size.y-105)

func _atlas_scale()->float:
	var rect:=_atlas_rect()
	return minf(rect.size.x/maxf(1.0,atlas_bounds.size.x),rect.size.y/maxf(1.0,atlas_bounds.size.y))

func _atlas_point(p:Vector2)->Vector2:
	return _atlas_rect().get_center()+(p-atlas_bounds.get_center())*_atlas_scale()

func _draw_atlas()->void:
	var full:=Rect2(Vector2.ZERO,root.size)
	root.draw_rect(full,Color("0c1923f8"))
	_text(Vector2(30,48),"OPEN WORLD  /  KARTE" if imported_map else "NORDHAFEN  /  KARTE",27,Color("73d6c6"))
	_text(Vector2(350,46),("%d m  ·  %s"%[roundi(nav.remaining),nav.instruction]) if waypoint is Vector2 else "Straße antippen für ein eigenes Ziel",16,Color("ffce85"))
	var rect:=_atlas_rect()
	_panel(rect,Color("172e31"),10)
	if not imported_map:
		var water:=Rect2(_atlas_point(Vector2(-248,226)),Vector2(496,455)*_atlas_scale())
		root.draw_rect(water,Color("21465a"))
	_draw_routes(rect.get_center(),atlas_bounds.get_center(),_atlas_scale(),rect.grow(-6),3.7)
	for i in range(places.size()):
		var p:Vector2=_atlas_point(places[i].point)
		var col:=accent if i==map_selected else Color("75d7c6")
		root.draw_circle(p,7 if i==map_selected else 5,col)
		var label:=str(places[i].name)
		_text(p+Vector2(9,-9),label,13,Color.WHITE)
	if activity!=null:
		for event in activity.entries:
			var start:Vector2=_atlas_point(event.points[0])
			root.draw_circle(start,9,Color("d8b576"),false,2.0)
	_arrow(_atlas_point(Vector2(map_pos.x,map_pos.z)))
	if waypoint is Vector2:
		root.draw_circle(_atlas_point(waypoint),10,Color("ffb55a"),false,2.0)
	var side:=root.size.x-282
	_panel(Rect2(side,76,258,root.size.y-105),background)
	_text(Vector2(side+14,105),"ZIELE",18,Color("b5d7d2"))
	var rows:=_place_rows()
	place_page=clampi(place_page,0,maxi(0,ceili(float(places.size())/rows)-1))
	for i in range(place_page*rows,mini((place_page+1)*rows,places.size())):
		var r:=Rect2(side+10,117+(i-place_page*rows)*42,238,38)
		_panel(r,Color("28625e") if i==map_selected else Color("263844"),6)
		_text(r.position+Vector2(12,25),str(places[i].name),16)
	var bottom:=root.size.y-120
	if places.size()>rows:
		var prev:=Rect2(side+10,bottom-34,115,29)
		var next:=Rect2(side+130,bottom-34,118,29)
		_panel(prev,Color("354d58"),5)
		_panel(next,Color("354d58"),5)
		_center(prev,"‹ Vorherige",14)
		_center(next,"Nächste ›",14)
	for i in range(2):
		var r:=Rect2(side+10,bottom+i*41,238,37)
		_panel(r,Color("73d6c6") if i==1 else Color("354d58"),7)
		_center(r,"Hierher fahren" if i==0 else "Schnellreise",16,Color("122a2c") if i==1 else Color.WHITE)
	if waypoint is Vector2:
		_panel(Rect2(root.size.x-338,17,177,43),Color("583833"),7)
		_center(Rect2(root.size.x-338,17,177,43),"Route beenden",16)
	var close:=Rect2(root.size.x-150,17,125,43)
	_panel(close,Color("334856"),7)
	_center(close,"Schließen",18)

func _place_rows()->int:
	return maxi(1,floori((root.size.y-120-34-117)/42.0))

func _map_press(p:Vector2)->void:
	if waypoint is Vector2 and Rect2(root.size.x-338,17,177,43).has_point(p):
		activity_cancelled.emit()
		waypoint=null
		nav.goal=null
		nav.route.clear()
		return
	if Rect2(root.size.x-150,17,125,43).has_point(p):
		map_open=false
		return
	var side:=root.size.x-282
	var rows:=_place_rows()
	var bottom:=root.size.y-120
	if places.size()>rows:
		if Rect2(side+10,bottom-34,115,29).has_point(p):
			place_page=maxi(0,place_page-1)
			return
		if Rect2(side+130,bottom-34,118,29).has_point(p):
			place_page=mini(ceili(float(places.size())/rows)-1,place_page+1)
			return
	for i in range(places.size()):
		var visible_row:=i>=place_page*rows and i<(place_page+1)*rows
		if (visible_row and Rect2(side+10,117+(i-place_page*rows)*42,238,38).has_point(p)) or p.distance_to(_atlas_point(places[i].point))<14:
			map_selected=i
			place_page=i/rows
			return
	if _atlas_rect().has_point(p):
		activity_cancelled.emit()
		var raw:Vector2=(p-_atlas_rect().get_center())/_atlas_scale()+atlas_bounds.get_center()
		waypoint=nav.snap_point(raw)
		parking_mode=false
		nav.update(Vector2(map_pos.x,map_pos.z),waypoint,heading,true)
		return
	if map_selected>=0 and map_selected<places.size():
		if Rect2(side+10,bottom,238,37).has_point(p):
			activity_cancelled.emit()
			waypoint=places[map_selected].point
			if imported_map:
				var p3:Vector3=places[map_selected].position
				nav.goal_elevation=p3.y
			parking_mode=false
			nav.update(Vector2(map_pos.x,map_pos.z),waypoint,heading,true)
			map_open=false
		elif Rect2(side+10,bottom+41,238,37).has_point(p):
			map_open=false
			travel_requested.emit(map_selected)

func _photo_button()->Rect2:
	return Rect2(root.size.x-116,88,104,42)

func _events_button()->Rect2:
	return Rect2(root.size.x-238,88,112,42)

func _event_status_rect()->Rect2:
	return Rect2(root.size.x*0.5-204,82,408,68)

func _instrument_rect()->Rect2:
	return Rect2(root.size.x*0.5-132,root.size.y-190,264,184)

func _event_card(index:int)->Rect2:
	var h:=minf(72.0,(root.size.y-143.0)/6.0-6.0)
	var w:=(root.size.x-82.0)*0.5
	return Rect2(32+(index%2)*(w+18),92+floori(index/2.0)*(h+6),w,h)

func _draw_events()->void:
	root.draw_rect(Rect2(Vector2.ZERO,root.size),Color("0a1620fa"))
	_text(Vector2(32,43),"FAHRFESTIVAL",29,Color("e9f4f4"))
	_text(Vector2(32,70),"%d Cr     •     %d Events abgeschlossen     •     %d persönliche Bestzeiten"%[activity.credits,activity.completed,activity.records.size()],16,Color("83cdbf"))
	var close:=Rect2(root.size.x-150,24,118,48)
	_panel(close,Color("344a53"),7)
	_center(close,"Schließen",18)
	if activity.state!="idle":
		var cancel:=Rect2(root.size.x-335,24,170,48)
		_panel(cancel,Color("563b39"),7)
		_center(cancel,"Event abbrechen",16)
	for i in range(activity.entries.size()):
		var event:Dictionary=activity.entries[i]
		var r:=_event_card(i)
		var selected:bool=activity.active.get("id","")==event.id
		var tint:=Color("dcae74") if event.kind in ["drag","speed"] else (Color("d49be1") if event.kind=="drift" else Color("83d3bf"))
		_panel(r,Color("294e4e") if selected else Color("1b2c37"),7)
		root.draw_rect(Rect2(r.position+Vector2(0,7),Vector2(4,r.size.y-14)),tint)
		_text(r.position+Vector2(14,22),str(event.title),20)
		_text(r.position+Vector2(14,43),str(activity.type_name(event.kind))+"  ·  "+str(event.region),14,tint)
		_text(r.position+Vector2(14,62),activity.rule(event),13,muted)
		if activity.records.has(event.id):
			var record:String=activity.format_value(event.kind,float(activity.records[event.id]))
			_text(r.position+Vector2(r.size.x-125,22),record,16,Color("f1d49a"))
	_text(Vector2(32,root.size.y-17),"Event wählen → Navi zum Start folgen. Schnellreisen und Reset beenden einen laufenden Versuch.",15,muted)

func _event_press(p:Vector2)->void:
	if Rect2(root.size.x-150,24,118,48).has_point(p):
		events_open=false
		return
	if activity.state!="idle" and Rect2(root.size.x-335,24,170,48).has_point(p):
		activity_cancelled.emit()
		return
	for i in range(activity.entries.size()):
		if _event_card(i).has_point(p):
			activity_selected.emit(i)
			events_open=false
			cancel_touches()
			return

func _draw_instrument()->void:
	var r:=_instrument_rect()
	var c:=r.get_center()+Vector2(0,5)
	# Semi-circular RPM arc with a discrete redline and independent speed.
	# There is no full-screen post-processing or costly HUD texture layer.
	var start:=deg_to_rad(150.0)
	var finish:=deg_to_rad(390.0)
	root.draw_circle(c,77,Color("101820c2"))
	root.draw_arc(c,84,start,finish,64,Color("17242de7"),13,true)
	root.draw_arc(c,84,start,finish,64,Color("82939c70"),1.6,true)
	var fraction:=clampf(rpm/maxf(rpm_limit,1.0),0,1.0)
	if fraction>0.002:
		root.draw_arc(c,84,start,lerpf(start,finish,fraction),48,accent if fraction<0.86 else Color("f6ae66"),8,true)
	root.draw_arc(c,84,lerpf(start,finish,0.86),finish,12,Color("e85c55"),3,true)
	for j in range(13):
		var angle:=lerpf(start,finish,float(j)/12)
		var d:=Vector2.RIGHT.rotated(angle)
		root.draw_line(c+d*92,c+d*(99 if j%2==0 else 96),Color("c0ccd1"),1.5,true)
	_center(Rect2(c-Vector2(76,38),Vector2(152,53)),"%d"%roundi(speed),48,Color.WHITE)
	_center(Rect2(c-Vector2(55,-9),Vector2(110,24)),"km/h",15,muted)
	_center(Rect2(c+Vector2(-30,34),Vector2(60,30)),("D%d"%current_ratio if gear=="D" else gear),23,accent)
	_text(c+Vector2(-115,-57),"RPM",11,muted)

func _control_icon(r:Rect2,kind:int,active:bool=false)->void:
	var col:=accent if active else Color("e1e9ed")
	var c:=r.get_center()+Vector2(0,-5)
	_panel(r,Color("23453edb") if active else Color("101920bb"),23)
	match kind:
		3: # Headlight
			root.draw_arc(c+Vector2(-5,0),9,-PI/2,PI/2,18,col,2.2,true)
			root.draw_line(c+Vector2(-5,-9),c+Vector2(-5,9),col,2.2,true)
			for y in [-7,0,7]:
				root.draw_line(c+Vector2(6,y),c+Vector2(14,y+3),col,2,true)
		4: # Camera
			root.draw_rect(Rect2(c-Vector2(13,9),Vector2(26,18)),col,false,2.0)
			root.draw_circle(c,5.5,col,false,2.0,true)
			root.draw_line(c+Vector2(-6,-12),c+Vector2(5,-12),col,2,true)
		5: # Garage
			root.draw_polyline(PackedVector2Array([c+Vector2(-13,10),c+Vector2(-13,-4),c+Vector2(0,-13),c+Vector2(13,-4),c+Vector2(13,10),c+Vector2(-13,10)]),col,2,true)
			for y in [-1,4,9]:
				root.draw_line(c+Vector2(-8,y),c+Vector2(8,y),col,1.5,true)
		6: # Recovery
			root.draw_arc(c,10,-1.1,4.0,24,col,2.5,true)
			root.draw_colored_polygon(PackedVector2Array([c+Vector2(11,-11),c+Vector2(12,1),c+Vector2(1,-5)]),col)
		7,8:
			var d:float=-1.0 if kind==7 else 1.0
			root.draw_colored_polygon(PackedVector2Array([c+Vector2(d*14,0),c+Vector2(d*1,-10),c+Vector2(d*1,-5),c+Vector2(-13*d,-5),c+Vector2(-13*d,5),c+Vector2(d*1,5),c+Vector2(d*1,10)]),col)
		9:
			_center(Rect2(r.position,Vector2(r.size.x,r.size.y-4)),"WECHSEL",11,col)
		11:
			for y in [-7,0,7]:
				root.draw_line(c+Vector2(-12,y),c+Vector2(12,y),col,2,true)
		12:
			root.draw_circle(c,13,col,false,2.0,true)
			_center(Rect2(c-Vector2(15,14),Vector2(30,28)),"P",18,col)
	var labels:Dictionary={3:"Licht",4:"Kamera",5:"Garage",6:"Reset",11:"Menü",12:"Hand"}
	if labels.has(kind):
		_center(Rect2(r.position+Vector2(0,r.size.y-17),Vector2(r.size.x,15)),labels[kind],10,col)

func _draw_pedal(r:Rect2,amount:float,is_gas:bool)->void:
	var tint:=Color("39d38e") if is_gas else Color("ed6257")
	_panel(r,Color("111c24b8"),13)
	var track:=r.grow(-8)
	track.size.y-=21
	_panel(track,Color("1b2933dc"),8)
	var h:=track.size.y*clampf(amount,0,1)
	if h>1.0:
		_panel(Rect2(Vector2(track.position.x,track.end.y-h),Vector2(track.size.x,h)),tint.darkened(0.13),6)
	for i in range(1,7):
		var y:=lerpf(track.position.y,track.end.y,i/7.0)
		root.draw_line(Vector2(track.position.x+9,y),Vector2(track.end.x-9,y),Color("d4e4e63a"),2,true)
	_center(Rect2(r.position+Vector2(0,r.size.y-24),Vector2(r.size.x,22)),"GAS" if is_gas else "BREMSE",12,Color("eef4f6"))
	if amount>0.03:
		_center(Rect2(track.position,Vector2(track.size.x,28)),"%d%%"%roundi(amount*100),13,Color.WHITE)

func _draw_hud() -> void:
	if menu_open or workshop_open:
		return
	if photo_open:
		for i in range(3):
			var r:=Rect2(root.size.x-294+i*68,20,58 if i<2 else 134,48)
			_panel(r,Color("12232bdc"),7)
			_center(r,["−","+","Fertig"][i],21)
		return
	if events_open and activity!=null:
		_draw_events()
		return
	if map_open:
		_draw_atlas()
		return
	if not controls_enabled:
		_panel(_areas()[5],background)
		_center(_areas()[5],"FERTIG",16)
		return
	_map()
	var areas:=_areas()
	var info_rect:=_route_rect()
	_panel(info_rect,Color("101b25c4"),11)
	_center(info_rect,info,17,Color("e0edf1"))
	_draw_instrument()
	_panel(_photo_button(),Color("17252fc7") if speed<4.0 else Color("1a23286e"),11)
	_center(_photo_button(),"FOTO",14,Color.WHITE if speed<4.0 else muted)
	if activity!=null and not activity.entries.is_empty():
		_panel(_events_button(),Color("17252fc7"),11)
		_center(_events_button(),"EVENTS",14,accent)
		if activity.state!="idle":
			var event_rect:=_event_status_rect()
			_panel(event_rect,Color("102630d9"),10)
			_text(event_rect.position+Vector2(15,24),str(activity.active.title),18,accent)
			_text(event_rect.position+Vector2(15,49),activity.readout(Vector2(map_pos.x,map_pos.z)),15)
	for i in range(areas.size()):
		var a:=areas[i]
		if i==0:
			if wheel_mode:
				continue
			_panel(a,Color("101b25c4"),17)
			if buttons:
				for side in [-1,1]:
					var key:=Rect2(a.get_center()+Vector2(side*67-61,-32),Vector2(122,64))
					_panel(key,Color("236d65") if steer*side>0.1 else Color("283640"))
					_center(key,"‹" if side<0 else "›",42)
			else:
				root.draw_line(a.position+Vector2(28,a.size.y*0.5),a.end-Vector2(28,a.size.y*0.5),muted,3,true)
				root.draw_circle(a.get_center()+Vector2(steer*(a.size.x*0.41),0),25,accent)
		elif i in [1,2]:
			_draw_pedal(a,gas if i==2 else brake,i==2)
		elif i==10:
			_panel(a,Color("111b24b8"),14)
			for n in range(3):
				var mode:String=["R","P","D"][n]
				var slot:=Rect2(a.position+Vector2(4,n*62+3),Vector2(a.size.x-8,56))
				if gear==mode:
					_panel(slot,Color("377a6b"),10)
				_center(slot,mode,22,Color.WHITE if gear==mode else muted)
		else:
			_control_icon(a,i,(i==3 and headlights_on) or (i==7 and signal_dir<0) or (i==8 and signal_dir>0) or (i==12 and hand))

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel_touches()
		gas=0
		brake=0
		steer=0


