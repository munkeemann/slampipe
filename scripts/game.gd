extends Node3D
## Slampipe: the join screen, then a match. The keyboard + mouse, and each gamepad, that joins controls one robot in
## third person (its own camera; the screen splits for several people); bots play the rest. The simulation (Match)
## steps at 60 Hz in _physics_process; views follow it in _process.
##
## Command line (after --):  --bots      skip the join screen and watch six bots
##                           --quick     skip the join screen: keyboard + mouse plays orange's dasher
##                           --sandbox   skip the join screen into practice alone (scripts/sandbox.gd): keyboard +
##                                       mouse plays (a gamepad's A takes over); with --humans=1 a bot plays it
##                           --humans=N  N people's views without N devices: bots play those robots but each
##                                       gets a third-person camera (split-screen preview; with --quick, kb1 is one)
##                           --skill=0.6 bot skill 0..1
##                           --quit-after=SECONDS   (smoke tests)
##                           --log-dir=PATH  record every match to PATH/<start time>/log.jsonl (see play_log.gd)
## Tools can set fake_humans before adding the node, turn off its processing and call step_tick / step_frame.

enum Mode { LOBBY, MATCH, PAUSE, OVER }

const SKILLS := [["Easy", 0.3], ["Normal", 0.6], ["Hard", 0.85]]
const ROLES := ["crusher", "dasher", "hopper"]

var mode := Mode.LOBBY
var arena_view: ArenaView
var cam: CameraRig
var split: SplitScreen
var hud: Hud
var ball_view: BallView
var robot_views: Array[RobotView] = []
var m: Match
var bots: Array[Bot] = []
var controls := {}         # device name -> Controls
var joined: Array = []     # [{device, team, slot, tag}]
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
var sandbox: Sandbox = null     # practice alone (scripts/sandbox.gd), while one runs


func _ready() -> void:
	Steady.begin()
	arena_view = ArenaView.new()
	add_child(arena_view)
	cam = CameraRig.new()
	add_child(cam)
	ball_view = BallView.new()
	ball_view.visible = false
	add_child(ball_view)
	split = SplitScreen.new()
	add_child(split)
	hud = Hud.new()
	add_child(hud)
	controls["kb1"] = Controls.new("kb1")
	for p in Input.get_connected_joypads():
		controls["pad%d" % p] = Controls.new("pad%d" % p)
	Input.joy_connection_changed.connect(_on_joy)
	add_child(play_log)
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--skill="):
			var want := float(a.substr(8))
			skill_i = 0 if want < 0.45 else (2 if want > 0.75 else 1)
		elif a.begins_with("--quit-after="):
			_quit_after = float(a.substr(13))
		elif a.begins_with("--humans="):
			fake_humans = clampi(int(a.substr(9)), 0, 6)
	if "--sandbox" in args:
		_start_sandbox("fake0" if fake_humans > 0 else "kb1")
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
		_enter_lobby()


func _on_joy(device: int, connected: bool) -> void:
	var key := "pad%d" % device
	if connected:
		controls[key] = Controls.new(key)
		(controls[key] as Controls).sandbox = sandbox != null
	else:
		controls.erase(key)
		for j in joined.duplicate():
			if j.device == key:
				joined.erase(j)
		if mode == Mode.LOBBY:
			_refresh_lobby()


# --- join screen ---

func _enter_lobby() -> void:
	_end_sandbox()
	mode = Mode.LOBBY
	m = null
	for rv in robot_views:
		rv.queue_free()
	robot_views.clear()
	ball_view.visible = false
	split.clear()
	players.clear()
	humans.clear()
	fake.clear()
	hud.show_mode("lobby")
	_refresh_lobby()
	_update_mouse()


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


func _lobby_input(presses: Dictionary) -> void:
	for dev in presses:
		var p: Array = presses[dev]
		if "practice" in p and (dev == "kb1" or String(dev).begins_with("pad")):
			_start_sandbox(dev)
			return
		var me: Dictionary = {}
		for j in joined:
			if j.device == dev:
				me = j
		if me.is_empty():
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
		if "back" in p:
			joined.erase(me)
		if "start" in p:
			_start_match()
			return
	_refresh_lobby()


func _refresh_lobby() -> void:
	var rows := []
	for team in 2:
		for slot in 3:
			var r := {"role": ROLES[slot], "tag": "", "device": ""}
			for j in joined:
				if j.team == team and j.slot == slot:
					r.tag = j.tag
					r.device = Controls.label_for(j.device)
			rows.append(r)
	var pads := 0
	for k in controls:
		if k.begins_with("pad"):
			pads += 1
	var info := "Join: A on a gamepad, or Space for keyboard + mouse.   Left / Right: team.   Up / Down: robot.   Back / Esc: leave.\n"
	info += "Start / Enter: play (bots fill empty spots).   F2: watch six bots.   F3: bot skill: %s.   Gamepads connected: %d\n" % [SKILLS[skill_i][0], pads]
	info += "P / Y: SANDBOX - practise alone, no clock (that keyboard or gamepad plays)"
	hud.update_lobby(rows, info)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match (event as InputEventKey).physical_keycode:
		KEY_F1:
			hud.toggle_help()
		KEY_F2:
			if mode == Mode.LOBBY:
				joined.clear()
				_start_match()
		KEY_F3:
			if mode == Mode.LOBBY:
				skill_i = (skill_i + 1) % SKILLS.size()
				_refresh_lobby()
		KEY_BACKSPACE:
			if mode == Mode.PAUSE or mode == Mode.OVER:
				_enter_lobby()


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
	if event is InputEventMouseMotion:
		if mode == Mode.MATCH and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			(controls["kb1"] as Controls).add_mouse((event as InputEventMouseMotion).screen_relative)
	elif event is InputEventMouseButton and event.pressed:
		if mode == Mode.MATCH and _kb_playing() and _mouse_hold:
			_mouse_hold = false
			_update_mouse()
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_mouse_hold = true
		_update_mouse()


# --- match ---

## Practice alone (scripts/sandbox.gd): this device plays orange's dasher with no clock; the others stand aside.
func _start_sandbox(dev: String) -> void:
	joined = [{"device": dev, "team": 0, "slot": 1, "tag": "P1"}]
	_start_match(true)


func _end_sandbox() -> void:
	if sandbox != null:
		sandbox.queue_free()   # its trail goes with it
		sandbox = null
	for k in controls:
		(controls[k] as Controls).sandbox = false
	hud.show_sandbox(false)


func _start_match(practice: bool = false) -> void:
	_end_sandbox()
	m = Match.new(seed_n)
	seed_n += 1
	humans.clear()
	fake.clear()
	tags.clear()
	players.clear()
	for j in joined:
		var a := m.athletes[j.team * 3 + j.slot]
		tags[a.id] = j.tag
		players.append({"id": a.id, "tag": j.tag, "device": j.device})
		if String(j.device).begins_with("fake"):
			fake[a.id] = true
		else:
			a.human = true
			humans[a.id] = j.device
	players.sort_custom(func(x, y): return int(x.tag.substr(1)) < int(y.tag.substr(1)))
	bots.clear()
	for a in m.athletes:
		if not humans.has(a.id):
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
	hud.setup_cards(m, tags)
	hud.set_help(not humans.is_empty() or practice)
	if practice:
		sandbox = Sandbox.new()
		sandbox.name = "Sandbox"
		add_child(sandbox)
		hud.banner("SANDBOX  -  practise alone", Color(1.0, 0.85, 0.35), 1.6)
	else:
		hud.banner("3v3  -  GO!", Color(1.0, 0.85, 0.35), 1.4)
	_update_mouse()
	play_log.match_start(self)
	if sandbox != null:
		sandbox.begin(self, players[0].id, players[0].device)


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


## One simulation tick: devices, menus, intents, the match.
func step_tick(dt: float) -> void:
	var presses := {}
	for dev in controls:
		presses[dev] = (controls[dev] as Controls).presses()
	play_log.tick(self, presses)
	match mode:
		Mode.LOBBY:
			_lobby_input(presses)
		Mode.MATCH:
			for dev in presses:
				# In the sandbox a gamepad's Back hands the ball back instead (Start still pauses).
				if "start" in presses[dev] or ("back" in presses[dev] and (sandbox == null or dev == "kb1")):
					if dev == "kb1" or dev.begins_with("pad"):
						mode = Mode.PAUSE
						hud.show_mode("pause")
						_update_mouse()
						return
			_play_tick(dt, presses)
		Mode.PAUSE:
			for dev in presses:
				if "start" in presses[dev] or ("back" in presses[dev] and dev == "kb1"):
					mode = Mode.MATCH
					hud.show_mode("match")
					_mouse_hold = false
					_update_mouse()
				elif "back" in presses[dev]:
					_enter_lobby()
					return
		Mode.OVER:
			for dev in presses:
				if "start" in presses[dev] or "join" in presses[dev]:
					_start_match()
					return
				if "back" in presses[dev]:
					_enter_lobby()
					return


func _play_tick(dt: float, presses: Dictionary) -> void:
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
	for e in m.take_events():
		play_log.event(e)
		_on_event(e)
		if sandbox != null:
			sandbox.on_event(e)
	play_log.after_step(self)
	if sandbox != null:
		sandbox.after_step(dt)
	if m.phase == Match.Phase.OVER:
		mode = Mode.OVER
		hud.show_mode("over")
		_update_mouse()
		var w := -1
		if m.score[0] != m.score[1]:
			w = 0 if m.score[0] > m.score[1] else 1
		var text := "DRAW" if w < 0 else "%s WINS" % Match.team_name(w)
		hud.show_end("%s\n%d  -  %d\n\nStart / Enter: rematch      Back / Esc: join screen" % [text, m.score[0], m.score[1]],
				Color.WHITE if w < 0 else Hud.team_color(w))


func _who(id: int) -> String:
	if id < 0:
		return ""
	var a := m.athletes[id]
	return tags.get(id, a.role.to_upper())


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
		"block":
			hud.toast("BLOCKED!", Hud.team_color(m.athletes[e.who].team))
		"call":
			if tags.has(e.who) and m.ball.holder != null and m.ball.holder.team == m.athletes[e.who].team:
				hud.toast("OPEN!", Hud.team_color(m.athletes[e.who].team), 0.5)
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
			split.reset_behind(m)


func _process(dt: float) -> void:
	_t += dt
	if _quit_after > 0.0 and _t > _quit_after:
		print("smoke: ran %.1f s, mode %s, score %s, views %d%s" % [_t, Mode.keys()[mode], str(m.score) if m != null else "-",
				split.cams.size(), ("; " + sandbox.summary()) if sandbox != null else ""])
		get_tree().quit()
		return
	step_frame(dt)


## One rendered frame: turn the cameras by their players' mouse / right stick, then pose every view.
func step_frame(dt: float) -> void:
	_update_mouse()
	if m == null:
		cam.drift(_t)
		return
	var alpha := Engine.get_physics_interpolation_fraction()
	if mode == Mode.PAUSE:
		alpha = 1.0
	for i in robot_views.size():
		robot_views[i].sync(m.athletes[i], alpha, dt if mode == Mode.MATCH else 0.0)
	ball_view.sync(m.ball, alpha, dt)
	cam.follow(m.ball.pos, dt)
	if mode == Mode.MATCH:
		_turn_cams(dt)
	else:
		(controls["kb1"] as Controls).reset_look()
	split.update(m, alpha, dt)
	hud.update_match(m)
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
