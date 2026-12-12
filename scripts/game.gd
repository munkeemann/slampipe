extends Node3D
## Slampipe: the front menu, the join screen, then a match. The keyboard + mouse, and each gamepad, that joins
## controls one robot in third person (its own camera; the screen splits for several people); bots play the rest. The
## simulation (Match) steps at 60 Hz in _physics_process; views follow it in _process.
##
## Screens: Mode says which. MENU is the front menu and what hangs off it (practice setup, settings, how to play,
## the controls card); LOBBY the join screen; PAUSE and OVER have their own menus. Menus (scripts/view/menus.gd)
## draws them all and calls back in here (enter_lobby, start_practice, resume, ...). Settings (scripts/settings.gd)
## are read into the devices, cameras and HUD by apply_settings.
##
## Keys that work anywhere: F1 the controls card, F11 / Alt+Enter full screen. On the join screen F2 watches six
## bots and F3 changes bot skill. Backspace leaves a paused or finished match to the front menu.
##
## The join screen: a card per robot, three a team (slot 0, 1, 2). A person on a card picks its team (left / right),
## its spot (up / down) and their robot (Q / E, LB / RB: Controls' pick_prev / pick_next); until they pick one they
## play their spot's own (ROLES). Bots play the rest, filled so a team has a heavy unless it's three people
## (Match.fill_lineup); lineups() is what the cards show and the match plays.
##
## Command line (after --):  --bots      skip the menus and watch six bots
##                           --quick     skip the menus: keyboard + mouse plays orange's dasher
##                           --sandbox   skip the menus into practice alone (scripts/sandbox.gd): keyboard +
##                                       mouse plays (a gamepad's A takes over); with --humans=1 a bot plays it
##                           --drill=oop|oop_finish|block   with --sandbox: straight into that drill
##                           --humans=N  N people's views without N devices: bots play those robots but each
##                                       gets a third-person camera (split-screen preview; with --quick, kb1 is one)
##                           --skill=0.6 bot skill 0..1
##                           --shot-power=150, --pass-speed=150   the Shot power / Pass speed settings, in %, for
##                                       this run (not saved)
##                           --restart=inbound|kickoff|classic, --inv-time=1, --chute-wait=3, --kick-time=5,
##                                       --kick-onside=10   the Developer page's RESTART rows for this run (not saved;
##                                       --kickoff=1|0 is the old switch: kickoff / classic)
##                           --jump-balls=off, --def-calls=off   the Developer page's Jump balls / Defensive calls
##                                       for this run (not saved)
##                           --quit-after=SECONDS   (smoke tests)
##                           --log-dir=PATH  record every match to PATH/<start time>/log.jsonl (see play_log.gd)
##                           --host      host an online match: straight to the join screen, open to other PCs
##                           --join=ADDRESS[:PORT]   join one (its join screen, then the host's)
##                           --port=N    the port for both (else the Online port setting, 7777)
##                           --start-when=N   (host) start the match once N spots are taken from other PCs
##                           --net-test, --net-goal-at=S, --net-rematch-at=S, --net-build=X, --leave-after=S|goal,
##                                       --net-pick=ROLE (tools/net_check.py)
##                           --update-check, --update-now, --update-url=URL, --update-platform=, --update-target=,
##                                       --update-curl, --updated   the updater (scripts/updater.gd; tools/update_check.py)
## Online (scripts/net/net.gd): the host runs everything as above; a joined PC's devices are "net<peer>:<dev>" in its
## joined list and their robots get their intents from the network (Net.host_intents). A client mirrors the host's
## match (Net.client_advance) instead of stepping its own, and sends its people's intents (Net.send_intents).
## Tools can set fake_humans before adding the node, turn off its processing and call step_tick / step_frame.
##
## Replays (scripts/view/replay.gd): every tick of a match (not practice) goes on Replay's tape. Replay.DELAY after a
## goal, with the Replays setting on, the match stops where it is and the replay plays full screen on its own camera
## (the split views, the live robots and the ball are hidden, untouched, and the HUD's banners held); A, Space, Enter
## or a click skips it. Then the screen is put back exactly as it was and play goes on from the same tick: the rest of
## the GOAL wait, then the restart (or the final score). While it plays the match isn't stepped, its clock doesn't
## run, bots and audio get nothing and the live cameras don't move, so a match plays out the same with or without.

enum Mode { LOBBY, MATCH, PAUSE, OVER, MENU }   # PlayLog.MODES names them, in this order

const SKILLS := [["Easy", 0.3], ["Normal", 0.6], ["Hard", 0.85]]
const ROLES := ["crusher", "dasher", "hopper"]
const CALL_SHOW := 1.6       # s: a called play's word stays under the crosshairs (CrossHair.show_call)
const AUDIO := preload("res://scripts/audio.gd")   # by path: works before the editor has seen its class_name

var mode := Mode.MENU
var arena_view: ArenaView
var cam: CameraRig
var split: SplitScreen
var hud: Hud
var menus: Menus
var ball_view: BallView
var robot_views: Array[RobotView] = []
var m: Match
var bots: Array[Bot] = []
var controls := {}         # device name -> Controls
var joined: Array = []     # [{device, team, slot, tag, role}]: role is the robot a person picked ("" or none: the slot's)
var players: Array = []    # everyone with a camera, in split-screen order: [{id, tag, device}]
var humans := {}           # athlete id -> device, for people on a real device
var fake := {}             # athlete id -> true: a --humans player (a bot plays it; it still has a camera)
var tags := {}             # athlete id -> "P1".. for people
var fake_humans := 0
var skill_i := 1
var seed_n := 1
var _t := 0.0
var _quit_after := -1.0
var _mouse_hold := false   # the window lost focus: leave the mouse alone until a click in the window
var play_log := PlayLog.new()   # records matches people play (scripts/play_log.gd; --log-dir=PATH for tests)
var audio: Node = AUDIO.new()   # music and sound effects (scripts/audio.gd): hears every event and tick
var sandbox: Sandbox = null     # practice alone (scripts/sandbox.gd), while one runs
var _swallow := false          # a menu button was just used: drop the next tick's presses (the same Enter / Space / A)
var _practice_setup := {"foes": 0, "spot": 0, "drill": 0}   # what the next practice starts with (start_practice)
var _card_shown := false       # the controls card was shown at a kickoff already (once per launch)
var replay: Replay              # the replay after a score: its tape, views and camera (scripts/view/replay.gd)
var replays_shown := 0          # for tools
var _replay_wait := -1          # ticks of play left until a replay starts (-1: none due)
var _replay_goal := {}          # the goal it's for
var _replay_skip := false       # a click asked to skip it (the next tick ends it)
var _replay_saved := {}         # what the replay changed on screen, to put back
var fixed_alpha := -1.0         # tools stepping by hand: draw at this interpolation fraction, not the engine's
var net: Net                    # online play (scripts/net/net.gd): off unless hosting or joined
var _start_when := -1           # --start-when=N: the host starts once N spots are taken from other PCs
var _paused_note := 0.0         # a client: when "PAUSED BY THE HOST" last went up
var _host_ball := {}            # a client: the host's shot power, pass speed and pace for its match (net_start)
var _host_rules := {}           # a client: the host's contact rules for its match (net_start; Match.RULES)
var _host_restart := {}         # a client: the host's restart after a score for its match (net_start; Match.RESTART_RULES)
var updater: Updater            # the in-game updater (scripts/updater.gd): the front menu's corner and the update screen


func _ready() -> void:
	Steady.begin()
	Settings.begin()
	var args := OS.get_cmdline_user_args()
	updater = Updater.new()
	updater.name = "Updater"
	add_child(updater)
	updater.begin(args)   # (tidies up after an update first)
	if updater.headless_mode != "":
		# --update-check / --update-now (tools/update_check.py): no arena, no menus, just the updater.
		set_process(false)
		set_physics_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)
		updater.run_headless()
		return
	_menu_keys()
	arena_view = ArenaView.new()
	add_child(arena_view)
	cam = CameraRig.new()
	add_child(cam)
	ball_view = BallView.new()
	ball_view.visible = false
	add_child(ball_view)
	replay = Replay.new()
	replay.name = "Replay"
	add_child(replay)
	split = SplitScreen.new()
	add_child(split)
	hud = Hud.new()
	add_child(hud)
	menus = Menus.new()
	menus.game = self
	add_child(menus)
	controls["kb1"] = Controls.new("kb1")
	for p in Input.get_connected_joypads():
		controls["pad%d" % p] = Controls.new("pad%d" % p)
	Input.joy_connection_changed.connect(_on_joy)
	add_child(play_log)
	audio.game = self
	add_child(audio)
	replay.sound.connect(audio.replay_event)
	net = Net.new()
	net.name = "Net"
	net.game = self
	add_child(net)
	apply_settings()
	Settings.apply_display()
	updater.changed.connect(menus.update_changed)
	menus.update_changed()
	updater.check_soon()   # (2 s in, on threads, quiet if it fails; never in a dev run or headless)
	for a in args:
		if a.begins_with("--skill="):
			var want := float(a.substr(8))
			Settings.put("bot_skill", 0 if want < 0.45 else (2 if want > 0.75 else 1))   # for this run: not saved
			skill_i = int(Settings.val("bot_skill"))
		elif a.begins_with("--quit-after="):
			_quit_after = float(a.substr(13))
		elif a.begins_with("--humans="):
			fake_humans = clampi(int(a.substr(9)), 0, 6)
		elif a.begins_with("--start-when="):
			_start_when = int(a.substr(13))
		elif a.begins_with("--shot-power="):
			Settings.put("shot_power", float(a.substr(13)) / 100.0)   # for this run: not saved
		elif a.begins_with("--pass-speed="):
			Settings.put("pass_speed", float(a.substr(13)) / 100.0)
		elif a.begins_with("--restart="):
			Settings.put("restart", a.substr(10))   # the restart after a score, for this run: inbound / kickoff / classic
		elif a.begins_with("--kickoff="):
			Settings.put("restart", "kickoff" if a.substr(10) != "0" else "classic")   # (the old switch)
		elif a.begins_with("--inv-time="):
			Settings.put("inv_time", float(a.substr(11)))
		elif a.begins_with("--chute-wait="):
			Settings.put("chute_wait", float(a.substr(13)))
		elif a.begins_with("--kick-time="):
			Settings.put("kick_time", float(a.substr(12)))
		elif a.begins_with("--kick-onside="):
			Settings.put("kick_onside", float(a.substr(14)))
		elif a.begins_with("--speed-scale="):
			Settings.put("speed_scale", float(a.substr(14)) / 100.0)   # the pace, for this run: not saved
		elif a.begins_with("--accel-ramp="):
			Settings.put("accel_ramp", float(a.substr(13)))
		elif a.begins_with("--sacks="):
			Settings.put("sacks", a.substr(8) != "0")   # the contact rules, for this run: not saved
		elif a.begins_with("--blocks="):
			Settings.put("lead_blocks", a.substr(9) != "0")
		elif a.begins_with("--burst="):
			Settings.put("pick_burst", a.substr(8) != "0")
		elif a.begins_with("--jump-balls="):
			Settings.put("jump_balls", a.substr(13) != "off")   # for this run: not saved
		elif a.begins_with("--def-calls="):
			Settings.put("def_calls", a.substr(12) != "off")
	var port := int(Settings.val("net_port"))
	var join_to := ""
	for a in args:
		if a.begins_with("--port="):
			port = int(a.substr(7))
		elif a.begins_with("--join="):
			join_to = a.substr(7)
	net.verbose = "--host" in args or join_to != ""
	if "--host" in args:
		if host_game(port) == "":
			var k := 0
			while joined.size() < fake_humans:
				_join("fake%d" % k)
				k += 1
			_refresh_lobby()
		else:
			print("net: can't host: " + net.status)
	elif join_to != "":
		menus.show_screen("join")
		join_game(join_to, port)
	elif "--sandbox" in args:
		var drill := 0
		for a in args:
			if a.begins_with("--drill="):
				drill = Drill.index_named(a.substr(8))   # straight into a drill (scripts/drill.gd)
		_start_sandbox("fake0" if fake_humans > 0 else "kb1", "dasher", 0, 0, drill)
	elif "--quick" in args or fake_humans > 0:
		if "--quick" in args:
			_join("kb1")
		var k := 0
		while joined.size() < fake_humans:
			_join("fake%d" % k)
			k += 1
		_start_match()
	elif "--bots" in args:
		_start_match()
	else:
		enter_menu()


## WASD moves the focus in the menus like the arrows do, and A on any gamepad presses the button in focus (Godot 4's
## ui_accept has no gamepad button of its own: only Enter and Space). Once: the InputMap outlives this node.
## (The join screen's buttons take no focus, so A there only joins; B is Controls' cancel, not ui_cancel.)
func _menu_keys() -> void:
	for pair in [["ui_up", KEY_W], ["ui_down", KEY_S], ["ui_left", KEY_A], ["ui_right", KEY_D]]:
		var e := InputEventKey.new()
		e.physical_keycode = pair[1]
		if not InputMap.action_has_event(pair[0], e):
			InputMap.action_add_event(pair[0], e)
	var pad_a := InputEventJoypadButton.new()
	pad_a.button_index = JOY_BUTTON_A
	pad_a.device = -1   # every pad
	if not InputMap.action_has_event("ui_accept", pad_a):
		InputMap.action_add_event("ui_accept", pad_a)


# --- settings ---

## Reads the settings into everything they steer (at the start, and after any change).
func apply_settings() -> void:
	for k in controls:
		var c := controls[k] as Controls
		c.mouse_sens = Controls.MOUSE_SENS * float(Settings.val("mouse_sens"))
		c.pad_sens = float(Settings.val("pad_sens"))
		c.invert_y = bool(Settings.val("invert_y"))
		c.dir_pass = bool(Settings.val("dir_pass"))
		c.dir_tackle = bool(Settings.val("dir_tackle"))
		c.wedge = float(Settings.val("hoop_wedge"))
		c.pass_cone = float(Settings.val("pass_cone"))
		c.contact_arc = float(Settings.val("contact_arc"))
		c.def_calls = bool(Settings.val("def_calls"))
	PlayerCam.fov_scale = float(Settings.val("fov")) / PlayerCam.HFOV
	split.refit()
	hud.set_hints(bool(Settings.val("hints")))
	skill_i = int(Settings.val("bot_skill"))
	AUDIO.apply_settings()
	if net != null and not net.online():
		ball_power()   # a match on (practice too) takes them at once; online the host's numbers rule, from its next match
		contact_rules()
		restart_rules()


## Menus: a person changed this setting (it's saved already).
func setting_changed(key: String) -> void:
	apply_settings()
	if key == "display":
		Settings.apply_display()
	play_log.ui({"do": "setting", "key": key, "value": Settings.val(key)})
	if mode == Mode.LOBBY:
		_refresh_lobby()


func set_skill(i: int) -> void:
	if Settings.change("bot_skill", clampi(i, 0, SKILLS.size() - 1)):
		setting_changed("bot_skill")


## F11 / Alt+Enter.
func toggle_fullscreen() -> void:
	Settings.toggle_fullscreen()
	play_log.ui({"do": "setting", "key": "display", "value": Settings.val("display")})
	if menus.screen == "settings":
		menus.show_screen("settings")


## A menu button was used: the press that did it must not also count as this tick's Start / Join / Back.
func swallow() -> void:
	_swallow = true


func _on_joy(device: int, connected: bool) -> void:
	var key := "pad%d" % device
	if connected:
		controls[key] = Controls.new(key)
		(controls[key] as Controls).sandbox = sandbox != null
		apply_settings()
	else:
		controls.erase(key)
		for j in joined.duplicate():
			if j.device == key:
				joined.erase(j)
		if mode == Mode.LOBBY:
			_refresh_lobby()


# --- front menu ---

## The front menu (or another of its screens: "practice", "settings", ...). Ends online play (hosting or joined).
func enter_menu(screen: String = "front") -> void:
	net.stop()
	_leave_match()
	mode = Mode.MENU
	hud.show_mode("menu")
	menus.show_screen(screen)
	_update_mouse()


func watch_bots() -> void:
	joined.clear()
	_start_match()


func quit_game() -> void:
	net.stop("The host closed the game.")
	get_tree().quit()


# --- online (scripts/net/net.gd) ---

## The front menu's Host: open to other PCs on this port, then the join screen. "" when it's up, else what went
## wrong (shown on a notice).
func host_game(port: int = -1) -> String:
	var err := net.host(port if port > 0 else int(Settings.val("net_port")))
	if err != "":
		net.status = err
		menus.notice("CAN'T HOST", err)
		return err
	play_log.ui({"do": "host", "port": net.port})
	joined.clear()
	_enter_lobby()
	return ""


## The join screen's Connect: starts joining (the join screen's status line follows it). "" or what went wrong.
func join_game(addr: String, port: int) -> String:
	var err := net.join(addr, port)
	if err != "":
		net.status = err
		net.status_bad = true
	play_log.ui({"do": "join", "ok": err == ""})
	return err


## Net: joining failed (no answer, or the host refused): the join screen says why. Turned away for another build
## ("Update your game"), its UPDATE button has the focus.
func net_failed(why: String) -> void:
	if mode == Mode.MENU:
		menus.show_screen("join")
	else:
		enter_menu("join")
	net.status = why
	net.status_bad = true
	menus.focus_join_update()


# --- updating (scripts/updater.gd) ---

## The front menu's corner button and the join screen's UPDATE: the update screen, and a fresh check unless an update
## is already waiting (or on its way).
func open_update(from: String) -> void:
	menus.open_update(from)
	if updater.state in ["idle", "none", "older", "unknown", "error"]:
		updater.check()


## Net: the connection to the host is gone (it left, or the line dropped): back to the front menu, saying so.
func net_lost(why: String) -> void:
	enter_menu()
	menus.notice("DISCONNECTED", why)


## Net (a client): the host's join screen, as it is now: {joined, skill}.
func net_lobby(d: Dictionary) -> void:
	joined = (d.get("joined", []) as Array).duplicate(true)
	skill_i = clampi(int(d.get("skill", skill_i)), 0, SKILLS.size() - 1)
	if mode != Mode.LOBBY:
		_enter_lobby()
	else:
		_refresh_lobby()


## The contact rules' words (Match: sacks, lead blocks): SACKED! over the hit's own word, a small BLOCK, a PANCAKE!
## banner. In the hitter's team colour.
func _contact_word(e: Dictionary) -> void:
	var col := Hud.team_color(m.athletes[e.by].team)
	match e.type:
		"sack":
			hud.toast("SACKED!", col, 1.1)
		"lead_block":
			hud.toast("BLOCK", col, 0.6, true)
		"pancake":
			hud.banner("PANCAKE!", col, 1.2)   # (its "hit" shakes the cameras, as any hard hit)


## Net (a client): the host started a match: {seed, roster, lineups, skill, shot_power, pass_speed, the pace (speed_scale,
## accel_ramp, accel_curve, mound_fix), the contact rules, the restart after a score, ...}. Net writes its keyframe in
## after.
func net_start(d: Dictionary) -> void:
	joined = (d.get("roster", []) as Array).duplicate(true)
	skill_i = clampi(int(d.get("skill", skill_i)), 0, SKILLS.size() - 1)
	_host_ball = {"shot_power": float(d.get("shot_power", Match.SHOT_POWER)),
			"pass_speed": float(d.get("pass_speed", Match.PASS_SPEED_X)),
			"speed_scale": float(d.get("speed_scale", Match.SPEED_SCALE)),
			"accel_ramp": float(d.get("accel_ramp", Match.ACCEL_RAMP)),
			"accel_curve": bool(d.get("accel_curve", true)), "mound_fix": float(d.get("mound_fix", 1.0))}
	_host_rules = (d.get("rules", {}) as Dictionary).duplicate()
	_host_restart = (d.get("restart", {}) as Dictionary).duplicate()
	_start_match(false, int(d.get("seed", 1)), _valid_lineups(d.get("lineups", [])))


## The ball's two settings into the match on (Match.shot_power, pass_speed): Shot power and Pass speed, and the pace
## (Match.speed_scale, accel_ramp, accel_curve, mound_fix: the Developer settings); or on a PC that joined an online
## match, the host's (net_start), so its mirror and its own bots play as the host's match does.
func ball_power() -> void:
	if m == null:
		return
	var from: Dictionary = _host_ball if net.is_client() else \
			{"shot_power": Settings.val("shot_power"), "pass_speed": Settings.val("pass_speed"),
			"speed_scale": Settings.val("speed_scale"), "accel_ramp": Settings.val("accel_ramp"),
			"accel_curve": Settings.val("accel_curve"), "mound_fix": Settings.val("mound_fix")}
	m.shot_power = float(from.get("shot_power", Match.SHOT_POWER))
	m.pass_speed = float(from.get("pass_speed", Match.PASS_SPEED_X))
	m.speed_scale = float(from.get("speed_scale", Match.SPEED_SCALE))
	m.accel_ramp = float(from.get("accel_ramp", Match.ACCEL_RAMP))
	m.accel_curve = bool(from.get("accel_curve", true))
	m.mound_fix = float(from.get("mound_fix", 1.0))


## The contact rules into the match on (Match.RULES: sacks, lead blocks, pick-six bursts and their numbers), and the
## jump-ball rule with them (Match.JUMP_RULES: jump_rules): the Developer page's, or on a PC that joined an online
## match, the host's (net_start), like ball_power.
func contact_rules() -> void:
	if m == null:
		return
	var from := _host_rules
	if not net.is_client():
		from = jump_rules()
		for k in Match.RULES:
			from[k] = Settings.val(k)
	m.set_rules(from)


## The restart after a score into the match on (Match.RESTART_RULES: inbound / kickoff / classic, the chute's and the
## kickoff's numbers; the Developer page's RESTART tab), or on a PC that joined an online match, the host's (net_start),
## like ball_power. A match on takes a change from its next restart.
func restart_rules() -> void:
	if m == null:
		return
	var from := _host_restart
	if not net.is_client():
		from = {}
		for k in Match.RESTART_RULES:
			from[k] = Settings.val(k)
	m.set_restart_rules(from)


## The jump-ball rule from the settings (Match.JUMP_RULES: jump_balls, jb_margin, jb_window): a rule of the match like
## the contact rules, so online the host's (Net's START carries it in Match.rules()).
static func jump_rules() -> Dictionary:
	var out := {}
	for k in Match.JUMP_RULES:
		out[k] = Settings.val(k)
	return out


func refresh_lobby() -> void:
	if mode == Mode.LOBBY:
		_refresh_lobby()


## How good the bots are now (0..1).
func bot_level() -> float:
	return SKILLS[skill_i][1]


## The join screen's line under a person's tag.
func device_label(dev: String) -> String:
	return net.device_label(dev)


## Practice with this robot ("crusher" / "dasher" / "hopper"), opponents (Sandbox.Foes) and practice spot.
func start_practice(dev: String, role: String = "dasher", foes: int = 0, spot: int = 0, drill: int = 0) -> void:
	_start_sandbox(dev, role, foes, spot, drill)


func pause() -> void:
	if mode != Mode.MATCH:
		return
	mode = Mode.PAUSE
	hud.show_mode("pause")
	menus.show_screen("pause")
	_update_mouse()


func resume() -> void:
	if mode != Mode.PAUSE:
		return
	mode = Mode.MATCH
	hud.show_mode("match")
	menus.show_screen("")
	_mouse_hold = false
	_update_mouse()


func rematch() -> void:
	_start_match(sandbox != null)


# --- join screen ---

func enter_lobby() -> void:
	_enter_lobby()


## The join screen's Start: whoever pressed it joins first if nobody has.
func lobby_start(dev: String) -> void:
	if joined.is_empty():
		_join(dev if controls.has(dev) else "kb1")
	_start_match()


func _enter_lobby() -> void:
	_leave_match()
	mode = Mode.LOBBY
	hud.show_mode("lobby")
	menus.show_screen("lobby")
	net.lobby_entered()
	_refresh_lobby()
	_update_mouse()


## Takes the match off the screen (the views, the robots, practice).
func _leave_match() -> void:
	if sandbox != null:
		joined.clear()   # the practice player isn't waiting on the join screen
	_end_replay(true)
	replay.begin({})
	_replay_wait = -1
	_end_sandbox()
	m = null
	for rv in robot_views:
		rv.queue_free()
	robot_views.clear()
	ball_view.visible = false
	split.clear()
	players.clear()
	humans.clear()
	fake.clear()


func _taken(team: int, slot: int) -> bool:
	for j in joined:
		if j.team == team and j.slot == slot:
			return true
	return false


func _free_slot(team: int, from_slot: int = 0, step: int = 1) -> int:
	for k in 3:
		var s := posmod(from_slot + k * step, 3)
		if not _taken(team, s):
			return s
	return -1


func _join(device: String) -> void:
	for j in joined:
		if j.device == device:
			return
	var count := [0, 0]
	for j in joined:
		count[j.team] += 1
	var team := 0 if count[0] <= count[1] else 1
	var slot := _free_slot(team, 1)
	if slot < 0:
		team = 1 - team
		slot = _free_slot(team, 1)
	if slot < 0:
		return
	var used := []
	for j in joined:
		used.append(j.tag)
	var tag := ""
	for n in range(1, 7):
		if not ("P%d" % n) in used:
			tag = "P%d" % n
			break
	joined.append({"device": device, "team": team, "slot": slot, "tag": tag})


## The robot a person on the join screen plays: the one they picked, else their spot's own.
static func person_role(j: Dictionary) -> String:
	var r := String(j.get("role", ""))
	return r if r in ROLES else ROLES[int(j.slot)]


## Both teams' line-ups from the join screen, [orange's, teal's] by slot: the people's robots, the bots' filled in
## (Match.fill_lineup). What the cards show and the next match plays.
func lineups() -> Array:
	var picks := [["", "", ""], ["", "", ""]]
	for j in joined:
		picks[int(j.team)][int(j.slot)] = person_role(j)
	return [Match.fill_lineup(picks[0]), Match.fill_lineup(picks[1])]


## Line-ups from the network (a host's START): [[3 robot names], [3]], else [] (then the client works them out).
static func _valid_lineups(v: Variant) -> Array:
	if not (v is Array) or (v as Array).size() != 2:
		return []
	for t in v:
		if not (t is Array) or (t as Array).size() != ROLES.size():
			return []
		for r in t:
			if not (String(r) in ROLES):
				return []
	return (v as Array).duplicate(true)


func _lobby_input(presses: Dictionary) -> void:
	presses.merge(net.take_presses())   # hosting: other PCs' devices ("net<peer>:<dev>"; never Start)
	for dev in presses:
		var p: Array = presses[dev]
		var real: bool = dev == "kb1" or String(dev).begins_with("pad")
		if "practice" in p and real and not net.online():
			menus.last_dev = dev
			enter_menu("practice")
			return
		if "skill" in p and String(dev).begins_with("pad"):
			set_skill((skill_i + 1) % SKILLS.size())
		var me: Dictionary = {}
		for j in joined:
			if j.device == dev:
				me = j
		if me.is_empty():
			if ("back" in p or "cancel" in p) and real:
				enter_menu()
				return
			if "join" in p:
				_join(dev)
			elif "start" in p and joined.is_empty():
				_join(dev)
				_start_match()
				return
			continue
		if "left" in p or "right" in p:
			var team := 0 if "left" in p else 1
			if team != me.team:
				var s := _free_slot(team, me.slot)
				if s >= 0:
					me.team = team
					me.slot = s
		if "up" in p or "down" in p:
			var step := -1 if "up" in p else 1
			var s := _free_slot(me.team, me.slot + step, step)
			if s >= 0:
				me.slot = s
		if "pick_prev" in p or "pick_next" in p:
			var i := ROLES.find(person_role(me))
			me.role = ROLES[posmod(i + (-1 if "pick_prev" in p else 1), ROLES.size())]
		if "back" in p or "cancel" in p:
			joined.erase(me)
		if "start" in p:
			_start_match()
			return
	_refresh_lobby()
	if _start_when > 0 and net.is_host():
		var remote := 0
		for j in joined:
			if String(j.device).begins_with("net"):
				remote += 1
		if remote >= _start_when:
			_start_when = -1
			_start_match()


## A client's join screen: its own devices join, pick and leave through the host (Start is the host's). Back with no
## spot leaves the online game.
func _client_lobby_input(presses: Dictionary) -> void:
	for dev in presses:
		var p: Array = presses[dev]
		var real: bool = dev == "kb1" or String(dev).begins_with("pad")
		if p.is_empty() or not real:
			continue
		var mine := false
		for j in joined:
			if j.device == net.my_device(dev):
				mine = true
		if ("back" in p or "cancel" in p) and not mine:
			enter_menu()
			return
		var send := []
		for x in p:
			if x in Net.LOBBY_PRESSES:
				send.append(x)
		if not send.is_empty():
			net.send_press(dev, send)


func _refresh_lobby() -> void:
	var rows := []
	var lines := lineups()
	for team in 2:
		for slot in 3:
			var r := {"role": lines[team][slot], "tag": "", "device": "", "here": false}
			for j in joined:
				if j.team == team and j.slot == slot:
					r.tag = j.tag
					r.device = device_label(j.device)
					r.here = net.local_device(String(j.device)) != ""
			rows.append(r)
	var pads := 0
	for k in controls:
		if k.begins_with("pad"):
			pads += 1
	menus.update_online(_online_info())   # first: the join screen's hint depends on it
	menus.update_lobby(rows, skill_i, pads)
	net.lobby_changed()


## What the join screen and the pause and final-score menus say about online play: {role: "" / "host" / "client",
## line, sub}.
func _online_info() -> Dictionary:
	if net.is_host():
		var n := net.peer_count()
		return {"role": "host", "line": "HOSTING   %s" % Net.address_line(net.port),
				"sub": "%s.   Read your address out to whoever joins." % ("Nobody online yet" if n == 0
				else ("1 PC joined" if n == 1 else "%d PCs joined" % n))}
	if net.is_client():
		return {"role": "client", "line": "ONLINE   joined %s, port %d" % [net.address, net.port],
				"sub": "The host picks the bot skill and starts the match."}
	return {"role": ""}

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).physical_keycode:
		KEY_F1:
			toggle_controls()
		KEY_F2:
			if mode == Mode.LOBBY and not net.is_client():
				watch_bots()
		KEY_F3:
			if mode == Mode.LOBBY and not net.is_client():
				set_skill((skill_i + 1) % SKILLS.size())
		KEY_BACKSPACE:
			if mode == Mode.PAUSE or mode == Mode.OVER:
				play_log.ui({"do": "menu", "screen": menus.screen, "pick": "leave", "dev": "kb1"})
				enter_menu()


## F1: the controls card. Over play it's a card on the HUD; in a menu (pause too) it's the controls screen.
func toggle_controls() -> void:
	if mode == Mode.MATCH:
		hud.toggle_card()
	elif mode == Mode.LOBBY:
		pass   # everyone is picking robots there: the prompts along the bottom are the help
	elif menus.screen == "controls":
		menus.back()
	else:
		menus.show_screen("controls")


# --- mouse ---

func _kb_playing() -> bool:
	return "kb1" in humans.values()


## The mouse is captured (hidden, turning the camera) only in a running match that keyboard + mouse plays in, and
## only while the window has focus; after the window loses it, a click in the window takes it back.
func _update_mouse() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var want := mode == Mode.MATCH and _kb_playing() and not _mouse_hold
	var mm := Input.MOUSE_MODE_CAPTURED if want else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mm:
		Input.mouse_mode = mm
		(controls["kb1"] as Controls).reset_look()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		if k == KEY_F11 or ((k == KEY_ENTER or k == KEY_KP_ENTER) and (event as InputEventKey).alt_pressed):
			toggle_fullscreen()
			swallow()   # Alt+Enter is not Start
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion:
		if mode == Mode.MATCH and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			(controls["kb1"] as Controls).add_mouse((event as InputEventMouseMotion).screen_relative)
	elif event is InputEventMouseButton and event.pressed:
		if mode == Mode.MATCH and replay.active():
			_replay_skip = true   # a click skips the replay (the next tick)
		if mode == Mode.MATCH and _kb_playing() and _mouse_hold:
			_mouse_hold = false
			_update_mouse()
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_mouse_hold = true
		_update_mouse()


# --- match ---

## Practice alone (scripts/sandbox.gd): this device plays one of orange's robots with no clock; the others stand
## aside (or are dummies or bots: Sandbox.Foes).
func _start_sandbox(dev: String, role: String = "dasher", foes: int = 0, spot: int = 0, drill: int = 0) -> void:
	var slot := ROLES.find(role)
	joined = [{"device": dev, "team": 0, "slot": slot if slot >= 0 else 1, "tag": "P1"}]
	_practice_setup = {"foes": clampi(foes, 0, Sandbox.FOE_NAMES.size() - 1), "spot": clampi(spot, 0, Sandbox.spots().size()),
			"drill": clampi(drill, 0, Drill.PICKS.size() - 1)}
	_start_match(true)


func _end_sandbox() -> void:
	if sandbox != null:
		sandbox.queue_free()   # its trail goes with it
		sandbox = null
	for k in controls:
		(controls[k] as Controls).sandbox = false
	hud.show_sandbox(false)


## seed >= 0: this seed (a client: the host's). lines: who plays what ([orange's, teal's] roles by slot; a client: the
## host's); else the join screen's lineups(). Practice plays one of each (Sandbox switches its robot itself).
func _start_match(practice: bool = false, seed: int = -1, lines: Array = []) -> void:
	_end_replay(true)
	_replay_wait = -1
	_end_sandbox()
	if lines.is_empty():
		lines = [Match.LINEUP, Match.LINEUP] if practice else lineups()
	m = Match.new(seed_n if seed < 0 else seed, lines)
	if seed < 0:
		seed_n += 1
	ball_power()
	contact_rules()
	restart_rules()
	if net.is_client():
		m.take_events()   # the mirror never steps: the opening's events come from the host
		m.mirror = true   # (the host's bots answer calls)
	humans.clear()
	fake.clear()
	tags.clear()
	players.clear()
	net.before_match()
	for j in joined:
		var a := m.athletes[j.team * 3 + j.slot]
		tags[a.id] = j.tag
		var dev := net.local_device(String(j.device))
		if dev == "":
			net.remote_player(a, String(j.device))   # another PC plays it
			continue
		players.append({"id": a.id, "tag": j.tag, "device": dev})
		if dev.begins_with("fake"):
			fake[a.id] = true
		else:
			a.human = true
			humans[a.id] = dev
	players.sort_custom(func(x, y): return int(x.tag.substr(1)) < int(y.tag.substr(1)))
	replay.begin(tags)
	bots.clear()
	for a in m.athletes:
		# Online: the host's bots play nobody another PC plays; a client's only drive its own --humans robots.
		if not humans.has(a.id) and not net.drives(a.id) and (fake.has(a.id) or not net.is_client()):
			bots.append(Bot.new(a, m, SKILLS[skill_i][1], seed_n))
	for rv in robot_views:
		rv.queue_free()
	robot_views.clear()
	for a in m.athletes:
		robot_views.append(_new_robot_view(a))
	ball_view.visible = true
	split.setup(m, players, cam)
	for id in fake:
		(split.cams[id] as PlayerCam).auto = true
	# Your own tag would hang just off your crosshair: each person's camera leaves out their own robot's tag.
	for p in players:
		(split.cams[p.id] as PlayerCam).cull_mask &= ~(1 << (10 + int(p.id)))
	_mouse_hold = false
	mode = Mode.MATCH
	hud.show_mode("match")
	menus.show_screen("")
	# The controls card, once, at the first kickoff someone plays (F1 brings it back any time).
	hud.hide_card()
	if (not humans.is_empty() or practice) and not _card_shown and bool(Settings.val("hints")):
		_card_shown = true
		hud.show_card(Hud.CARD_SECS)
	if practice:
		sandbox = Sandbox.new()
		sandbox.name = "Sandbox"
		sandbox.foes = _practice_setup.foes as Sandbox.Foes
		sandbox.spot = _practice_setup.spot
		sandbox.drill_pick = int(_practice_setup.get("drill", 0))
		add_child(sandbox)
		hud.banner("PRACTICE", Color(1.0, 0.85, 0.35), 1.6)
	else:
		hud.banner("3v3  -  GO!", Color(1.0, 0.85, 0.35), 1.4)
	_update_mouse()
	play_log.match_start(self)
	if sandbox != null:
		sandbox.begin(self, players[0].id, players[0].device)
	net.match_started()


## A robot for athlete a, its look from its role. A person's own tag goes on a layer only the other cameras show.
func _new_robot_view(a: Athlete) -> RobotView:
	var rv := RobotView.new()
	add_child(rv)
	rv.setup(a.role, a.team, tags.get(a.id, ""))
	for p in players:
		if p.id == a.id:
			for n in rv.find_children("*", "Label3D", true, false):
				(n as Label3D).layers = 1 << (10 + a.id)
	return rv


## A new robot for athlete id after its role changed (the sandbox switching class).
func replace_robot_view(id: int) -> void:
	var old := robot_views[id]
	robot_views[id] = _new_robot_view(m.athletes[id])
	old.queue_free()


## The sandbox's robot goes to another device (Space / A pressed on one that isn't playing).
func take_over(id: int, dev: String) -> void:
	var a := m.athletes[id]
	if fake.has(id):
		fake.erase(id)
		for b in bots.duplicate():
			if (b as Bot).me == a:
				bots.erase(b)
		(split.cams[id] as PlayerCam).auto = false
	a.human = true
	a.intent.clear()
	humans[id] = dev
	for p in players:
		if p.id == id:
			p.device = dev
	for j in joined:
		if j.tag == tags.get(id, ""):
			j.device = dev
	if controls.has(dev):
		(controls[dev] as Controls).reset_look()
	_mouse_hold = false
	_update_mouse()


func _physics_process(dt: float) -> void:
	step_tick(dt)


## One simulation tick: the network, devices, menus, intents, the match.
func step_tick(dt: float) -> void:
	net.begin_tick(dt)
	var presses := {}
	for dev in controls:
		presses[dev] = (controls[dev] as Controls).presses()
	if _swallow:
		# A menu button was just used (by the same Enter, Space or A): those presses are spent.
		_swallow = false
		for dev in presses:
			presses[dev] = [] as Array[String]
	play_log.tick(self, presses)
	match mode:
		Mode.MENU:
			for dev in presses:
				if "back" in presses[dev] or "cancel" in presses[dev]:
					menus.back()
					return
		Mode.LOBBY:
			if net.is_client():
				_client_lobby_input(presses)
			else:
				_lobby_input(presses)
		Mode.MATCH:
			if replay.active():
				if _replay_tick(presses):
					return
			elif _replay_wait == 0:
				_start_replay()
				if replay.active():
					return
			for dev in presses:
				# In the sandbox a gamepad's Back hands the ball back instead (Start still pauses).
				if "start" in presses[dev] or ("back" in presses[dev] and (sandbox == null or dev == "kb1")):
					if dev == "kb1" or dev.begins_with("pad"):
						pause()
						return
			_play_tick(dt, presses)
		Mode.PAUSE:
			if net.is_client() and m != null:
				_client_tick(dt, {}, true)   # the match goes on at the host (its bots play this PC's robots meanwhile)
			for dev in presses:
				var p: Array = presses[dev]
				if menus.screen != "pause":
					# Settings or the controls card, opened from pause: back goes to the pause menu.
					if "back" in p or "cancel" in p:
						menus.back()
						return
					if "start" in p and dev != "kb1":
						resume()
						return
				elif "start" in p or "cancel" in p or ("back" in p and dev == "kb1"):
					resume()
					return
				elif "back" in p:
					enter_menu()
					return
		Mode.OVER:
			if net.is_client():
				# The host picks rematch or change teams; Back here leaves.
				for dev in presses:
					if "back" in presses[dev] and (dev == "kb1" or String(dev).begins_with("pad")):
						enter_menu()
						return
				return
			for dev in presses:
				if "start" in presses[dev]:
					_start_match()
					return
				if "back" in presses[dev]:
					_enter_lobby()
					return


func _play_tick(dt: float, presses: Dictionary) -> void:
	if net.is_client():
		_client_tick(dt, presses, false)
		return
	for id in humans:
		var c: Controls = controls.get(humans[id])
		var a := m.athletes[id]
		if c == null:
			a.intent.clear()
			continue
		var pr: Array[String] = []
		if presses.has(humans[id]):
			pr = presses[humans[id]]
		var axes := (split.cams[id] as PlayerCam).ground_axes() if split.cams.has(id) else cam.ground_axes()
		c.fill(a.intent, pr, axes[0], axes[1])
	net.host_intents(dt)   # hosting: the robots other PCs play
	for b in bots:
		if sandbox == null or sandbox.runs(b):
			b.update(dt)
	# Everyone with a camera aims where its crosshair (the middle of their view) points.
	for id in split.cams:
		var pc := split.cams[id] as PlayerCam
		m.athletes[id].intent.aim = pc.aim_dir()
		m.athletes[id].intent.aim_from = pc.aim_from()
	if sandbox != null:
		sandbox.before_step(dt, presses)
	play_log.before_step(self)
	m.step(dt)
	var evs := m.take_events()
	for e in evs:
		play_log.event(e)
		audio.event(e)
		_on_event(e)
		if sandbox != null:
			sandbox.on_event(e)
	if sandbox == null:
		_tape(dt, evs)
	net.host_step(evs)   # hosting: the snapshot and these events to every PC
	play_log.after_step(self)
	audio.tick(dt)
	if sandbox != null:
		sandbox.after_step(dt)
	if m.phase == Match.Phase.OVER:
		_show_over()


## The final score.
func _show_over() -> void:
	mode = Mode.OVER
	hud.show_mode("over")
	hud.hide_card()
	var w := -1
	if m.score[0] != m.score[1]:
		w = 0 if m.score[0] > m.score[1] else 1
	menus.show_end("DRAW" if w < 0 else "%s WINS" % Match.team_name(w), "%d  -  %d" % [m.score[0], m.score[1]],
			Color.WHITE if w < 0 else Hud.team_color(w))
	menus.update_online(_online_info())
	menus.show_screen("over")
	_update_mouse()


## A client's tick of a match: the next host tick drawn into the mirror (its events to the sounds, banners and the
## replay's tape, like the host's own), then this PC's people's intents, from what they see, to the host. away: this
## PC is in the pause menu (the host's bots play its robots meanwhile).
func _client_tick(dt: float, presses: Dictionary, away: bool) -> void:
	var evs := net.client_advance()
	for e in evs:
		play_log.event(e)
		audio.event(e)
		_on_event(e)
	for id in humans:
		var c: Controls = controls.get(humans[id])
		var a := m.athletes[id]
		if c == null or away:
			a.intent.clear()
			continue
		var pr: Array[String] = []
		if presses.has(humans[id]):
			pr = presses[humans[id]]
		var axes := (split.cams[id] as PlayerCam).ground_axes() if split.cams.has(id) else cam.ground_axes()
		c.fill(a.intent, pr, axes[0], axes[1])
	if net.advanced:
		for b in bots:
			b.update(dt)
	for id in split.cams:
		var pc := split.cams[id] as PlayerCam
		m.athletes[id].intent.aim = pc.aim_dir()
		m.athletes[id].intent.aim_from = pc.aim_from()
	play_log.before_step(self)
	net.send_intents(away)
	if net.advanced:
		_tape(dt, evs)
		play_log.after_step(self)
		audio.tick(dt)
	if net.host_paused and _t - _paused_note > 1.0:
		_paused_note = _t
		hud.banner("PAUSED BY THE HOST", Color(1.0, 0.85, 0.35), 1.2)
	if m.phase == Match.Phase.OVER and mode == Mode.MATCH:
		_show_over()

# --- the replay after a score ---

## After every match step: the tick goes on the replay's tape; a goal starts the count to its replay.
func _tape(dt: float, evs: Array[Dictionary]) -> void:
	replay.record(m, evs, ball_view.spin_quat())
	if _replay_wait > 0:
		_replay_wait -= 1
	for e in evs:
		if e.type == "goal" and (net.host_replays if net.is_client() else bool(Settings.val("replays"))):
			_replay_goal = e
			_replay_wait = maxi(1, ceili(Replay.DELAY / dt - 0.001))


func in_replay() -> bool:
	return replay.active()


## The replay takes the screen: its camera full screen, the live views hidden as they are (not stepped, not moved).
func _start_replay() -> void:
	_replay_wait = -1
	_replay_skip = false
	if not replay.start(_replay_goal):
		return
	var vp := get_viewport()
	var s := {"robots": [], "ball": ball_view.visible, "split": split.visible, "no3d": vp.disable_3d,
			"cam": vp.get_camera_3d(), "vps": []}
	for rv in robot_views:
		s.robots.append(rv.visible)
		rv.visible = false
	ball_view.visible = false
	for c in split.cells():
		var sv: SubViewport = c.vp
		if sv != null:
			s.vps.append([sv, sv.render_target_update_mode])
			sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
	split.visible = false
	vp.disable_3d = false
	replay.cam.make_current()
	_replay_saved = s
	var g := _replay_goal
	var team: int = g.get("team", 0)
	var how := "DUNK" if g.get("kind", "") == "dunk" else ("OWN GOAL" if g.get("kind", "") == "own" else "IN")
	var by: int = g.get("by", -1)
	var cap := "+%d %s  -  %s" % [g.get("points", 0), Match.team_name(team), how]
	if by >= 0 and g.get("kind", "") != "own":
		cap += " BY %s" % _who(by)
	hud.show_replay(true, cap, Hud.team_color(team))
	audio.replay(true)
	replays_shown += 1
	play_log.ui({"do": "replay", "goal_t": g.get("t", 0.0)})


## While the replay plays, one tick: skip (A / Space / Enter, or a click) or pause (Esc / Start), or its end. True
## when the tick is spent on it (the match isn't stepped); false when it just ended and this tick plays on.
func _replay_tick(presses: Dictionary) -> bool:
	var skip := _replay_skip
	_replay_skip = false
	if net.is_client():
		# Nobody plays while it's on: the host's robots for this PC stand still (and stay this PC's).
		for p in players:
			m.athletes[p.id].intent.clear()
		net.send_intents(false)
	for dev in presses:
		var p: Array = presses[dev]
		var real: bool = dev == "kb1" or String(dev).begins_with("pad")
		if not real:
			continue
		if "join" in p or (dev == "kb1" and "start" in p):
			skip = true
		elif "start" in p or "back" in p:
			pause()
			return true
	if skip:
		_end_replay(true)
		return true   # the press that skipped it is spent
	if net.host_moved_on():
		_end_replay(false)   # a client: the host's replay is over and play went on there
		return false
	if replay.over():
		_end_replay(false)
		return false
	return true


## Back to the match: everything the replay hid or took over, exactly as it was.
func _end_replay(skipped: bool) -> void:
	if not replay.active():
		return
	var s := _replay_saved
	var vp := get_viewport()
	var robots: Array = s.get("robots", [])
	for i in mini(robots.size(), robot_views.size()):
		robot_views[i].visible = robots[i]
	ball_view.visible = s.get("ball", ball_view.visible)
	for pair in s.get("vps", []):
		if is_instance_valid(pair[0]):
			(pair[0] as SubViewport).render_target_update_mode = pair[1]
	split.visible = s.get("split", true)
	vp.disable_3d = s.get("no3d", vp.disable_3d)
	var c: Camera3D = s.get("cam")
	if c != null and is_instance_valid(c) and c.is_inside_tree():
		c.make_current()
	replay.finish()
	hud.show_replay(false)
	audio.replay(false)
	_replay_saved = {}
	play_log.ui({"do": "replay_end", "skipped": skipped})


func _who(id: int) -> String:
	if id < 0:
		return ""
	var a := m.athletes[id]
	return tags.get(id, UiText.robot(a.role).name)


## A set play called (1-4 / the d-pad): its word under the crosshair of everyone on the caller's team here (the
## caller's tag in front on a teammate's). A defence (the "def_call" event: the same keys without the ball) reads
## "DEF" and its word (UiText.DEF_WORDS), so it's clear it's for when they have the ball.
func _show_call(e: Dictionary, defence: bool = false) -> void:
	var who: Athlete = m.athletes[e.who]
	var word: String = UiText.CALL_WORDS.get(String(e.call), String(e.call).to_upper())
	if defence:
		word = "DEF " + String(UiText.DEF_WORDS.get(String(e.call), String(e.call).to_upper()))
	if e.type == "kick_call":
		word = UiText.KICK_WORDS.get(String(e.form), String(e.form).to_upper())   # lined up: the formation
	for id in split.hairs:
		if m.athletes[id].team != who.team:
			continue
		var text := word if id == who.id else "%s  %s" % [tags.get(who.id, "BOT"), word]
		(split.hairs[id] as CrossHair).show_call(text, Hud.team_color(who.team), CALL_SHOW)


func _on_event(e: Dictionary) -> void:
	match e.type:
		"goal":
			var col := Hud.team_color(e.team)
			var head := "DUNK!" if e.kind == "dunk" else ("OWN GOAL!" if e.kind == "own" else "IN!")
			hud.banner("%s  +%d %s" % [head, e.points, Match.team_name(e.team)], col, 2.4)
			cam.kick(1.2 if e.kind == "dunk" else 0.6)
			split.kick_near(m.ball.pos, 0.9 if e.kind == "dunk" else 0.4)
		"hit":
			if e.hard:
				cam.kick(0.35 if not e.get("slam", false) else 0.8)
				split.kick_near(m.athletes[e.on].pos, 0.6 if not e.get("slam", false) else 1.0)
				if e.get("stuffed", false):
					hud.toast("STUFFED!", Hud.team_color(m.athletes[e.by].team))
				elif e.get("slam", false):
					hud.toast("SLAM!", Hud.team_color(m.athletes[e.by].team))
				elif e.fumble:
					hud.toast("FUMBLE!", Hud.team_color(m.athletes[e.by].team))
		"shockwave":
			robot_views[e.who].shockwave(e.pos, e.get("radius", RobotView.WAVE_RADIUS))
			split.kick_near(e.pos, 0.5)
		"intercept":
			hud.toast("PICKED OFF!", Hud.team_color(m.athletes[e.who].team))
		"sack", "lead_block", "pancake":
			_contact_word(e)
		"block":
			hud.toast("BLOCKED!", Hud.team_color(m.athletes[e.who].team))
		"call":
			if tags.has(e.who) and m.ball.holder != null and m.ball.holder.team == m.athletes[e.who].team:
				hud.toast("OPEN!", Hud.team_color(m.athletes[e.who].team), 0.5)
		"play_call", "kick_call":
			_show_call(e)
		"def_call":
			_show_call(e, true)
		"jump_ball":
			hud.toast("JUMP BALL!" if not e.tipped else "JUMP BALL - TIPPED!",
					Hud.team_color(e.team) if not e.tipped else Color(1.0, 0.85, 0.35), 1.1)
		"kick_touch":
			# The kickoff (Match: "the kickoff"): the kicking team got it back, or it went dead at a hole.
			if e.how == "onside":
				hud.toast("ONSIDE!", Hud.team_color(e.team))
			elif e.how == "touchback":
				hud.toast("TOUCHBACK", Hud.team_color(e.team))
		"strip":
			hud.toast("STUFFED!" if e.get("stuffed", false) else "STRIPPED!", Hud.team_color(m.athletes[e.by].team))
		"steal":
			hud.toast("STUFFED!" if e.get("stuffed", false) else "STOLEN!", Hud.team_color(m.athletes[e.who].team))
		"fake":
			if tags.has(e.who):
				hud.toast("FAKE", Hud.team_color(m.athletes[e.who].team), 0.5)
		"overtime":
			hud.banner("OVERTIME  -  next score wins", Color(1.0, 0.85, 0.35), 2.5)
		"kickoff":
			if not e.get("inbound", false):
				split.reset_behind(m)   # (the inbound moves nobody: the cameras stay where they are)
			if e.get("kick", false):
				hud.toast("KICKOFF", Hud.team_color(e.team), 1.2)
			if e.get("tipoff", false):
				split.look_at_drop(m)
				hud.banner("TIP-OFF", Color(1.0, 0.85, 0.35), Match.TIPOFF_HOLD + 0.3)
		"inbound":
			hud.toast("INBOUND", Hud.team_color(e.team), maxf(float(e.get("inv", 1.0)), 0.8))
		"tipoff_count":
			hud.toast(str(e.n), Color.WHITE, Match.TIPOFF_BEAT * 0.9)
		"tipoff_drop":
			hud.toast("GO!", Color(1.0, 0.85, 0.35), 0.8)


func _process(dt: float) -> void:
	_t += dt
	if _quit_after > 0.0 and _t > _quit_after:
		print("smoke: ran %.1f s, mode %s, score %s, views %d, replays %d%s%s" % [_t, Mode.keys()[mode],
				str(m.score) if m != null else "-", split.cams.size(), replays_shown,
				("; " + sandbox.summary()) if sandbox != null else "", net.summary()])
		get_tree().quit()
		return
	step_frame(dt)


## One rendered frame: turn the cameras by their players' mouse / right stick, then pose every view.
func step_frame(dt: float) -> void:
	_update_mouse()
	if m == null:
		cam.drift(_t)
		return
	if replay.active():
		# The replay plays (held while paused); the live views stay exactly where they were.
		replay.advance(dt if mode == Mode.MATCH else 0.0)
		(controls["kb1"] as Controls).reset_look()
		hud.update_match(m)
		return
	var alpha := Engine.get_physics_interpolation_fraction() if fixed_alpha < 0.0 else fixed_alpha
	var live := mode == Mode.MATCH or (mode == Mode.PAUSE and net.is_client())   # a client's pause doesn't stop it
	if not live:
		alpha = 1.0
	for i in robot_views.size():
		robot_views[i].sync(m.athletes[i], alpha, dt if live else 0.0)
	ball_view.sync(m.ball, alpha, dt)
	cam.follow(m.ball.pos, dt)
	if mode == Mode.MATCH:
		_turn_cams(dt)
	else:
		(controls["kb1"] as Controls).reset_look()
	split.update(m, alpha, dt)
	hud.update_match(m)
	hud.avoid(split.single_marks())
	if sandbox != null:
		sandbox.frame(dt)


func _turn_cams(dt: float) -> void:
	for p in players:
		var pc: PlayerCam = split.cams.get(p.id)
		if pc == null:
			continue
		if fake.has(p.id):
			if pc.auto:
				pc.auto_look(m.athletes[p.id], dt)
		elif controls.has(p.device):
			pc.turn((controls[p.device] as Controls).look(dt))
