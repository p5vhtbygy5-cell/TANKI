extends CanvasLayer
## Always on, including desktop, because mouse-to-touch emulation is how the
## owner tries the phone controls on Windows.

signal fire_pressed

const _STICK := 188.0
const _FIRE := 168.0

var move_vector := Vector2.ZERO
var pitch_vector := Vector2.ZERO
var debug_open := false

var _debug_panel: Panel
var _debug_label: Label


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var drive := Stick.new()
	drive.name = "DriveStick"
	_place_bottom_left(drive, 36.0, _STICK)
	drive.changed.connect(func(value: Vector2) -> void: move_vector = value)
	root.add_child(drive)
	root.add_child(_caption("jazda", 36.0, _STICK, false))

	var pitch := Stick.new()
	pitch.name = "PitchStick"
	_place_bottom_right(pitch, 220.0, _STICK)
	pitch.changed.connect(func(value: Vector2) -> void: pitch_vector = value)
	root.add_child(pitch)
	root.add_child(_caption("lufa", 220.0, _STICK, true))

	var fire := Button.new()
	fire.name = "FireButton"
	fire.text = "PUUF"
	fire.focus_mode = Control.FOCUS_NONE
	fire.mouse_filter = Control.MOUSE_FILTER_STOP
	_place_bottom_right(fire, 28.0, _FIRE)
	_style_fire(fire)
	fire.pressed.connect(func() -> void: fire_pressed.emit())
	root.add_child(fire)

	var dbg := Button.new()
	dbg.name = "DebugButton"
	dbg.text = "DBG"
	dbg.focus_mode = Control.FOCUS_NONE
	dbg.mouse_filter = Control.MOUSE_FILTER_STOP
	dbg.anchor_left = 1.0
	dbg.anchor_right = 1.0
	dbg.anchor_top = 0.0
	dbg.anchor_bottom = 0.0
	dbg.offset_right = -20.0
	dbg.offset_left = -92.0
	dbg.offset_top = 16.0
	dbg.offset_bottom = 56.0
	dbg.pressed.connect(toggle_debug)
	var dbg_style := StyleBoxFlat.new()
	dbg_style.bg_color = Color(0.22, 0.16, 0.1, 0.82)
	dbg_style.corner_radius_top_left = 8
	dbg_style.corner_radius_top_right = 8
	dbg_style.corner_radius_bottom_left = 8
	dbg_style.corner_radius_bottom_right = 8
	dbg.add_theme_stylebox_override("normal", dbg_style)
	dbg.add_theme_stylebox_override("hover", dbg_style)
	dbg.add_theme_stylebox_override("pressed", dbg_style)
	dbg.add_theme_stylebox_override("focus", dbg_style)
	dbg.add_theme_font_size_override("font_size", 16)
	dbg.add_theme_color_override("font_color", Color(1.0, 0.92, 0.75))
	dbg.add_theme_color_override("font_hover_color", Color(1.0, 0.92, 0.75))
	root.add_child(dbg)

	_debug_panel = Panel.new()
	_debug_panel.anchor_left = 0.0
	_debug_panel.anchor_right = 0.0
	_debug_panel.anchor_top = 0.0
	_debug_panel.anchor_bottom = 0.0
	_debug_panel.offset_left = 16.0
	_debug_panel.offset_top = 16.0
	_debug_panel.offset_right = 280.0
	_debug_panel.offset_bottom = 110.0
	_debug_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug_panel.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.04, 0.72)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	_debug_panel.add_theme_stylebox_override("panel", style)
	root.add_child(_debug_panel)

	_debug_label = Label.new()
	_debug_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_debug_label.offset_left = 12.0
	_debug_label.offset_top = 8.0
	_debug_label.add_theme_font_size_override("font_size", 20)
	_debug_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.75))
	_debug_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_debug_panel.add_child(_debug_label)


func toggle_debug() -> void:
	debug_open = not debug_open
	_debug_panel.visible = debug_open


func set_debug_text(value: String) -> void:
	if _debug_label != null:
		_debug_label.text = value


func _place_bottom_left(node: Control, margin: float, side: float) -> void:
	node.anchor_left = 0.0
	node.anchor_right = 0.0
	node.anchor_top = 1.0
	node.anchor_bottom = 1.0
	node.offset_left = margin
	node.offset_right = margin + side
	node.offset_bottom = -margin
	node.offset_top = -margin - side


func _place_bottom_right(node: Control, margin: float, side: float) -> void:
	node.anchor_left = 1.0
	node.anchor_right = 1.0
	node.anchor_top = 1.0
	node.anchor_bottom = 1.0
	node.offset_right = -margin
	node.offset_left = -margin - side
	node.offset_bottom = -margin
	node.offset_top = -margin - side


func _caption(text: String, margin: float, side: float, from_right: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.7, 0.9))
	label.anchor_top = 1.0
	label.anchor_bottom = 1.0
	if from_right:
		label.anchor_left = 1.0
		label.anchor_right = 1.0
		label.offset_right = -margin
		label.offset_left = -margin - side
	else:
		label.anchor_left = 0.0
		label.anchor_right = 0.0
		label.offset_left = margin
		label.offset_right = margin + side
	label.offset_bottom = -margin + 4.0
	label.offset_top = -margin - 22.0
	return label


func _style_fire(button: Button) -> void:
	var normal := _fire_style(Color(0.86, 0.28, 0.12))
	var pressed := _fire_style(Color(0.62, 0.16, 0.08))
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", normal)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", normal)
	button.add_theme_font_size_override("font_size", 36)
	button.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.88))
	button.add_theme_color_override("font_pressed_color", Color(1.0, 0.9, 0.7))


func _fire_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = 84
	style.corner_radius_top_right = 84
	style.corner_radius_bottom_left = 84
	style.corner_radius_bottom_right = 84
	style.border_color = Color(0.35, 0.1, 0.05)
	style.set_border_width_all(6)
	return style


class Stick extends Control:
	signal changed(value: Vector2)

	var _pointer := -1
	var _value := Vector2.ZERO
	var _radius := 74.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_NONE
		resized.connect(queue_redraw)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			var touch := event as InputEventScreenTouch
			if touch.pressed:
				_pointer = touch.index
				_set_from(touch.position)
			elif touch.index == _pointer:
				_pointer = -1
				_value = Vector2.ZERO
				changed.emit(_value)
				queue_redraw()
			accept_event()
		elif event is InputEventScreenDrag:
			var drag := event as InputEventScreenDrag
			if drag.index == _pointer:
				_set_from(drag.position)
				accept_event()

	func _set_from(pos: Vector2) -> void:
		var delta := pos - size * 0.5
		var value := delta / _radius
		if value.length() > 1.0:
			value = value.normalized()
		_value = Vector2(value.x, -value.y)
		changed.emit(_value)
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		draw_circle(center, _radius, Color(0.12, 0.08, 0.05, 0.48))
		draw_arc(center, _radius, 0.0, TAU, 48, Color(0.96, 0.82, 0.48, 0.95), 4.0, true)
		var knob := center + Vector2(_value.x, -_value.y) * _radius * 0.62
		draw_circle(knob, 30.0, Color(0.95, 0.76, 0.24, 0.96))
		draw_arc(knob, 30.0, 0.0, TAU, 32, Color(0.45, 0.28, 0.08, 0.9), 3.0, true)
