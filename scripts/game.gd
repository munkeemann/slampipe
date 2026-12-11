extends Node3D
## Slampipe: the join screen, then a match. Each keyboard layout or gamepad that joins controls one robot; bots
## play the rest. The simulation (Match) steps at 60 Hz in _physics_process; views follow it in _process.
##
## Command line (after --):  --bots      skip the join screen and watch six bots
##                           --quick     skip the join screen: WASD keyboard plays orange's dasher
##                           --skill=0.6 bot skill 0..1
##                           --quit-after=SECONDS   (smoke tests)

enum Mode { LOBBY, MATCH, PAUSE, OVER }

const SKILLS := [["Easy", 0.3], ["Normal", 0.6], ["Hard", 0.85]]
const ROLES := ["crusher", "dasher", "hopper"]

var mode := Mode.LOBBY
var arena_view: ArenaView
var cam: CameraRig
var hud: Hud
var ball_view: BallView
var robot_views: Array[RobotView] = []
var m: Match
var bots: Array[Bot] = []
var controls := {}         # device name -> Controls
var joined: Array = []     # [{device, team, slot, tag}]
var humans := {}           # athlete id -> device
var tags := {}             # athlete id -> "P1".. for people
var skill_i := 1
var seed_n := 1
var _t := 0.0
var _quit_after := -1.0


func _ready() -> void:
	Steady.begin()
	arena_view = ArenaView.new()
	add_child(arena_view)
	cam = CameraRig.new()
	add_child(cam)
	ball_view = BallView.new()
	ball_view.visible = false
	add_child(ball_view)
	hud = Hud.new()
	add_child(hud)
	controls["kb1"] = Controls.new("kb1")
	controls["kb2"] = Controls.new("kb2")
	for p in Input.get_connected_joypads():
		controls["pad%d" % p] = Controls.new("pad%d" % p)
	Input.joy_connection_changed.connect(_on_joy)
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--skill="):
			var want := float(a.substr(8))
			skill_i = 0 if want < 0.45 else (2 if want > 0.75 else 1)
		elif a.begins_with("--quit-after="):
			_quit_after = float(a.substr(13))
	if "--bots" in args:
		_start_match()
	elif "--quick" in args:
		_join("kb1")
		_start_match()
	else:
		_enter_lobby()


func _on_joy(device: int, connected: bool) -> void:
	var key := "pad%d" % device
	if connected:
		controls[key] = Controls.new(key)
	else:
		controls.erase(key)
		for j in joined.duplicate():
			if j.device == key:
				joined.erase(j)
		if mode == Mode.LOBBY:
			_refresh_lobby()


# --- join screen ---

func _enter_lobby() -> void:
	mode = Mode.LOBBY
	m = null
	for rv in robot_views:
		rv.queue_free()
	robot_views.clear()
	ball_view.visible = false
	hud.show_mode("lobby")
	_refresh_lobby()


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
	var info := "Join: A on a gamepad, Space (WASD keyboard) or Numpad 0 (arrow keys).   Left / Right: team.   Up / Down: robot.\n"
	info += "Start / Enter: play (bots fill empty spots).   F2: watch six bots.   F3: bot skill: %s.   Gamepads connected: %d" % [SKILLS[skill_i][0], pads]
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


# --- match ---

func _start_match() -> void:
	m = Match.new(seed_n)
	seed_n += 1
	humans.clear()
	tags.clear()
	for j in joined:
		var a := m.athletes[j.team * 3 + j.slot]
		a.human = true
		humans[a.id] = j.device
		tags[a.id] = j.tag
	bots.clear()
	for a in m.athletes:
		if not a.human:
			bots.append(Bot.new(a, m, SKILLS[skill_i][1], seed_n))
	for rv in robot_views:
		rv.queue_free()
	robot_views.clear()
	for a in m.athletes:
		var rv := RobotView.new()
		add_child(rv)
		rv.setup(a.role, a.team, tags.get(a.id, ""))
		robot_views.append(rv)
	ball_view.visible = true
	mode = Mode.MATCH
	hud.show_mode("match")
	hud.setup_cards(m, tags)
	hud.set_help(not humans.is_empty())
	hud.banner("3v3  -  GO!", Color(1.0, 0.85, 0.35), 1.4)


func _physics_process(dt: float) -> void:
	var presses := {}
	for dev in controls:
		presses[dev] = (controls[dev] as Controls).presses()
	match mode:
		Mode.LOBBY:
			_lobby_input(presses)
		Mode.MATCH:
			for dev in presses:
				if "start" in presses[dev] or "back" in presses[dev]:
					if dev == "kb1" or dev.begins_with("pad"):
						mode = Mode.PAUSE
						hud.show_mode("pause")
						return
			_play_tick(dt, presses)
		Mode.PAUSE:
			for dev in presses:
				if "start" in presses[dev] or ("back" in presses[dev] and dev == "kb1"):
					mode = Mode.MATCH
					hud.show_mode("match")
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
	var axes := cam.ground_axes()
	for id in humans:
		var c: Controls = controls.get(humans[id])
		var a := m.athletes[id]
		if c == null:
			a.intent.clear()
			continue
		var pr: Array[String] = []
		if presses.has(humans[id]):
			pr = presses[humans[id]]
		c.fill(a.intent, pr, axes[0], axes[1])
	for b in bots:
		b.update(dt)
	m.step(dt)
	for e in m.take_events():
		_on_event(e)
	if m.phase == Match.Phase.OVER:
		mode = Mode.OVER
		hud.show_mode("over")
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
		"hit":
			if e.hard:
				cam.kick(0.35 if not e.get("slam", false) else 0.8)
				if e.get("stuffed", false):
					hud.toast("STUFFED!", Hud.team_color(m.athletes[e.by].team))
				elif e.get("slam", false):
					hud.toast("SLAM!", Hud.team_color(m.athletes[e.by].team))
				elif e.fumble:
					hud.toast("FUMBLE!", Hud.team_color(m.athletes[e.by].team))
		"intercept":
			hud.toast("PICKED OFF!", Hud.team_color(m.athletes[e.who].team))
		"block":
			hud.toast("BLOCKED!", Hud.team_color(m.athletes[e.who].team))
		"juked":
			if tags.has(e.who) or tags.has(e.by):
				hud.toast("JUKED!", Hud.team_color(m.athletes[e.who].team), 0.6)
		"overtime":
			hud.banner("OVERTIME  -  next score wins", Color(1.0, 0.85, 0.35), 2.5)
		"kickoff":
			pass


func _process(dt: float) -> void:
	_t += dt
	if _quit_after > 0.0 and _t > _quit_after:
		print("smoke: ran %.1f s, mode %s, score %s" % [_t, Mode.keys()[mode], str(m.score) if m != null else "-"])
		get_tree().quit()
		return
	if m == null:
		cam.drift(_t)
		return
	var alpha := Engine.get_physics_interpolation_fraction()
	if mode == Mode.PAUSE:
		alpha = 1.0
	for i in robot_views.size():
		robot_views[i].sync(m.athletes[i], alpha, dt if mode == Mode.MATCH else 0.0)
	ball_view.sync(m.ball, alpha, dt)
	var focus := m.ball.pos
	cam.follow(focus, dt)
	hud.update_match(m)
