class_name UiOption
extends Button
## One setting on one line: its name on the left, "<  value  >" on the right, and for a number a thin bar under the
## value. With focus, left / right (keys, d-pad, stick) step it; accept steps it forward; a click on the left arrow
## steps back, anywhere else forward. It only says which way (stepped); whoever made it changes the value and calls
## show_value.

signal stepped(dir: int)

var key := ""
var _value: Label
var _left: Label
var _bar: ProgressBar
var _zone: Control


func _init(title: String, p_key: String = "", width: int = 640) -> void:
	key = p_key
	custom_minimum_size = Vector2(width, 54)
	focus_mode = Control.FOCUS_ALL
	var h := UiTheme.hbox(10)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 18
	h.offset_right = -14
	add_child(h)
	var name_l := UiTheme.label(title)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(name_l)
	_zone = UiTheme.hbox(8)
	h.add_child(_zone)
	_left = UiTheme.label("<", "", UiTheme.CYAN)
	_zone.add_child(_left)
	var mid := UiTheme.vbox(2)
	mid.custom_minimum_size.x = 170
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	_zone.add_child(mid)
	_value = UiTheme.label("")
	_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(_value)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.custom_minimum_size = Vector2(150, 5)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.visible = false
	mid.add_child(_bar)
	_zone.add_child(UiTheme.label(">", "", UiTheme.CYAN))
	mouse_entered.connect(grab_focus)


## text: the value as words; frac: 0..1 along its range for a number (-1: no bar).
func show_value(text: String, frac: float = -1.0) -> void:
	_value.text = text
	_bar.visible = frac >= 0.0
	_bar.value = clampf(frac, 0.0, 1.0)


func value_text() -> String:
	return _value.text


func _gui_input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_left", true):
		accept_event()
		stepped.emit(-1)
	elif e.is_action_pressed("ui_right", true):
		accept_event()
		stepped.emit(1)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		var x: float = (e as InputEventMouseButton).position.x
		var z0 := _zone.get_parent_control().position.x + _zone.position.x
		var mid := z0 + _left.size.x + 8.0 + 85.0
		stepped.emit(-1 if (x < mid and x > z0 - 10.0) else 1)


func _pressed() -> void:
	stepped.emit(1)
