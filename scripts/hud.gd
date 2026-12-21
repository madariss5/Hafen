class_name DriveHud
extends CanvasLayer

signal reset_pressed
signal camera_pressed
signal lights_pressed
signal garage_pressed
signal blink(dir: int)

var gas := 0.0
var brake := 0.0
var steer := 0.0
var root: Control
var speed_label: Label
var info_label: Label
var gear_label: Label
var gas_slider: VSlider
var brake_slider: VSlider
var steer_slider: HSlider

func _ready() -> void:
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	speed_label = _label(Vector2(28, 28), 42)
	info_label = _label(Vector2(28, 78), 20)
	gear_label = _label(Vector2(28, 108), 20)
	gas_slider = _vslider(true)
	brake_slider = _vslider(false)
	steer_slider = HSlider.new()
	steer_slider.min_value = -1
	steer_slider.max_value = 1
	steer_slider.step = 0.01
	steer_slider.custom_minimum_size = Vector2(280, 48)
	steer_slider.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	steer_slider.position = Vector2(28, -78)
	root.add_child(steer_slider)
	_button("Licht", Vector2(-360, 18), lights_pressed)
	_button("Kamera", Vector2(-250, 18), camera_pressed)
	_button("Garage", Vector2(-140, 18), garage_pressed)
	_button("Reset", Vector2(-140, 64), reset_pressed)
	var left := _button_raw("◀", Vector2(28, -150))
	left.pressed.connect(func(): blink.emit(-1))
	var right := _button_raw("▶", Vector2(120, -150))
	right.pressed.connect(func(): blink.emit(1))
	steer_slider.value_changed.connect(func(v): steer = v)
	gas_slider.value_changed.connect(func(v): gas = v)
	brake_slider.value_changed.connect(func(v): brake = v)

func _process(_dt: float) -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not _touching():
		if absf(steer_slider.value) > 0.01 and not Input.is_key_pressed(KEY_A) and not Input.is_key_pressed(KEY_D):
			steer_slider.value = move_toward(steer_slider.value, 0.0, 0.08)
		if gas_slider.value > 0.0 and not Input.is_key_pressed(KEY_W):
			gas_slider.value = move_toward(gas_slider.value, 0.0, 0.08)
		if brake_slider.value > 0.0 and not Input.is_key_pressed(KEY_S):
			brake_slider.value = move_toward(brake_slider.value, 0.0, 0.08)
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		gas_slider.value = 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		brake_slider.value = 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		steer_slider.value = -1.0
	elif Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		steer_slider.value = 1.0

func set_readout(kmh: float, text: String, gear: String) -> void:
	speed_label.text = "%d km/h" % roundi(kmh)
	info_label.text = text
	gear_label.text = gear

func _touching() -> bool:
	return Input.get_connected_joypads().size() < 0

func _vslider(gas_side: bool) -> VSlider:
	var s := VSlider.new()
	s.min_value = 0
	s.max_value = 1
	s.step = 0.01
	s.custom_minimum_size = Vector2(64, 220)
	s.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	s.position = Vector2(-86 if gas_side else -168, -250)
	root.add_child(s)
	var tag := Label.new()
	tag.text = "GAS" if gas_side else "BREMSE"
	tag.position = s.position + Vector2(-8, 224)
	root.add_child(tag)
	return s

func _label(pos: Vector2, size: int) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.WHITE)
	root.add_child(l)
	return l

func _button(text: String, pos: Vector2, sig: Signal) -> void:
	var b := _button_raw(text, pos)
	b.pressed.connect(func(): sig.emit())

func _button_raw(text: String, pos: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(100, 40)
	if pos.x < 0:
		b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	else:
		b.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	b.position = pos
	root.add_child(b)
	return b
