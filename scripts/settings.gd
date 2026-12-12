class_name Settings
extends RefCounted
## The player's settings: one table of values, kept in user://settings.cfg.
##
## Game calls begin() when it starts (defaults, then the file) and reads the values into the things they steer
## (Game.apply_settings). The menus change them with change(), which saves.
##
## Tests, tools and headless runs never touch the file: under the headless display begin() doesn't read it (every run
## plays with the defaults) and save() refuses to write it. Tools that want to watch the window mode being set put a
## Callable in display_hook; the real DisplayServer is then left alone.

const PATH := "user://settings.cfg"
const DISPLAYS := ["windowed", "borderless", "fullscreen"]
const DISPLAY_NAMES := {"windowed": "Windowed", "borderless": "Borderless", "fullscreen": "Fullscreen"}

## key -> {section, def, and for numbers: lo, hi, step; for a choice (a String): choices (the values, in order; else
## DISPLAYS) and names (how each reads); optionally fmt: how the value reads (a format with one %d or %s: "+-%d°"),
## help: a line about it (the Developer page shows it under the rows)}
const SPEC := {
	"display": {"section": "video", "def": "windowed"},
	"fov": {"section": "video", "def": 95.0, "lo": 80.0, "hi": 110.0, "step": 5.0},
	"mouse_sens": {"section": "controls", "def": 1.0, "lo": 0.2, "hi": 3.0, "step": 0.1},
	"pad_sens": {"section": "controls", "def": 1.0, "lo": 0.4, "hi": 2.5, "step": 0.1},
	"invert_y": {"section": "controls", "def": false},
	"hints": {"section": "game", "def": true},
	"bot_skill": {"section": "game", "def": 1, "lo": 0, "hi": 2, "step": 1},
	"replays": {"section": "game", "def": true},
	# The ball (Match.SHOT_POWER): x every robot's arm at the hole, and x every pass's pace. A match takes them as it
	# starts (Game.ball_power); online, the host's. Never below the robots as built (1): under that the heavy can't pass
	# out of the paint or shoot from outside it and bot games stall (selfplay at 70%: 14 of 40 still level at 400 s).
	"shot_power": {"section": "game", "def": Match.SHOT_POWER, "lo": 1.0, "hi": 2.0, "step": 0.05},
	"pass_speed": {"section": "game", "def": Match.PASS_SPEED_X, "lo": 1.0, "hi": 2.0, "step": 0.05},
	"music_vol": {"section": "audio", "def": 0.7, "lo": 0.0, "hi": 1.0, "step": 0.1},
	"sfx_vol": {"section": "audio", "def": 0.9, "lo": 0.0, "hi": 1.0, "step": 0.1},
	"net_port": {"section": "online", "def": 7777, "lo": 1024, "hi": 65535, "step": 1},
	# The Developer page (Menus.DEV_ROWS): numbers and try-outs to play with. The directional try-outs below are each
	# person's own (online too: they go with their intents); off and the defaults are the game as it plays without them.
	# The pace (Match.SPEED_SCALE), the Developer page's SPEED rows: how fast the robots run (1 is the game before 12 Dec),
	# how long the medium takes to get to 90% of its sprint, the ramp on or off (off: the old even push), and how much the
	# mounds and the air keep the old pace. Game rules, not a person's own: a match takes them as it starts
	# (Game.ball_power); online, the host's.
	"speed_scale": {"section": "developer", "def": Match.SPEED_SCALE, "lo": 0.8, "hi": 2.0, "step": 0.05,
			"help": "How fast every robot runs; 100% is the game before 12 Dec. Online, the host's counts."},
	"accel_ramp": {"section": "developer", "def": Match.ACCEL_RAMP, "lo": 0.5, "hi": 3.0, "step": 0.25,
			"help": "Seconds a Vector takes to reach 90% of its sprint from standing; the others in their ratios."},
	"accel_curve": {"section": "developer", "def": true,
			"help": "On: a quick first step that eases off near top speed. Off: the old even push. Online, the host's."},
	"mound_fix": {"section": "developer", "def": 1.0, "lo": 0.0, "hi": 1.0, "step": 0.1,
			"help": "How much the mounds and jumps keep their old feel at the new speed. 100%: launches as before."},
	"dir_pass": {"section": "developer", "def": false,
			"help": "Throw with the crosshair off the hoop: the pass goes the way the left stick points as you let go."},
	"hoop_wedge": {"section": "developer", "def": Match.HOOP_WEDGE, "lo": 10.0, "hi": 45.0, "step": 1.0, "fmt": "±%d°",
			"help": "Aim this close to the line to the hoop and the throw stays a shot (wider still close to the hoop)."},
	"pass_cone": {"section": "developer", "def": Match.PASS_CONE, "lo": 10.0, "hi": 60.0, "step": 5.0, "fmt": "±%d°",
			"help": "A teammate this close to the stick's way gets the pass, led. Nobody there: a flat pass that way."},
	"dir_tackle": {"section": "developer", "def": false,
			"help": "Melee without the ball goes the way the left stick points, and takes the ball if it reaches it."},
	"contact_arc": {"section": "developer", "def": Match.CONTACT_ARC, "lo": 30.0, "hi": 90.0, "step": 5.0,
			"fmt": "±%d°", "help": "How far round from your lunge it reaches the ball. 90 is anywhere in front of you."},
	# The restart after a score (Match.RESTART_RULES, same names; the Developer page's RESTART tab): rules of the match,
	# not each person's own, so online the host's go to everyone (Game.restart_rules, like the contact rules). Inbound
	# (Match: "the inbound chute") is the game as it plays now; Kickoff (Match: "the kickoff") and Classic (the old
	# restart, ball in hand) are the earlier ones.
	"restart": {"section": "developer", "def": Match.RESTART, "choices": Match.RESTARTS,
			"names": {"inbound": "Inbound", "kickoff": "Kickoff", "classic": "Classic"},
			"help": "After a score: the ball comes up a chute (Inbound), the scorers throw it deep, or all reset."},
	"inv_time": {"section": "developer", "def": Match.INV_TIME, "lo": 0.0, "hi": 3.0, "step": 0.1, "fmt": "%.1f s",
			"help": "Inbound: the robot that picks the ball up out of the chute can't be hit or robbed for this long."},
	"inv_pass_ends": {"section": "developer", "def": Match.INV_PASS_ENDS,
			"help": "Inbound: passing or shooting ends the invincibility early (it's for the pick-up). Host's online."},
	"chute_wait": {"section": "developer", "def": Match.CHUTE_WAIT, "lo": 1.0, "hi": 8.0, "step": 0.5, "fmt": "%.1f s",
			"help": "Inbound: how long the ball waits up out of the chute; then it drops, a loose ball anyone can take."},
	"chute_rise": {"section": "developer", "def": Match.CHUTE_RISE, "lo": 0.3, "hi": 2.5, "step": 0.1, "fmt": "%.1f s",
			"help": "Inbound: how long the ball takes to come up out of the floor once the hatch opens."},
	"chute_out": {"section": "developer", "def": Match.CHUTE_OUT, "lo": 9.0, "hi": 16.0, "step": 1.0, "fmt": "%d m",
			"help": "Inbound: how far out from the hole the chute opens, on the floor in front of it. 10: the paint's top."},
	"kick_time": {"section": "developer", "def": Match.KICK_TIME, "lo": 2.0, "hi": 10.0, "step": 0.5, "fmt": "%.1f s",
			"help": "The kicker's time to kick. When it runs out the game kicks it deep for them. Host's online."},
	"kick_onside": {"section": "developer", "def": Match.KICK_ONSIDE, "lo": 5.0, "hi": 20.0, "step": 1.0, "fmt": "%d m",
			"help": "How far past the line the kick must go before the kicking team can take it back. Host's online."},
	# The contact rules (Match.RULES, same names; the Developer page's CONTACT tab): rules of the match, not one
	# person's. A match takes them as it starts (Game.contact_rules); online the host's, for everyone.
	"sacks": {"section": "developer", "def": true,
			"help": "Hit a robot winding up a throw and it's a SACK: the ball pops loose and it stays down longer."},
	"sack_stagger": {"section": "developer", "def": Match.SACK_STAGGER, "lo": 1.0, "hi": 3.0, "step": 0.1, "fmt": "%.1fx",
			"help": "How much longer a sacked robot stays down or staggered than after the same hit."},
	"lead_blocks": {"section": "developer", "def": true,
			"help": "Your team has the ball, you don't: melee is a BLOCK that ties a defender up. Much bigger and fast: PANCAKE."},
	"block_lock": {"section": "developer", "def": Match.BLOCK_LOCK, "lo": 0.5, "hi": 2.0, "step": 0.1, "fmt": "%.1f s",
			"help": "How long a block ties a defender up (a smaller blocker holds for less)."},
	"pancake_ratio": {"section": "developer", "def": Match.PANCAKE_RATIO, "lo": 1.2, "hi": 3.0, "step": 0.1, "fmt": "%.1fx",
			"help": "A blocker this many times the defender's weight, coming in fast, flattens him. 2.0: the Sentinel on the Relay."},
	"pick_burst": {"section": "developer", "def": true,
			"help": "Pick off a pass and get a burst of speed to run it back."},
	"burst_time": {"section": "developer", "def": Match.BURST_TIME, "lo": 0.5, "hi": 2.0, "step": 0.1, "fmt": "%.1f s",
			"help": "How long a pick-six burst lasts."},
	"burst_speed": {"section": "developer", "def": Match.BURST_SPEED, "lo": 1.1, "hi": 1.6, "step": 0.05, "fmt": "%.2fx",
			"help": "A pick-six burst's top speed, x the robot's own."},
	# The DEFENCE tab, on to start. Defensive calls are each person's own like the directional try-outs (Controls.
	# def_calls, Intent.def_calls). Jump balls are a rule of the match (Match.JUMP_RULES, same names): a match takes
	# them as it starts (Game.contact_rules, with the contact rules), and online the host's go to everyone.
	"def_calls": {"section": "developer", "def": true,
			"help": "Without the ball the d-pad / 1-4 call a defence for your bots: Up Blitz, Left Man, Right Zone, Down Spy. Yours online."},
	"jump_balls": {"section": "developer", "def": true,
			"help": "A pass coming down among both teams, someone jumping, is a contest: on time and taller wins. Host's online."},
	"jb_margin": {"section": "developer", "def": Match.JB_MARGIN, "lo": 0.0, "hi": 25.0, "step": 1.0, "fmt": "%d pts",
			"help": "Jump-ball scores this close (a perfect jump is 80) tip the ball up and away instead. Host's online."},
	"jb_window": {"section": "developer", "def": Match.JB_WINDOW, "lo": 0.1, "hi": 0.5, "step": 0.05, "fmt": "%.2f s",
			"help": "How far either side of the top of your jump still counts toward timing a jump ball. Host's online."},
}

static var values := {}
static var saves := 0                    # how many times the file was written (for tools)
static var display_hook := Callable()    # tools: called with the DisplayServer.WindowMode instead of setting it
static var _last_full := "borderless"    # what F11 goes to from a window


static func headless() -> bool:
	return DisplayServer.get_name() == "headless"


## Defaults, then the saved file (not under the headless display).
static func begin() -> void:
	values.clear()
	for k in SPEC:
		values[k] = SPEC[k].def
	if headless():
		return
	values.display = start_display()
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	for k in SPEC:
		var s: Dictionary = SPEC[k]
		if cf.has_section_key(s.section, k):
			values[k] = _fit(k, cf.get_value(s.section, k))
	if values.display != "windowed":
		_last_full = values.display


static func val(key: String) -> Variant:
	if values.is_empty():
		for k in SPEC:
			values[k] = SPEC[k].def
	return values[key]


## A value of the key's type, inside its range (a bad one becomes the default).
static func _fit(key: String, v: Variant) -> Variant:
	var s: Dictionary = SPEC[key]
	var def: Variant = s.def
	if def is bool:
		return bool(v) if (v is bool or v is int) else def
	if def is String:
		return v if (v is String and v in choices(key)) else def
	if not (v is float or v is int):
		return def
	var f := clampf(float(v), float(s.lo), float(s.hi))
	if def is int:
		return roundi(f)
	return snappedf(f, 0.01)


## Sets a value without saving (flags, tools). Returns true when it changed.
static func put(key: String, v: Variant) -> bool:
	v = _fit(key, v)
	if val(key) == v:
		return false
	values[key] = v
	if key == "display" and v != "windowed":
		_last_full = v
	return true


## A person changed a setting: sets it and saves.
static func change(key: String, v: Variant) -> bool:
	if not put(key, v):
		return false
	save()
	return true


## Writes the file. Never under the headless display; returns whether it wrote.
static func save() -> bool:
	if headless():
		return false
	var cf := ConfigFile.new()
	for k in SPEC:
		cf.set_value(SPEC[k].section, k, val(k))
	if cf.save(PATH) != OK:
		push_warning("settings: can't write %s" % PATH)
		return false
	saves += 1
	return true


static func reset() -> void:
	for k in SPEC:
		put(k, start_display() if k == "display" else SPEC[k].def)
	save()


## Every setting in one section back to its default (the Developer page's RESET TO DEFAULTS), and saves.
static func reset_section(section: String) -> void:
	for k in SPEC:
		if SPEC[k].section == section:
			put(k, SPEC[k].def)
	save()


## The keys in a section, in SPEC's order.
static func keys_in(section: String) -> Array[String]:
	var out: Array[String] = []
	for k in SPEC:
		if SPEC[k].section == section:
			out.append(k)
	return out


# --- the window ---

## The display a first start (and Reset) gets: windowed, except on a Steam Deck, or a Linux screen too small for the
## 1600x900 window, which start borderless (in the Deck's Gaming Mode a window would only be shrunk into black bars).
static func start_display() -> String:
	if headless():
		return SPEC.display.def
	var want := Vector2i(int(ProjectSettings.get_setting("display/window/size/viewport_width", 1600)),
			int(ProjectSettings.get_setting("display/window/size/viewport_height", 900)))
	var screen := DisplayServer.screen_get_size()
	var small := screen.x > 0 and (screen.x < want.x or screen.y < want.y)
	if OS.get_environment("SteamDeck") == "1" or (OS.get_name() == "Linux" and small):
		return "borderless"
	return SPEC.display.def

static func window_mode_for(display: String) -> int:
	match display:
		"borderless":
			return DisplayServer.WINDOW_MODE_FULLSCREEN            # fills the screen, no mode switch
		"fullscreen":
			return DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	return DisplayServer.WINDOW_MODE_WINDOWED


## Puts the window in the saved mode (a tool's display_hook gets the mode instead; headless without one: nothing).
static func apply_display() -> void:
	var mode := window_mode_for(val("display"))
	if display_hook.is_valid():
		display_hook.call(mode)
		return
	if headless():
		return
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)


## F11 / Alt+Enter: a window goes to the last full-screen kind picked, anything else back to a window.
static func toggle_fullscreen() -> String:
	change("display", _last_full if val("display") == "windowed" else "windowed")
	apply_display()
	return val("display")


# --- how the menus show them ---

static func text_of(key: String) -> String:
	return text_for(key, val(key))


## A choice setting's values, in order (a String setting: display's are DISPLAYS).
static func choices(key: String) -> Array:
	return SPEC[key].get("choices", DISPLAYS)


## How a value of this key reads.
static func text_for(key: String, v: Variant) -> String:
	if SPEC[key].has("names"):
		return String(SPEC[key].names.get(v, str(v)))
	if SPEC[key].has("fmt"):
		return String(SPEC[key].fmt) % (roundi(v) if String(SPEC[key].fmt).contains("%d") else v)
	match key:
		"display":
			return DISPLAY_NAMES[v]
		"fov":
			return "%d°" % roundi(v)
		"mouse_sens", "pad_sens":
			return "%.1f x" % v
		"bot_skill":
			return ["Easy", "Normal", "Hard"][v]
		"music_vol", "sfx_vol":
			return "Off" if v <= 0.001 else "%d%%" % roundi(v * 100.0)
		"shot_power", "pass_speed", "speed_scale", "mound_fix":
			return "%d%%" % roundi(v * 100.0)
		"accel_ramp":
			return "%.2f s" % v
		"net_port":
			return str(int(v))
	return "On" if v else "Off"


## The next value up or down (choices wrap, numbers stop at their ends).
static func stepped(key: String, dir: int) -> Variant:
	var s: Dictionary = SPEC[key]
	var v: Variant = val(key)
	if v is bool:
		return not v
	if v is String:
		var c := choices(key)
		return c[posmod(c.find(v) + dir, c.size())]
	if key == "bot_skill":
		return posmod(int(v) + dir, 3)
	if key == "net_port":
		return clampi(int(v) + dir, int(s.lo), int(s.hi))
	return clampf(float(v) + dir * float(s.step), float(s.lo), float(s.hi))


## A line about a setting for the Developer page: its help, then its range and default ("On or off" for a switch).
static func about(key: String) -> String:
	var s: Dictionary = SPEC[key]
	var span := "On or off, %s to start." % text_for(key, s.def) if s.def is bool \
			else "%s to start." % text_for(key, s.def) if s.def is String \
			else "%s to %s, %s to start." % [text_for(key, s.lo), text_for(key, s.hi), text_for(key, s.def)]
	return "%s   %s" % [s.get("help", ""), span]


## 0..1 along a number's range (-1 for choices): the little bar under a setting.
static func fraction(key: String) -> float:
	var s: Dictionary = SPEC[key]
	if not s.has("lo") or key == "bot_skill" or key == "net_port":
		return -1.0
	return inverse_lerp(float(s.lo), float(s.hi), float(val(key)))
