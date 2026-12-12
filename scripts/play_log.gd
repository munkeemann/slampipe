class_name PlayLog
extends Node
## Records play sessions, so what happened in a match can be read afterwards (tools/session_report.py sums one up).
## One JSON object per line in user://sessions/<YYYY-MM-DD_HH-MM-SS>/log.jsonl, one folder per launch of the game
## (%APPDATA%/Godot/app_userdata/Slampipe/sessions on Windows). Nothing leaves the PC.
##
## When: a match is recorded in a real window with at least one person playing it (keyboard + mouse or a gamepad).
## Headless runs never write to the sessions folder. --log-dir=PATH records every match (bots only and headless too)
## to PATH/<start time>/log.jsonl instead: that's for tests and tools.
##
## Every line has "log" (what kind of line) and "t" (match time in seconds: Match.time, which stops while paused).
## Positions are [x, y, z] in metres (x across, z along the length, y up; orange attacks +z), rounded to 1 cm.
##   session  once, when the first match is recorded: date, git {commit, branch}, Godot version, window, args,
##            snap_every, and every constant of Arena, Match and Athlete (arena, match, athlete; Athlete.ROLES too)
##   match    a match starts: n, wall, date, mode ("match", or "sandbox": practice alone, scripts/sandbox.gd), seed,
##            bot_skill, skill_i, length, shot_power / pass_speed (the match's: Match.shot_power, 1 = the robots' own),
##            speed_scale / accel_ramp / accel_curve / mound_fix (the match's pace: Match.speed_scale),
##            restart (the match's restart after a score, Match.restart_rules(): restart inbound / kickoff / classic,
##            inv_time, inv_pass_ends, chute_wait, chute_rise, chute_out, kick_time, kick_onside),
##            rules (the contact rules, Match.rules(): sacks, sack_stagger, lead_blocks, block_lock, pancake_ratio,
##            pick_burst, burst_time, burst_speed; and the jump-ball rule: jump_balls, jb_margin, jb_window),
##            def_calls (this PC's Defensive calls setting: Controls.def_calls),
##            music_vol / sfx_vol (the volume settings, 0..1), pads [{dev, name}], robots [{id, team,
##            role (the robot it plays: the team's line-up from the join screen, people's picks and the bots' fill),
##            ability, tag (P1..), ctrl (keyboard / pad / bot), dev (kb1, pad0, fake0..), cam (has a third-person
##            camera), person (a real person plays it; cam without person = a --humans bot), picked (a person picked
##            this robot on the join screen; false: their card's own, or a bot's)}]
##   ev       one sim event (Match.take_events): every field as the sim wrote it ("type", ids, Vector3s as arrays,
##            athletes as their id), plus "@p": every robot's feet by id and "@b": the ball, right after that tick.
##            Throws ("shot", "pass") carry inherit: the velocity the ball took from the thrower's own motion (run-up,
##            jump; Match.INHERIT of it), v being the whole launch; people's also falling (let go on the way down) and
##            short (the aimed point was out of the arm's reach). "fake": a person held a throw to the bottom of the
##            meter and it was called off (who, air).
##            The melee button (each class its own move; Athlete.defence without the ball, Athlete.offence with it):
##              tackle {who, move (tackle: the heavy's / shoulder: the medium's / swipe: the light's), dir}: a press
##              without the ball. Its outcomes: "hit" (the heavy's tackle, as before; hits by a trucking heavy carry
##              truck: true), "strip" (a shoulder on the ball's side, aimed at it: the ball knocked loose) or "bump"
##              (any other shoulder: shoved and staggered, the ball kept), both {by, on, impact, move, ball (on had
##              it), dir (the lunge), at (the ball), stuffed (a dunk stopped), charge_lost, speed, by_role, on_role};
##              "steal" {who, on, stuffed, air, by_role, on_role}: a swipe took the ball; "whiff" {who, on (the
##              carrier whose body it hit; -1: it ran out at nothing)}.
##              spin {who, dir (where the run swings to), side (the hand the ball went to)}, dash {who, dir}, truck
##              {who, dir}: a press with the ball.
##            A directional pass (Match.dir_pass_of) is a "pass" with dir: true, stick_hd (the stick's way), aim_hd
##            (the crosshair's), hd (the ball's as it left; degrees like cam yaw) and late (s since the stick was
##            pushed that way: let go a moment before the throw; 0: still pushed).
##            The contact rules (Match.sacks, lead_blocks, pick_burst; each on to start, on the Developer page):
##              "sack" {by, on, move (tackle / shoulder / swipe / slam), hard, by_role, on_role, at}: a hit on a
##              carrier winding up a throw knocked the ball loose (after its own "hit" / "strip", which carry sack:
##              true; a swipe's is a "strip" with move swipe). tackle with move block: the melee pressed off the ball
##              while a teammate carries it, a lead block; "lead_block" {by, on, lock (s), speed, by_role, on_role,
##              at}: it tied a defender up; "lead_block_end" {by, on, why (time / down / ball / turnover / apart /
##              play / lost)}: they let go; "pancake" {by, on, impact, speed, by_role, on_role}: a much bigger blocker
##              flattened him instead (after a hard "hit" with pancake: true). "pick_burst" {who, secs, x}: an
##              interception's burst of speed.
##              hand {who, side (left / right), why (run: the court side it was running toward, for a second;
##              spin)}: the ball changed hands
##            Set plays a person called (1-4 / the d-pad; scripts/sim/bot.gd "people's calls"): "play_call" {who, call
##            (lob / screen / spread / long), ball (who had it)}: it counted (their team had the ball); "call_start"
##            {who, team, call, play (the book's play: oop / pnr / kick / spread / bomb), handler, partner (the cutter,
##            screener or runner; -1 none), bots (ids of the bots in it)}: the bot teammates took it up; "call_end"
##            {who, team, call, play, done (it did its job: the lob caught in the air, the screen hit, the kick or
##            spread pass caught, the long pass caught), why ("" done, time, moved_on, loose_<kind>, called (another
##            call replaced it), nobody (no bot teammates to run it), landed, cutter_down, short, pressed, no_help,
##            stopped), secs}; "call_scored" {who, team, call, points}: a goal within Bot.SCORE_WINDOW of it doing
##            its job. A pass that was a called play's carries play: true.
##            Defences a person called (the same keys without the ball; Match.DEF_CALLS, bot.gd "defensive calls"):
##            "def_call" {who, team, call (blitz / man / zone / spy), key (lob / screen / spread / long: the key's
##            play), ball (who had it, -1 loose)}; "def_end" {who, team, call, why (ball: the team got it / restart: a
##            score or a restart / called: another call), secs}.
##            Jump balls (Match.jump_balls): "jump_ball" {who (the winner, -1 tipped), team, tipped, by (the passer),
##            to (who it was meant for, -1 none), won (att: the passer's side / def / "" tipped), pos, scores [{who,
##            team, score, air, timing (0..1), size}], best first}, right after the winner's catch / intercept.
##            The kickoff after a score (scripts/sim/match.gd "the kickoff"; the Developer page's kickoff rows):
##              "kickoff" {team (kicking), kick: true, kicker} and "kick_lineup" {team (kicking), receivers, kicker,
##              scorer (-1: an own goal), forms [orange's, teal's formation], time (the kicker's), onside (m)}: both
##              teams lined up; "kick_call" {who, team, call, form (wedge / left / right / deep receiving, onside /
##              cover kicking), kicking}: a call while lined up picked a formation; "kick" {who, team, from, v, speed,
##              power (0..1 of the arm), aim (where it was aimed to come down), past (m past the line), auto (the game
##              kicked it: the kicker's time ran out), short}; "kick_touch" {who, team, how (catch: in the air,
##              pickup: off the floor, onside: the kicking team's, touchback: dead at a hole, handed to who at the
##              top of that paint), onside, air, pos, secs (since the kick), past}: the first hand on the kick;
##              "return_end" {who, team, why (tackled, with how: hit / strip / steal; passed; shot; scored), gain (m
##              up the floor from the catch: the yards gained), secs, from, to (z)}: the receivers' return is over.
##            The inbound chute after a score (scripts/sim/match.gd "the inbound chute"; restart inbound, the default):
##              "kickoff" {team (inbounding), inbound: true, at} and "chute_open" {team, at (the hatch), rise, wait,
##              inv (the invincible time), near (flat m from the hatch to each inbounding robot, by id)} as the hatch
##              opens (nobody moved); "chute_up" {team, secs}: the ball is up and live; "inbound" {who, team, secs
##              (since the hatch opened), pos, inv}: picked up (after its "pickup"), the picker invincible for inv s;
##              "chute_loose" {team, pos, secs}: nobody took it in time, a loose ball; "inv_end" {who, why (time /
##              pass), held (s it lasted)}; "shielded" {by, on, move (tackle / shoulder / swipe / slam), ring (in the
##              hatch's ring, not a pick-up's)}: a hit that came off an invincible robot.
##   snap     every SNAP_EVERY s of match time: ph (phase: kickoff / play / goal / over), clk (clock left), sc (score),
##            r: per robot {i (id), p, v (flat speed), s (state: run / tackle / spin / down / getup / dunk / swipe
##            / dash / truck / block: a lead block's lunge), b (has the ball), bh (the ball's hand: left / right, carriers only), e (stamina 0..1), c (charge in s, -1 when not winding up), g (on the ground), spr (sprinting:
##            the button, moving, not winded), w (winded)}, ball {p, v (speed), h (holder id, -1 loose), k (kind)}
##   in       an input edge of a robot with a camera, stamped with the tick it acts in (that tick's events have the
##            same t): k = throw (down: true on the press, false on the release), tackle, ability, jump, sprint (on;
##            real people only: bots flick it), call (call: lob / screen / spread / long: a set play pressed). All
##            carry ball / air (carrying / off the ground then). Throws and tackles carry aim (Match.aim_info: hole,
##            on_target, mate, who, point, surface, miss) and cam {yaw, pitch} in degrees (yaw 0 looks down +z, pitch
##            up positive); a release carries power (0..1, -1: no wind-up running: after a fake, say), falling (the
##            power was on its way back down) and held (seconds since the press). Throws also carry stick ([x, z]: the
##            stick as a way on the floor, world space, the camera's turn in it; [0, 0] centred) and modes (the
##            person's try-outs: dir_pass, dir_tackle, wedge, cone, arc); with dir_pass on, a press in_wedge (a
##            shot) and a release dir_hd (the directional pass's heading, null: none, the crosshair's throw).
##   menu     start / back pressed in a match, the pause menu or the end screen: dev, press, mode, wall
##   mode     the game's screen changed: from, to (menu / lobby / match / pause / over), wall
##   ui       a menu pick (do "menu": screen, pick, dev) or a settings change (do "setting": key, value); "early":
##            it happened before this log was opened (wall 0)
##   focus    the window lost or got back focus: in, wall
##   pad      a gamepad was connected or disconnected: dev, on, name, wall
##   end      a match ended: n, how (over / left: back to the join screen / rematch / quit), score, winner (-1 draw),
##            dur (match time), clock, overtime, real (real seconds the match took, pauses included), wall,
##            possession (s per team), stats (Match.stats); a sandbox's also sandbox (its tally, Sandbox.tally)
##   sandbox  practice mode (scripts/sandbox.gd), what the person set up and how each throw went: "do" says which:
##              start {role, foes, spot, dev}, ball {why: key / goal / dead / held / spot / class / foes, at, spot},
##              class {role}, foes {foes: none / dummies / bots}, spot {spot: its name or "free", at}, trail {on},
##              device {dev: a gamepad or the keyboard took the robot over},
##              result {what: throw / dunk, word: IN / SHORT / LONG / WIDE / RIM / BLOCKED, role, spot, foes,
##                dist (m from the hole at the release), from, down (where it came down), along / side (m long + /
##                short -, right + / left - of the hole as seen from the throw), power, real, rim, reach (an aimed
##                throw past the arm's reach), by (who took it, BLOCKED), dir (a directional pass)}
##              The drills (scripts/drill.gd): drill {drill: free / oop / block, side: throw / finish, rim}, rep {why:
##                start / key / ..., side, rim, partner}, call {auto (the cutter went by himself), play, partner,
##                bots}, throw {lob, play, up, to, ...}, attempt {n, wave: drive / shot / dunk / oop, level,
##                attackers}, level {level}, round {round}, round_end {round, stops, tries}, and result {what: oop /
##                block, word (OOP! / TOO EARLY / ... ; SWAT! / HIT! / ... / SCORED), detail, made, role, secs; an
##                oop's side, rim, partner; a block's wave, level, how}
##            Ball hand-backs show as "give" events too.
##   quit     the game closed: how (window closed / exit), wall, date
## "wall" is real seconds since the log began.
## Lines are flushed at least every second, and the file is closed when the game quits or its window is closed.

const SNAP_EVERY := 0.25
const FLUSH_MS := 1000
const MODES := ["lobby", "match", "pause", "over", "menu"]   # game.gd's Mode, in order
const UI_KEEP := 40      # menu lines kept from before the log opens

var log_dir := ""        # --log-dir=PATH
var dir := ""            # this session's folder, once a match was recorded
var recording := false   # the current match is being recorded
var _f: FileAccess
var _last_flush := 0
var _m: Match
var _n := 0
var _ended := true
var _next_snap := 0.0
var _wall0 := 0         # msec the current match started
var _session_ms := 0     # msec the session (this log) started
var _mode := -1
var _cams := {}          # athlete id -> PlayerCam, for people's yaw / pitch
var _person := {}        # athlete id -> true: a real person plays it (not a --humans bot with a camera)
var _held := {}          # athlete id -> {shoot, sprint, shoot_t}: last tick's held buttons
var _ui_early := []      # menu picks and settings changes from before the log was opened
var _pending := []       # this tick's input lines, written once the tick's time is known
var _sandbox_tally := {} # the sandbox's tally, for its end line (empty for a normal match)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--log-dir="):
			log_dir = a.substr(10).strip_edges().replace("\\", "/")
	Input.joy_connection_changed.connect(_on_joy)


# --- hooks (scripts/game.gd) ---

## The game started a match (end of Game._start_match). Records it when a person plays it in a window, or always
## with --log-dir.
func match_start(g: Node) -> void:
	_close_match("rematch")
	_m = null
	recording = false
	var m: Match = g.m
	var person := not (g.humans as Dictionary).is_empty()
	if log_dir == "" and (DisplayServer.get_name() == "headless" or not person):
		return
	if not _open():
		return
	recording = true
	_m = m
	_n += 1
	_ended = false
	_next_snap = 0.0
	_wall0 = Time.get_ticks_msec()
	_held.clear()
	_cams.clear()
	_person.clear()
	_pending.clear()
	_sandbox_tally = {}
	var robots := []
	var picked := {}   # athlete id -> true: a person picked its robot on the join screen (Game.joined's role)
	for j in g.joined:
		if String(j.get("role", "")) != "":
			picked[int(j.team) * 3 + int(j.slot)] = true
	for a in m.athletes:
		var dev: String = g.humans.get(a.id, "")
		var cam = g.split.cams.get(a.id) if g.split != null else null
		if cam != null:
			_cams[a.id] = cam
		var ctrl := "bot"
		if dev == "kb1":
			ctrl = "keyboard"
		elif dev.begins_with("pad"):
			ctrl = "pad"
		if dev == "":
			for p in g.players:
				if p.id == a.id:
					dev = p.device
		if g.humans.has(a.id):
			_person[a.id] = true
		robots.append({"id": a.id, "team": a.team, "role": a.role, "ability": a.ability, "tag": g.tags.get(a.id, ""),
				"ctrl": ctrl, "dev": dev, "cam": cam != null, "person": g.humans.has(a.id), "picked": picked.has(a.id)})
	var skill := -1.0
	for b in g.bots:
		skill = (b as Bot).skill
		break
	var pads := []
	for p in Input.get_connected_joypads():
		pads.append({"dev": "pad%d" % p, "name": Input.get_joy_name(p)})
	var mode := "sandbox" if g.get("sandbox") != null else "match"
	write({"log": "match", "t": m.time, "wall": _wall(), "n": _n, "date": _date(), "mode": mode, "seed": m.rng.seed, "bot_skill": skill,
			"skill_i": g.skill_i, "length": Match.LENGTH, "shot_power": m.shot_power, "pass_speed": m.pass_speed,
			"speed_scale": m.speed_scale, "accel_ramp": m.accel_ramp, "accel_curve": m.accel_curve, "mound_fix": m.mound_fix,
			"restart": m.restart_rules(), "rules": m.rules(),
			"def_calls": bool(Settings.val("def_calls")),
			"music_vol": Settings.val("music_vol"), "sfx_vol": Settings.val("sfx_vol"),
			"pads": pads, "robots": robots})
	flush()


## Every physics tick, right after the devices were read (Game.step_tick): screen changes and menu presses.
func tick(g: Node, presses: Dictionary) -> void:
	var mode: int = g.mode
	if mode != _mode:
		if _mode >= 0 and _f != null:
			write({"log": "mode", "t": _time(), "wall": _wall(), "from": _mode_name(_mode), "to": _mode_name(mode)})
			flush()
		if mode == 0 or mode == 4:
			_close_match("left")
		_mode = mode
	if _f != null and Time.get_ticks_msec() - _last_flush >= FLUSH_MS:
		flush()
	if not recording or mode == 0 or mode == 4:
		return
	for dev in presses:
		for p in presses[dev]:
			if p == "start" or p == "back":
				write({"log": "menu", "t": _time(), "wall": _wall(), "dev": dev, "press": p, "mode": _mode_name(mode)})


## Before Match.step, once everyone's intent (aim included) is in: the input edges of everyone with a camera (sprint
## only for real people: a bot flicks it on and off). Stamped with the time of the tick they act in, like its events.
func before_step(g: Node) -> void:
	if not recording or g.m != _m:
		return
	var t := _m.time
	for id in _cams:
		var a: Athlete = _m.athletes[id]
		var it := a.intent
		var was: Dictionary = _held.get(id, {"shoot": false, "sprint": false, "shoot_t": t})
		if it.shoot != was.shoot:
			var d := {"log": "in", "t": 0.0, "who": id, "k": "throw", "down": it.shoot, "ball": a.has_ball,
					"air": not a.grounded}
			if not it.shoot:
				d["power"] = Match.throw_power(a) if a.charge >= 0.0 else -1.0
				d["falling"] = a.charge >= 0.0 and Match.power_falling(a)
				d["held"] = t - float(was.shoot_t)
			else:
				was.shoot_t = t
			_add_aim(d, a)
			_add_stick(d, a, it.shoot)
			_pending.append(d)
		if it.sprint != was.sprint and _person.has(id):
			_pending.append({"log": "in", "t": 0.0, "who": id, "k": "sprint", "on": it.sprint, "ball": a.has_ball})
		if it.tackle:
			var d := {"log": "in", "t": 0.0, "who": id, "k": "tackle", "ball": a.has_ball, "air": not a.grounded}
			_add_aim(d, a)
			_pending.append(d)
		if it.ability:
			_pending.append({"log": "in", "t": 0.0, "who": id, "k": "ability", "ball": a.has_ball, "air": not a.grounded})
		if it.jump:
			_pending.append({"log": "in", "t": 0.0, "who": id, "k": "jump", "ball": a.has_ball, "air": not a.grounded})
		if it.call != "":
			_pending.append({"log": "in", "t": 0.0, "who": id, "k": "call", "call": it.call, "ball": a.has_ball})
		was.shoot = it.shoot
		was.sprint = it.sprint
		_held[id] = was


func _write_pending() -> void:
	for d in _pending:
		d.t = _m.time
		write(d)
	_pending.clear()


## One sim event, as the sim wrote it.
func event(e: Dictionary) -> void:
	if not recording or _m == null:
		return
	_write_pending()
	var d := {"log": "ev", "t": e.get("t", _m.time)}
	for k in e:
		if k != "t":
			d[k] = e[k]
	var at := []
	for a in _m.athletes:
		at.append(a.pos)
	d["@p"] = at
	d["@b"] = _m.ball.pos
	write(d)


## After Match.step and its events: snapshots, the end of the match, flushing.
func after_step(g: Node) -> void:
	if not recording or g.m != _m:
		return
	_write_pending()
	var m := _m
	if m.time >= _next_snap:
		_snap(m)
		while _next_snap <= m.time:
			_next_snap += SNAP_EVERY
	if m.phase == Match.Phase.OVER:
		_close_match("over")
	if Time.get_ticks_msec() - _last_flush >= FLUSH_MS:
		flush()


## A sandbox line (scripts/sandbox.gd): d has "do" and its fields; tally is the sandbox's tally so far (for the end
## line).
func sandbox(d: Dictionary, tally: Dictionary) -> void:
	_sandbox_tally = tally
	if not recording or _m == null:
		return
	_write_pending()
	var line := {"log": "sandbox", "t": _m.time}
	line.merge(d)
	write(line)


## A menu pick or a settings change (Menus, Game): {do: "menu", screen, pick, dev} / {do: "setting", key, value}.
## Lines from before the first recorded match are kept and written when the log opens.
func ui(d: Dictionary) -> void:
	var line := {"log": "ui", "t": _time(), "wall": _wall() if _f != null else 0.0}
	line.merge(d)
	if _f != null:
		write(line)
	elif dir == "" and _ui_early.size() < UI_KEEP:
		_ui_early.append(line)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			_finish("window closed")
		NOTIFICATION_EXIT_TREE, NOTIFICATION_PREDELETE:
			_finish("exit")
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN:
			if _f != null:
				write({"log": "focus", "t": _time(), "wall": _wall(), "in": what == NOTIFICATION_APPLICATION_FOCUS_IN})
				flush()


func _on_joy(device: int, connected: bool) -> void:
	if _f != null:
		write({"log": "pad", "t": _time(), "wall": _wall(), "dev": "pad%d" % device, "on": connected,
				"name": Input.get_joy_name(device) if connected else ""})


# --- lines ---

func _snap(m: Match) -> void:
	var r := []
	for a in m.athletes:
		var it := a.intent
		var sprinting := it.sprint and a.state == Athlete.State.RUN and it.move.length() > 0.2 and not a.winded \
				and not a.boosting()
		var row := {"i": a.id, "p": a.pos, "v": _num(Vector2(a.vel.x, a.vel.z).length()), "s": _state_name(a.state),
				"b": int(a.has_ball), "e": _num(a.stamina), "c": _num(a.charge), "g": int(a.grounded),
				"spr": int(sprinting), "w": int(a.winded)}
		if a.has_ball:
			row["bh"] = "right" if a.ball_side > 0.0 else "left"
		r.append(row)
	var b := m.ball
	write({"log": "snap", "t": m.time, "ph": _phase_name(m.phase), "clk": _num(m.clock), "sc": m.score, "r": r,
			"ball": {"p": b.pos, "v": _num(b.vel.length()), "h": b.holder.id if b.holder != null else -1, "k": b.kind}})


## A throw's input line: the stick (Intent.move: flat, world, the camera's turn in it) and the person's try-out modes;
## with directional passing on, a press says whether it was in the hoop wedge (in_wedge: a shot), a release which way
## the directional pass goes (dir_hd: Match.dir_pass_of's way, the stick let go a moment before included; null: it's
## no directional pass, the crosshair decides).
func _add_stick(d: Dictionary, a: Athlete, press: bool) -> void:
	var it := a.intent
	d["stick"] = [_num(it.move.x), _num(it.move.z)]
	d["modes"] = {"dir_pass": it.dir_pass, "dir_tackle": it.dir_tackle, "wedge": it.wedge, "cone": it.pass_cone,
			"arc": it.contact_arc}
	if not it.dir_pass or not a.has_ball:
		return
	if press:
		d["in_wedge"] = Match.in_hoop_wedge(a.pos, it.aim, Arena.hole_center(Match.attack_side(a.team)), it.wedge)
	else:
		var dp := _m.dir_pass_of(a)
		d["dir_hd"] = _num(Match.heading(dp.way)) if not dp.is_empty() else null


func _add_aim(d: Dictionary, a: Athlete) -> void:
	d["aim"] = _m.aim_info(a)
	var pc = _cams.get(a.id)
	if pc != null and is_instance_valid(pc):
		d["cam"] = {"yaw": rad_to_deg(pc.yaw), "pitch": rad_to_deg(pc.pitch)}


func _close_match(how: String) -> void:
	if not recording or _ended or _m == null:
		return
	_ended = true
	var m := _m
	var w := -1
	if m.score[0] != m.score[1]:
		w = 0 if m.score[0] > m.score[1] else 1
	var end := {"log": "end", "t": m.time, "n": _n, "how": how, "score": m.score, "winner": w, "dur": m.time,
			"clock": m.clock, "overtime": m.overtime, "real": (Time.get_ticks_msec() - _wall0) / 1000.0, "wall": _wall(),
			"possession": m.possession, "stats": m.stats}
	if not _sandbox_tally.is_empty():
		end["sandbox"] = _sandbox_tally
	write(end)
	flush()


func _finish(how: String) -> void:
	if _f == null:
		return
	_close_match("quit")
	write({"log": "quit", "t": _time(), "wall": _wall(), "how": how, "date": _date()})
	_f.close()
	_f = null
	recording = false


func _time() -> float:
	return _m.time if _m != null else 0.0


## Real seconds since this log was started (pauses and menus included).
func _wall() -> float:
	return (Time.get_ticks_msec() - _session_ms) / 1000.0


static func _mode_name(mode: int) -> String:
	return MODES[mode] if mode >= 0 and mode < MODES.size() else str(mode)


static func _state_name(s: int) -> String:
	var k := Athlete.State.keys()
	return String(k[s]).to_lower() if s >= 0 and s < k.size() else str(s)


static func _phase_name(p: int) -> String:
	var k := Match.Phase.keys()
	return String(k[p]).to_lower() if p >= 0 and p < k.size() else str(p)


static func _date() -> String:
	return Time.get_datetime_string_from_system().replace("T", " ")


# --- the file ---

## Opens this session's log (once): the folder named by the start time, and the session line.
func _open() -> bool:
	if _f != null:
		return true
	if dir != "":
		return false   # it was closed (the game is quitting)
	var base := log_dir if log_dir != "" else "user://sessions"
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var path := base.path_join(stamp)
	var k := 2
	while DirAccess.dir_exists_absolute(path):
		path = base.path_join("%s_%d" % [stamp, k])
		k += 1
	if DirAccess.make_dir_recursive_absolute(path) != OK:
		push_warning("play log: can't make %s" % path)
		return false
	_f = FileAccess.open(path.path_join("log.jsonl"), FileAccess.WRITE)
	if _f == null:
		push_warning("play log: can't write in %s" % path)
		return false
	dir = path
	_session_ms = Time.get_ticks_msec()
	print("play log: ", ProjectSettings.globalize_path(path.path_join("log.jsonl")))
	var win := Vector2i.ZERO
	if is_inside_tree():
		win = get_window().size
	write({"log": "session", "t": 0.0, "date": _date(), "git": git_head(), "godot": Engine.get_version_info().string,
			"os": OS.get_name(), "display": DisplayServer.get_name(), "window": win, "args": OS.get_cmdline_user_args(),
			"snap_every": SNAP_EVERY, "arena": _constants("res://scripts/sim/arena.gd"),
			"match": _constants("res://scripts/sim/match.gd"), "athlete": _constants("res://scripts/sim/athlete.gd")})
	for line in _ui_early:
		line["early"] = true
		write(line)
	_ui_early.clear()
	flush()
	return true


func write(d: Dictionary) -> void:
	if _f != null:
		_f.store_line(JSON.stringify(clean(d), "", false))


func flush() -> void:
	if _f != null:
		_f.flush()
		_last_flush = Time.get_ticks_msec()


## Every constant a sim script declares (numbers, tables), so the log says what the rules were.
static func _constants(path: String) -> Dictionary:
	var s := load(path) as Script
	if s == null:
		return {}
	var out := {}
	var map := s.get_script_constant_map()
	for k in map:
		var v = map[k]
		if v is Script or v is Resource:
			continue   # enums come through as dictionaries; skip inner classes
		out[k] = v
	return out


## Anything the sim puts in an event, as JSON: vectors as rounded [x, y, z], floats rounded, athletes as their id,
## non-finite numbers as null.
static func clean(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			return _num(v, 0.001)
		TYPE_VECTOR3:
			return [_num(v.x), _num(v.y), _num(v.z)]
		TYPE_VECTOR2:
			return [_num(v.x), _num(v.y)]
		TYPE_VECTOR3I:
			return [v.x, v.y, v.z]
		TYPE_VECTOR2I:
			return [v.x, v.y]
		TYPE_DICTIONARY:
			var o := {}
			for k in v:
				o[str(k)] = clean(v[k])
			return o
		TYPE_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_INT32_ARRAY, \
				TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_VECTOR2_ARRAY:
			var o := []
			for x in v:
				o.append(clean(x))
			return o
		TYPE_STRING_NAME, TYPE_NODE_PATH, TYPE_COLOR:
			return str(v)
		TYPE_OBJECT:
			if v == null:
				return null
			if "id" in v:
				return v.id
			return str(v)
	return v


static func _num(x: float, step: float = 0.01) -> Variant:
	if not is_finite(x):
		return null
	return snappedf(x, step)


## The commit the game runs from, read straight from .git (a folder, or in a worktree a file pointing at one).
## An exported build has no git: tools/build_win.py packs the commit in as res://build_stamp.txt ("<commit> <date>").
## {} when there's neither.
static func git_head() -> Dictionary:
	if FileAccess.file_exists("res://build_stamp.txt"):
		var st := FileAccess.get_file_as_string("res://build_stamp.txt").strip_edges().split(" ")
		return {"commit": st[0], "build": st[1] if st.size() > 1 else ""}
	var root := ProjectSettings.globalize_path("res://")
	if root == "":
		return {}
	var git := root.path_join(".git")
	var gitdir := git
	if FileAccess.file_exists(git):
		var txt := FileAccess.get_file_as_string(git).strip_edges()
		if not txt.begins_with("gitdir:"):
			return {}
		gitdir = txt.substr(7).strip_edges()
		if gitdir.is_relative_path():
			gitdir = root.path_join(gitdir).simplify_path()
	elif not DirAccess.dir_exists_absolute(git):
		return {}
	if not FileAccess.file_exists(gitdir.path_join("HEAD")):
		return {}
	var head := FileAccess.get_file_as_string(gitdir.path_join("HEAD")).strip_edges()
	if not head.begins_with("ref:"):
		return {"commit": head}
	var ref := head.substr(4).strip_edges()
	var out := {"branch": ref.trim_prefix("refs/heads/")}
	var common := gitdir
	if FileAccess.file_exists(gitdir.path_join("commondir")):
		var c := FileAccess.get_file_as_string(gitdir.path_join("commondir")).strip_edges()
		common = c if c.is_absolute_path() else gitdir.path_join(c).simplify_path()
	for base in [gitdir, common]:
		if FileAccess.file_exists(base.path_join(ref)):
			out["commit"] = FileAccess.get_file_as_string(base.path_join(ref)).strip_edges()
			return out
	if FileAccess.file_exists(common.path_join("packed-refs")):
		for line in FileAccess.get_file_as_string(common.path_join("packed-refs")).split("\n"):
			if line.ends_with(" " + ref):
				out["commit"] = line.get_slice(" ", 0)
				return out
	return out
