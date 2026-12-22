class_name WorkshopUI
extends Control

signal close_requested
signal menu_requested
signal car_step(step:int)
signal tune_changed(key:String,value:Variant)
signal setup_requested(values:Dictionary)
signal paint_changed(hex:String,painted:bool)
signal orbit_dragged(delta:Vector2)
signal camera_set(angle:float)
signal zoom_changed(step:float)
signal lights_requested
signal dyno_requested
signal reset_requested
signal profile_requested(slot:int,save:bool)
signal surface_requested(kind:String,button:Button)

var vehicle:DriveVehicle
var section:="Karosserie"
var nav:VBoxContainer
var top:Panel
var rail:Panel
var inspector:Panel
var footer:Panel
var drag_area:Control
var content:VBoxContainer
var scroll:ScrollContainer
var title_label:Label
var status_label:Label
var stats_label:Label
var section_label:Label
var options:Dictionary={}
var fine_sliders:Dictionary={}
var nav_buttons:Dictionary={}
var color_picker:ColorPickerButton
var touch_id:=-2
var mouse_drag:=false
var profile_labels:Array[Label]=[]
var surface_available:=false

const BG:=Color("111c24ee")
const PANEL:=Color("15242df7")
const EDGE:=Color("30434b")
const ACCENT:=Color("73d6c6")
const MUTED:=Color("a7bbc2")
const FG:=Color("eff6f5")

func _ready()->void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	var th:=Theme.new()
	th.default_font_size=17
	theme=th
	drag_area=Control.new()
	drag_area.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(drag_area)
	drag_area.gui_input.connect(_orbit_input)
	top=_panel()
	var top_row:=HBoxContainer.new()
	_fill(top,top_row,10)
	top_row.add_theme_constant_override("separation",10)
	var brand:=_label("HAFENWERK",24,ACCENT)
	brand.custom_minimum_size.x=168
	top_row.add_child(brand)
	var prev:=_button("‹",func():car_step.emit(-1))
	prev.custom_minimum_size.x=54
	top_row.add_child(prev)
	title_label=_label("",23,FG)
	title_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	title_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	title_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	top_row.add_child(title_label)
	var next:=_button("›",func():car_step.emit(1))
	next.custom_minimum_size.x=54
	top_row.add_child(next)
	var home:=_button("Menü",func():menu_requested.emit())
	home.custom_minimum_size.x=92
	top_row.add_child(home)
	var done:=_button("Fahren  ›",func():close_requested.emit(),true)
	done.custom_minimum_size.x=128
	top_row.add_child(done)
	rail=_panel()
	nav=VBoxContainer.new()
	_fill(rail,nav,10)
	nav.add_theme_constant_override("separation",7)
	for item in TuningData.SECTIONS:
		var b:=_button(item,_set_section.bind(item))
		b.custom_minimum_size.y=47
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		nav.add_child(b)
		nav_buttons[item]=b
	var space:=Control.new()
	space.size_flags_vertical=Control.SIZE_EXPAND_FILL
	nav.add_child(space)
	status_label=_label("Live-Vorschau",13,MUTED)
	status_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	nav.add_child(status_label)
	inspector=_panel()
	var column:=VBoxContainer.new()
	_fill(inspector,column,12)
	column.add_theme_constant_override("separation",7)
	section_label=_label("",22,FG)
	column.add_child(section_label)
	var line:=HSeparator.new()
	column.add_child(line)
	scroll=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	content=VBoxContainer.new()
	content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",10)
	scroll.add_child(content)
	var restored:=_button("Kategorie zurücksetzen",_reset_section)
	column.add_child(restored)
	footer=_panel()
	var foot_col:=VBoxContainer.new()
	_fill(footer,foot_col,8)
	foot_col.add_theme_constant_override("separation",4)
	stats_label=_label("",16,FG)
	stats_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	foot_col.add_child(stats_label)
	var ang:=HBoxContainer.new()
	ang.alignment=BoxContainer.ALIGNMENT_CENTER
	ang.add_theme_constant_override("separation",5)
	foot_col.add_child(ang)
	for pair in [["Front",0.86],["Seite",PI*0.5],["Heck",PI+0.74]]:
		var b:=_button(pair[0],func():camera_set.emit(float(pair[1])))
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y=36
		ang.add_child(b)
	for pair in [["−",0.6],["+",-0.6]]:
		var b:=_button(pair[0],func():zoom_changed.emit(float(pair[1])))
		b.custom_minimum_size=Vector2(42,36)
		ang.add_child(b)
	var lights:=_button("Licht",func():lights_requested.emit())
	lights.custom_minimum_size.y=36
	ang.add_child(lights)
	resized.connect(_layout)
	_layout()
	_set_section(section)

func _layout()->void:
	if not top:
		return
	var w:=maxf(size.x,800)
	var h:=maxf(size.y,440)
	var left:=clampf(w*0.155,168,216)
	var right:=clampf(w*0.276,308,388)
	var top_h:=62.0
	var bottom_h:=98.0
	top.position=Vector2(10,8)
	top.size=Vector2(w-20,top_h)
	rail.position=Vector2(10,top_h+16)
	rail.size=Vector2(left,h-top_h-26)
	inspector.position=Vector2(w-right-10,top_h+16)
	inspector.size=Vector2(right,h-top_h-26)
	footer.position=Vector2(left+22,h-bottom_h-10)
	footer.size=Vector2(w-left-right-44,bottom_h)
	drag_area.position=Vector2(left+22,top_h+16)
	drag_area.size=Vector2(w-left-right-44,h-top_h-bottom_h-36)

func _style(bg:Color,border:Color=EDGE)->StyleBoxFlat:
	var st:=StyleBoxFlat.new()
	st.bg_color=bg
	st.border_color=border
	st.set_border_width_all(1)
	st.set_corner_radius_all(7)
	st.content_margin_left=11
	st.content_margin_right=11
	st.content_margin_top=5
	st.content_margin_bottom=5
	return st

func _panel()->Panel:
	var p:=Panel.new()
	p.mouse_filter=Control.MOUSE_FILTER_STOP
	p.add_theme_stylebox_override("panel",_style(PANEL))
	add_child(p)
	return p

func _fill(p:Control,c:Control,margin:int)->void:
	p.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.offset_left=margin
	c.offset_top=margin
	c.offset_right=-margin
	c.offset_bottom=-margin

func _label(text:String,pt:int,color:Color)->Label:
	var lab:=Label.new()
	lab.text=text
	lab.add_theme_font_size_override("font_size",pt)
	lab.add_theme_color_override("font_color",color)
	lab.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return lab

func _button(label:String,action:Callable,primary:bool=false)->Button:
	var b:=Button.new()
	b.text=label
	b.custom_minimum_size.y=40
	b.add_theme_font_size_override("font_size",17)
	b.add_theme_stylebox_override("normal",_style(ACCENT if primary else Color("20333c"),ACCENT if primary else EDGE))
	b.add_theme_stylebox_override("hover",_style(Color("34505a") if not primary else Color("9bf1db"),ACCENT))
	b.add_theme_stylebox_override("pressed",_style(Color("355c60"),ACCENT))
	b.add_theme_stylebox_override("focus",_style(Color("27454c"),ACCENT))
	b.add_theme_color_override("font_color",Color("102922") if primary else FG)
	b.add_theme_color_override("font_hover_color",FG if not primary else Color("102922"))
	b.pressed.connect(action)
	return b

func bind_car(car:DriveVehicle)->void:
	vehicle=car
	_refresh_values()

func _refresh_values()->void:
	if not is_instance_valid(vehicle):
		return
	title_label.text=str(vehicle.spec.name)
	var p:=vehicle.performance
	stats_label.text="%d PS*   ·   %d kg   ·   Grip %.2f   ·   %s"%[int(p.ps),int(p.mass),float(p.friction),["AWD","RWD","FWD","AWD"][vehicle.drive_layout]]
	if options.has("kit"):
		var label:String=TuningMesh.FIT[vehicle.spec.id][0]
		options.kit.set_item_text(1,label+" · Street")
		options.kit.set_item_text(2,label+" · Club")
		for item in ["front","rear","skirts"]:
			if options.has(item):
				for button in options[item].get_parent().get_children():
					button.disabled=vehicle.tune.kit>0
	for key in options:
		var opt:OptionButton=options[key]
		opt.select(clampi(int(vehicle.tune.get(key,0)),0,opt.item_count-1))
	for key in fine_sliders:
		var data:Array=fine_sliders[key]
		var value:=int(vehicle.tune.get(key,10))
		data[0].set_value_no_signal(value)
		data[1].text=TuningData.fine_text(key,value,float(data[2]))
		var supported:=not str(key).begins_with("fine_gear_") or int(str(key).get_slice("_",2))<=vehicle.ratios.size()
		data[3].visible=supported
	if is_instance_valid(color_picker):
		color_picker.color=Color.from_string(str(vehicle.tune.paint),Color.WHITE)

func refresh_stats()->void:
	_refresh_values()

func set_profile_status(occupied:Array[bool])->void:
	for i in range(profile_labels.size()):
		if is_instance_valid(profile_labels[i]):
			profile_labels[i].text="Setup %d  ·  %s"%[i+1,"gespeichert" if occupied[i] else "leer"]

func _set_section(new_section:String)->void:
	section=new_section
	section_label.text=section
	for key in nav_buttons:
		var b:Button=nav_buttons[key]
		b.add_theme_stylebox_override("normal",_style(Color("254e50") if key==section else Color("20333c"),ACCENT if key==section else EDGE))
		b.text=("  ●  " if key==section else "      ")+str(key)
	for child in content.get_children():
		content.remove_child(child)
		child.queue_free()
	options.clear()
	fine_sliders.clear()
	profile_labels.clear()
	color_picker=null
	scroll.scroll_vertical=0
	if section=="Lack & Folie":
		_add_paint()
	if section=="Räder":
		var hint:=_label("Felgenmaße und Sattelfarbe nutzen Zubehörfelgen. Reifendurchmesser bleibt erhalten.",13,MUTED)
		hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		content.add_child(hint)
	if section=="Karosserie":
		var hint:=_label("Modellpaket ersetzt Splitter, Schweller und Diffusor. Mit „Einzelteile“ wieder separat wählen.",13,MUTED)
		hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		content.add_child(hint)
	if section=="Feinsetup":
		_add_fine_setup()
	elif section=="Garage":
		_add_profiles()
	else:
		for row in TuningData.ROWS.get(section,[]):
			_add_option(str(row[0]),str(row[1]),row[2])
	if section=="Motor":
		var dyno:=_button("Motor anhören · 4 Sek.",func():dyno_requested.emit(),true)
		content.add_child(dyno)
		var note:=_label("*Leistung ist ein berechneter Spielwert. Klang aus Aufnahmen echter Autos, drehzahlabhängig bearbeitet.",13,MUTED)
		note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		content.add_child(note)
	if section=="Lack & Folie":
		var note:=_label("Tönung nutzt erkannte Fenster-Materialien; beim Audi sind die Scheiben bereits undurchsichtig.",13,MUTED)
		note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		content.add_child(note)
	status_label.text="Auto drehen: in der freien Fläche wischen. Alle Teile kostenlos."
	_refresh_values()

func _add_fine_setup()->void:
	var note:=_label("Feinabstimmung relativ zum verbauten Teil. Abtrieb wirkt mit gewähltem Aero-Paket; Gangwerte bleiben absteigend.",13,MUTED)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	content.add_child(note)
	var presets:=HBoxContainer.new()
	content.add_child(presets)
	for preset in ["Straße","Rundkurs","Drift"]:
		var button:=_button(preset,func():setup_requested.emit(TuningData.fine_preset(preset)))
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		button.add_theme_font_size_override("font_size",14)
		presets.add_child(button)
	for row in TuningData.FINE_ROWS:
		_add_fine_slider(str(row[0]),str(row[1]),float(row[2]))

func _add_fine_slider(key:String,label:String,step:float)->void:
	var box:=VBoxContainer.new()
	content.add_child(box)
	var header:=HBoxContainer.new()
	box.add_child(header)
	var name_label:=_label(label,15,MUTED)
	name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	header.add_child(name_label)
	var value_label:=_label(TuningData.fine_text(key,10,step),15,ACCENT)
	header.add_child(value_label)
	var bar:=HBoxContainer.new()
	box.add_child(bar)
	var slider:=HSlider.new()
	slider.min_value=0
	slider.max_value=20
	slider.step=1
	slider.value=10
	slider.custom_minimum_size.y=40
	slider.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(value:float):
		value_label.text=TuningData.fine_text(key,int(value),step)
	)
	slider.drag_ended.connect(func(changed:bool):
		if changed:
			tune_changed.emit(key,int(slider.value))
	)
	for delta in [-1,1]:
		var button:=_button("−" if delta<0 else "+",func():
			var value:=clampi(int(slider.value)+delta,0,20)
			tune_changed.emit(key,value)
		)
		button.custom_minimum_size.x=43
		bar.add_child(button)
		if delta<0:
			bar.add_child(slider)
	fine_sliders[key]=[slider,value_label,step,box]

func _add_option(key:String,label:String,values:Array)->void:
	var box:=VBoxContainer.new()
	box.add_theme_constant_override("separation",3)
	content.add_child(box)
	box.add_child(_label(label,15,MUTED))
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",4)
	box.add_child(row)
	var opt:=OptionButton.new()
	opt.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	opt.fit_to_longest_item=false
	opt.clip_text=true
	opt.custom_minimum_size.y=43
	opt.add_theme_stylebox_override("normal",_style(Color("253943"),EDGE))
	opt.add_theme_stylebox_override("hover",_style(Color("34505a"),ACCENT))
	opt.add_theme_stylebox_override("pressed",_style(Color("305958"),ACCENT))
	opt.add_theme_color_override("font_color",FG)
	opt.add_theme_font_size_override("font_size",16)
	var pop:=opt.get_popup()
	pop.add_theme_font_size_override("font_size",18)
	pop.add_theme_constant_override("v_separation",15)
	for item in values:
		opt.add_item(str(item))
	opt.item_selected.connect(func(id:int):
		tune_changed.emit(key,id)
	)
	var prev:=_button("‹",func():
		var id:=posmod(opt.selected-1,opt.item_count)
		opt.select(id)
		tune_changed.emit(key,id)
	)
	prev.custom_minimum_size.x=42
	row.add_child(prev)
	row.add_child(opt)
	var next:=_button("›",func():
		var id:=posmod(opt.selected+1,opt.item_count)
		opt.select(id)
		tune_changed.emit(key,id)
	)
	next.custom_minimum_size.x=42
	row.add_child(next)
	options[key]=opt

func _add_paint()->void:
	content.add_child(_label("Karosseriefarbe",15,MUTED))
	var grid:=GridContainer.new()
	grid.columns=4
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",6)
	content.add_child(grid)
	for hex in TuningData.PAINT_COLORS:
		var c:=Color(hex)
		var b:=Button.new()
		b.custom_minimum_size=Vector2(50,41)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.tooltip_text="#"+hex
		b.add_theme_stylebox_override("normal",_style(c,Color("d1d8d6")))
		b.add_theme_stylebox_override("pressed",_style(c.lightened(0.13),ACCENT))
		b.add_theme_stylebox_override("hover",_style(c.lightened(0.10),ACCENT))
		b.pressed.connect(func():paint_changed.emit(hex,true))
		grid.add_child(b)
	var row:=HBoxContainer.new()
	content.add_child(row)
	var original:=_button("Werkslack",func():paint_changed.emit("c43b2b",false))
	original.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(original)
	color_picker=ColorPickerButton.new()
	color_picker.text="Eigene Farbe"
	color_picker.edit_alpha=false
	color_picker.custom_minimum_size.y=42
	color_picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	color_picker.color_changed.connect(func(c:Color):paint_changed.emit(c.to_html(false),true))
	row.add_child(color_picker)

func _add_profiles()->void:
	var hint:=_label("Speichere drei individuelle Setups pro Fahrzeug. Auswahl oder Laden übernimmt alle Teile und Werte.",14,MUTED)
	hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	content.add_child(hint)
	for i in range(3):
		var lab:=_label("Setup %d"%[i+1],18,FG)
		content.add_child(lab)
		profile_labels.append(lab)
		var row:=HBoxContainer.new()
		content.add_child(row)
		for p in [["Speichern",true],["Laden",false]]:
			var save:bool=p[1]
			var b:=_button(p[0],func():profile_requested.emit(i,save))
			b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			row.add_child(b)
	var reset:=_button("Alle Teile auf Serie",_confirm_reset)
	content.add_child(reset)
	if surface_available:
		content.add_child(_label("Stadtoberflächen",15,MUTED))
		for pair in [["Straße 4K","road"],["Beton 4K","walk"],["Wand 4K","wall"]]:
			var btn:=_button(str(pair[0]),func():pass)
			var kind:String=pair[1]
			btn.pressed.connect(func():surface_requested.emit(kind,btn))
			content.add_child(btn)
	var credit:=_label("Fahrzeugmodelle: SRT Performance, Tanvir.Ahmed, Aditya Voxel, danok98, Manuel Contento, funkyJeans (300 SL) · CC BY 4.0. Soundaufnahmen: Andreabarata, Jonas Jocys, FiExhaust, Taz Ringer, TheLittleCrow, marcelweiss. Quellen und Lizenzen in RECORDED-AUDIO.md.",12,MUTED)
	credit.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	content.add_child(credit)
	profile_requested.emit(-1,false)

func _confirm_reset()->void:
	var popup:=ConfirmationDialog.new()
	popup.title="Fahrzeug zurücksetzen"
	popup.dialog_text="Alle aktiven Tuningteile auf Serie zurücksetzen? Gespeicherte Setups bleiben erhalten."
	popup.confirmed.connect(func():reset_requested.emit())
	popup.confirmed.connect(popup.queue_free)
	popup.canceled.connect(popup.queue_free)
	add_child(popup)
	popup.popup_centered(Vector2i(430,190))

func _reset_section()->void:
	if section=="Feinsetup":
		setup_requested.emit(TuningData.fine_preset("Straße"))
		return
	if section=="Garage":
		return
	for row in TuningData.ROWS.get(section,[]):
		var key:String=row[0]
		tune_changed.emit(key,TuningData.DEFAULTS[key])
	if section=="Lack & Folie":
		paint_changed.emit("c43b2b",false)
	_refresh_values()

func _orbit_input(event:InputEvent)->void:
	if event is InputEventScreenTouch:
		if event.pressed and touch_id==-2:
			touch_id=event.index
		elif not event.pressed and touch_id==event.index:
			touch_id=-2
	elif event is InputEventScreenDrag and event.index==touch_id:
		orbit_dragged.emit(event.relative)
	elif event is InputEventMouseButton and not DisplayServer.is_touchscreen_available():
		if event.button_index==MOUSE_BUTTON_LEFT:
			mouse_drag=event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_changed.emit(-0.4 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 0.4)
	elif event is InputEventMouseMotion and mouse_drag:
		orbit_dragged.emit(event.relative)
	accept_event()

