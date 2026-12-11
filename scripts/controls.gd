class_name Controls
extends RefCounted
## Reads one input device (a keyboard layout or a gamepad) into an Intent each physics tick, and its menu presses.
## Devices: "kb1" (WASD), "kb2" (arrows + numpad), "pad0", "pad1", ...
##
##             kb1        kb2          pad
##   move      WASD       arrows       left stick / d-pad
##   sprint    Shift      Right Ctrl   RT
##   jump      Space      Numpad 0     A
##   pass      J          Numpad 1     X
##   throw     K (hold)   Numpad 2     B (hold) - in the air near the hole: dunk
##   tackle    L          Numpad 3     RB  (juke while carrying)
##   ability   I          Numpad 5     Y or LB
##   join      Space      Numpad 0     A
##   start     Enter      Enter        Start
##   back      Esc        Esc          Back / B

const DEADZONE := 0.2

var device := "kb1"
var pad := -1
var _was := {}       # button name -> held last tick, for presses


func _init(dev: String) -> void:
	device = dev
	if dev.begins_with("pad"):
		pad = int(dev.substr(3))


static func label_for(dev: String) -> String:
	match dev:
		"kb1":
			return "Keyboard (WASD)"
		"kb2":
			return "Keyboard (arrows)"
	return "Gamepad %d" % (int(dev.substr(3)) + 1)


func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)


func _btn(b: JoyButton) -> bool:
	return Input.is_joy_button_pressed(pad, b)


## Raw held state of each named control.
func held() -> Dictionary:
	var h := {}
	if device == "kb1":
		h.jump = _key(KEY_SPACE)
		h.pass = _key(KEY_J)
		h.shoot = _key(KEY_K)
		h.tackle = _key(KEY_L)
		h.ability = _key(KEY_I)
		h.sprint = _key(KEY_SHIFT)
		h.start = _key(KEY_ENTER) or _key(KEY_KP_ENTER)
		h.back = _key(KEY_ESCAPE)
		h.join = _key(KEY_SPACE)
		h.left = _key(KEY_A)
		h.right = _key(KEY_D)
		h.up = _key(KEY_W)
		h.down = _key(KEY_S)
	elif device == "kb2":
		h.jump = _key(KEY_KP_0)
		h.pass = _key(KEY_KP_1)
		h.shoot = _key(KEY_KP_2)
		h.tackle = _key(KEY_KP_3)
		h.ability = _key(KEY_KP_5)
		h.sprint = _key(KEY_CTRL) and not _key(KEY_SHIFT)
		h.start = false
		h.back = false
		h.join = _key(KEY_KP_0)
		h.left = _key(KEY_LEFT)
		h.right = _key(KEY_RIGHT)
		h.up = _key(KEY_UP)
		h.down = _key(KEY_DOWN)
	else:
		var st := _stick()
		h.jump = _btn(JOY_BUTTON_A)
		h.pass = _btn(JOY_BUTTON_X)
		h.shoot = _btn(JOY_BUTTON_B)
		h.tackle = _btn(JOY_BUTTON_RIGHT_SHOULDER)
		h.ability = _btn(JOY_BUTTON_Y) or _btn(JOY_BUTTON_LEFT_SHOULDER)
		h.sprint = Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) > 0.35
		h.start = _btn(JOY_BUTTON_START)
		h.back = _btn(JOY_BUTTON_BACK)
		h.join = _btn(JOY_BUTTON_A)
		h.left = st.x < -0.6
		h.right = st.x > 0.6
		h.up = st.y < -0.6
		h.down = st.y > 0.6
	return h


func _stick() -> Vector2:
	var v := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
	if _btn(JOY_BUTTON_DPAD_LEFT):
		v.x = -1.0
	if _btn(JOY_BUTTON_DPAD_RIGHT):
		v.x = 1.0
	if _btn(JOY_BUTTON_DPAD_UP):
		v.y = -1.0
	if _btn(JOY_BUTTON_DPAD_DOWN):
		v.y = 1.0
	if v.length() < DEADZONE:
		return Vector2.ZERO
	return v.limit_length(1.0)


## Screen-space movement: x right, y down (like a stick).
func stick() -> Vector2:
	if pad >= 0:
		return _stick()
	var h := held()
	var v := Vector2(float(h.right) - float(h.left), float(h.down) - float(h.up))
	return v.normalized() if v.length() > 0.0 else v


## Names of the controls pressed this tick (held now, not held last tick).
func presses() -> Array[String]:
	var h := held()
	var out: Array[String] = []
	for k in h:
		if h[k] and not _was.get(k, false):
			out.append(k)
	_was = h
	return out


## Fills an athlete's intent for this tick. right/forward are the camera's ground-plane axes.
func fill(it: Intent, pressed: Array[String], right: Vector3, forward: Vector3) -> void:
	var h := held()
	var st := stick()
	var mv := right * st.x + forward * (-st.y)
	mv.y = 0.0
	it.move = mv.limit_length(1.0)
	it.sprint = h.sprint
	it.shoot = h.shoot
	it.jump = "jump" in pressed
	it.pass_ball = "pass" in pressed
	it.tackle = "tackle" in pressed
	it.ability = "ability" in pressed
	it.pass_dir = Vector3.ZERO
