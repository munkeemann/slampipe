class_name Bot
extends RefCounted
## A computer player: fills an empty slot and plays the matches the tools run headless. Writes me.intent each tick.
##
## Positions: each bot plays one, given per team by line-up (team_positions): the biggest robot is the centre, the
## next the wing, the smallest the guard (three of a kind: by slot). The position decides where it goes and what it
## looks for; the robot's own tools (melee move, ability, arm, speed) decide how.
##   Centre (the heavy's job, Shaq): on defence stays home up the mound in its own paint, 3.5-4.5 m out between the
##     hole and the danger (where a heavy reaches a dunker), meets a carrier who comes into the paint, jumps as a dunker
##     comes in (a medium's dunk is only swatted by a heavy in the air), leans on anyone camped by the hole, but doesn't
##     chase out to the perimeter. On offence goes up with the play and posts up in their paint once the ball is over
##     halfway, on the open side of the ball, takes the entry pass and finishes with a quick short shot; with the ball
##     in its own end it outlets to the guard. A chaser coming at its ball side: TRUCK (it can't be stripped then).
##   Wing (the medium, Kobe / LeBron): the slasher. Waits in a slot on the weak side and cuts at the rim; with the
##     ball attacks the rim off the dribble (around a heavy guarding it, DASH past one in the way or closing on the
##     ball), dunking off the lip or with the long JET dunk (take off 8-11 m out sprinting straight at the hole, JET
##     about 0.4 s later), or takes a long open shot with its arm. A heavy anchored on its line: mostly the shot.
##   Guard (the light, Iverson): brings it up and moves it on quickly, to a cutting wing or a posted-up centre first;
##     pulls up from range when open (8 m or more: a light doesn't lay it in), keeps moving round the arc, and against
##     a heavy guarding the rim it pulls up or kicks out instead of driving; boosts away from pressure in the open.
##     On defence it pressures the carrier (steals) while the wing sits in the passing lane, or the other way round,
##     whichever is nearer.
## Carrier, any position: throw if open within range, pass under pressure, the class's melee move on a defender close
## by: the heavy trucks through one in the way, the medium dashes past, the light spins away from one at its ball
## (which puts the ball in the other hand). Abilities: boosters (the light) boost into dunk runs and chases, jetters
## (the medium) jet to reach the hole or a flier, crushers slam when opponents crowd them. Teammates of the carrier
## flatten anyone closing on it. Defenders at the carrier come at its ball side and go for the ball (a shoulder
## strips it, a swipe steals it). Loose ball: the nearest two go for where it will come down (the centre is keener
## near a hole and leaves the open court to the others).

const PAINT_R := Match.PAINT_R  # m, flat from either hole's centre: the paint (Match.in_paint)
const POST_R := 7.5           # a centre posts up this far from the hole it attacks (just up the foot of the ramp)
const HOME_R := 4.0           # a centre waits at home this far from its own hole (3.5-4.5: nearer as the ball comes),
                              # up the mound between the hole and the ball: where a heavy reaches a dunker from
const SLOT_R := 15.0          # a wing waits this far out on the weak side, room for a run at the rim
const TRAIL_D := 42.0         # m: a centre goes up to post once our carrier is this close to their hole (over halfway)
const PICKUP_D := 45.0        # m: further than this from our hole, an on-ball defender picks the carrier up in front (no press)
const ANG_MAX := 1.35         # rad: spots round a hole stay within this of straight out (the mound backs onto the end glass)

var me: Athlete
var m: Match
var skill := 0.6               # 0..1: reaction time, timing of throws, judgement
var rng := RandomNumberGenerator.new()
var think_t := 0.0
var release_at := 0.8          # charge level this bot lets go of a throw at
var going_for_dunk := false
var side_pref := 1.0
var tip_plan := -1             # the tip-off, decided at the drop: 0 under the ball, 1 in beside it, 2 hang back; -1 not yet
var tip_err := 0.0             # s: this tip-off's jump timing error (by skill)
var position := "wing"         # centre / wing / guard (team_positions), refreshed every tick
var pos_of := {}               # athlete id -> position, for my whole team
var post_ang := 0.0            # centre: the post spot it holds (angle round the hole, see _round_hole)
var cutting := false           # wing: on its cut at the rim (else waiting in the slot)
var doing := ""                # what it did this tick, in a word (tests and tools read it): carry, post, home, ...
var hold_t := 0.0              # s: how long I've had the ball (a carrier held up too long settles for a contested shot)
var jet_from := 0.0            # a jetter's long dunk: take off this far (flat) from the hole, then JET ...
var jet_at := 0.0              # ... this long after take-off; 0 while not on one


func _init(athlete: Athlete, match_ref: Match, skill_level: float = 0.6, seed_value: int = 0) -> void:
	me = athlete
	m = match_ref
	skill = skill_level
	rng.seed = seed_value * 7919 + athlete.id * 131 + 17
	side_pref = 1.0 if athlete.id % 2 == 0 else -1.0


## Who plays where on a team: the biggest robot is the centre, the next the wing, the smallest the guard; robots of a
## size go by slot (id). Two on a team: centre and guard; one: wing. Returns athlete id -> position.
static func team_positions(mt: Match, team: int) -> Dictionary:
	var list: Array[Athlete] = []
	for a in mt.athletes:
		if a.team == team:
			list.append(a)
	list.sort_custom(func(a, b): return a.size > b.size if absf(a.size - b.size) > 0.001 else a.id < b.id)
	var names := ["centre", "wing", "guard"]
	if list.size() == 2:
		names = ["centre", "guard"]
	elif list.size() == 1:
		names = ["wing"]
	var out := {}
	for i in list.size():
		out[list[i].id] = names[i] if i < names.size() else "wing"
	return out


func update(dt: float) -> void:
	pos_of = team_positions(m, me.team)
	position = pos_of.get(me.id, "wing")
	hold_t = hold_t + dt if me.has_ball else 0.0
	var it := me.intent
	var keep_shoot := it.shoot
	it.clear()
	doing = ""
	if m.phase == Match.Phase.KICKOFF or m.phase == Match.Phase.OVER:
		tip_plan = -1
		return
	if me.is_down() or me.state == Athlete.State.DUNK:
		return
	think_t -= dt
	var think := think_t <= 0.0
	if think:
		think_t = lerpf(0.3, 0.1, skill) + rng.randf_range(0.0, 0.08)
	var side := Match.attack_side(me.team)
	if m.phase == Match.Phase.GOAL:
		doing = "goal"
		_go(Vector3(me.pos.x * 0.5, 0, -side * 10.0), false)
		return
	var holder := m.ball.holder
	if m.ball.tipoff and holder == null:
		doing = "tipoff"
		_tipoff(side, think)
		return
	if me.has_ball:
		doing = "carry"
		_carry(side, think, keep_shoot)
	elif holder != null and holder.team == me.team:
		_support(side, holder, think)
	elif holder != null:
		_defend(side, holder, think)
	else:
		_loose(side, think)


# --- helpers ---

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


## Steer for a point on the pitch (it may be up a ramp). Sprints when asked and far enough.
func _go(target: Vector3, sprint: bool, slow_r: float = 1.2) -> void:
	var to := _flat(target - me.pos)
	var d := to.length()
	if d < 0.25:
		return
	# Ease off early enough to stop where we mean to: heavier robots slide further.
	me.intent.move = to / d * clampf(d / maxf(slow_r, me.stop_dist() + 0.5), 0.0, 1.0)
	me.intent.sprint = sprint and d > 3.0 and me.stamina > 0.25


func _opponents() -> Array[Athlete]:
	var out: Array[Athlete] = []
	for o in m.athletes:
		if o.team != me.team and not o.is_down():
			out.append(o)
	return out


func _mates() -> Array[Athlete]:
	var out: Array[Athlete] = []
	for o in m.athletes:
		if o.team == me.team and o != me and not o.is_down():
			out.append(o)
	return out


func _nearest(list: Array[Athlete], p: Vector3) -> Athlete:
	var best: Athlete = null
	var bd := INF
	for o in list:
		var d := _flat(o.pos - p).length()
		if d < bd:
			bd = d
			best = o
	return best


static func _seg_dist(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := Vector3(b.x - a.x, 0, b.z - a.z)
	var ap := Vector3(p.x - a.x, 0, p.z - a.z)
	var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return (ap - ab * t).length()


func _on_ramp(side: int) -> bool:
	return signf(me.pos.z) == side and Arena.mound_r(me.pos.x, me.pos.z) < Arena.FOOT_R + 0.2


## Clamp a spot to the flat pitch, inside the side glass.
func _on_pitch(p: Vector3, margin: float = 1.0) -> Vector3:
	return Vector3(clampf(p.x, -Arena.HALF_WID + margin, Arena.HALF_WID - margin), 0,
			clampf(p.z, -Arena.HALF_LEN + margin, Arena.HALF_LEN - margin))


## Flat distance from p to the hole at `side`.
static func _hole_d(p: Vector3, side: int) -> float:
	var c := Arena.hole_center(side)
	return Vector2(p.x - c.x, p.z - c.z).length()


## A spot on the floor r m out from the hole at `side`, ang round it (0: straight out toward midcourt, + toward +x),
## kept within ANG_MAX of straight out.
static func _round_hole(side: int, ang: float, r: float) -> Vector3:
	var a := clampf(ang, -ANG_MAX, ANG_MAX)
	var c := Arena.hole_center(side)
	return Vector3(c.x + sin(a) * r, 0, c.z - side * cos(a) * r)


## The angle of p round the hole at `side` (as _round_hole takes it).
static func _ang_of(p: Vector3, side: int) -> float:
	var c := Arena.hole_center(side)
	return atan2(p.x - c.x, -side * (p.z - c.z))


## A heavy, up, in either paint: he can't be knocked down, stripped or stolen from there, his hits flatten a carrier,
## and he swats dunks (Match.anchored).
static func _anchored(a: Athlete) -> bool:
	return Match.anchored(a)


## An anchored heavy of theirs in the paint I attack (the nearest the hole), or null.
func _rim_guard(side: int) -> Athlete:
	var best: Athlete = null
	for o in _opponents():
		if _anchored(o) and _hole_d(o.pos, side) < PAINT_R and (best == null or _hole_d(o.pos, side) < _hole_d(best.pos, side)):
			best = o
	return best


## Light robots (the hopper) get stuffed attacking the rim near a heavy: they pull up or kick out instead.
func _is_light() -> bool:
	return me.power < 0.8


func _try_tackle(target: Athlete, think: bool) -> bool:
	if me.tackle_cd > 0.0 or not target.can_be_hit():
		return false
	if me.defence == "swipe":
		return _try_swipe(target, think)
	if me.defence == "shoulder" and target.has_ball:
		return _try_shoulder(target, think)
	var lead := target.center() + target.vel * 0.12 - me.center()
	var d := lead.length()
	var reach := me.radius() + target.radius() + Match.TACKLE_REACH + Athlete.TACKLE_SPEED * Athlete.TACKLE_TIME * 0.55
	if not me.grounded:
		reach = me.radius() + target.radius() + Match.TACKLE_REACH + 1.6
	if me.aoe_tackle:
		reach = Match.TACKLE_AOE_R + 0.8
	if d > reach or not think:
		return false
	var dir := _flat(lead).normalized()
	# What the hit would come to with the lunge this tackle would make.
	var saved := me.vel
	var lunge := me.lunge_speed(dir)
	me.vel = Vector3(dir.x, 0, dir.z) * lunge
	var impact := Match.hit_impact(me, target, dir)
	if me.aoe_tackle:
		impact = maxf(impact, Match.AOE_SHARE * lunge * sqrt(me.power / target.power))
	var hard := impact >= Match.HARD_HIT
	me.vel = saved
	# Skilled bots don't throw a tackle that will only bump (they run up and come in square instead), except a
	# carrier right on top of them, whom a bump still slows.
	if not hard:
		var worth := target.has_ball and d < 1.6 and rng.randf() < 0.4
		if not worth:
			return false
	me.intent.move = dir
	me.intent.tackle = true
	return true


## Where to aim at a carrier's ball a moment from now, a little off by skill.
func _at_ball(target: Athlete, ahead: float) -> Vector3:
	var lead := m.held_ball(target) + target.vel * ahead - me.center()
	var dir := _flat(lead).normalized()
	return dir.rotated(Vector3.UP, deg_to_rad(rng.randfn(0.0, 6.0 + 30.0 * (1.0 - skill))))


## The medium's shoulder at a carrier: thrown at the ball when it's on my side (that knocks it loose); from the far
## side only now and then, right on top of them (a hard bump still breaks a wind-up).
func _try_shoulder(target: Athlete, think: bool) -> bool:
	var to_ball := m.held_ball(target) + target.vel * 0.12 - me.center()
	var d := to_ball.length()
	var reach := me.radius() + target.radius() + Match.TACKLE_REACH + Athlete.TACKLE_SPEED * Athlete.TACKLE_TIME * 0.55
	if not me.grounded:
		reach = me.radius() + target.radius() + Match.TACKLE_REACH + 1.6
	if d > reach or not think or rng.randf() > 0.35 + 0.4 * skill:
		return false
	var dir := _at_ball(target, 0.12)
	if not m.ball_exposed(me, target, dir, Match.SHOULDER_BEHIND) and not (d < 1.8 and rng.randf() < 0.3):
		return false
	me.intent.move = dir
	me.intent.tackle = true
	return true


## The light's swipe: only at a carrier, only with the ball in reach (with the swipe's step) on my side.
func _try_swipe(target: Athlete, think: bool) -> bool:
	if not target.has_ball or not think:
		return false
	var d := (m.held_ball(target) + target.vel * 0.1 - me.center()).length()
	var step := clampf(_flat(me.vel).length() + Athlete.SWIPE_KICK, Athlete.SWIPE_MIN, Athlete.SWIPE_MAX) \
			* Athlete.SWIPE_TIME * 0.8
	if d > Match.SWIPE_REACH + step or rng.randf() > 0.2 + 0.35 * skill:
		return false
	# Chasing from well behind, mostly keep running with them (a swipe that misses loses the chase).
	var rel := _flat(me.pos - target.pos)
	if rel.length() > 0.1 and rel.normalized().dot(_flat(target.facing).normalized()) < -0.5 and rng.randf() > 0.3 * skill:
		return false
	var dir := _at_ball(target, 0.1)
	if not m.ball_exposed(me, target, dir):
		return false
	me.intent.move = dir
	me.intent.tackle = true
	return true


## Where a defender should run at a carrier: the medium and the light come round to the ball's side.
func _chase_spot(carrier: Athlete, lead_t: float) -> Vector3:
	var spot := carrier.pos + _flat(carrier.vel) * lead_t
	if me.defence != "tackle" and carrier.has_ball:
		var gap := _flat(carrier.pos - me.pos).length()
		spot += _flat(carrier.right()).normalized() * carrier.ball_side * clampf(gap * 0.3, 0.6, 2.0)
	return spot


# --- with the ball ---

## The class's melee move on a defender close by. Returns true if it went.
func _melee_out(side: int, opps: Array[Athlete], hoop: Vector3) -> bool:
	var to_goal := _flat(hoop - me.pos).normalized()
	for o in opps:
		var rel := _flat(me.center() - o.center())
		var d := rel.length()
		if d < 0.01:
			continue
		var lunging := o.lunging() and o.vel.dot(rel / d) > 4.0 and d < 3.4
		var ahead := (-rel / d).dot(to_goal)
		match me.offence:
			"dash":
				# Past one lunging at me, or one close in front: a burst diagonally past them, forward.
				if (lunging and rng.randf() < 0.3 + 0.6 * skill) or (d < 3.0 and ahead > 0.5 and rng.randf() < 0.15 + 0.25 * skill):
					var past := Vector3(-rel.z, 0, rel.x).normalized()
					if past.dot(to_goal) < 0.0 or (absf(past.dot(to_goal)) < 0.2 and side_pref < 0.0):
						past = -past
					me.intent.move = (past + to_goal * 0.8).normalized()
					me.intent.tackle = true
					return true
			"spin":
				# One coming at my ball: spin, so the ball goes to the other hand, and swing away from them.
				if (lunging or d < 2.6) and m.ball_exposed(o, me, rel / d) and rng.randf() < 0.3 + 0.6 * skill:
					var away := rel / d
					me.intent.move = (away + to_goal).normalized() if (away + to_goal).length() > 0.1 else to_goal
					me.intent.tackle = true
					return true
			"truck":
				# One in the way, ahead on my line: head down and through.
				if me.grounded and d < 4.5 and d > 1.0 and ahead > 0.85 and not _on_ramp(side) \
						and rng.randf() < 0.25 + 0.5 * skill:
					me.intent.move = to_goal
					me.intent.tackle = true
					return true
	return false


## A chaser coming at my ball side (lunging, or closing fast): the heavy trucks (head down for the hole: it can't be
## stripped while it runs, and bumps them aside), the medium dashes clear (it can't be stolen from mid-dash). Not up
## the steep part of the ramp, and not a heavy in a paint (nobody gets the ball off him there).
func _shake_chaser(side: int, opps: Array[Athlete], hoop: Vector3) -> bool:
	if me.offence != "truck" and me.offence != "dash":
		return false
	if not me.grounded or _anchored(me) or (Arena.on_mound(me.pos.x, me.pos.z) and Arena.mound_r(me.pos.x, me.pos.z) < 5.0):
		return false
	for o in opps:
		var rel := _flat(me.center() - o.center())
		var d := rel.length()
		if d < 0.01 or d > 4.2:
			continue
		var closing := _flat(o.vel - me.vel).dot(rel / d)
		if not (o.lunging() or (closing > 2.0 and d < 3.6)):
			continue
		if not m.ball_exposed(o, me, rel / d, Match.SHOULDER_BEHIND) or rng.randf() > 0.35 + 0.55 * skill:
			continue
		var dir := _flat(hoop - me.pos).normalized()
		if _hole_d(me.pos, side) > 30.0 or me.offence == "dash":
			# Away from them and on up the court (a dash goes nearly straight: not back into them).
			dir = (rel / d + dir).normalized()
		me.intent.move = dir
		me.intent.tackle = true
		return true
	return false


## How keen (per think) this carrier is to go up the ramp for a dunk rather than shoot or pass.
func _drive_chance(side: int, hd: float, reach: float, lane_clear: bool, rim_guard: Athlete) -> float:
	var in_range := hd < reach * 0.85
	if _is_light():
		# A light at the rim with a heavy there gets swatted: hardly ever (now and then at low skill). With nobody
		# home it still mostly pulls up or moves it on: speed, passing and range are its game.
		if rim_guard != null:
			return 0.15 * (1.0 - skill)
		return 0.5 * _position_drive(side, hd, in_range, lane_clear, rim_guard)
	return _position_drive(side, hd, in_range, lane_clear, rim_guard)


## An anchored heavy of theirs on my line to the hole: he swats a dunk (a medium's if he jumps for it).
func _on_my_line(rim_guard: Athlete, side: int) -> bool:
	return rim_guard != null and _seg_dist(rim_guard.pos, me.pos, Arena.hole_center(side)) < 3.8


func _position_drive(side: int, hd: float, in_range: bool, lane_clear: bool, rim_guard: Athlete) -> float:
	match position:
		"wing":
			# The slasher: in its range it picks the drive or the open shot (best arm); out of it, it drives. A heavy
			# home on its line: mostly the shot or the pass instead (now and then round him); one in the way: dash past.
			if hd > 27.0 or (not in_range and hd > Match.arm_reach(me.arm, me.throw_point().y) * 0.92):
				return 0.85 if hd < 27.0 else 0.0
			if _on_my_line(rim_guard, side):
				return 0.2
			if lane_clear or rim_guard != null:
				return 0.6
			return 0.4 if me.offence == "dash" else 0.15
		"centre":
			# From the edge of the paint with a lane: a run up (from the post itself there's no run-up: shoot).
			if hd > Arena.FOOT_R + 1.5 and hd < 17.0 and lane_clear and rim_guard == null:
				return 0.35
			return 0.0
		_:
			# The guard pulls up or moves it on more than it goes in (a light most of all).
			if hd < 24.0 and lane_clear:
				return 0.2 if in_range else 0.6
			return 0.0


## Where a dunk run aims: straight at the hole and on past it, or round a heavy guarding it (in from the side away from
## them, then up).
func _drive_goal(side: int, hoop: Vector3, rim_guard: Athlete) -> Vector3:
	var straight := hoop + _flat(hoop - me.pos).normalized() * 5.0
	if rim_guard == null or _on_ramp(side) or _hole_d(me.pos, side) < Arena.FOOT_R + 2.5:
		return straight
	if _seg_dist(rim_guard.pos, me.pos, hoop) > 3.5:
		return straight
	var mine := _ang_of(me.pos, side)
	var theirs := _ang_of(rim_guard.pos, side)
	var away := signf(mine - theirs) if absf(mine - theirs) > 0.05 else side_pref
	return _round_hole(side, theirs + away * 1.2, Arena.FOOT_R + 2.0)


## Whether to take off now for a long jet dunk: a jetter with JET ready, on the flat or the foot of the ramp at its
## take-off distance, sprinting nearly straight at the hole, and no anchored heavy waiting on that line (a medium's
## dunk is swatted by a heavy who jumps for it).
func _long_jet_ok(side: int, hoop: Vector3, hd: float, rim_guard: Athlete) -> bool:
	if me.ability != "jet" or me.ability_cd > 0.0 or me.jet_used or not me.grounded or jet_from <= 0.0:
		return false
	if hd > jet_from or hd < jet_from - 1.5:
		return false
	var at := _flat(hoop - me.pos) / hd
	var v := _flat(me.vel)
	if v.dot(at) < 7.5 or v.normalized().dot(at) < 0.96:
		return false
	if rim_guard != null and _seg_dist(rim_guard.pos, me.pos, hoop) < 3.8:
		return false
	return true


func _pass_to(t: Athlete) -> void:
	me.intent.pass_dir = _flat(t.pos - me.pos)
	me.intent.pass_ball = true


func _carry(side: int, think: bool, keep_shoot: bool) -> void:
	var it := me.intent
	var hoop := Arena.hole_center(side)
	var to_hoop := _flat(hoop - me.pos)
	var hd := to_hoop.length()
	var opps := _opponents()
	var threat := _nearest(opps, me.pos)
	var threat_d := _flat(threat.pos - me.pos).length() if threat != null else 99.0
	# In the air: dunk when it can start. On a long jet dunk, JET at its moment after take-off; off the lip, the medium
	# jets closer if short.
	if not me.grounded:
		it.move = _flat(hoop - me.pos).normalized() * (1.0 if jet_at > 0.0 else 0.5)
		if m.can_dunk(me):
			it.shoot = true
		elif keep_shoot and me.charge >= 0.0:
			it.shoot = me.charge < release_at
		elif me.ability == "jet" and not me.jet_used and me.ability_cd <= 0.0:
			if jet_at > 0.0:
				it.ability = me.air_time >= jet_at
			elif hd < 7.0 and me.vel.y < 1.0:
				it.ability = true
				it.move = _flat(hoop - me.pos).normalized()
		return
	jet_at = 0.0
	# Up on the deck with the ball: jump and slam it in.
	if Arena.on_deck(me.pos.x, me.pos.z) and signf(me.pos.z) == side:
		it.move = _flat(hoop - me.pos).normalized() * (0.6 if hd > 2.2 else 0.0)
		it.jump = think and hd < 3.0
		return
	# Mid-throw: let go at the chosen moment, or early if someone is about to hit.
	if me.charge >= 0.0:
		it.shoot = me.charge < release_at and (threat_d > 1.8 or _anchored(me))
		_go(hoop, false)
		return
	# Crusher: blow apart a crowd.
	if think and me.ability == "slam" and me.ability_cd <= 0.0:
		var close := 0
		for o in opps:
			if _flat(o.pos - me.pos).length() < Match.SLAM_HARD_R - 0.2 and o.grounded:
				close += 1
		if close >= 2 and threat_d < 2.0:
			it.ability = true
			return
	# The heavy trucks, the medium dashes, away from a chaser at the ball.
	if think and me.tackle_cd <= 0.0 and _shake_chaser(side, opps, hoop):
		return
	# The class's melee move past (or through) a defender close by.
	if think and me.tackle_cd <= 0.0 and _melee_out(side, opps, hoop):
		return
	# A person on my team calling for it: give it to them if the lane is open enough and they're in reach.
	if think:
		for t in _mates():
			if t.call_t > 0.0 and not t.is_down():
				var dist := _flat(t.pos - me.pos).length()
				var lane := 99.0
				for o in opps:
					lane = minf(lane, _seg_dist(o.pos, me.pos, t.pos))
				if dist > 2.5 and dist < _pass_range() and lane > 1.2:
					_pass_to(t)
					t.call_t = 0.0
					return
	var reach := Match.arm_reach(me.arm, me.throw_point().y)
	var rim_guard := _rim_guard(side)
	# The centre doesn't bring it up: out to a guard or wing in the back court.
	if think and position == "centre" and hd > 30.0 and rng.randf() < 0.4 + 0.5 * skill:
		var o := _open_mate(side, 1.0)
		if o != null:
			_pass_to(o)
			return
	# The guard runs the offence: the cutter or the post first, quickly; held a moment, to whoever is open.
	if think and position == "guard" and hd < 34.0 and rng.randf() < 0.3 + 0.4 * skill:
		var t := _playmaker_target(side)
		if t == null and hold_t > 1.2 and rng.randf() < 0.4:
			t = _open_mate(side)
		if t != null:
			_pass_to(t)
			return
	var lane_clear := true
	for o in opps:
		# The wing goes round a heavy at the rim rather than calling the drive off for it.
		if position == "wing" and o == rim_guard and not _is_light():
			continue
		if _seg_dist(o.pos, me.pos, Vector3(0, 0, hoop.z)) < (2.2 if position == "wing" else 3.0) \
				and (o.pos.z - me.pos.z) * side > -1.0:
			lane_clear = false
	if think:
		var committed := going_for_dunk and _on_ramp(side) and _flat(me.vel).dot(to_hoop / maxf(hd, 0.01)) > 3.0
		# The slasher sticks with a drive once it's started (a heavy at home is gone round, one in the way dashed past).
		committed = committed or (going_for_dunk and position == "wing" and hd < 27.0 and not (_is_light() and rim_guard != null)
				and not (_on_my_line(rim_guard, side) and hd < PAINT_R + 4.0 and not _on_ramp(side)))
		if not committed:
			var was := going_for_dunk
			going_for_dunk = rng.randf() < _drive_chance(side, hd, reach, lane_clear, rim_guard)
			if going_for_dunk and not was:
				# A long jet dunk's take-off: further out the better the bot (12 m is the edge; 8-11 is safe).
				jet_from = rng.randf_range(lerpf(7.5, 9.0, skill), lerpf(9.0, 10.8, skill))
	if think and not going_for_dunk:
		var max_range := reach * lerpf(0.7, 0.92, skill)
		var spread := m.shot_spread(me, 1.0)
		var room := 3.0
		var quick := 0.82
		if position == "guard":
			room = 2.0      # quick hands: gets it off with a defender closer
			quick = 0.62
		if position == "centre" and hd < PAINT_R + 1.0:
			room = 0.0 if _anchored(me) else 1.6    # in the post: a quick turn and a short shot (a heavy there can't be stripped)
			quick = 0.5
		# Shots from the lower ramp (the paint) are fine; not from up the steep part. A light pulls up from out of the
		# paint's middle (8 m or more) rather than lay it in.
		var footing := not Arena.on_mound(me.pos.x, me.pos.z) or Arena.mound_r(me.pos.x, me.pos.z) > 5.0
		var min_d := 7.5 if _is_light() else 4.5
		if hold_t > 3.0:
			# Held up too long: settle for a contested shot (and closer in), then for any shot in range.
			room = minf(room, 1.2 if hold_t < 5.0 else 0.0)
			min_d = 4.5
			spread = minf(spread, 0.7)
		if hd > min_d and hd < max_range and threat_d > room and spread < 0.75 + 0.3 * (1.0 - skill) and footing:
			it.shoot = true
			release_at = clampf(quick + rng.randfn(0.0, 0.16 * (1.0 - skill) + 0.03), 0.3, 1.3)
			return
	# Out of my range: move it on to someone open further up, or to someone who can shoot from where they are.
	if think and hd > reach * 0.9 and rng.randf() < 0.25 + 0.4 * skill:
		var fwd := _forward_mate(side)
		if fwd != null:
			_pass_to(fwd)
			return
	# Under pressure: to whoever is open (a slasher on its way to the rim keeps going: it has the dash).
	var driving := position == "wing" and (going_for_dunk or hd < 27.0) and (me.tackle_cd <= 0.0 or threat_d > 2.5)
	if think and threat_d < 4.0 + 2.0 * skill and not driving:
		var mate := _open_mate(side)
		if mate != null and rng.randf() < 0.45 + 0.5 * skill:
			_pass_to(mate)
			return
	# A light with a heavy at the rim: kick it out rather than go in.
	if think and _is_light() and rim_guard != null and hd < PAINT_R + 3.0 and rng.randf() < 0.3 + 0.5 * skill:
		var out := _open_mate(side)
		if out != null:
			_pass_to(out)
			return
	# The medium's long dunk: sprinting straight at the hole with the lane open, take off 8-11 m out and JET in the air.
	if going_for_dunk and _long_jet_ok(side, hoop, hd, rim_guard):
		it.move = to_hoop / hd
		it.sprint = true
		it.jump = true
		jet_at = clampf(0.4 + rng.randfn(0.0, 0.02 + 0.06 * (1.0 - skill)), 0.3, 0.5)
		doing = "jet_dunk"
		return
	# Run: at the ramp under the ring when going for a dunk, otherwise to my spot (the centre to the post, the others
	# to the top, in range), around defenders. (A dunk run goes straight up the mound at the hole and on past it, from
	# whichever side you're on.)
	var goal := Vector3(hoop.x, 0, side * (Arena.HALF_LEN - 6.0))
	if going_for_dunk:
		goal = _drive_goal(side, hoop, rim_guard)
	elif position == "centre":
		goal = _round_hole(side, _ang_of(me.pos, side), POST_R)
	elif position == "guard" and hd < 24.0:
		# Round the arc in my range, never standing still with it (a still ball is an easy steal).
		var r_g := clampf(reach * 0.75, 9.0, 16.0)
		var a_g := _ang_of(me.pos, side)
		if absf(a_g) > 0.9:
			side_pref = -signf(a_g)
		goal = _round_hole(side, a_g + side_pref * 0.6, r_g)
	var dir := _flat(goal - me.pos).normalized()
	if not _on_ramp(side):
		for o in opps:
			var away := _flat(me.pos - o.pos)
			var d := away.length()
			if d < 7.0 and d > 0.01 and (o.pos.z - me.pos.z) * side > -1.5:
				dir += away / d * (7.0 - d) / 7.0 * 1.3
	var gd := _flat(goal - me.pos).length()
	it.move = dir.normalized() * (clampf(gd / 2.0, 0.0, 1.0) if not going_for_dunk and position == "centre" else 1.0)
	it.sprint = (me.stamina > 0.2 or going_for_dunk) and (going_for_dunk or gd > 3.0)
	if think and me.ability == "boost" and me.ability_cd <= 0.0 and not _on_ramp(side):
		# Into a dunk run, or (quick handles) away from a defender on me in the open court.
		var shake := threat_d < 3.5 and hd > 24.0 and rng.randf() < 0.3 + 0.5 * skill
		if (going_for_dunk and hd < 22.0) or shake:
			it.ability = true


func _open_mate(side: int, outlet: float = 0.0) -> Athlete:
	var best: Athlete = null
	var best_sc := 0.5
	var opps := _opponents()
	for t in _mates():
		var dist := _flat(t.pos - me.pos).length()
		if dist < 4.0 or dist > _pass_range():
			continue
		var lane := 99.0
		for o in opps:
			lane = minf(lane, _seg_dist(o.pos, me.pos, t.pos))
		if lane < 1.8:
			continue
		var marked := m.open_space(t)
		var ahead := (t.pos.z - me.pos.z) * side
		var sc := minf(marked, 8.0) * 0.6 + minf(lane, 5.0) * 0.4 + ahead * 0.12 - dist * 0.04 + _target_bonus(t, side)
		if outlet > 0.0 and pos_of.get(t.id, "") != "centre":
			sc += outlet * (2.0 if pos_of.get(t.id, "") == "guard" else 1.0)   # the centre's outlet: the guard first
		if t.human:
			sc += 2.0   # people get the ball: it's their game
		if sc > best_sc:
			best_sc = sc
			best = t
	return best


## What a teammate is worth as a target for where they are in their position: a centre posted up and open (the entry
## pass), a wing cutting at the rim.
func _target_bonus(t: Athlete, side: int) -> float:
	var thd := _hole_d(t.pos, side)
	match pos_of.get(t.id, ""):
		"centre":
			if thd < PAINT_R and m.open_space(t) > 2.2:
				return 2.5
		"wing":
			var at_rim := _flat(Arena.hole_center(side) - t.pos).normalized()
			if thd < SLOT_R + 2.0 and m.open_space(t) > 2.5 and _flat(t.vel).dot(at_rim) > 3.0:
				return 2.5
			if thd < SLOT_R + 3.0 and m.open_space(t) > 4.0:
				return 1.5   # waiting in its slot, open: give it a run at the rim
			if thd < 30.0 and m.open_space(t) > 3.0 and thd < _hole_d(me.pos, side) - 3.0:
				return 1.0   # ahead of me and open: let it attack
	return 0.0


## The guard's look: a posted-up centre or a cutting wing, open and in reach, with a clear lane.
func _playmaker_target(side: int) -> Athlete:
	var best: Athlete = null
	var best_sc := 0.0
	var opps := _opponents()
	for t in _mates():
		var bonus := _target_bonus(t, side)
		if bonus <= 0.0:
			continue
		var dist := _flat(t.pos - me.pos).length()
		if dist < 4.0 or dist > _pass_range():
			continue
		var lane := 99.0
		for o in opps:
			lane = minf(lane, _seg_dist(o.pos, me.pos, t.pos))
		if lane < 1.8:
			continue
		var sc := bonus + minf(m.open_space(t), 6.0) * 0.3 + minf(lane, 4.0) * 0.2 + (2.0 if t.human else 0.0)
		if sc > best_sc:
			best_sc = sc
			best = t
	return best


## How far I can pass on a flat-ish lob without it dying short. A pass's speed cap is the arm times the robot's pass
## pace (the light's passes fly faster; read by name, 1 where the rules have no pass pace).
func _pass_range() -> float:
	var pp = me.get("pass_pace")
	var v := me.arm * (float(pp) if pp != null else 1.0)
	return v * v / Ball.GRAVITY * 0.85


## An open teammate worth passing to when I'm out of range: well ahead of me, or already in their own range.
func _forward_mate(side: int) -> Athlete:
	var best: Athlete = null
	var best_sc := 0.0
	var opps := _opponents()
	var hoop := Arena.hole_center(side)
	var my_hd := _flat(hoop - me.pos).length()
	for t in _mates():
		if t.is_down() or not t.grounded:
			continue
		var dist := _flat(t.pos - me.pos).length()
		if dist < 5.0 or dist > _pass_range():
			continue
		var lane := 99.0
		for o in opps:
			lane = minf(lane, _seg_dist(o.pos, me.pos, t.pos))
		if lane < 2.0 or m.open_space(t) < 3.5:
			continue
		var their_hd := _flat(hoop - t.pos).length()
		var gain := my_hd - their_hd
		var in_range := their_hd < Match.arm_reach(t.arm, t.throw_point().y) * 0.85
		if gain < 4.0 and not in_range:
			continue
		var sc := gain * 0.2 + (3.0 if in_range else 0.0) + minf(m.open_space(t), 8.0) * 0.3 + (2.0 if t.human else 0.0) \
				+ _target_bonus(t, side)
		if sc > best_sc:
			best_sc = sc
			best = t
	return best


# --- teammate has it ---

func _support(side: int, carrier: Athlete, think: bool) -> void:
	# Flatten whoever is closing in on the carrier (the centre and the wing only when they're right there: they have a
	# post to hold or a cut to make).
	var help_r := 6.0 if position == "guard" else 4.0
	for o in _opponents():
		var to_carrier := _flat(carrier.pos - o.pos).length()
		var to_me := _flat(o.pos - me.pos).length()
		if to_carrier < 4.5 and to_me < help_r and to_me < to_carrier + 2.0:
			doing = "screen"
			if _try_tackle(o, think and rng.randf() < 0.5):
				return
			_go(o.pos + o.vel * 0.3, true)
			return
	var chd := _hole_d(carrier.pos, side)
	if position == "centre":
		doing = "post"
		_post_up(side, carrier, think)
		return
	if chd > 30.0:
		doing = "spread"
		_spread(side, carrier)
		return
	var ball_ang := _ang_of(carrier.pos, side)
	var hd := _hole_d(me.pos, side)
	if position == "wing":
		# The weak-side slot, then a cut at the rim (the carrier's first look); back out to the slot after.
		var weak := -signf(ball_ang) if absf(ball_ang) > 0.15 else side_pref
		var slot := _round_hole(side, weak * 0.55, SLOT_R)
		if think:
			if cutting and hd < Arena.FOOT_R + 1.0:
				cutting = false
			elif not cutting and _flat(slot - me.pos).length() < 3.0 and rng.randf() < 0.2 + 0.3 * skill:
				cutting = true
		doing = "cut" if cutting else "slot"
		if cutting:
			_go(_round_hole(side, _ang_of(me.pos, side) * 0.7, Arena.FOOT_R), true, 0.3)
		else:
			_go(slot, _flat(slot - me.pos).length() > 5.0)
		return
	# Guard: the kick-out spot, in my own range: beside a posted centre with the ball, else the top opposite the wing.
	var r := clampf(Match.arm_reach(me.arm, me.throw_point().y) * 0.8, 9.0, 16.0)
	var ang := -signf(ball_ang) * 0.35 if absf(ball_ang) > 0.15 else -side_pref * 0.35
	if pos_of.get(carrier.id, "") == "centre" and chd < PAINT_R + 3.0:
		ang = ball_ang + (0.7 if ball_ang <= 0.0 else -0.7)
	var spot := _round_hole(side, ang, r)
	doing = "kickout"
	_go(spot, _flat(spot - me.pos).length() > 6.0)


## The old open-court spread: across the width and ahead of the carrier (a pass across beats a defender in the middle).
func _spread(side: int, carrier: Athlete) -> void:
	var idx := 0
	for t in _mates():
		if t != carrier and t.id < me.id:
			idx += 1
	var lateral := (-1.0 if idx == 0 else 1.0) * 11.0
	if absf(carrier.pos.x) > 7.0:
		lateral = -signf(carrier.pos.x) * (7.0 + idx * 7.0)
	var spot := carrier.pos + Vector3(lateral, 0, side * (7.0 + idx * 4.0))
	spot = _on_pitch(spot, 1.5)
	_go(spot, _flat(spot - me.pos).length() > 6.0)


## The centre without the ball on offence: to their paint once the ball is over halfway (it's slow: until then it
## goes up with the play, an option ahead of the carrier and still near home), and get open there, on the side of the
## ball or round from a defender.
func _post_up(side: int, carrier: Athlete, think: bool) -> void:
	var chd := _hole_d(carrier.pos, side)
	if chd > TRAIL_D:
		# Our end still: up with the play as an option ahead of the carrier, never far from home.
		doing = "trail"
		_spread(side, carrier)
		return
	var ball_ang := _ang_of(carrier.pos, side)
	if think:
		var best := post_ang
		var best_sc := -INF
		for k in [-0.75, 0.0, 0.75]:
			var a := clampf(ball_ang * 0.6 + k, -ANG_MAX, ANG_MAX)
			var p := _round_hole(side, a, POST_R)
			var open := 99.0
			for o in _opponents():
				open = minf(open, _flat(o.pos - p).length())
			var sc := minf(open, 5.0) - absf(k) * 0.8 - absf(a - post_ang) * 0.6
			if sc > best_sc:
				best_sc = sc
				best = a
		post_ang = best
	var spot := _round_hole(side, post_ang, POST_R)
	_go(spot, _flat(spot - me.pos).length() > 4.0, 0.8)


# --- they have it ---

## Go at the carrier and hit it: a little ahead to come at it from the side (the ball's side for a shoulder or swipe),
## the ability when it fits, a jump at a flier.
func _chase_carrier(carrier: Athlete, think: bool) -> void:
	if doing == "":
		doing = "on_ball"
	if _try_tackle(carrier, think):
		return
	var gap := _flat(carrier.pos - me.pos).length()
	if think and me.ability_cd <= 0.0:
		if me.ability == "boost" and gap > 7.0:
			me.intent.ability = true
		elif me.ability == "slam" and gap < Match.SLAM_HARD_R - 0.2 and carrier.grounded and me.grounded \
				and me.tackle_cd > 0.0:
			me.intent.ability = true
			return
		elif me.ability == "jet" and not carrier.grounded and gap < 6.0 and carrier.pos.y > me.pos.y + 1.5:
			me.intent.ability = true
			me.intent.move = _flat(carrier.pos - me.pos).normalized()
			return
	if not carrier.grounded and me.grounded and gap < 4.0 and carrier.pos.y > me.pos.y + 1.0:
		me.intent.jump = think
	var lead_t := clampf(gap / 14.0, 0.0, 0.6)
	_go(_chase_spot(carrier, lead_t), true, 0.5)


func _defend(side: int, carrier: Athlete, think: bool) -> void:
	var own := -side
	if position == "centre":
		_defend_rim(side, carrier, think)
		return
	var cd := _hole_d(carrier.pos, own)
	# Wing and guard: one takes the carrier, the other sits in the passing lane. The guard is keener on the ball.
	var my_d := _flat(carrier.pos - me.pos).length() - (2.5 if position == "guard" else 0.0)
	var on_ball := true
	var home_centre := false
	for t in _mates():
		var tp: String = pos_of.get(t.id, "")
		if tp == "centre":
			home_centre = _hole_d(t.pos, own) < PAINT_R and not t.is_down()
			continue
		var td := _flat(carrier.pos - t.pos).length() - (2.5 if tp == "guard" else 0.0)
		if td < my_d or (absf(td - my_d) < 0.01 and t.id < me.id):
			on_ball = false
	# Near our hole with nobody home to protect it, both go.
	if on_ball or (cd < PAINT_R + 3.0 and not home_centre):
		var gap := _flat(carrier.pos - me.pos).length()
		if on_ball and cd > PICKUP_D and gap > 2.5:
			# Still in their end: no full-court press. Pick it up in front of the carrier, on the way to our hole, and
			# only go for the ball if they bring it right at me.
			doing = "contain"
			var in_front := carrier.pos + _flat(Arena.hole_center(own) - carrier.pos).normalized() * 5.5
			_go(_on_pitch(in_front), true, 0.6)
			return
		_chase_carrier(carrier, think)
		return
	# The lane to their most dangerous receiver (nearest our hole), nearer the carrier for the guard.
	var danger: Athlete = null
	var dz := INF
	for o in _opponents():
		if o == carrier:
			continue
		var zz := _hole_d(o.pos, own)
		if zz < dz:
			dz = zz
			danger = o
	if danger == null:
		_chase_carrier(carrier, think)
		return
	doing = "lane"
	if _flat(danger.pos - me.pos).length() < 3.0 and _try_tackle(danger, think and rng.randf() < 0.25):
		return
	var k := 0.45 if position == "guard" else 0.7
	_go(_on_pitch(carrier.pos.lerp(danger.pos, k)), true)


## The centre on defence: home up the mound in our paint, between the hole and the danger, where a heavy reaches a
## dunker; meets whoever brings the ball close, jumps as a flier comes in (a medium's or heavy's dunk is only swatted
## by a heavy in the air), and leans on anyone camped by the hole. It doesn't chase out of the paint.
func _defend_rim(side: int, carrier: Athlete, think: bool) -> void:
	var own := -side
	var cd := _hole_d(carrier.pos, own)
	var gap := _flat(carrier.pos - me.pos).length()
	var my_hd := _hole_d(me.pos, own)
	if not carrier.grounded and gap < 7.0 and cd < PAINT_R:
		# A flier at our rim: up to meet it (a medium's or heavy's dunk is only swatted by a heavy in the air), and hit
		# it if it's in reach.
		doing = "swat"
		if _try_tackle(carrier, think):
			return
		if me.grounded and (gap < 5.0 or carrier.state == Athlete.State.DUNK):
			me.intent.jump = true
		var mid := _round_hole(own, _ang_of(carrier.pos, own), HOME_R)
		_go(mid, false, 0.4)
		return
	var shooting := carrier.charge >= 0.0 and gap < 6.5
	if (cd < PAINT_R and gap < 5.5 and my_hd < PAINT_R) or gap < 3.0 or shooting:
		doing = "contest"
		_chase_carrier(carrier, think)
		return
	# Anyone of theirs camped by our hole: lean on them. The danger to stand in front of is the carrier, or a receiver
	# in our paint while the carrier is out on the court.
	var threat := carrier
	var td := cd
	for o in _opponents():
		if o == carrier:
			continue
		var od := _hole_d(o.pos, own)
		if od < PAINT_R and _flat(o.pos - me.pos).length() < 3.2 and _try_tackle(o, think and rng.randf() < 0.3):
			doing = "lean"
			return
		if od < PAINT_R and cd > PAINT_R + 6.0 and od < td:
			threat = o
			td = od
	# Home: between the hole and the danger, nearer the hole the closer it is.
	var r := clampf(lerpf(HOME_R - 0.5, HOME_R + 0.5, (td - 8.0) / 25.0), HOME_R - 0.5, HOME_R + 0.5)
	var spot := _round_hole(own, _ang_of(threat.pos, own), r)
	doing = "home"
	_go(spot, _flat(spot - me.pos).length() > 4.0, 0.6)


# --- the tip-off ---

## How long a sprint to p takes from how a is moving now: speeding up at its own rate to its own top speed.
static func sprint_eta(a: Athlete, p: Vector3) -> float:
	var to := Vector3(p.x - a.pos.x, 0, p.z - a.pos.z)
	var d := to.length()
	if d < 0.01:
		return 0.0
	var top := Athlete.SPRINT_SPEED * a.sprint_mult * a.speed_mult
	var acc := Athlete.ACCEL * a.accel_mult
	var v0 := clampf(Vector3(a.vel.x, 0, a.vel.z).dot(to / d), 0.0, top)
	var d_acc := (top * top - v0 * v0) / (2.0 * acc)
	if d <= d_acc:
		return (sqrt(v0 * v0 + 2.0 * acc * d) - v0) / acc
	return (top - v0) / acc + (d - d_acc) / top


## Seconds until the loose ball, falling, is down to height y (INF if it never gets that low on this flight).
func _ball_time_to(y: float) -> float:
	var b := m.ball
	var g := Ball.GRAVITY
	var disc := b.vel.y * b.vel.y + 2.0 * g * (b.pos.y - y)
	if disc < 0.0:
		return INF
	return maxf((b.vel.y + sqrt(disc)) / g, 0.0)


## The opening drop. Decided once, at the drop, the same way by every bot on a team: the two who'd get under it
## soonest go in (a person on the team counts as one of them: people always might), the other hangs back between the
## ball and our hole, ready to defend or take a pass. The first goer runs to the spot under the ball and jumps to
## meet it at the top of the jump; the second comes in beside it, ready for whoever catches it. Anyone of theirs
## standing under it as it arrives gets hit.
func _tipoff(side: int, think: bool) -> void:
	var land := m.drop_spot()
	if tip_plan < 0:
		var team: Array[Athlete] = []
		for o in m.athletes:
			if o.team == me.team:
				team.append(o)
		team.sort_custom(func(a, b):
			if a.human != b.human:
				return a.human
			var ea := sprint_eta(a, land)
			var eb := sprint_eta(b, land)
			return ea < eb if absf(ea - eb) > 0.0001 else a.id < b.id)
		tip_plan = team.find(me)
		tip_err = rng.randfn(0.0, lerpf(0.16, 0.04, skill))
	if tip_plan >= 2:
		_go(Vector3(clampf(me.pos.x * 0.5, -6.0, 6.0), 0, land.z - side * 9.0), false)
		return
	var ball_t := _ball_time_to(Arena.ground_y(land.x, land.z) + 3.0)
	for o in _opponents():
		if ball_t < 0.35 and _flat(o.pos - land).length() < 1.8 and _flat(o.pos - me.pos).length() < 4.0:
			if _try_tackle(o, think and rng.randf() < 0.6):
				return
	var spot := land
	if tip_plan == 1:
		# Beside the first goer, on our side of the ball: close enough to jump for it too, or hit whoever gets it.
		spot = land + Vector3(side_pref * 0.8, 0, -side * 1.0)
	_go(spot, true, 0.4)
	if not me.grounded:
		return
	# Jump so the top of the jump meets the ball: up to the apex takes v / g, and at the apex the hands are this high.
	var jv := Athlete.JUMP_V * me.jump_mult
	var apex_t := jv / Athlete.GRAVITY
	var reach := me.pos.y + jv * jv / (2.0 * Athlete.GRAVITY) + me.height() + 0.3 + 0.8
	var meet_t := _ball_time_to(reach)
	var at_apex := me.pos + _flat(me.vel) * apex_t
	var under := _flat(at_apex - m.ball.pos).length() < 1.4 or _flat(me.pos - m.ball.pos).length() < 1.0
	if under and meet_t - apex_t <= tip_err:
		me.intent.jump = true


# --- loose ball ---

## Where the ball can next be reached: the first point on its path at catching height, or where it rolls.
func _ball_spot() -> Vector3:
	var b := m.ball
	var p := b.pos
	var v := b.vel
	if p.y < 2.2 and v.y <= 0.5:
		return p + _flat(v) * 0.25
	for i in 60:
		var t := 0.03
		v.y -= Ball.GRAVITY * t
		p += v * t
		if v.y < 0.0 and p.y < Arena.ground_y(p.x, p.z) + 1.8:
			break
	return p


func _loose(side: int, think: bool) -> void:
	var spot := _ball_spot()
	var mine := _mates()
	mine.append(me)
	# The centre goes for balls by either hole (rebounds) and leaves the open court to the others.
	var by_hole := minf(_hole_d(spot, 1), _hole_d(spot, -1)) < PAINT_R + 4.0
	var keyed := func(a: Athlete) -> float:
		var d := _flat(a.pos - spot).length()
		if pos_of.get(a.id, "") == "centre":
			d += -3.0 if by_hole else 4.0
		return d
	mine.sort_custom(func(a, b): return keyed.call(a) < keyed.call(b))
	var rank := mine.find(me)
	# Someone on the other team about to pick it up: hit them.
	for o in _opponents():
		if _flat(o.pos - spot).length() < 2.0 and _flat(o.pos - me.pos).length() < 4.0:
			if _try_tackle(o, think and rng.randf() < 0.6):
				return
	if rank <= 1:
		doing = "loose"
		_go(spot, true, 0.4)
		if m.ball.pos.y > 2.6 and m.ball.vel.y < 0.0 and _flat(m.ball.pos - me.pos).length() < 2.0 and me.grounded:
			me.intent.jump = think
		return
	var own := -side
	if position == "centre":
		var home := _round_hole(own, _ang_of(spot, own), HOME_R)
		doing = "home"
		_go(home, _flat(home - me.pos).length() > 8.0)
		return
	doing = "back"
	_go(Vector3(clampf(spot.x * 0.5, -9, 9), 0, own * (Arena.HALF_LEN - 4.0)), false)
