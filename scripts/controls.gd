class_name Controls
extends RefCounted
## Reads one input device (the keyboard and mouse, or a gamepad) into an Intent each physics tick, its menu presses,
## and how far its player turned their camera. Devices: "kb1" (keyboard + mouse: one player), "pad0", "pad1", ...
##
##             keyboard + mouse        gamepad
##   move      WASD                    left stick
##   aim       mouse                   right stick
##   throw     Q                       LT                 - pass or shot, by where you aim; in the air near the hole: dunk
##   tackle    E                       X or RB            (MELEE: the robot's own move; another with the ball)
##   ability   F                       LB or Y
##   jump      Space                   A
##   sprint    Shift                   RT or L3
##   join      Space                   A
##   start     Enter                   Start
##   back      Esc                     Back
##   cancel    -                       B                  (menus and pause: back / resume)
##   practice  P                       Y                  (join screen: to practice setup)
##   pick_prev Q                       LB                 (join screen: your robot, the one before / after:
##   pick_next E                       RB                  Sentinel, Vector, Relay)
##   skill     -                       X                  (join screen: bot skill; F3 on the keyboard is Game's)
## Set plays, on offence in a match (Intent.call; the bot teammates run them, Bot "people's calls"):
##   call_lob     1                    d-pad up           LOB: alley-oop (a bot cuts to the rim / "lob it to me")
##   call_screen  2                    d-pad left         SCREEN: pick and roll on your man
##   call_spread  3                    d-pad right        SPREAD: bots spread out to catch (drive and kick)
##   call_long    4                    d-pad down         GO LONG: a bot runs deep / you run, the carrier throws long
## (Keypad 1-4 too.) The d-pad never moves the robot: the left stick does.
## Without the ball (their team has it, or it's loose) the same keys call a defence for the bot teammates
## (Intent.def_calls, Settings' Developer page, on to start; Match.DEF_CALLS, Bot "defensive calls"):
##   1 / d-pad up BLITZ (both rush the carrier), 2 / left MAN (each marks one), 3 / right ZONE (they hold the passing
##   lanes), 4 / down SPY (one shadows their slasher, the other guards the paint).
## On the join screen WASD / the left stick / the d-pad pick team (left/right) and spot (up/down).
## Sandbox keys (scripts/sandbox.gd reads them; they mean nothing elsewhere):
##   sb_reset  R                       Back               the ball back to you
##   sb_heavy / sb_medium / sb_light   1 / 2 / 3          robot class (1-4 aren't calls in practice)
##   sb_prev / sb_next                 d-pad left / right robot class, the one before / after
##   sb_spot   T                       d-pad up           next practice spot
##   sb_foes   B                       d-pad down         opponents: none, dummies, bots
##   sb_trail  G                       B                  the last throw's trail on / off
##   sb_robot  C                       -                  the next robot class
##   sb_drill  V                       -                  the next drill (scripts/drill.gd; a pad: the pause menu)
##   sb_side   T                       R3                 in a drill: the alley-oop's side / a new block round
##   sb_level  B                       d-pad down         in a drill: the alley-oop's rim defender on / off
## While `sandbox` is on the d-pad and 1-4 are sandbox keys, not calls (unless `calls`: the alley-oop drill, where
## 1 / d-pad up is LOB as in a match and the drill keeps only that one).
## The camera turns with the mouse (Game feeds it mouse motion while the mouse is captured) or the right stick; the
## throw goes along the crosshair (Game puts the camera's ray in Intent.aim). intent.shoot is the button's held state:
## the sim decides what pressing and holding it does (hold for power, let go to throw). People have no pass button:
## a throw at a teammate is the pass.
## Two try-outs on Settings' Developer page, each person's own, off to start: directional passing (throw pressed with
## the crosshair off the hoop: the pass goes the way the left stick / WASD points when it's let go, or was pushed a
## moment before: Match.pass_stick) and directional
## tackles (the melee button's move without the ball goes the way the stick points, and gets the ball by reaching it).
## Their stick is the move stick, read relative to the crosshair (stick_move); see Intent.dir_pass / dir_tackle.

const DEADZONE := 0.2          # left stick, radial; rescaled so just past it is a slow walk
const AIM_DEADZONE := 0.15     # right stick, radial
const AIM_OUTER := 0.95        # right stick: full speed from here out
const AIM_CURVE := 2.0         # right stick response: deflection^2, fine aim near the centre
const AIM_YAW_RATE := 2.8      # radians per second at full tilt
const AIM_PITCH_RATE := 1.9
const MOUSE_SENS := 0.0025     # radians per pixel
const TRIGGER_ON := 0.35
const CALL_KEYS := {"call_lob": "lob", "call_screen": "screen", "call_spread": "spread", "call_long": "long"}

var device := "kb1"
var pad := -1
var invert_y := false
var mouse_sens := MOUSE_SENS    # radians per pixel (Game sets these three from Settings)
var pad_sens := 1.0            # times the right stick's turn rates
var sandbox := false           # practice mode: the d-pad and 1-4 are sandbox keys, not calls ...
var calls := false             # ... except in a practice drill that wants them (Sandbox sets it)
# The person's own try-out modes and their numbers (Settings' Developer page; Game sets them): fill() puts them in
# every intent (Intent.dir_pass ...).
var dir_pass := false
var dir_tackle := false
var wedge := Match.HOOP_WEDGE
var pass_cone := Match.PASS_CONE
var contact_arc := Match.CONTACT_ARC
var def_calls := true          # the call keys without the ball call a defence (Intent.def_calls)
var _was := {}               # button name -> held last tick, for presses
var _mouse := Vector2.ZERO     # mouse motion since the last look()


func _init(dev: String) -> void:
	device = dev
	if dev.begins_with("pad"):
		pad = int(dev.substr(3))


static func label_for(dev: String) -> String:
	if dev == "kb1":
		return "Keyboard + mouse"
	if dev.begins_with("pad"):
		return "Gamepad %d" % (int(dev.substr(3)) + 1)
	return "Bot camera"


func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)


func _btn(b: JoyButton) -> bool:
	return Input.is_joy_button_pressed(pad, b)


func _trigger(axis: JoyAxis) -> bool:
	return Input.get_joy_axis(pad, axis) > TRIGGER_ON


## Raw held state of each named control.
func held() -> Dictionary:
	var h := {}
	if device == "kb1":
		h.jump = _key(KEY_SPACE)
		h.shoot = _key(KEY_Q)
		h.pass = false
		h.tackle = _key(KEY_E)
		h.ability = _key(KEY_F)
		h.sprint = _key(KEY_SHIFT)
		h.start = _key(KEY_ENTER) or _key(KEY_KP_ENTER)
		h.back = _key(KEY_ESCAPE)
		h.join = _key(KEY_SPACE)
		h.left = _key(KEY_A)
		h.right = _key(KEY_D)
		h.up = _key(KEY_W)
		h.down = _key(KEY_S)
		h.practice = _key(KEY_P)
		h.pick_prev = _key(KEY_Q)
		h.pick_next = _key(KEY_E)
		h.sb_reset = _key(KEY_R)
		h.sb_heavy = _key(KEY_1) or _key(KEY_KP_1)
		h.sb_medium = _key(KEY_2) or _key(KEY_KP_2)
		h.sb_light = _key(KEY_3) or _key(KEY_KP_3)
		h.sb_spot = _key(KEY_T)
		h.sb_foes = _key(KEY_B)
		h.sb_trail = _key(KEY_G)
		h.sb_robot = _key(KEY_C)
		h.sb_drill = _key(KEY_V)
		h.sb_side = _key(KEY_T)
		h.sb_level = _key(KEY_B)
		h.call_lob = _key(KEY_1) or _key(KEY_KP_1)
		h.call_screen = _key(KEY_2) or _key(KEY_KP_2)
		h.call_spread = _key(KEY_3) or _key(KEY_KP_3)
		h.call_long = _key(KEY_4) or _key(KEY_KP_4)
	else:
		var st := _stick()
		h.jump = _btn(JOY_BUTTON_A)
		h.shoot = _trigger(JOY_AXIS_TRIGGER_LEFT)    # aim-and-shoot on the left trigger, sprint on the right
		h.pass = false
		h.tackle = _btn(JOY_BUTTON_X) or _btn(JOY_BUTTON_RIGHT_SHOULDER)
		h.ability = _btn(JOY_BUTTON_Y) or _btn(JOY_BUTTON_LEFT_SHOULDER)
		h.sprint = _trigger(JOY_AXIS_TRIGGER_RIGHT) or _btn(JOY_BUTTON_LEFT_STICK)
		h.start = _btn(JOY_BUTTON_START)
		h.back = _btn(JOY_BUTTON_BACK)
		h.join = _btn(JOY_BUTTON_A)
		h.left = st.x < -0.6 or _btn(JOY_BUTTON_DPAD_LEFT)
		h.right = st.x > 0.6 or _btn(JOY_BUTTON_DPAD_RIGHT)
		h.up = st.y < -0.6 or _btn(JOY_BUTTON_DPAD_UP)
		h.down = st.y > 0.6 or _btn(JOY_BUTTON_DPAD_DOWN)
		h.practice = _btn(JOY_BUTTON_Y)
		h.pick_prev = _btn(JOY_BUTTON_LEFT_SHOULDER)
		h.pick_next = _btn(JOY_BUTTON_RIGHT_SHOULDER)
		h.skill = _btn(JOY_BUTTON_X)
		h.sb_reset = _btn(JOY_BUTTON_BACK)
		h.sb_prev = _btn(JOY_BUTTON_DPAD_LEFT)
		h.sb_next = _btn(JOY_BUTTON_DPAD_RIGHT)
		h.sb_spot = _btn(JOY_BUTTON_DPAD_UP)
		h.sb_foes = _btn(JOY_BUTTON_DPAD_DOWN)
		h.sb_trail = _btn(JOY_BUTTON_B)
		h.sb_side = _btn(JOY_BUTTON_RIGHT_STICK)
		h.sb_level = _btn(JOY_BUTTON_DPAD_DOWN)
		h.cancel = _btn(JOY_BUTTON_B)
		h.call_lob = _btn(JOY_BUTTON_DPAD_UP)
		h.call_screen = _btn(JOY_BUTTON_DPAD_LEFT)
		h.call_spread = _btn(JOY_BUTTON_DPAD_RIGHT)
		h.call_long = _btn(JOY_BUTTON_DPAD_DOWN)
	return h


## Radial deadzone, rescaled so the stick's range past `inner` maps onto 0..1.
static func shape(v: Vector2, inner: float, outer: float = 1.0) -> Vector2:
	var l := v.length()
	if l <= inner:
		return Vector2.ZERO
	return v / l * clampf((l - inner) / (outer - inner), 0.0, 1.0)


## The left stick (the d-pad is the set plays: it never moves the robot).
func _stick() -> Vector2:
	var v := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
	return shape(v, DEADZONE)


## Screen-space movement: x right, y down (like a stick).
func stick() -> Vector2:
	if pad >= 0:
		return _stick()
	var h := held()
	var v := Vector2(float(h.right) - float(h.left), float(h.down) - float(h.up))
	return v.normalized() if v.length() > 0.0 else v


## Mouse motion (screen pixels) while the mouse is captured; Game forwards it from _input.
func add_mouse(rel: Vector2) -> void:
	_mouse += rel


## How far to turn the camera this frame, in radians: x = yaw to the right, y = pitch up.
func look(dt: float) -> Vector2:
	var d := Vector2.ZERO
	if pad >= 0:
		var v := shape(Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y)),
				AIM_DEADZONE, AIM_OUTER)
		var l := v.length()
		if l > 0.0:
			v = v / l * pow(l, AIM_CURVE)
		d = Vector2(v.x * AIM_YAW_RATE, -v.y * AIM_PITCH_RATE) * dt * pad_sens
	else:
		d = Vector2(_mouse.x, -_mouse.y) * mouse_sens
		_mouse = Vector2.ZERO
	if invert_y:
		d.y = -d.y
	return d


## Drop mouse motion gathered while nobody was looking (pause, menus).
func reset_look() -> void:
	_mouse = Vector2.ZERO


## Names of the controls pressed this tick (held now, not held last tick).
func presses() -> Array[String]:
	var h := held()
	var out: Array[String] = []
	for k in h:
		if h[k] and not _was.get(k, false):
			out.append(k)
	_was = h
	return out


## The stick (screen-space: x right, y down) as a way to go on the ground, from the camera's ground-plane axes: pushed
## straight up is the camera's forward, which is the crosshair's heading (PlayerCam), so the stick 45 degrees left is 45
## degrees left of where the person aims (directional passing and tackles go by this: Match.stick_dir). Length 0..1.
static func stick_move(st: Vector2, right: Vector3, forward: Vector3) -> Vector3:
	var mv := right * st.x + forward * (-st.y)
	mv.y = 0.0
	return mv.limit_length(1.0)


## Fills an athlete's intent for this tick. right/forward are the player's camera's ground-plane axes. The aim ray
## (intent.aim / aim_from) is Game's job: it comes from the player's camera.
func fill(it: Intent, pressed: Array[String], right: Vector3, forward: Vector3) -> void:
	var h := held()
	it.move = stick_move(stick(), right, forward)
	it.sprint = h.sprint
	it.shoot = h.shoot
	it.jump = "jump" in pressed
	it.pass_ball = "pass" in pressed
	it.tackle = "tackle" in pressed
	it.ability = "ability" in pressed
	it.pass_dir = Vector3.ZERO
	it.dir_pass = dir_pass
	it.dir_tackle = dir_tackle
	it.wedge = wedge
	it.pass_cone = pass_cone
	it.contact_arc = contact_arc
	it.def_calls = def_calls
	it.call = ""
	if not sandbox or calls:
		for k in CALL_KEYS:
			if k in pressed:
				it.call = CALL_KEYS[k]
