class_name Sandbox
extends Node
## Practice mode: one person alone on the pitch, no clock and no score limit, learning to throw, dunk and tackle.
## Game (scripts/game.gd) makes one for a sandbox match (the front menu's Practice, or play.bat --sandbox), adds it as a
## child and calls it every tick (before_step, on_event, after_step) and every frame (frame). The person plays
## orange's robot; the other five stay in the Match and are kept out of the way, stand as dummies or play as bots.
##
##   keyboard / gamepad
##   R / Back                the ball back to you (to the practice spot, if one is picked)
##   1 2 3 / d-pad L R       robot class: 1 heavy (crusher), 2 medium (dasher), 3 light (hopper); you keep the ball
##   T / d-pad up            next practice spot: short 12 m, medium 22 m, wide 14 m, dunk run, free (no spot)
##   B / d-pad down          opponents: none, dummies (three standing at midfield), bots (the other five play 3v3)
##   G / pad B               the last throw's trail on / off
##   C                       the next robot class (any time; the d-pad's left / right on a pad)
##   V                       the next drill: free practice, alley-oop (you throw / you finish), block (scripts/drill.gd);
##                           on a pad the pause menu's Drill row (and practice setup's) picks one
##   Space / A               on a device that isn't playing: it takes the robot over
## In a drill (Drill): 1 / d-pad up calls LOB as in a match (the alley-oop), T / R3 switches side (block: a new round),
## B / d-pad down a rim defender on / off, R / Back starts the rep over; the drill places everyone, its words replace
## the throw words, and the guides add the lob and the cutter's path.
##
## The ball comes back by itself after any goal (GOAL_WAIT, no kickoff), and with no opponents after it lies dead for
## DEAD_TIME. Guides (G turns them off): while Q is held the arc the ball would fly (run-up and jump included), a reach
## line on the floor (standing still: a run-up reaches further), and after a throw a dotted trail of where it really
## flew and a word for how it went at the hole: IN, SHORT, LONG, WIDE, RIM or BLOCKED (a throw that wasn't at the hole
## says PASS and what it was aimed at). Everything is logged as "sandbox" lines (play_log.gd).

enum Foes { NONE, DUMMIES, BOTS }

const FOE_NAMES := ["none", "dummies", "bots"]
const ROLES := ["crusher", "dasher", "hopper"]
const CLASS_OF := {"crusher": "heavy", "dasher": "medium", "hopper": "light"}
const GOAL_WAIT := 0.8          # after a goal: a moment to see it drop, then the ball is yours again
const DEAD_TIME := 3.0          # no opponents: a ball lying still this long comes back
const DEAD_SPEED := 0.8
const SETTLE := 1.0             # a throw that came down by the hole (or off the rim) gets this long to drop in
const NEAR_HOLE := 1.0          # "by the hole": within this of the rim
const JUDGE_MAX := 8.0          # a throw is judged by now whatever it's doing
const BENCH_X := [-18.0, -14.0, 10.0, 14.0, 18.0]   # out of the way: along the far end glass, beside the mound
# Dummies stand at midfield in the half you attack (x, distance from the centre line), a heavy and a light close
# enough together for one area tackle to reach both, a medium on its own. In Match order: crusher, dasher, hopper.
const DUMMY_SPOTS := [Vector2(7.0, 12.0), Vector2(-6.0, 12.0), Vector2(5.0, 12.0)]
const BOT_SPOTS := [Vector2(0.0, 8.0), Vector2(-12.0, 15.0), Vector2(12.0, 15.0)]   # bots start in their own half
const TRAIL_MAX := 600          # dots (one per tick: 10 s of flight)
const TRAIL_DOT := 0.07
const TRAIL_HOLD := 4.0         # seconds the trail stays after the throw is judged...
const TRAIL_FADE := 2.0         # ...then fades out over this
const WORD_COLORS := {"IN": Color(0.4, 1.0, 0.45), "RIM": Color(1.0, 0.85, 0.3), "SHORT": Color(1.0, 0.5, 0.35),
		"LONG": Color(1.0, 0.5, 0.35), "WIDE": Color(1.0, 0.5, 0.35), "BLOCKED": Color(0.78, 0.6, 1.0),
		"PASS": Color(0.75, 0.8, 0.88)}
const FLYING := Color(1.0, 0.95, 0.8)
# Guides (G toggles them all): the arc the ball would fly while Q is held, the floor line of the farthest you can be
# from the hole and still reach it with this robot's arm, and the trail of the last throw.
const ARC_MAX := 240            # ticks of flight drawn at most (4 s)
const ARC_DOT := 0.06
const ARC_DT := 1.0 / 60.0
const ARC_COLOR := Color(0.55, 0.85, 1.0)
const ARC_IN := Color(0.4, 1.0, 0.45)
const RANGE_W := 0.24           # the range line's width on the floor
const RANGE_COLOR := Color(1.0, 0.78, 0.25)

var game: Node                  # scripts/game.gd
var m: Match
var me: Athlete
var device := ""
var foes := Foes.NONE
var spot := 0                   # index into spots(); spots().size() means free: no spot, the ball comes to you
var trail_on := true            # the guides: arc, range line and trail
var tally := {}                 # throws / throws_in / dunks / dunks_in, words {IN: n, ...}, roles {role: the same four}
var word := ""                  # the last result word shown

var _goal_t := -1.0             # counting down to the hand-back after a goal
var _dead_t := 0.0
var _fly := {}                  # the person's last throw until it's judged ({} when none)
var _dunk := {}                 # their dunk until it scores or is stuffed
var _homes := {}                # athlete id -> {at: Vector2 (x, z), face: Vector3}: where a held-back robot stands
var _trail: MultiMeshInstance3D
var _trail_mat: StandardMaterial3D
var _trail_pts: Array[Vector3] = []
var _trail_dirty := false
var _trail_age := -1.0          # seconds since the trail's throw was judged (-1 while it flies)
var _trail_color := FLYING
var _arc: MultiMeshInstance3D
var _arc_mat: StandardMaterial3D
var _arc_state := {"points": 0, "in": false}
var _range: MeshInstance3D
var _range_label: Label3D
var _range_role := ""
var _range_arm := 0.0           # the arm (Match.arm_of: the robot's x the shot power) the line was drawn for
var drill: Drill = null         # the drill going on (scripts/drill.gd), null in free practice
var drill_pick := 0             # Drill.PICKS index to start with (Game sets it from practice setup)
var _dl_path: MultiMeshInstance3D   # the drill's guides: where the cutter will be ...
var _dl_lob: MultiMeshInstance3D    # ... the lob's flight ...
var _dl_at: MeshInstance3D          # ... a ring at the catch point ...
var _dl_reach: MeshInstance3D       # ... and (you finish) the ring up at the rim's height a dunk starts inside


## Practice spots on the flat in front of the hole orange attacks (+z): {name, x, z, dist (flat, to the hole)}.
static func spots() -> Array[Dictionary]:
	var c := Arena.hole_center(1)
	var w := deg_to_rad(45.0)
	var out: Array[Dictionary] = [
		{"name": "short 12 m", "x": 0.0, "z": c.z - 12.0},
		{"name": "medium 22 m", "x": 0.0, "z": c.z - 22.0},
		{"name": "wide 14 m", "x": -14.0 * sin(w), "z": c.z - 14.0 * cos(w)},
		{"name": "dunk run", "x": 0.0, "z": Arena.HALF_LEN - 6.0},
	]
	for s in out:
		s["dist"] = Vector2(s.x - c.x, s.z - c.z).length()
	return out


func spot_name() -> String:
	return spots()[spot].name if spot < spots().size() else "free"


## Game calls this once the match is made and logged: athlete id is the person's, dev their device.
func begin(g: Node, id: int, dev: String) -> void:
	game = g
	m = g.m
	me = m.athletes[id]
	device = dev
	tally = {"throws": 0, "throws_in": 0, "dunks": 0, "dunks_in": 0, "words": {}, "roles": {}}
	for k in g.controls:
		(g.controls[k] as Controls).sandbox = true
	g.hud.show_sandbox(true)
	_build_trail()
	_build_arc()
	_build_range()
	_build_drill_guides()
	_place_others()
	_log({"do": "start", "role": me.role, "foes": FOE_NAMES[foes], "spot": spot_name(), "dev": device})
	hand_back("start")
	if drill_pick > 0:
		set_drill(drill_pick)


## Bots that play this tick: the person's own robot's (a --humans test player), and everyone's with bots on.
func runs(b: Bot) -> bool:
	if drill != null:
		return b.me == me or drill.runs(b.me)
	return b.me == me or foes == Foes.BOTS


# --- every tick (Game._play_tick) ---

## After everyone's intent is in, before Match.step: the clock, the person's sandbox keys, the held-back robots.
func before_step(_dt: float, presses: Dictionary) -> void:
	m.hold_clock()
	_take_over(presses)
	var p: Array = presses.get(device, [])
	var calls := drill != null and drill.kind == "oop"
	for k in game.controls:
		(game.controls[k] as Controls).calls = calls   # in the alley-oop drill 1-4 / the d-pad are calls, as in a match
	if "sb_reset" in p:
		hand_back("key")
	if drill == null:
		for i in ROLES.size():
			if ["sb_heavy", "sb_medium", "sb_light"][i] in p:
				set_class(ROLES[i])
	if "sb_prev" in p or "sb_next" in p or "sb_robot" in p:
		set_class(ROLES[posmod(ROLES.find(me.role) + (-1 if "sb_prev" in p else 1), ROLES.size())])
	if "sb_drill" in p:
		set_drill((drill_index() + 1) % Drill.PICKS.size())
	if drill != null:
		if "sb_side" in p:
			if drill.kind == "oop":
				set_drill(Drill.index_of("oop", "finish" if drill.side == "throw" else "throw"))
			else:
				drill.new_round()
		if "sb_level" in p and drill.kind == "oop":
			set_rim(not drill.rim)
	else:
		if "sb_spot" in p:
			next_spot()
		if "sb_foes" in p:
			set_foes((foes + 1) % FOE_NAMES.size())
	if "sb_trail" in p:
		trail_on = not trail_on
		game.hud.toast("GUIDES %s" % ("ON" if trail_on else "OFF"), Color(0.9, 0.95, 1.0), 0.8)
		_log({"do": "guides", "on": trail_on})
	if drill != null:
		drill.before_step(_dt)
	else:
		_hold_others()


## One sim event (after Game's own handling).
func on_event(e: Dictionary) -> void:
	if drill != null:
		drill.on_event(e)
		if e.type in ["shot", "pass"] and e.who == me.id:
			_thrown(e)   # (the trail of where it really flew; the drill has the words)
		return
	match e.type:
		"shot", "pass":
			if e.who == me.id:
				_thrown(e)
		"dunk_start":
			if e.who == me.id:
				_dunk = {"role": me.role, "spot": spot_name(), "foes": FOE_NAMES[foes]}
				_count("dunks")
		"goal":
			_goal_t = GOAL_WAIT
			if e.by != me.id or e.team != me.team:
				_fly.clear()
				_dunk.clear()
			elif e.kind == "dunk":
				_dunk_result("IN", "+%d  dunk" % e.points)
			else:
				_throw_in(e)
		"catch", "pickup", "block", "intercept":
			if not _fly.is_empty():
				if e.who == me.id:
					_judge()
				else:
					_judge("BLOCKED", e.who)
		"hit":
			if e.get("stuffed", false) and e.on == me.id and not _dunk.is_empty():
				_dunk_result("BLOCKED", "dunk stuffed")


## After Match.step and its events: the flight being judged, the hand-backs.
func after_step(dt: float) -> void:
	_track(dt)
	if drill != null:
		drill.after_step(dt)
		return
	if _goal_t >= 0.0:
		_goal_t -= dt
		if _goal_t < 0.0:
			hand_back("goal")
		return
	if foes == Foes.NONE and m.ball.holder == null and m.ball.vel.length() < DEAD_SPEED:
		_dead_t += dt
		if _dead_t >= DEAD_TIME:
			hand_back("dead")
	else:
		_dead_t = 0.0


## Every rendered frame: the trail fading, the HUD panel.
func frame(dt: float) -> void:
	if _trail_age >= 0.0:
		_trail_age += dt
	var fade := 1.0
	if _trail_age > TRAIL_HOLD:
		fade = clampf(1.0 - (_trail_age - TRAIL_HOLD) / TRAIL_FADE, 0.0, 1.0)
	if _trail_dirty:
		_trail_dirty = false
		var mm := _trail.multimesh
		for i in _trail_pts.size():
			mm.set_instance_transform(i, Transform3D(Basis(), _trail_pts[i]))
		mm.visible_instance_count = _trail_pts.size()
	_trail.visible = trail_on and _trail_pts.size() > 1 and fade > 0.0
	_trail_mat.albedo_color = Color(_trail_color, 0.85 * fade)
	_draw_arc()
	_draw_drill()
	if me.role != _range_role or m.arm_of(me) != _range_arm:
		_build_range()
	_range.visible = trail_on
	_range_label.visible = trail_on
	game.hud.sandbox_keys(UiText.DRILL_KEYS.get(drill.kind, UiText.PRACTICE_KEYS) if drill != null
			else UiText.PRACTICE_KEYS)
	game.hud.update_sandbox(panel_text(), me.role, device)


func panel_text() -> String:
	if drill != null:
		return "%s  %s (%s)\n%s" % [game.tags.get(me.id, "P1"), _name(me.role), CLASS_OF[me.role], drill.panel_lines()]
	var t := tally
	return "%s  %s (%s)  reach %d m standing\nThrows in  %d / %d%s      Dunks  %d / %d\nOpponents: %s      Spot: %s%s" % [
			game.tags.get(me.id, "P1"), _name(me.role), CLASS_OF[me.role], roundi(reach_of(m.arm_of(me), me.size)),
			t.throws_in, t.throws,
			("  (%d%%)" % roundi(100.0 * t.throws_in / t.throws)) if t.throws > 0 else "", t.dunks_in, t.dunks,
			FOE_NAMES[foes], spot_name(), "" if trail_on else "      Guides: off"]


## A robot's name on screen (UiText: the placeholders, SENTINEL / VECTOR / RELAY; the code keeps its role ids).
static func _name(role: String) -> String:
	return String(UiText.ROBOTS.get(role, {}).get("name", role.to_upper()))


## For the smoke line.
func summary() -> String:
	if drill != null:
		return "sandbox %s, %s" % [me.role, drill.summary()]
	return "sandbox %s, throws %d/%d, dunks %d/%d, opponents %s, spot %s" % [me.role, tally.throws_in, tally.throws,
			tally.dunks_in, tally.dunks, FOE_NAMES[foes], spot_name()]


# --- what the keys do ---

## The ball back to you: at the practice spot if one is picked (you go there too, facing the hole's end), else where
## you stand (back on your feet first if you were down or in the air). A throw still being judged is dropped.
func hand_back(why: String) -> void:
	if drill != null:
		drill.restart(why)   # the rep over again, from the drill's own spots
		return
	_goal_t = -1.0
	_dead_t = 0.0
	_fly.clear()
	_dunk.clear()
	if spot < spots().size():
		var s: Dictionary = spots()[spot]
		me.spawn(s.x, s.z, Vector3(0, 0, Match.attack_side(me.team)))
		var pc: PlayerCam = game.split.cams.get(me.id)
		if pc != null:
			pc.reset_behind(me)
	elif not (me.grounded and me.state == Athlete.State.RUN):
		var f := Vector3(me.facing.x, 0, me.facing.z)
		me.spawn(me.pos.x, me.pos.z, f.normalized() if f.length() > 0.01 else Vector3(0, 0, 1))
	m.give_ball(me)
	_log({"do": "ball", "why": why, "at": me.pos, "spot": spot_name()})


## A new robot of this class where you stand, ball in hand.
func set_class(role: String) -> void:
	if role == me.role or not Athlete.ROLES.has(role):
		return
	me.set_role(role)
	me.ability_cd = 0.0
	me.ability_t = 0.0
	game.replace_robot_view(me.id)
	game.hud.toast("%s  %s" % [_name(role), CLASS_OF[role].to_upper()], Color(1.0, 0.85, 0.35), 1.0)
	_log({"do": "class", "role": role})
	hand_back("class")
	if drill != null:
		_build_range()


func next_spot() -> void:
	spot = (spot + 1) % (spots().size() + 1)
	var free := spot >= spots().size()
	_log({"do": "spot", "spot": spot_name(), "at": Vector3.ZERO if free else Vector3(spots()[spot].x, 0, spots()[spot].z)})
	game.hud.toast("FREE: THE BALL COMES TO YOU" if free else "SPOT: %s" % spot_name().to_upper(), Color(0.9, 0.95, 1.0), 1.2)
	if not free:
		hand_back("spot")


func set_foes(f: int) -> void:
	foes = f as Foes
	_place_others()
	if m.ball.holder != me:   # a bot had it, or knocked it loose: switching opponents gives it back
		hand_back("foes")
	_log({"do": "foes", "foes": FOE_NAMES[foes]})
	var say: String = ["NO OPPONENTS", "DUMMIES AT MIDFIELD", "BOTS: A REAL 3v3, NO CLOCK"][foes]
	game.hud.toast(say, Color(0.9, 0.95, 1.0), 1.4)


## Another device (Space / A on it) takes the robot over.
func _take_over(presses: Dictionary) -> void:
	for dev in presses:
		if dev == device or not (dev == "kb1" or String(dev).begins_with("pad")):
			continue
		if "join" in presses[dev]:
			game.take_over(me.id, dev)
			device = dev
			game.hud.toast("%s PLAYS" % Controls.label_for(dev).to_upper(), Color(0.9, 0.95, 1.0), 1.2)
			_log({"do": "device", "dev": dev})
			return


# --- the other five ---

## Puts everyone else where the opponents setting wants them: on the bench (the far deck), as dummies, or in their
## own half to play.
func _place_others() -> void:
	_homes.clear()
	var bench := 0
	var dummy := 0
	var side := Match.attack_side(me.team)
	for a in m.athletes:
		a.benched = false
		if a == me:
			continue
		a.intent.clear()
		if foes == Foes.BOTS:
			var k: Vector2 = BOT_SPOTS[a.id % BOT_SPOTS.size()]
			var dir := Match.attack_side(a.team)
			a.spawn(k.x, -k.y * dir, Vector3(0, 0, dir))
			continue
		var home := {}
		if foes == Foes.DUMMIES and a.team != me.team:
			var d: Vector2 = DUMMY_SPOTS[dummy % DUMMY_SPOTS.size()]
			dummy += 1
			home = {"at": Vector2(d.x, d.y * side), "face": Vector3(0, 0, -side), "dummy": true}
		else:
			home = {"at": Vector2(BENCH_X[bench % BENCH_X.size()], -side * (Arena.BACK_Z - 1.0)), "face": Vector3(0, 0, side),
					"dummy": false}
			bench += 1
			a.benched = true   # (never a directional pass's mark: Match.dir_receiver)
		_homes[a.id] = home
		a.spawn(home.at.x, home.at.y, home.face)


## Held-back robots stand still at home (walking back there after a hit). Benched ones never touch the ball; dummies
## can catch it (a throw into one is BLOCKED) and be tackled for it.
func _hold_others() -> void:
	if foes == Foes.BOTS:
		return
	for a in m.athletes:
		if a == me or not _homes.has(a.id):
			continue
		a.intent.clear()
		var home: Dictionary = _homes[a.id]
		if not home.dummy:
			a.grab_cd = maxf(a.grab_cd, 0.5)
		if a.state != Athlete.State.RUN or not a.grounded:
			continue
		var to := Vector2(home.at.x - a.pos.x, home.at.y - a.pos.z)
		var d := to.length()
		if d > 0.35:
			a.intent.move = Vector3(to.x, 0, to.y) / d * clampf(d / 1.5, 0.3, 1.0)
		elif Vector2(a.vel.x, a.vel.z).length() < 0.5:
			a.facing = home.face


func is_benched(a: Athlete) -> bool:
	return _homes.has(a.id) and not _homes[a.id].dummy


func home_of(a: Athlete) -> Vector2:
	return _homes[a.id].at if _homes.has(a.id) else Vector2.INF


# --- judging a throw ---

func _thrown(e: Dictionary) -> void:
	if drill != null:
		_fly = {"drill": true, "t": 0.0}   # (a drill judges its own throws: here only the trail)
		_trail_pts = [me.throw_point()]
		_trail_dirty = true
		_trail_age = -1.0
		_trail_color = FLYING
		return
	var from: Vector3 = e.get("from", me.throw_point())
	var c := Arena.hole_center(Match.attack_side(me.team))
	_fly = {"shot": e.type == "shot", "t": 0.0, "from": from, "dist": Vector2(c.x - from.x, c.z - from.z).length(),
			"power": e.get("power", -1.0), "real": e.get("real", true), "reach": e.get("short", false),
			"point": e.get("point", Vector3.ZERO), "to": e.get("to", -1), "dir": e.get("dir", false), "role": me.role,
			"spot": spot_name(),
			"foes": FOE_NAMES[foes], "down": null, "down_t": 0.0, "rim": false}
	if _fly.shot:
		_count("throws")
	_trail_pts = [from]
	_trail_dirty = true
	_trail_age = -1.0
	_trail_color = FLYING


## Follows the ball after a throw: the trail, where it came down (through the hole's height on the way down, or its
## first bounce), and judges it once it can't go in any more.
func _track(dt: float) -> void:
	if _fly.is_empty():
		return
	_fly.t += dt
	var b := m.ball
	if _fly.has("drill"):
		if b.holder == null and b.kind != "" and _fly.t < JUDGE_MAX:
			if _trail_pts.size() < TRAIL_MAX:
				_trail_pts.append(b.pos)
				_trail_dirty = true
		else:
			_fly = {}
			_trail_age = 0.0
		return
	if b.holder == null:
		if _trail_pts.size() < TRAIL_MAX:
			_trail_pts.append(b.pos)
			_trail_dirty = true
		_fly.rim = _fly.rim or b.rimmed
		if _fly.down == null:
			if b.prev_pos.y > Arena.HOLE_Y and b.pos.y <= Arena.HOLE_Y:
				_fly.down = b.prev_pos.lerp(b.pos, (b.prev_pos.y - Arena.HOLE_Y) / (b.prev_pos.y - b.pos.y))
			elif b.kind == "":
				_fly.down = b.pos
	if _fly.down != null:
		_fly.down_t += dt
		var near := Arena.hole_dist(_fly.down) < Arena.HOLE_R + NEAR_HOLE
		if not (near or _fly.rim) or _fly.down_t >= SETTLE:
			_judge()
	elif _fly.t >= JUDGE_MAX:
		_fly.down = b.pos
		_judge()


## How a throw went that didn't go in: by where it came down against the hole, as the thrower saw it (or BLOCKED
## when someone else took it). A throw that wasn't at the hole is a PASS.
func _judge(forced: String = "", by: int = -1) -> void:
	var f := _fly
	_fly = {}
	_trail_age = 0.0
	var c := Arena.hole_center(Match.attack_side(me.team))
	var p: Vector3 = f.down if f.down != null else m.ball.pos
	var from: Vector3 = f.from
	var fwd := Vector3(c.x - from.x, 0, c.z - from.z)
	fwd = fwd.normalized() if fwd.length() > 0.01 else Vector3(0, 0, Match.attack_side(me.team))
	var right := fwd.cross(Vector3.UP)
	var off := Vector3(p.x - c.x, 0, p.z - c.z)
	var along := off.dot(fwd)
	var side := off.dot(right)
	var res := {"do": "result", "what": "throw", "role": f.role, "spot": f.spot, "foes": f.foes, "dist": f.dist,
			"from": from, "down": p, "along": along, "side": side, "power": f.power, "real": f.real, "rim": f.rim,
			"reach": f.reach}
	if f.get("dir", false):
		res["dir"] = true
	var w := forced
	var detail := ""
	if w == "BLOCKED":
		var o := m.athletes[by]
		detail = "taken by %s %s" % ["your" if o.team == me.team else "the", _name(o.role)]
		res["by"] = by
	elif not f.shot:
		w = "PASS"
		detail = _pass_detail(f)
	elif f.rim:
		w = "RIM"
		detail = "off the rim"
	elif absf(side) > Arena.HOLE_R and absf(side) > absf(along):
		w = "WIDE"
		detail = _metres(side, "right", "left")
	elif along < 0.0:
		w = "SHORT"
		detail = _metres(-along, "short", "") + _aside(side)
	else:
		w = "LONG"
		detail = _metres(along, "long", "") + _aside(side)
	if f.shot and w != "BLOCKED":
		detail += "   (from %.0f m%s)" % [f.dist, _how(f)]
	res["word"] = w
	_trail_color = WORD_COLORS.get(w, FLYING)
	if f.shot:
		tally.words[w] = tally.words.get(w, 0) + 1
	_show(w, detail, 1.6 if w == "PASS" else 2.6)
	_log(res)


func _throw_in(e: Dictionary) -> void:
	var f := _fly
	_fly = {}
	_trail_age = 0.0
	if f.is_empty():
		var from := me.throw_point()
		var c := Arena.hole_center(Match.attack_side(me.team))
		f = {"shot": false, "from": from, "dist": Vector2(c.x - from.x, c.z - from.z).length(), "power": -1.0,
				"real": true, "reach": false, "role": me.role, "spot": spot_name(), "foes": FOE_NAMES[foes], "rim": false}
	if not f.shot:
		_count("throws")   # aimed somewhere else but it went in: it counts
	_count("throws_in")
	tally.words["IN"] = tally.words.get("IN", 0) + 1
	var rim: bool = e.get("rimmed", false) or f.rim
	_trail_color = WORD_COLORS.IN
	_show("IN", "+%d%s   (from %.0f m%s)" % [e.points, "  off the rim" if rim else "", f.dist, _how(f)])
	_log({"do": "result", "what": "throw", "word": "IN", "role": f.role, "spot": f.spot, "foes": f.foes,
			"dist": f.dist, "from": f.from, "down": Arena.hole_center(Match.attack_side(me.team)), "along": 0.0,
			"side": 0.0, "power": f.power, "real": f.real, "rim": rim, "reach": f.reach})


func _dunk_result(w: String, detail: String) -> void:
	var d := _dunk
	_dunk = {}
	if w == "IN":
		_count("dunks_in")
	_show(w, detail)
	_log({"do": "result", "what": "dunk", "word": w, "role": d.get("role", me.role), "spot": d.get("spot", spot_name()),
			"foes": d.get("foes", FOE_NAMES[foes])})


func _pass_detail(f: Dictionary) -> String:
	if f.get("dir", false):
		return "a directional pass" + (" to your %s" % _name(m.athletes[f.to].role) if int(f.to) >= 0 else "")
	if int(f.to) >= 0:
		var o := m.athletes[f.to]
		return "aimed at %s %s" % ["your" if o.team == me.team else "the", _name(o.role)]
	if not f.real:
		var fp := f.point as Vector3
		var what := "the deck" if Arena.on_deck(fp.x, fp.z) else ("the ramp" if Arena.on_mound(fp.x, fp.z) else "the floor")
		return "aimed at %s, not the hole: it went exactly there" % what
	return "a throw away from the hole"


func _how(f: Dictionary) -> String:
	if f.real:
		return ", power %d%%" % roundi(100.0 * maxf(f.power, 0.0))
	return ", out of reach of the %s's arm" % f.role if f.reach else ""


static func _metres(v: float, pos: String, neg: String) -> String:
	if neg == "" or v >= 0.0:
		return "%.1f m %s" % [absf(v), pos]
	return "%.1f m %s" % [absf(v), neg]


static func _aside(side: float) -> String:
	if absf(side) < 0.5:
		return ""
	return ", " + _metres(side, "right", "left")


func _count(key: String) -> void:
	tally[key] += 1
	var r: Dictionary = tally.roles.get(me.role, {"throws": 0, "throws_in": 0, "dunks": 0, "dunks_in": 0})
	r[key] += 1
	tally.roles[me.role] = r


func _show(w: String, detail: String, secs: float = 2.6) -> void:
	word = w
	game.hud.sandbox_word(w, detail, WORD_COLORS.get(w, Color.WHITE), secs)


func _log(d: Dictionary) -> void:
	game.play_log.sandbox(d, tally)


# --- the trail ---

func _build_trail() -> void:
	_trail_mat = StandardMaterial3D.new()
	_trail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_trail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_trail_mat.albedo_color = FLYING
	var dot := SphereMesh.new()
	dot.radius = TRAIL_DOT
	dot.height = TRAIL_DOT * 2.0
	dot.radial_segments = 6
	dot.rings = 3
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = dot
	mm.instance_count = TRAIL_MAX
	mm.visible_instance_count = 0
	_trail = MultiMeshInstance3D.new()
	_trail.multimesh = mm
	_trail.material_override = _trail_mat
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail.top_level = true
	_trail.visible = false
	add_child(_trail)


## For tools: the trail's dots so far, whether it shows, and its colour (alpha = how faded).
func trail_state() -> Dictionary:
	return {"points": _trail_pts.size(), "visible": _trail.visible, "drawn": _trail.multimesh.visible_instance_count,
			"color": _trail_mat.albedo_color, "flying": not _fly.is_empty()}


# --- the arc while Q is held ---

func _build_arc() -> void:
	_arc_mat = StandardMaterial3D.new()
	_arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_arc_mat.albedo_color = Color(ARC_COLOR, 0.9)
	var dot := SphereMesh.new()
	dot.radius = ARC_DOT
	dot.height = ARC_DOT * 2.0
	dot.radial_segments = 6
	dot.rings = 3
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = dot
	mm.instance_count = ARC_MAX + 1
	mm.visible_instance_count = 0
	_arc = MultiMeshInstance3D.new()
	_arc.multimesh = mm
	_arc.material_override = _arc_mat
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc.top_level = true
	_arc.visible = false
	add_child(_arc)


## The flight the ball would take if you let go now, while you hold Q with the ball: the real ball's physics from your
## hand, up to where it first lands, drops in or touches a rim. {points, in (it would score), end}.
func arc_now() -> Dictionary:
	var pts: Array[Vector3] = []
	if not (me.has_ball and me.charge >= 0.0 and m.aiming(me) and me.state == Athlete.State.RUN):
		return {"points": pts, "in": false, "end": Vector3.ZERO}
	if drill != null and not (drill.guide().lob as Array).is_empty():
		return {"points": pts, "in": false, "end": Vector3.ZERO}   # (the called lob goes where the drill's guide says)
	return arc_for(m, me)


## Turns a person's camera (and so their aim) toward the hole they attack, at this pitch: the yaw puts the camera's
## line of sight over the hole's centre. For tools (pictures and checks).
static func look_at_hole(pc: PlayerCam, me: Athlete, pitch: float) -> void:
	var c := Arena.hole_center(Match.attack_side(me.team))
	for i in 3:
		var cp := pc.global_position
		pc.set_look(atan2(c.x - cp.x, c.z - cp.z), pitch)
		for k in 2:
			pc.follow(me, 1.0, ARC_DT)
	me.intent.aim = pc.aim_dir()
	me.intent.aim_from = pc.global_position


## The flight a's throw would take if they let go now (any robot holding the ball and aiming): Match.person_throw's
## launch, which carries the run-up or the jump it's let go in; a directional pass's (Match.dir_pass_throw: the
## stick's way, homing in on the teammate it's for) while one winds up.
static func arc_for(m: Match, me: Athlete) -> Dictionary:
	var pts: Array[Vector3] = []
	var from := me.throw_point()
	var dp := m.dir_pass_throw(me, from)
	var b := Ball.new()
	b.pos = from
	b.prev_pos = from
	b.vel = dp.v if not dp.is_empty() else m.person_throw(me, from).v
	if not dp.is_empty() and not dp.play:
		b.pass_target = dp.to
	b.kind = "pass"
	var scored := 0
	pts.append(from)
	for i in ARC_MAX:
		scored = b.fly(ARC_DT)
		pts.append(b.pos)
		if scored != 0 or b.kind == "" or b.rimmed:
			break
	return {"points": pts, "in": scored == Match.attack_side(me.team), "end": b.pos}


func _draw_arc() -> void:
	var arc := arc_now() if trail_on else {"points": [], "in": false}
	var pts: Array = arc.points
	var mm := _arc.multimesh
	for i in pts.size():
		mm.set_instance_transform(i, Transform3D(Basis(), pts[i]))
	mm.visible_instance_count = pts.size()
	_arc.visible = pts.size() > 1
	_arc_mat.albedo_color = Color(ARC_IN if arc.in else ARC_COLOR, 0.9)
	_arc_state = {"points": pts.size(), "in": arc.in, "visible": _arc.visible}


## For tools: how many dots the arc has now, whether it shows and whether it says it'd go in.
func arc_state() -> Dictionary:
	return _arc_state


# --- the range line on the floor ---

## How far from the hole (flat distance) a robot with this arm (Match.arm_of: the match's shot power in it) can stand
## on the flat and still drop it in.
static func reach_of(arm: float, size: float) -> float:
	return shot_reach(arm, 1.15 * size)


## The farthest a full-power throw from hand height from_y can come down into the hole, standing still (a run-up at the
## hole carries Match.INHERIT of its speed into the ball and reaches further; the arc shows that): it has to get the
## ball's centre just above the rim by the middle of the hole, and can land up to ~0.8 m past the middle. Checked against
## people's real throws (camera and all, scripts/view/player_cam.gd) in tools/view_check.gd: at the default shot power
## (Match.SHOT_POWER, 1.2) the medium scores from about 40 m, the light 29 m, the heavy 24 m (27, 19 and 16 at 1).
static func shot_reach(arm: float, from_y: float) -> float:
	var g := Ball.GRAVITY
	var v2 := arm * arm
	var h := Arena.HOLE_Y + 0.25 - from_y
	return sqrt(maxf(v2 * v2 / (g * g) - 2.0 * h * v2 / g, 0.0)) + 0.8


## The range line: the farthest you can stand from the hole you attack and still reach it, on the floor and up the
## mound (higher up you reach a little further). Pieces of line, each a list of surface points; cut at the side glass
## and the far end glass (a big enough shot power reaches past it: then there's no line).
static func range_line(arm: float, size: float, side: int) -> Array:
	var c := Arena.hole_center(side)
	var pieces: Array = []
	var cur: Array[Vector3] = []
	for k in range(-90, 91):
		var th := deg_to_rad(float(k))
		var d := Vector2(sin(th), -side * cos(th))
		var r := reach_of(arm, size)
		for it in 3:
			r = shot_reach(arm, Arena.ground_y(c.x + d.x * r, c.z + d.y * r) + 1.15 * size)
		var x := c.x + d.x * r
		var z2 := c.z + d.y * r
		if absf(x) > Arena.HALF_WID - 0.15 or absf(z2) > Arena.end_z() - 0.15:
			if cur.size() > 1:
				pieces.append(cur)
			cur = []
			continue
		cur.append(Arena.ground_point(x, z2) + Arena.ground_normal(x, z2) * 0.04)
	if cur.size() > 1:
		pieces.append(cur)
	return pieces


func _build_range() -> void:
	_range_role = me.role
	_range_arm = m.arm_of(me)
	if _range == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color(RANGE_COLOR, 0.9)
		_range = MeshInstance3D.new()
		_range.material_override = mat
		_range.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_range.top_level = true
		add_child(_range)
		_range_label = Label3D.new()
		_range_label.font_size = 64
		_range_label.pixel_size = 0.012
		_range_label.outline_size = 10
		_range_label.modulate = RANGE_COLOR
		_range_label.top_level = true
		add_child(_range_label)
	var side := Match.attack_side(me.team)
	_range.mesh = range_mesh(_range_arm, me.size, side)
	# Painted just inside the line, straight in front of the hole, reading the right way up from behind it.
	var r := reach_of(_range_arm, me.size)
	_range_label.text = "%s REACH  %d m" % [CLASS_OF[me.role].to_upper(), roundi(r)]
	_range_label.global_transform = label_xform(side, r)


## Where the reach label lies: on the floor just inside the line, straight in front of the hole, reading the right
## way up for someone behind it facing the hole (a reach past the far end glass: just inside that).
static func label_xform(side: int, r: float) -> Transform3D:
	var c := Arena.hole_center(side)
	var z := c.z - side * (minf(r, Arena.HOLE_Q + Arena.end_z() - 1.0) - 1.6)
	return Transform3D(Basis(Vector3(-side, 0, 0), Vector3(0, 0, side), Vector3(0, 1, 0)),
			Vector3(c.x, Arena.ground_y(c.x, z) + 0.05, z))


## The reach line as a flat ribbon mesh on the floor, ramp and deck.
static func range_mesh(arm: float, size: float, side: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for piece in range_line(arm, size, side):
		for i in piece.size() - 1:
			var p0: Vector3 = piece[i]
			var p1: Vector3 = piece[i + 1]
			var n := Arena.ground_normal(p0.x, p0.z)
			var w := (p1 - p0).cross(n).normalized() * RANGE_W * 0.5
			# Clockwise seen from above: Godot's front faces, so the line faces up (exports and renders right too).
			st.set_normal(n)
			for v in [p0 - w, p1 + w, p0 + w, p0 - w, p1 - w, p1 + w]:
				st.add_vertex(v)
	return st.commit()


## For tools: the range line's class, piece count, vertex count and the reach it's drawn at.
func range_state() -> Dictionary:
	var verts := 0
	if _range.mesh != null and _range.mesh.get_surface_count() > 0:
		verts = (_range.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	return {"role": _range_role, "verts": verts, "visible": _range.visible, "reach": reach_of(_range_arm, me.size),
			"label": _range_label.text}


# --- drills (scripts/drill.gd) ---

## The drill going on as a Drill.PICKS index (0: free practice).
func drill_index() -> int:
	return 0 if drill == null else Drill.index_of(drill.kind, drill.side)


## Starts the drill at Drill.PICKS index i (0: back to free practice, everyone where the opponents setting wants them).
func set_drill(i: int) -> void:
	var pick := Drill.pick_of(i)
	if pick.is_empty():
		if drill == null:
			return
		drill.stop()
		drill = null
		_log({"do": "drill", "drill": "free"})
		game.hud.toast("FREE PRACTICE", Color(0.9, 0.95, 1.0), 1.2)
		_place_others()
		hand_back("drill")
		return
	var bmap := {}
	for b in game.bots:
		bmap[(b as Bot).me.id] = b
	var rim := drill.rim if drill != null else foes != Foes.NONE
	if drill == null:
		drill = Drill.new(m, me, bmap, self)
	drill.bots = bmap
	drill.rim = rim
	_goal_t = -1.0
	_dead_t = 0.0
	drill.start(pick[0], pick[1])
	game.hud.toast(String(UiText.DRILL_NAMES[i]).to_upper(), Color(1.0, 0.85, 0.35), 1.4)


## The alley-oop drill's rim defender on or off.
func set_rim(on: bool) -> void:
	if drill == null or drill.kind != "oop":
		return
	drill.set_rim(on)
	game.hud.toast("RIM DEFENDER %s" % ("ON" if on else "OFF"), Color(0.9, 0.95, 1.0), 1.0)


## Where the drill benches robot k (along the far end glass, as _place_others).
func bench_at(k: int) -> Vector2:
	return Vector2(BENCH_X[k % BENCH_X.size()], -Match.attack_side(me.team) * (Arena.BACK_Z - 1.0))


func drill_say(w: String, detail: String, c: Color, secs: float) -> void:
	word = w
	game.hud.sandbox_word(w, detail, c, secs)


func drill_toast(text: String) -> void:
	game.hud.toast(text, Color(1.0, 0.85, 0.35), 1.4)


func drill_log(d: Dictionary) -> void:
	_log(d)


func drill_view(id: int) -> void:
	game.replace_robot_view(id)


func drill_cam():
	return game.split.cams.get(me.id)


func _dots(c: Color, n: int, r: float) -> MultiMeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = c
	var dot := SphereMesh.new()
	dot.radius = r
	dot.height = r * 2.0
	dot.radial_segments = 6
	dot.rings = 3
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = dot
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	mi.visible = false
	add_child(mi)
	return mi


func _ring(c: Color, r: float, w: float) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = c
	var t := TorusMesh.new()
	t.inner_radius = r - w
	t.outer_radius = r + w
	t.rings = 48
	t.ring_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = t
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	mi.visible = false
	add_child(mi)
	return mi


func _build_drill_guides() -> void:
	_dl_path = _dots(Color(DRILL_PATH, 0.85), 200, ARC_DOT * 0.8)
	_dl_lob = _dots(Color(ARC_COLOR, 0.9), 200, ARC_DOT)
	_dl_at = _ring(Color(ARC_IN, 0.9), 0.75, 0.06)
	_dl_reach = _ring(Color(RANGE_COLOR, 0.55), Match.DUNK_REACH, 0.05)


const DRILL_PATH := Color(1.0, 0.78, 0.25)   # the cutter's path (where he'll be); the lob is ARC_COLOR, its catch ARC_IN


## The drill's guides each frame (G hides them with the rest): the cutter's path, the lob, the catch ring, the reach
## ring at the rim.
func _draw_drill() -> void:
	var gd := {} if drill == null or not trail_on else drill.guide()
	for pair in [[_dl_path, gd.get("path", [])], [_dl_lob, gd.get("lob", [])]]:
		var mi: MultiMeshInstance3D = pair[0]
		var pts: Array = pair[1]
		var n := mini(pts.size(), mi.multimesh.instance_count)
		for i in n:
			mi.multimesh.set_instance_transform(i, Transform3D(Basis(), pts[i]))
		mi.multimesh.visible_instance_count = n
		mi.visible = n > 1
	var at: Vector3 = gd.get("at", Vector3.INF)
	_dl_at.visible = at != Vector3.INF
	if _dl_at.visible:
		_dl_at.global_transform = Transform3D(Basis(), at)
	_dl_reach.visible = gd.get("ring", false)
	if _dl_reach.visible:
		var c := Arena.hole_center(Match.attack_side(me.team))
		_dl_reach.global_transform = Transform3D(Basis(), Vector3(c.x, Arena.HOLE_Y, c.z))


## For tools: the drill (kind, side, rim, tally, word, rep state) and its guides as drawn.
func drill_state() -> Dictionary:
	if drill == null:
		return {"kind": "free", "path": 0, "lob": 0, "at": false, "ring": false}
	return {"kind": drill.kind, "side": drill.side, "rim": drill.rim, "tally": drill.tally.duplicate(true),
			"word": drill.word, "state": String(drill.rep.get("state", "")), "pick": drill_index(),
			"path": _dl_path.multimesh.visible_instance_count if _dl_path.visible else 0,
			"lob": _dl_lob.multimesh.visible_instance_count if _dl_lob.visible else 0, "at": _dl_at.visible,
			"ring": _dl_reach.visible}
