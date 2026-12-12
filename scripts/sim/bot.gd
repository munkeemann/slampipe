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
## Set plays (the playbook, from basketball and football): the carrier calls one by situation and the teammate it's
## built round plays its part (see "the playbook" below): the pick and roll (the centre runs at the handler's man and
## flattens him, then rolls to the rim), the alley-oop (a jetter cuts and takes off, the carrier lobs to where it'll
## be, it catches in the air and dunks), drive and kick (the light attacks the gap and passes to the man the help came
## off), and the go route (a teammate behind their defence streaks for the hole and gets a long lob). On defence the
## wing and guard help on a driver who has beaten his man (or with his man flattened: the switch).
## People call plays too (1-4 / the d-pad: Match.CALLS): the book answers each call with one of these, run by the bot
## teammates; it ends after CALL_LIVE s, when it has done its job, or when possession changes, and then the bots go
## back to calling their own (see "people's calls" below).

const PAINT_R := Match.PAINT_R  # m, flat from either hole's centre: the paint (Match.in_paint)
const POST_R := 7.5           # a centre posts up this far from the hole it attacks (just up the foot of the ramp)
const HOME_R := 4.0           # a centre waits at home this far from its own hole (3.5-4.5: nearer as the ball comes),
                              # up the mound between the hole and the ball: where a heavy reaches a dunker from
const SLOT_R := 15.0          # a wing waits this far out on the weak side, room for a run at the rim
const TRAIL_D := 42.0         # m: a centre goes up to post once our carrier is this close to their hole (over halfway)
const PICKUP_D := 45.0        # m: further than this from our hole, an on-ball defender picks the carrier up in front (no press)
const ANG_MAX := 1.35         # rad: spots round a hole stay within this of straight out (the mound backs onto the end glass)
const PLAYS := ["pnr", "oop", "kick", "bomb"]   # the playbook (see "the playbook" below)
const PLAY_GAP := 2.0         # s: after a play ends, the next one waits this long
const SCORE_WINDOW := 5.0     # s: a goal this soon after a play did its job (the ball kept) is credited to it
const PICK_TIME := 1.8        # s: a screener who hasn't knocked his man over by now rolls anyway
const ROLL_R := 6.0           # m from the hole: where the screener rolls to
const BLOCK_LOOK := 7.0       # m from our carrier: a defender in his way this close gets a lead block (Match.lead_blocks)
const BLOCK_GO := 4.5         # m: the nearest of us goes to block him if it's this near (the guard a bit further)
const BLOCK_DRIVE := 4.0      # m/s (at pace 1: x Athlete.pace): only for a carrier going forward this fast (a drive or a return)
const BLOCK_GAP := 3.0        # s: after one of us throws a lead block, the next of us waits this long (not all the time)
const BLOCK_SIZE := 0.8       # a bot blocks only a defender up to 1/this its power (the light only the light)
const BOMB_DONE_D := 36.0     # m from their hole: a bomb caught nearer than this is a completed go route
const BOMB_TIME := 2.5        # s: a go route not thrown to by now is off
const KICK_END := 7.5         # m from the hole: a drive that gets this far with no help is the driver's own (pull-up)
const KICK_PASS := 30.0       # m: the farthest kick-out (a pass out to the perimeter, however far a quick pass could go)
const CALL_PLAY := {"lob": "oop", "screen": "pnr", "spread": "kick", "long": "bomb"}   # a person's call -> the play
const CALL_LIVE := 5.0        # s: a called play is over after this long (longer while its pass is in the air)
const CALL_PICK := 2.6        # s: a called screen's screener rolls by now (it may have further to go)
const CUT_LOOK := 2.6         # s: how far ahead a cut is followed for its lob (cut_path)
const LOB_LOOK := 0.05        # s: a called lob's point is worked out again this often (cut_path: a millisecond or two)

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
var playbook := true           # calls set plays (see "the playbook"); off, it still plays its part in a teammate's
var jb_ball := -1.0            # jump balls: the pass (when it was thrown) jb_err was drawn for ...
var jb_err := 0.0              # ... and my jump's timing error on it (s, by skill: _jump_ball_jump)
var kick_seen := -INF          # the kickoff line-up this bot last set up for (when it began: Match.time - Ball.kick_t)
var kick_wait := 0.0           # the kicker: kick this long into the line-up
var kick_lane := 0.0           # the kicking team: the lane (x) it covers down, from its spot in the line-up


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
	book(m).bots[me.id] = m.time   # a bot plays this robot here (a person's call is answered by these)
	_book_tick()
	pos_of = team_positions(m, me.team)
	position = pos_of.get(me.id, "wing")
	hold_t = hold_t + dt if me.has_ball else 0.0
	var it := me.intent
	var keep_shoot := it.shoot
	it.clear()
	doing = ""
	if (m.phase == Match.Phase.KICKOFF and m.ball.kick != "set") or m.phase == Match.Phase.OVER:
		tip_plan = -1
		return
	if me.is_down() or me.state == Athlete.State.DUNK:
		return
	if me.lock_t > 0.0:
		_locked()   # tied up in a lead block (Match.lead_blocks): push
		return
	think_t -= dt
	var think := think_t <= 0.0
	if think:
		think_t = lerpf(0.3, 0.1, skill) + rng.randf_range(0.0, 0.08)
	var side := Match.attack_side(me.team)
	if _kick_part(side, think):
		return   # the kickoff after a score: lined up, the kick in the air, the return (see "the kickoff")
	if m.phase == Match.Phase.GOAL:
		if m.restart == "inbound" and _inbound_setup(side):
			return   # nobody's moved for the inbound: set up for it from here (see "the inbound chute")
		doing = "goal"
		_go(Vector3(me.pos.x * 0.5, 0, -side * 10.0), false)
		return
	var holder := m.ball.holder
	if m.ball.chute != "" and holder == null:
		_chute_part(side, think)   # the ball coming up out of the chute (see "the inbound chute")
		return
	if m.ball.tipoff and holder == null:
		doing = "tipoff"
		_tipoff(side, think)
		return
	if me.grounded and not me.has_ball:
		jet_at = 0.0
	if me.has_ball:
		doing = "carry"
		_carry(side, think, keep_shoot)
	elif _play_part(side):
		pass   # my part in our set play (its pass may be in the air)
	elif holder != null and holder.team == me.team:
		_support(side, holder, think)
	elif holder != null:
		if not _called_defence(side, holder, think):
			_defend(side, holder, think)
	elif not _called_loose(side, think):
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
	return _foes(me.team)


## Team t's opponents still up.
func _foes(t: int) -> Array[Athlete]:
	var out: Array[Athlete] = []
	for o in m.athletes:
		if o.team != t and not o.is_down():
			out.append(o)
	return out


func _mates() -> Array[Athlete]:
	var out: Array[Athlete] = []
	for o in m.athletes:
		# (Not one practice keeps out of play, Athlete.benched: it never catches; scripts/drill.gd's attacks.)
		if o.team == me.team and o != me and not o.is_down() and not o.benched:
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
	if me.tackle_cd > 0.0 or not target.can_be_hit() or m.shielded(target) or m.shielded(me):
		return false   # (shielded: the inbound's invincibility, or the chute's ring: no hit lands, none goes)
	if m.lead_blocks and m.blocking(me):
		return _try_block(target, think)   # our ball: the melee button is a lead block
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
		if not worth and m.sackable(target):
			worth = true   # winding up a throw: even a bump is a sack (Match.sacks)
		if not worth:
			return false
	me.intent.move = dir
	me.intent.tackle = true
	return true


## A lead block (Match.lead_blocks, our ball, not mine): lunge into him when the block's short lunge reaches (not a
## carrier, not one tied up already, not one much bigger than me (it'd hardly hold him); one of us blocking at a time,
## BLOCK_GAP s apart).
func _try_block(target: Athlete, think: bool) -> bool:
	if not think or target.has_ball or target.lock_t > 0.0 or target.state == Athlete.State.DUNK \
			or me.power < target.power * BLOCK_SIZE:
		return false
	var bk := book(m)
	var last: Array = bk.get("blocked", [-INF, -INF])
	if m.time - float(last[me.team]) < BLOCK_GAP:
		return false
	for t in _mates():
		if t.lock_t > 0.0 or t.state == Athlete.State.BLOCK:
			return false
	var lead := _flat(target.center() + target.vel * 0.15 - me.center())
	var d := lead.length()
	if d < 0.01:
		return false
	var dir := lead / d
	var reach := me.radius() + target.radius() + Match.BLOCK_REACH + me.block_speed(dir) * Athlete.BLOCK_TIME * 0.6
	if not me.grounded or d > reach:
		return false
	me.intent.move = dir
	me.intent.tackle = true
	last[me.team] = m.time
	bk["blocked"] = last
	return true


## Lead blocking (Match.lead_blocks) on a drive or a return (the carrier going forward, BLOCK_DRIVE): the defender in
## his way (ahead of him, or closing on him fast, within BLOCK_LOOK) gets tied up by whichever of us is nearest the
## spot between them, if that's me and it isn't far (BLOCK_GO; the guard's further). Not near their rim (the paint's
## the plays' and the post's), not for a carrier who's going up. Returns whether I'm on it.
func _lead_block(side: int, carrier: Athlete, _think: bool) -> bool:
	if _hole_d(carrier.pos, side) < PAINT_R + 4.0 or carrier.charge >= 0.0 or not carrier.grounded:
		return false
	var run := _flat(carrier.vel)
	if run.z * side < BLOCK_DRIVE * Athlete.pace:
		return false
	var ahead := run / run.length()
	var best: Athlete = null
	var best_d := INF
	for o in _opponents():
		if o.lock_t > 0.0 or not o.can_be_hit() or not o.grounded or me.power < o.power * BLOCK_SIZE:
			continue
		var rel := _flat(o.pos - carrier.pos)
		var d := rel.length()
		if d > BLOCK_LOOK or d < 0.5:
			continue
		var in_way := rel.dot(ahead) / d > 0.5
		var closing := d < 5.0 and -_flat(o.vel).dot(rel / d) > 4.0 * Athlete.pace
		if (in_way or closing) and d < best_d:
			best_d = d
			best = o
	if best == null:
		return false
	var spot := best.pos + _flat(carrier.pos - best.pos).normalized() * (best.radius() + me.radius())
	var mine := _flat(spot - me.pos).length()
	if mine > BLOCK_GO * (1.4 if position == "guard" else 1.0):
		return false
	for t in _mates():
		if t != carrier and t.lock_t <= 0.0 and _flat(spot - t.pos).length() < mine - 0.3:
			return false   # a mate's nearer: his job
	doing = "block"
	if _try_block(best, _think and rng.randf() < 0.25 + 0.5 * skill):
		return true
	_go(spot + _flat(best.vel) * 0.3, true, 0.0)
	return true


## Tied up in a lead block: the blocker drives his man away from our carrier (or the ball); the defender fights
## toward it. Nothing else till it lets go.
func _locked() -> void:
	doing = "locked"
	var o: Athlete = m.athletes[me.lock_with] if me.lock_with >= 0 and me.lock_with < m.athletes.size() else null
	if o == null:
		return
	var goal := m.ball.holder.pos if m.ball.holder != null else m.ball.pos
	var dir := _flat(o.pos - goal) if me.lock_lead else _flat(goal - me.pos)
	if dir.length() < 0.1:
		dir = _flat(o.pos - me.pos) if me.lock_lead else _flat(me.pos - o.pos)
	me.intent.move = dir.normalized() if dir.length() > 0.01 else Vector3.ZERO
	me.intent.sprint = me.stamina > 0.25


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
	if not m.ball_exposed(me, target, dir, Match.SHOULDER_BEHIND) and not (d < 1.8 and rng.randf() < 0.3) \
			and not m.sackable(target):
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
	if not m.ball_exposed(me, target, dir) and not m.sackable(target):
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
			if hd > 27.0 or (not in_range and hd > Match.arm_reach(m.arm_of(me), me.throw_point().y) * 0.92):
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
	if v.dot(at) < 7.5 * Athlete.pace or v.normalized().dot(at) < 0.96:   # (speeds: x the pace, Athlete.PACED)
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
	# Just out of the inbound chute, the shield on: run it up the floor (see "the inbound chute").
	if me.inv_t > 0.0 and me.charge < 0.0 and _carry_shielded(side, think):
		return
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
	if think and me.ability == "slam" and me.ability_cd <= 0.0 and not m.shielded(me):
		var close := 0
		for o in opps:
			if _flat(o.pos - me.pos).length() < Match.SLAM_HARD_R - 0.2 and o.grounded:
				close += 1
		if close >= 2 and threat_d < 2.0:
			it.ability = true
			return
	# The heavy trucks, the medium dashes, away from a chaser at the ball.
	if think and me.tackle_cd <= 0.0 and not m.shielded(me) and _shake_chaser(side, opps, hoop):
		return
	# The class's melee move past (or through) a defender close by.
	if think and me.tackle_cd <= 0.0 and not m.shielded(me) and _melee_out(side, opps, hoop):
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
	var reach := Match.arm_reach(m.arm_of(me), me.throw_point().y)
	var rim_guard := _rim_guard(side)
	# Our set play, if one's on (or one called now): the carrier's part in it.
	if _carrier_play(side, think, opps, hd, threat_d, reach):
		return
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
		var committed := going_for_dunk and _on_ramp(side) and _flat(me.vel).dot(to_hoop / maxf(hd, 0.01)) > 3.0 * Athlete.pace
		# The slasher sticks with a drive once it's started (a heavy at home is gone round, one in the way dashed past).
		committed = committed or (going_for_dunk and position == "wing" and hd < 27.0 and not (_is_light() and rim_guard != null)
				and not (_on_my_line(rim_guard, side) and hd < PAINT_R + 4.0 and not _on_ramp(side)))
		if not committed:
			var was := going_for_dunk
			going_for_dunk = rng.randf() < _drive_chance(side, hd, reach, lane_clear, rim_guard)
			if going_for_dunk and not was:
				# A long jet dunk's take-off: further out the better the bot (12 m is the edge; 8-11 is safe).
				jet_from = rng.randf_range(lerpf(7.5, 9.0, skill), lerpf(9.0, 10.8, skill))
	if think and not going_for_dunk and _try_shot(hd, reach, threat_d):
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


## Take the shot from here if it's on: in range, room enough from the nearest defender (less for the guard's quick
## hands, none for a heavy in the post), the spread small enough, and footing. Starts the wind-up; true if it did.
func _try_shot(hd: float, reach: float, threat_d: float) -> bool:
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
		me.intent.shoot = true
		release_at = clampf(quick + rng.randfn(0.0, 0.16 * (1.0 - skill) + 0.03), 0.3, 1.3)
		return true
	return false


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
			if thd < SLOT_R + 2.0 and m.open_space(t) > 2.5 and _flat(t.vel).dot(at_rim) > 3.0 * Athlete.pace:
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
## pace (the light's passes fly faster; read by name, 1 where the rules have no pass pace) and the match's pass speed.
func _pass_range() -> float:
	var v := me.arm * _pace()
	return v * v / Ball.GRAVITY * 0.85


## The robot's pass pace (1 where the rules have none) x the match's pass speed (Match.pace_of).
func _pace() -> float:
	var pp = me.get("pass_pace")
	return (float(pp) if pp != null else 1.0) * m.pass_speed


## How close the nearest opponent comes to the line from a to b (flat).
func _lane(a: Vector3, b: Vector3) -> float:
	var lane := 99.0
	for o in _opponents():
		lane = minf(lane, _seg_dist(o.pos, a, b))
	return lane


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
		var in_range := their_hd < Match.arm_reach(m.arm_of(t), t.throw_point().y) * 0.85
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
	if m.lead_blocks and _lead_block(side, carrier, think):
		return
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
	var r := clampf(Match.arm_reach(m.arm_of(me), me.throw_point().y) * 0.8, 9.0, 16.0)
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
				and me.tackle_cd > 0.0 and not m.shielded(carrier):
			me.intent.ability = true
			return
		elif me.ability == "jet" and not carrier.grounded and gap < 6.0 and carrier.pos.y > me.pos.y + 1.5:
			me.intent.ability = true
			me.intent.move = _flat(carrier.pos - me.pos).normalized()
			return
	if not carrier.grounded and me.grounded and gap < 4.0 and carrier.pos.y > me.pos.y + 1.0:
		me.intent.jump = think
	var lead_t := clampf(gap / (14.0 * Athlete.pace), 0.0, 0.6)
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
		if on_ball and cd > PICKUP_D and gap > 2.5 and not _pressing():
			# Still in their end: no full-court press. Pick it up in front of the carrier, on the way to our hole, and
			# only go for the ball if they bring it right at me.
			doing = "contain"
			var in_front := carrier.pos + _flat(Arena.hole_center(own) - carrier.pos).normalized() * 5.5
			_go(_on_pitch(in_front), true, 0.6)
			return
		_chase_carrier(carrier, think)
		return
	# Help: a carrier driving at our hole past whoever had it (or with him down: the switch). Step up and stop the ball,
	# leaving my man (that's the kick-out).
	if _beat_driver(carrier, own):
		doing = "help"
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


# --- the playbook ---

## The playbook's shared state on a match (made on first use, one per match, so every bot on a team sees the same
## plays): each team's current play, what's been called and how it went (stats[team][play] = {called, done, scored}),
## the last play that did its job (a goal soon after is credited to it), when the next may be called, and a log of
## how plays ended. People's calls: calls[team][call] = {called, done, scored} (not in stats), seen (athlete id ->
## Athlete.play_calls answered), bots (athlete id -> when a bot here last played it).
static func book(mt: Match) -> Dictionary:
	if not mt.has_meta("bot_book"):
		var stats := [{}, {}]
		for t in 2:
			for p in PLAYS:
				stats[t][p] = {"called": 0, "done": 0, "scored": 0}
		var calls := [{}, {}]
		for t in 2:
			for c in Match.CALLS:
				calls[t][c] = {"called": 0, "done": 0, "scored": 0}
		mt.set_meta("bot_book", {"play": [{}, {}], "stats": stats, "last": [{}, {}], "next": [0.0, 0.0],
				"score": [mt.score[0], mt.score[1]], "t": -1.0, "log": [], "calls": calls, "seen": {}, "bots": {}})
	return mt.get_meta("bot_book")


## My team's current play ({} when none).
func _my_play() -> Dictionary:
	return book(m).play[me.team]


## Calls a play for my team with me on the ball; `partner` the teammate it's built round (-1: none).
func _start(name: String, partner: int, extra: Dictionary) -> bool:
	var bk := book(m)
	var p := {"name": name, "handler": me.id, "partner": partner, "t0": m.time, "max_t": 4.0, "phase": "", "done": false}
	p.merge(extra, true)
	bk.play[me.team] = p
	bk.stats[me.team][name]["called"] += 1
	return true


## Team t's play is over (why, for the book's log: how plays end, for tuning); the next waits PLAY_GAP s.
func _end_play(bk: Dictionary, t: int, why: String = "") -> void:
	var p: Dictionary = bk.play[t]
	if not p.is_empty():
		bk.log.append({"team": t, "name": p.name, "phase": p.phase, "done": p.done, "why": why, "t0": p.t0, "t": m.time})
		if bk.log.size() > 400:
			bk.log.pop_front()
		if p.has("call"):
			m.note({"type": "call_end", "who": int(p.caller), "team": t, "call": p.call, "play": p.name, "done": p.done,
					"why": why, "secs": m.time - float(p.t0)})
	bk.play[t] = {}
	bk.next[t] = m.time + PLAY_GAP


## The play did what it's for: counted once, and a goal within SCORE_WINDOW (without losing the ball) is credited to it.
func _play_done(bk: Dictionary, t: int, p: Dictionary) -> void:
	if p.done:
		return
	p.done = true
	if p.has("call"):
		bk.calls[t][p.call]["done"] += 1
		bk.last[t] = {"name": p.name, "t": m.time, "call": p.call, "caller": int(p.caller)}
		return
	bk.stats[t][p.name]["done"] += 1
	bk.last[t] = {"name": p.name, "t": m.time}


## Once a tick (whichever bot of the match runs first): credit goals, end plays that are over (the ball moved on, the
## other team has it, too long), and note when a play does its job.
func _book_tick() -> void:
	var bk := book(m)
	if bk.t == m.time:
		return
	bk.t = m.time
	if not m.mirror:
		_take_calls(bk)
	var h := m.ball.holder
	for t in 2:
		if m.score[t] > bk.score[t]:
			var last: Dictionary = bk.last[t]
			if not last.is_empty() and m.time - float(last.t) <= SCORE_WINDOW:
				if last.has("call"):
					bk.calls[t][last.call]["scored"] += 1
					m.note({"type": "call_scored", "who": int(last.caller), "team": t, "call": last.call,
							"points": m.score[t] - int(bk.score[t])})
				else:
					bk.stats[t][last.name]["scored"] += 1
			bk.last[t] = {}
			_end_play(bk, t, "goal")
		bk.score[t] = m.score[t]
		if h != null and h.team != t:
			bk.last[t] = {}
			if not bk.play[t].is_empty():
				_end_play(bk, t, "lost")
			continue
		var p: Dictionary = bk.play[t]
		if p.is_empty():
			continue
		# (A called play's pass still in the air keeps it going.)
		var flying := h == null and m.ball.kind == "pass" and m.ball.thrower != null \
				and m.ball.thrower.id == int(p.handler) and p.has("call")
		if m.phase != Match.Phase.PLAY or (m.time - float(p.t0) > float(p.max_t) and not flying):
			_end_play(bk, t, "time")
			continue
		_play_check(bk, t, p, h)
	if not m.mirror:
		_people_passes(bk)


func _play_check(bk: Dictionary, t: int, p: Dictionary, h: Athlete) -> void:
	var handler: Athlete = m.athletes[p.handler]
	var partner: Athlete = m.athletes[p.partner] if int(p.partner) >= 0 else null
	var called := p.has("call")
	var flying := h == null and m.ball.kind == "pass" and m.ball.thrower == handler
	if h == handler and p.phase in ["thrown", "kicked"]:
		# The pass never went (the handler was mid-move when it pressed): back a step, to try again.
		p.phase = {"oop": "air", "bomb": "go", "kick": "drive"}.get(String(p.name), p.phase)
	if h == handler and p.get("lobbed", false):
		p.lobbed = false
	match String(p.name):
		"pnr":
			var tg: Athlete = m.athletes[p.target]
			if p.phase == "pick":
				var bumped := m.time - float(p.get("hit_t", -9.0)) < 0.5 and tg.stagger > 0.3
				if m.lead_blocks and tg.lock_t > 0.0:
					bumped = true   # tied up in the screener's lead block
				if (tg.is_down() or bumped) and partner != null and _flat(tg.pos - partner.pos).length() < 4.5:
					_play_done(bk, t, p)
					p.phase = "roll"
				elif m.time - float(p.t0) > (CALL_PICK if called else PICK_TIME) or partner == null or partner.is_down():
					p.phase = "roll"
		"oop":
			if partner == null or partner.is_down():
				_end_play(bk, t, "cutter_down")
				return
			if h == partner:
				# (A called one: caught at the rim counts too, a person's catch on the lip before they're off it.)
				var up := not partner.grounded or (called and _hole_d(partner.pos, Match.attack_side(t)) < Match.DUNK_REACH)
				if up:
					_play_done(bk, t, p)
				_end_play(bk, t, "" if up else "caught")
				return
			if p.phase != "cut" and partner.grounded and m.time - float(p.get("air_t", p.t0)) > 0.25 \
					and not (called and flying):
				_end_play(bk, t, "landed")   # it came down without the ball
				return
		"kick":
			if p.phase == "kicked" and h != null and h != handler:
				_play_done(bk, t, p)
				_end_play(bk, t, "")
				return
		"spread":
			if h != null and h != handler:
				_play_done(bk, t, p)   # the person's pass found a teammate
				_end_play(bk, t, "")
				return
		"bomb":
			if h != null and h == partner:
				if called or _hole_d(h.pos, Match.attack_side(t)) < BOMB_DONE_D:
					_play_done(bk, t, p)
				_end_play(bk, t, "" if p.done else "short")
				return
	# The ball moved on some other way (a shot, another pass, knocked loose): the play is over.
	if h != null and h != handler:
		_end_play(bk, t, "moved_on")
	elif h == null and not (m.ball.kind == "pass" and m.ball.thrower == handler):
		_end_play(bk, t, "loose_" + m.ball.kind)


## The carrier's part in our play, or a play called now. True if it set this tick's intent (else the usual carry).
func _carrier_play(side: int, think: bool, opps: Array[Athlete], hd: float, threat_d: float, reach: float) -> bool:
	var bk := book(m)
	var p: Dictionary = bk.play[me.team]
	if p.is_empty():
		if not think or not playbook or m.time < float(bk.next[me.team]) or not _call_play(side, opps, hd, threat_d):
			return false
		p = bk.play[me.team]
	if int(p.handler) != me.id:
		return false
	var called := p.has("call")
	match String(p.name):
		"pnr":
			if called and int(p.get("for", me.id)) != me.id:
				return _feed_screen(side, think, p, hd)
			return _use_screen(side, think, p, hd, threat_d, reach)
		"oop":
			if called:
				return _lob_to_cutter(side, p, hd)
			return _throw_oop(side, p, hd)
		"kick":
			return _drive_kick(side, think, p, hd, opps)
		"bomb":
			return _throw_bomb(side, think, p, hd, threat_d)
	return false


## Which play to call with the ball in my hands here, if any (a look each think).
func _call_play(side: int, opps: Array[Athlete], hd: float, threat_d: float) -> bool:
	# Transition, nobody on me: a fast teammate already behind their defence runs a go route and I throw it long.
	if hd > 30.0:
		if threat_d > 4.0 and _pass_range() > 22.0:
			var s := _streaker(side)
			if s != null and rng.randf() < 0.3 + 0.5 * skill:
				return _start("bomb", s.id, {"max_t": BOMB_TIME, "phase": "go"})
		if hd > 38.0:
			return false
	if hd > 24.0 or hd < PAINT_R:
		return false
	# The alley-oop: a jetter set to cut at the rim, nobody of theirs by the rim to swat it, me near enough to lob it.
	var c := _oop_cutter(side)
	if c != null and rng.randf() < 0.2 + 0.4 * skill:
		var jf := rng.randf_range(lerpf(8.0, 8.5, skill), lerpf(9.0, 9.8, skill))
		return _start("oop", c.id, {"max_t": 3.5, "phase": "cut", "jet_from": jf})
	# Pick and roll: our centre near enough to come out to my man (one it can knock over: not a heavy in his paint).
	if position != "centre" and hd > 12.0:
		var cen := _screener()
		var man := _nearest(opps, me.pos)
		var sd := _flat(cen.pos - man.pos).length() if cen != null and man != null else 99.0
		if cen != null and man != null and not _anchored(man) and _flat(man.pos - me.pos).length() < 5.0 \
				and sd > 3.5 and sd < 10.0 and rng.randf() < 0.15 + 0.25 * skill:
			return _start("pnr", cen.id, {"max_t": 5.0, "phase": "pick", "target": man.id})
	# Drive and kick: the light attacks the gap and dishes when help comes.
	# (Only against a set defence: someone besides my man back near their hole to come and help. In transition it's
	# a run at the rim, the usual carry's.)
	var gap_to := Arena.hole_center(side) + _flat(me.pos - Arena.hole_center(side)).normalized() * KICK_END
	var first := _nearest(opps, me.pos)
	var lane_ok := true
	var help_back := false
	for o in opps:
		if o != first and _seg_dist(o.pos, me.pos, gap_to) < 2.5:
			lane_ok = false
		if o != first and _hole_d(o.pos, side) < 14.0:
			help_back = true
	if _is_light() and hd > 12.0 and hd < 22.0 and lane_ok and help_back and rng.randf() < 0.15 + 0.25 * skill:
		var marks := {}
		for t in _mates():
			var mk := _nearest(opps, t.pos)
			marks[t.id] = mk.id if mk != null else -1
		return _start("kick", -1, {"max_t": 3.0, "phase": "drive", "first": first.id if first != null else -1,
				"marks": marks})
	return false


## My part in our play when I'm the teammate it's built round (whoever has the ball). True if it set the intent.
func _play_part(side: int) -> bool:
	var p := _my_play()
	if p.is_empty():
		return false
	if p.has("spots") and (p.spots as Dictionary).has(me.id) and int(p.handler) != me.id:
		return _spread_out(p)
	if int(p.partner) != me.id:
		return false
	match String(p.name):
		"pnr":
			return _set_pick(side, p)
		"oop":
			return _cut_oop(side, p)
		"bomb":
			return _run_go(side, p)
	return false


## Keep the ball alive while a play develops: on the move round the arc in my range (a still ball is an easy steal),
## away from anyone close.
func _hold_ball(side: int, hd: float) -> bool:
	var r := clampf(hd, 9.0, 16.0)
	var a := _ang_of(me.pos, side)
	if absf(a) > 0.9:
		side_pref = -signf(a)
	var dir := _flat(_round_hole(side, a + side_pref * 0.4, r) - me.pos).normalized()
	for o in _opponents():
		var away := _flat(me.pos - o.pos)
		var d := away.length()
		if d < 5.0 and d > 0.01:
			dir += away / d * (5.0 - d) / 5.0 * 1.5
	me.intent.move = dir.normalized() * 0.7
	return true


# Pick and roll.

## Who sets our picks: the centre if it can knock a man over (a heavy's tackle, a medium's shoulder), else nobody.
func _screener() -> Athlete:
	for t in _mates():
		if pos_of.get(t.id, "") == "centre" and not t.human and t.defence != "swipe":
			return t
	return null


## The screener: run at the handler's man and knock him off the play (the heavy's tackle at a run flattens him; right
## on him, even a bump frees the ball); then roll to the rim for the pass.
func _set_pick(side: int, p: Dictionary) -> bool:
	var tg: Athlete = m.athletes[p.target]
	var h: Athlete = m.athletes[p.handler]
	if p.phase == "pick" and not tg.is_down():
		doing = "pick"
		var close := _flat(tg.pos - me.pos).length() < me.radius() + tg.radius() + Match.TACKLE_REACH + 0.6
		# (A light's swipe only takes a ball: it screens with its body, a called screen's last resort.)
		if (me.defence != "swipe" or (m.lead_blocks and m.blocking(me))) and (_try_tackle(tg, true)
				or (close and me.tackle_cd <= 0.0 and tg.can_be_hit() and me.grounded)):
			if not me.intent.tackle:
				me.intent.move = _flat(tg.pos - me.pos).normalized()
				me.intent.tackle = true
			p.hit_t = m.time
			return true
		_go(tg.pos + _flat(tg.vel) * 0.25, true, 0.0)
		return true
	doing = "roll"
	_go(_round_hole(side, _ang_of(h.pos, side) * 0.5, ROLL_R), true, 0.6)
	return true


## The handler: keep the ball alive till the pick comes, on the move but not running off from it (the usual carry's
## moves still get it out of trouble; left wide open: the pull-up). Off it: the roller if he's open in the paint, else
## the usual carry (the wing turns the corner and goes).
func _use_screen(side: int, think: bool, p: Dictionary, hd: float, threat_d: float, reach: float) -> bool:
	var scr: Athlete = m.athletes[p.partner]
	if p.phase == "pick":
		doing = "use_screen"
		if think and threat_d > 5.0 and _try_shot(hd, reach, threat_d):
			return true
		_hold_ball(side, hd)
		me.intent.move *= 0.6
		return true
	doing = "off_screen"
	if think and _hole_d(scr.pos, side) < PAINT_R and m.open_space(scr) > 2.0 and _lane(me.pos, scr.pos) > 1.5 \
			and _flat(scr.pos - me.pos).length() < _pass_range():
		_pass_to(scr)
		return true
	if think and position == "wing" and not going_for_dunk and not _on_my_line(_rim_guard(side), side):
		going_for_dunk = true
		jet_from = rng.randf_range(lerpf(7.5, 9.0, skill), lerpf(9.0, 10.8, skill))
	return false


# Alley-oop.

## A teammate to throw the alley-oop to: a jetter (JET ready) on the ground 12.5-22 m out with a run at the hole from
## the front, the catch spot in my lobbing reach, and nobody of theirs by the rim who could swat its dunk (a heavy in
## his paint, or anyone SWAT_BIGGER x its power) near its line or the catch. The wing first, then the most open.
func _oop_cutter(side: int) -> Athlete:
	var hoop := Arena.hole_center(side)
	var best: Athlete = null
	var best_sc := -INF
	for t in _mates():
		if t.human or t.ability != "jet" or t.ability_cd > 0.0 or not t.grounded:
			continue
		var thd := _hole_d(t.pos, side)
		if thd < 12.5 or thd > 22.0 or absf(_ang_of(t.pos, side)) > 1.0:
			continue
		var catch_p := hoop + _flat(t.pos - hoop).normalized() * 4.0
		if _flat(catch_p - me.pos).length() > me.arm * _pace() * 0.6:
			continue
		var guarded := false
		for o in _opponents():
			if _hole_d(o.pos, side) < PAINT_R + 2.0 and (_anchored(o) or o.power >= t.power * Match.SWAT_BIGGER) \
					and (_seg_dist(o.pos, t.pos, hoop) < 3.0 or _flat(o.pos - catch_p).length() < 4.0):
				guarded = true
		if guarded:
			continue
		var sc := (2.0 if pos_of.get(t.id, "") == "wing" else 0.0) + minf(m.open_space(t), 6.0) * 0.3
		if sc > best_sc:
			best_sc = sc
			best = t
	return best


## The cutter: sprint straight at the hole, take off at the play's distance (as in the long jet dunk) and JET in the
## air; the lob comes to where it'll be. Never up to speed in time: the play's off.
func _cut_oop(side: int, p: Dictionary) -> bool:
	var hoop := Arena.hole_center(side)
	var to := _flat(hoop - me.pos)
	var hd := to.length()
	me.intent.move = to / maxf(hd, 0.01)
	if not me.grounded:
		doing = "oop_air"
		if p.phase == "cut" and p.has("call"):
			p.phase = "air"   # off the lip (a called cut without the jet)
			p.air_t = m.time
		if me.ability == "jet" and not me.jet_used and me.ability_cd <= 0.0 and jet_at > 0.0 and me.air_time >= jet_at \
				and not p.get("lip", false):
			me.intent.ability = true
		return true
	if p.phase != "cut":
		return false
	doing = "oop_cut"
	me.intent.sprint = true
	if p.get("lip", false):
		return true   # straight on up the mound and off the lip (cut_path follows the same)
	var jf: float = p.jet_from
	var v := _flat(me.vel)
	if hd <= jf and hd > 0.1 and v.dot(to / hd) > 7.0 * Athlete.pace and v.normalized().dot(to / hd) > 0.95:
		me.intent.jump = true
		jet_at = float(p.jet_at) if p.has("jet_at") else clampf(0.4 + rng.randfn(0.0, 0.02 + 0.05 * (1.0 - skill)), 0.3, 0.5)
		p.phase = "air"
		p.jet_at = jet_at
		p.air_t = m.time
	elif hd < jf - 1.5:
		if p.has("call"):
			p.lip = true   # never up to speed for the jet: on up the mound instead
			return true
		_end_play(book(m), me.team, "slow")
		return false
	return true


## The passer: keep the ball alive while the cutter goes; once it's up, lob it to where it will be (_oop_lob). No lob
## that gets there over the defence: keep it (the play's off when the cutter comes down).
func _throw_oop(side: int, p: Dictionary, hd: float) -> bool:
	var c: Athlete = m.athletes[p.partner]
	if p.phase == "air" and not c.grounded:
		var lob := _oop_lob(c, side, float(p.jet_at))
		if not lob.is_empty():
			me.intent.pass_dir = _flat(c.pos - me.pos)
			me.intent.pass_at = lob.at
			me.intent.pass_time = lob.t
			me.intent.pass_ball = true
			p.phase = "thrown"
			p.at = lob.at
			p.max_t = m.time - float(p.t0) + float(lob.t) + 1.0
			doing = "lob"
			return true
		if c.air_time > 0.35:
			p.phase = "missed"
	if p.phase == "cut" or p.phase == "air":
		doing = "oop_wait"
		return _hold_ball(side, hd)
	return false


## The lob to c, up on its way to the hole at `side`: {at, t}, the first point of its flight (air_path) 2.4-5.5 m out
## from the hole on its way in (not past it), at least 0.28 s off, that my arm gets the ball to in time with no
## defender able to reach it on the way; {} if there's none.
func _oop_lob(c: Athlete, side: int, jet: float) -> Dictionary:
	var hoop := Arena.hole_center(side)
	var path := air_path(c, _flat(hoop - c.pos).normalized(), jet, 1.1)
	var from := me.throw_point()
	var w := Match.inherited(me)
	var cap := me.arm * _pace()
	var prev := INF
	for s in path:
		var t: float = s[0]
		var at: Vector3 = s[1]
		var chd := _hole_d(at, side)
		if chd > prev + 0.001:
			break   # past its nearest to the hole: it would come down beyond it
		prev = chd
		if t < 0.28 or chd > 5.5 or chd < 2.4:
			continue
		var d := at - from
		var v := Vector3(d.x / t, (d.y + 0.5 * Ball.GRAVITY * t * t) / t, d.z / t)
		if (v - w).length() > cap or not _lob_clear(from, v, t):
			continue
		return {"at": at, "t": t}
	return {}


## Whether a throw from `from` at v stays out of every opponent's reach (a jump's worth above his hands; an anchored
## heavy's long arms) over its first t s, after the catch grace.
func _lob_clear(from: Vector3, v: Vector3, t: float) -> bool:
	return _lob_clear_vs(_opponents(), from, v, t)


func _lob_clear_vs(foes: Array[Athlete], from: Vector3, v: Vector3, t: float) -> bool:
	var tk := Match.CATCH_GRACE - 0.03
	while tk < t:
		tk += 1.0 / 30.0
		var b := from + v * tk + Vector3.DOWN * (0.5 * Ball.GRAVITY * tk * tk)
		for o in foes:
			var op := o.pos + _flat(o.vel) * tk
			var reach := Match.GRAB_REACH * (Match.PAINT_REACH if _anchored(o) else 1.0)
			if _flat(b - op).length() < reach + 0.5 and b.y < op.y + o.height() + 0.3 + reach + 1.0:
				return false
	return true


## Where a's centre will be (each tick, over `secs` s) flying on as a bot flies: the stick at `move` and the JET at
## air time `jet` if it's still to come (0: none). Gravity, air control and the jet's kick as Athlete and Match apply
## them; it knows nothing of landing or the beam over the hole. [[t, centre], ...].
static func air_path(a: Athlete, move: Vector3, jet: float, secs: float) -> Array:
	var p := a.center()
	var v := a.vel
	var at := a.air_time
	var jetted := a.jet_used or a.ability != "jet" or jet <= 0.0
	var fwd := Vector3(move.x, 0, move.z).normalized()
	var dt := 1.0 / 60.0
	var out := []
	var t := 0.0
	while t < secs:
		if not jetted and at >= jet:
			v.y = Athlete.JET_UP
			v += fwd * Athlete.JET_FORWARD
			jetted = true
		at += dt
		v.y -= Athlete.GRAVITY * dt
		var h := Vector3(v.x, 0, v.z)
		var cap := maxf(a.air_top(), h.length())
		h += fwd * Athlete.AIR_ACCEL * dt
		if h.length() > cap:
			h = h.normalized() * cap
		v.x = h.x
		v.z = h.z
		p += v * dt
		t += dt
		out.append([t, p])
	return out


# Drive and kick.

## The driver (the light): attack the gap toward the paint; when a second defender comes to help (anyone but the man
## who had me), pass to the teammate that help left (else whoever's open). At the paint's edge with no help: the
## pull-up or whatever's on (the usual carry).
func _drive_kick(side: int, think: bool, p: Dictionary, hd: float, opps: Array[Athlete]) -> bool:
	if p.phase != "drive":
		return false
	var hoop := Arena.hole_center(side)
	for o in opps:
		var rel := _flat(me.pos - o.pos)
		var d := rel.length()
		if o.id == int(p.first):
			if d < 1.6 and (o.pos - me.pos).dot(hoop - me.pos) > 0.0:
				if p.has("call"):
					var out := _kick_target(side, o, p.marks)   # called: kick it out at once
					if out != null:
						_pass_to(out)
						p.phase = "kicked"
						doing = "kick"
						return true
				_end_play(book(m), me.team, "stopped")   # he's in front of me on the ball: no drive
				return false
			continue
		if d < 4.5 or (d < 6.5 and _flat(o.vel).dot(rel / maxf(d, 0.01)) > 1.5 * Athlete.pace):
			var t := _kick_target(side, o, p.marks)
			if t != null:
				_pass_to(t)
				p.phase = "kicked"
				doing = "kick"
				return true
	if hd < KICK_END:
		_end_play(book(m), me.team, "no_help")
		return false
	doing = "drive"
	_go(hoop + _flat(me.pos - hoop).normalized() * (KICK_END - 1.5), true, 0.5)
	if think and me.ability == "boost" and me.ability_cd <= 0.0 and hd > 15.0:
		me.intent.ability = true
	return true


## Who gets the kick-out: open, in reach (and within KICK_PASS) with a clear lane; best the one whose man came to help
## (marks: who was on whom when the drive started).
func _kick_target(side: int, helper: Athlete, marks: Dictionary) -> Athlete:
	var best: Athlete = null
	var best_sc := -INF
	for t in _mates():
		var dist := _flat(t.pos - me.pos).length()
		if dist < 3.0 or dist > minf(_pass_range(), KICK_PASS):
			continue
		var lane := _lane(me.pos, t.pos)
		if lane < 1.5:
			continue
		var left := int(marks.get(t.id, -1)) == helper.id
		var sc := minf(m.open_space(t), 8.0) + (3.0 if left else 0.0) + _target_bonus(t, side) + minf(lane, 4.0) * 0.3 \
				+ (2.0 if t.human else 0.0)
		if sc > best_sc:
			best_sc = sc
			best = t
	return best


## Help defence: the carrier is driving at our hole (inside 18 m, at it fast) close to me, and nobody of ours (but the
## centre at home) is still in front of him.
func _beat_driver(c: Athlete, own: int) -> bool:
	var cd := _hole_d(c.pos, own)
	if cd > 18.0 or cd < PAINT_R - 2.0 or not c.grounded or _flat(c.pos - me.pos).length() > 9.0:
		return false
	if _flat(c.vel).dot(_flat(Arena.hole_center(own) - c.pos) / cd) < 4.5 * Athlete.pace:
		return false
	for t in _mates():
		if pos_of.get(t.id, "") == "centre":
			continue
		if _flat(t.pos - c.pos).length() < 2.5 and _hole_d(t.pos, own) < cd + 0.5:
			return false
	return true


# The go route (football): in transition a fast teammate streaks for their hole and the carrier throws it long.

## The streaker: a teammate (not the centre) 6 m or more ahead of the ball and behind their defence (none of theirs
## nearer their hole but a heavy at home in his paint); the wing first, then the fastest.
func _streaker(side: int) -> Athlete:
	var my_hd := _hole_d(me.pos, side)
	var best: Athlete = null
	var best_sc := -INF
	for t in _mates():
		if t.human or pos_of.get(t.id, "") == "centre" or not t.grounded:
			continue
		var thd := _hole_d(t.pos, side)
		if thd > my_hd - 6.0 or thd < 14.0:
			continue
		var behind := true
		for o in _opponents():
			if not _anchored(o) and _hole_d(o.pos, side) < thd + 1.0:
				behind = false
		if not behind:
			continue
		var sc := (2.0 if pos_of.get(t.id, "") == "wing" else 0.0) + t.speed_mult * 2.0 + (my_hd - thd) * 0.1
		if sc > best_sc:
			best_sc = sc
			best = t
	return best


## The streaker's route: flat out for a spot 11 m short of their hole on its own side of the middle; once the bomb is
## up, to where it's coming down.
func _run_go(side: int, p: Dictionary) -> bool:
	doing = "go"
	if p.phase == "thrown" and p.has("at"):
		_go(p.at, true, 0.2)
		_jump_ball_jump()
		return true
	_go(_round_hole(side, clampf(_ang_of(me.pos, side), -0.6, 0.6), 11.0), true, 0.3)
	return true


## The passer: hang back (it runs away from me) and throw when it's 8 m or more ahead, a step clear of its nearest
## defender: a long lob to where it will be (_bomb_lob), over everyone. Pressed meanwhile: the play's off.
func _throw_bomb(side: int, think: bool, p: Dictionary, hd: float, threat_d: float) -> bool:
	if p.phase != "go":
		return false
	if threat_d < 2.5:
		_end_play(book(m), me.team, "pressed")
		return false
	var s: Athlete = m.athletes[p.partner]
	doing = "bomb_wait"
	var near := _nearest(_opponents(), s.pos)
	var sep := _flat(near.pos - s.pos).length() if near != null else 99.0
	if think and _hole_d(s.pos, side) < hd - (5.0 if p.has("call") else 8.0) and sep > 2.5:
		var lob := _bomb_lob(s, side)
		if not lob.is_empty():
			me.intent.pass_dir = _flat(s.pos - me.pos)
			me.intent.pass_at = lob.at
			me.intent.pass_time = lob.t
			me.intent.pass_ball = true
			p.phase = "thrown"
			p.at = lob.at
			p.max_t = m.time - float(p.t0) + float(lob.t) + 1.0
			doing = "bomb"
			return true
	_hold_ball(side, hd)
	me.intent.move *= 0.5
	return true


## The bomb to s on its go route: {at, t}, where it'll be (running on as it is, no further than 9 m short of their
## hole) t s from now, for the quickest t from 0.7 to 1.7 s that my arm manages, with no defender able to reach it on
## the way or nearer where it comes down than s; {} if none.
func _bomb_lob(s: Athlete, side: int) -> Dictionary:
	return _bomb_lob_from(me, s, side, true)


## _bomb_lob from any passer (a person too); careful: only if no defender is nearer where it comes down and none can
## reach it on the way (a bot's judgement; a person decided to throw).
func _bomb_lob_from(passer: Athlete, s: Athlete, side: int, careful: bool) -> Dictionary:
	var from := passer.throw_point()
	var w := Match.inherited(passer)
	var cap := passer.arm * m.pace_of(passer)   # (the match's pass speed: Match.pace_of)
	var foes := _foes(passer.team)
	var hoop := Arena.hole_center(side)
	for i in 11:
		var t := 0.7 + 0.1 * i
		var at := s.center() + s.run_ahead(t)
		if _hole_d(at, side) < 9.0:
			at = hoop + _flat(at - hoop).normalized() * 9.0 + Vector3.UP * (s.center().y - s.pos.y)
		at = Vector3(clampf(at.x, -Arena.HALF_WID + 1.0, Arena.HALF_WID - 1.0), at.y, at.z)
		if _hole_d(at, side) > BOMB_DONE_D - 3.0:
			continue
		var mine := _flat(at - s.pos).length()
		var first := true
		for o in foes:
			if _flat(at - o.pos).length() < mine + 2.0:
				first = false
		if careful and not first:
			continue
		var d := at - from
		var v := Vector3(d.x / t, (d.y + 0.5 * Ball.GRAVITY * t * t) / t, d.z / t)
		if (v - w).length() > cap or (careful and not _lob_clear_vs(foes, from, v, t)):
			continue
		return {"at": at, "t": t}
	return {}


# --- people's calls ---
# A person calls a play with 1-4 / the d-pad (Controls, Intent.call): LOB, SCREEN, SPREAD or GO LONG. Match counts it
# on offence (Athlete.play_call / play_calls, a "play_call" event); the book answers it the next tick with one of the
# plays above, run by the caller's bot teammates (bots playing on this PC: book.bots), with the caller in it:
#   lob     caller on the ball: a bot cutter (the medium if a bot plays it) runs at the rim: the long JET cut if its
#           jet is ready and it has room, else on up the mound and off the lip. The caller's pass is the lob to where
#           it will be in the air (cut_path). Off the ball: the caller is the cutter, and the carrier lobs to them as
#           they reach the rim (a bot carrier throws it; a person carrier's pass is the lob).
#   screen  a bot (the heavy if a bot plays it, else the one nearest) runs at the caller's man and knocks him off the
#           play, then rolls to the rim. On the ball the caller's pass then finds the roller; off it the carrier finds
#           the caller (freed), or the roller.
#   spread  the bots off the ball go to open spots round the arc (corners, wings, the top). A person on the ball: their
#           pass finds whoever's open. A bot on the ball: drive and kick (to the caller first: people get the ball).
#   long    caller on the ball: a bot (not the heavy if it can help it) runs a go route; the caller's pass is the long
#           lob to it. Off the ball: the caller runs, and the carrier throws it long when they're clear.
# The play ends after CALL_LIVE s, when it's done its job, or when the ball moves on or changes hands; then the bots
# call their own again. Events (Match.note): "call_start" {who (the caller), team, call, play, handler, partner, bots
# (ids of the bots in it)}, "call_end" {who, team, call, play, done, why, secs} and "call_scored" {who, team, call,
# points} (a goal within SCORE_WINDOW of it doing its job, the ball kept).

## Whether a bot plays a on this PC (it updated lately): only these answer a call.
func _driven(a: Athlete) -> bool:
	return float(book(m).bots.get(a.id, -INF)) >= m.time - 0.1


## Each person's new calls since the last tick (Athlete.play_calls), answered if their team still has the ball.
func _take_calls(bk: Dictionary) -> void:
	var seen: Dictionary = bk.seen
	for a in m.athletes:
		if a.play_calls == int(seen.get(a.id, 0)):
			continue
		seen[a.id] = a.play_calls
		var h := m.ball.holder
		if m.phase == Match.Phase.PLAY and h != null and h.team == a.team and a.play_call in CALL_PLAY:
			_answer_call(bk, a, h)


## Sets up the play for caller's call with h on the ball (see "people's calls"); it replaces the team's play.
func _answer_call(bk: Dictionary, caller: Athlete, h: Athlete) -> void:
	var t := caller.team
	var side := Match.attack_side(t)
	var call := caller.play_call
	if not bk.play[t].is_empty():
		_end_play(bk, t, "called")
	var p := {"name": CALL_PLAY[call], "call": call, "caller": caller.id, "handler": h.id, "partner": -1,
			"t0": m.time, "max_t": CALL_LIVE, "phase": "", "done": false}
	var crew: Array[int] = []
	match call:
		"lob":
			p.phase = "cut"
			var c := caller if caller != h else _call_cutter(t, side, h)
			if c != null:
				p.partner = c.id
				if _driven(c):
					var jf := lerpf(8.3, 9.4, skill)
					if c.ability == "jet" and c.ability_cd <= 0.0 and c.grounded and _hole_d(c.pos, side) > jf + 2.5:
						p.jet_from = jf
						p.jet_at = 0.4
					else:
						p.lip = true
		"screen":
			p.phase = "pick"
			p["for"] = caller.id
			var tg := _nearest(_foes(t), caller.pos)
			var sc := _call_screener(t, h, caller, tg)
			if tg != null and sc != null:
				p.partner = sc.id
				p.target = tg.id
		"spread":
			p.spots = _spread_spots(t, side, h)
			for id in p.spots:
				crew.append(int(id))
			if _driven(h):
				var foes := _foes(t)
				var first := _nearest(foes, h.pos)
				var marks := {}
				for a in m.athletes:
					if a.team == t and a != h:
						var mk := _nearest(foes, a.pos)
						marks[a.id] = mk.id if mk != null else -1
				p.phase = "drive"
				p.first = first.id if first != null else -1
				p.marks = marks
			else:
				p.name = "spread"
				p.phase = "spread"
		"long":
			p.phase = "go"
			var r := caller if caller != h else _call_runner(t, side, h)
			if r != null:
				p.partner = r.id
	if int(p.partner) >= 0 and _driven(m.athletes[p.partner]) and not crew.has(int(p.partner)):
		crew.append(int(p.partner))
	if _driven(h) and not crew.has(h.id):
		crew.append(h.id)   # a bot on the ball: its part (the lob, finding the caller, the long throw, drive and kick)
	bk.calls[t][call]["called"] += 1
	var partnered := call == "spread" or (int(p.partner) >= 0 and int(p.partner) != h.id)
	if not partnered or (crew.is_empty() and (h == caller or _driven(h))):
		# Nobody here to run it (no bot teammates, or none that fit).
		m.note({"type": "call_end", "who": caller.id, "team": t, "call": call, "play": p.name, "done": false,
				"why": "nobody", "secs": 0.0})
		return
	bk.play[t] = p
	m.note({"type": "call_start", "who": caller.id, "team": t, "call": call, "play": p.name, "handler": h.id,
			"partner": int(p.partner), "bots": crew})


## Team t's robots a bot plays here (fake people's too), standing, but not `not_a` / `not_b`.
func _team_bots(t: int, not_a: Athlete, not_b: Athlete = null) -> Array[Athlete]:
	var out: Array[Athlete] = []
	for a in m.athletes:
		if a.team == t and a != not_a and a != not_b and not a.is_down() and _driven(a):
			out.append(a)
	return out


## Who cuts for the caller's lob: the medium if a bot plays it, else the best cutter (jet ready, quick, open).
func _call_cutter(t: int, side: int, h: Athlete) -> Athlete:
	var best: Athlete = null
	var best_sc := -INF
	for a in _team_bots(t, h):
		var sc := (10.0 if a.role == "dasher" else 0.0) + (2.0 if a.ability == "jet" and a.ability_cd <= 0.0 else 0.0) \
				+ a.speed_mult * 2.0 + minf(m.open_space(a), 6.0) * 0.2 - absf(_hole_d(a.pos, side) - 16.0) * 0.05
		if sc > best_sc:
			best_sc = sc
			best = a
	return best


## Who runs the caller's go route: not the heavy if it can help it; quick, ahead of the ball, open.
func _call_runner(t: int, side: int, h: Athlete) -> Athlete:
	var best: Athlete = null
	var best_sc := -INF
	for a in _team_bots(t, h):
		var sc := (0.0 if a.role == "crusher" else 3.0) + a.speed_mult * 2.0 \
				+ (_hole_d(h.pos, side) - _hole_d(a.pos, side)) * 0.1 + minf(m.open_space(a), 6.0) * 0.2
		if sc > best_sc:
			best_sc = sc
			best = a
	return best


## Who sets the caller's screen on tg: the heavy if a bot plays it, else the bot nearest tg (never the carrier).
func _call_screener(t: int, h: Athlete, caller: Athlete, tg: Athlete) -> Athlete:
	var best: Athlete = null
	var best_sc := -INF
	for a in _team_bots(t, h, caller):
		var sc := (100.0 if a.role == "crusher" else 0.0) - (_flat(a.pos - tg.pos).length() if tg != null else 0.0)
		if sc > best_sc:
			best_sc = sc
			best = a
	return best


## SPREAD: an open spot round the arc for each bot off the ball (corners, wings, the top), the lowest id choosing first,
## away from the defence, the carrier and each other. Athlete id -> spot.
func _spread_spots(t: int, side: int, h: Athlete) -> Dictionary:
	var cands: Array[Vector3] = []
	for ar in [[-1.2, 11.5], [1.2, 11.5], [-0.65, 15.0], [0.65, 15.0], [0.0, 18.0]]:
		cands.append(_round_hole(side, ar[0], ar[1]))
	var foes := _foes(t)
	var taken: Array[Vector3] = [h.pos]
	var out := {}
	for a in _team_bots(t, h):
		var best := cands[0]
		var best_sc := -INF
		for c in cands:
			var open := 99.0
			for o in foes:
				open = minf(open, _flat(o.pos - c).length())
			var crowd := 0.0
			for q in taken:
				if _flat(q - c).length() < 6.0:
					crowd += 5.0
			var sc := minf(open, 8.0) - 0.12 * _flat(c - a.pos).length() - crowd
			if sc > best_sc:
				best_sc = sc
				best = c
		out[a.id] = best
		taken.append(best)
	return out


## A spreader: out to my spot, ready for the pass.
func _spread_out(p: Dictionary) -> bool:
	var spot: Vector3 = p.spots[me.id]
	doing = "spread_out"
	_go(spot, _flat(spot - me.pos).length() > 4.0, 0.8)
	return true


## The carrier when a teammate called a screen for himself: keep the ball alive till the pick comes; then find him
## (freed: in reach with a clear lane), or the roller open in the paint; else the usual carry.
func _feed_screen(side: int, think: bool, p: Dictionary, hd: float) -> bool:
	if p.phase == "pick":
		doing = "use_screen"
		_hold_ball(side, hd)
		me.intent.move *= 0.6
		return true
	doing = "feed"
	if think:
		var who: Athlete = m.athletes[int(p["for"])]
		var d := _flat(who.pos - me.pos).length()
		if not who.is_down() and d > 3.0 and d < _pass_range() and _lane(me.pos, who.pos) > 1.5:
			_pass_to(who)
			return true
		var scr: Athlete = m.athletes[p.partner]
		if _hole_d(scr.pos, side) < PAINT_R and m.open_space(scr) > 2.0 and _lane(me.pos, scr.pos) > 1.5 \
				and _flat(scr.pos - me.pos).length() < _pass_range():
			_pass_to(scr)
			return true
	return false


## The carrier in a called LOB ("lob it to me", or a bot cutting): keep the ball alive; once the cutter is at the rim
## (inside 15 m, running at it or up in the air), lob it to where it'll be (_cut_lob: a person as if they run straight
## on and off the lip; a bot on its plan). Out of every defender's reach if it can; right at the rim, whatever.
func _lob_to_cutter(side: int, p: Dictionary, hd: float) -> bool:
	if p.get("lobbed", false):
		return false
	var c: Athlete = m.athletes[p.partner]
	var hoop := Arena.hole_center(side)
	var chd := _hole_d(c.pos, side)
	var closing := _flat(c.vel).dot(_flat(hoop - c.pos) / maxf(chd, 0.01))
	if chd < 15.0 and (closing > 5.0 or not c.grounded) and m.time - float(p.get("look_t", -1.0)) >= LOB_LOOK:
		p.look_t = m.time
		var jf := 0.0 if p.get("lip", false) or not _driven(c) else float(p.get("jet_from", 0.0))
		var jet := float(p.get("jet_at", 0.0))
		var lob := _cut_lob(me, c, side, jf, jet, true)
		if lob.is_empty() and (not c.grounded or chd < 7.0):
			lob = _cut_lob(me, c, side, jf, jet, false)
		if not lob.is_empty():
			me.intent.pass_dir = _flat(c.pos - me.pos)
			me.intent.pass_at = lob.at
			me.intent.pass_time = lob.t
			me.intent.pass_exact = jf <= 0.0
			me.intent.pass_ball = true
			p.lobbed = true
			doing = "lob"
			return true
	doing = "oop_wait"
	return _hold_ball(side, hd)


## People on the ball in a called play: where their next throw that isn't a shot goes (Intent.play_to, pass_at /
## pass_time, read by Match._throw_person). Worked out while they wind up a throw (it can only go then).
func _people_passes(bk: Dictionary) -> void:
	for a in m.athletes:
		if a.human and not _driven(a):
			a.intent.play_to = -1
			a.intent.pass_time = 0.0
			a.intent.pass_exact = false
	for t in 2:
		var p: Dictionary = bk.play[t]
		if p.is_empty() or not p.has("call"):
			continue
		var h: Athlete = m.athletes[p.handler]
		if not h.human or _driven(h) or not h.has_ball or h.charge < 0.0:
			continue
		var side := Match.attack_side(t)
		var to := -1
		var lob := {}
		var exact := false
		match String(p.name):
			"oop":
				var c: Athlete = m.athletes[p.partner]
				var jf := 0.0 if p.get("lip", false) or not _driven(c) else float(p.get("jet_from", 0.0))
				# (Worked out every LOB_LOOK s, or when the point is nearly due: in between it's the same point, sooner.)
				var due := float(p.get("lob_due", -1.0))
				if m.time - float(p.get("look_t", -1.0)) >= LOB_LOOK or (due > 0.0 and due - m.time < 0.28):
					p.look_t = m.time
					var l := _cut_lob(h, c, side, jf, float(p.get("jet_at", 0.0)), false)
					p.lob_at = l.get("at", Vector3.ZERO)
					p.lob_due = m.time + float(l.t) if not l.is_empty() else -1.0
					due = float(p.lob_due)
				if due > 0.0:
					lob = {"at": p.lob_at, "t": due - m.time}
				exact = jf <= 0.0
				to = c.id
			"pnr":
				if p.phase == "roll":
					to = int(p["for"]) if int(p["for"]) != h.id else int(p.partner)
			"spread":
				var o := _open_for(h, side, p)
				to = o.id if o != null else -1
			"bomb":
				lob = _bomb_lob_from(h, m.athletes[p.partner], side, false)
				to = int(p.partner)
		h.intent.play_to = to
		if to >= 0 and not lob.is_empty():
			h.intent.pass_at = lob.at
			h.intent.pass_time = lob.t
			h.intent.pass_exact = exact


## SPREAD with a person on the ball: the teammate their pass should find: open, in their reach (KICK_PASS at most), a
## clear lane (the spreaders a little first); null if nobody is.
func _open_for(h: Athlete, side: int, p: Dictionary) -> Athlete:
	var best: Athlete = null
	var best_sc := -INF
	# (at the match's pass speed, and no further than a bot's kick-out: KICK_PASS)
	var range_ := minf(pow(h.arm * m.pace_of(h), 2.0) / Ball.GRAVITY * 0.85, KICK_PASS)
	var foes := _foes(h.team)
	for a in m.athletes:
		if a.team != h.team or a == h or a.is_down():
			continue
		var d := _flat(a.pos - h.pos).length()
		if d < 3.0 or d > range_:
			continue
		var lane := 99.0
		for o in foes:
			lane = minf(lane, _seg_dist(o.pos, h.pos, a.pos))
		if lane < 1.2:
			continue
		var sc := minf(m.open_space(a), 8.0) + minf(lane, 4.0) * 0.5 + (a.pos.z - h.pos.z) * side * 0.05 \
				+ (1.5 if (p.spots as Dictionary).has(a.id) else 0.0)
		if sc > best_sc:
			best_sc = sc
			best = a
	return best


## The lob from passer to c on its cut at the hole (cut_path with jf / jet: c's plan): {at, t}, the first point of
## its flight where it can take the ball and dunk, at least 0.28 s off, that the passer's arm gets the ball to in time
## (clear: and out of every defender's reach on the way). On a JET cut that's 2-5.5 m out on its way in (the
## alley-oop's catch, then the dunk); off the lip, within dunk reach and high enough to dunk at once. {} if none.
func _cut_lob(passer: Athlete, c: Athlete, side: int, jf: float, jet: float, clear: bool) -> Dictionary:
	var path := cut_path(c, side, jf, jet, CUT_LOOK)
	var from := passer.throw_point()
	var w := Match.inherited(passer)
	var cap := passer.arm * m.pace_of(passer)   # (the match's pass speed: Match.pace_of)
	var foes := _foes(passer.team)
	var prev := INF
	for s in path:
		if not s[2]:
			continue
		var t: float = s[0]
		var at: Vector3 = s[1]
		var chd := _hole_d(at, side)
		var ok_spot := false
		if jf > 0.0:
			if chd > prev + 0.001:
				break   # past its nearest to the hole
			prev = chd
			ok_spot = chd >= 2.4 and chd <= 5.5
		else:
			ok_spot = chd < Match.DUNK_REACH - 0.2 and (s[3] as Vector3).y > Arena.HOLE_Y - 0.3
		if t < 0.28 or not ok_spot:
			continue
		var d := at - from
		var v := Vector3(d.x / t, (d.y + 0.5 * Ball.GRAVITY * t * t) / t, d.z / t)
		if (v - w).length() > cap or (clear and not _lob_clear_vs(foes, from, v, t)):
			continue
		return {"at": at, "t": t}
	return {}


## Where c will be, tick by tick over `secs` s, cutting at the hole at `side` the way a set play's cutter does
## (_cut_oop): sprinting straight at it; jf > 0: taking off jf m out once fast and square to it and JETting `jet` s
## into the air (never up to speed in time: on up the mound); jf = 0: on up the mound and off the lip. Run on a
## stand-in with the robot's own physics (Athlete.tick: the ramp, the lip, the beam), alone on the pitch, until it
## comes down again. [[t, centre, in the air, feet], ...].
static func cut_path(c: Athlete, side: int, jf: float, jet: float, secs: float) -> Array:
	var g := stand_in(c)
	var hoop := Arena.hole_center(side)
	var lip := jf <= 0.0
	var jet_t := jet if not g.grounded and not lip else 0.0
	var flew := not g.grounded
	var dt := 1.0 / 60.0
	var t := 0.0
	var out := []
	while t < secs:
		var to := Vector3(hoop.x - g.pos.x, 0, hoop.z - g.pos.z)
		var hd := to.length()
		var it := g.intent
		it.clear()
		it.move = to / maxf(hd, 0.01)
		if g.grounded:
			if flew:
				break
			it.sprint = true
			if not lip:
				var v := Vector3(g.vel.x, 0, g.vel.z)
				if hd <= jf and hd > 0.1 and v.dot(to / hd) > 7.0 * Athlete.pace and v.normalized().dot(to / hd) > 0.95:
					it.jump = true
					jet_t = jet
				elif hd < jf - 1.5:
					lip = true
		elif jet_t > 0.0 and g.ability == "jet" and not g.jet_used and g.ability_cd <= 0.0 and g.air_time >= jet_t:
			it.ability = true
		if g.state == Athlete.State.RUN:
			if it.jump and g.grounded:
				g.jump()
			if it.ability:
				# Match.use_ability's JET in the air.
				g.vel.y = Athlete.JET_UP
				g.vel.x += it.move.x * Athlete.JET_FORWARD
				g.vel.z += it.move.z * Athlete.JET_FORWARD
				g.jet_used = true
				g.ability_cd = g.ability_cooldown
				g.ability_t = 0.35
		g.tick(dt)
		t += dt
		flew = flew or not g.grounded
		out.append([t, g.center(), not g.grounded, g.pos])
	return out


## A copy of a to try things on (every plain variable; a fresh intent).
static func stand_in(a: Athlete) -> Athlete:
	var g := Athlete.new()
	for pr in a.get_property_list():
		if (pr.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) and pr.name != "intent":
			var v = a.get(pr.name)
			g.set(pr.name, v.duplicate() if v is Array else v)
	return g


# --- the tip-off ---

## How long a sprint to p takes from how a is moving now: speeding up its own ramp to its own top speed.
static func sprint_eta(a: Athlete, p: Vector3) -> float:
	var to := Vector3(p.x - a.pos.x, 0, p.z - a.pos.z)
	var d := to.length()
	if d < 0.01:
		return 0.0
	return a.sprint_eta(d, maxf(Vector3(a.vel.x, 0, a.vel.z).dot(to / d), 0.0))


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


## Whether the ball (a pass, in flight) comes within reach of me as I run on the way I'm going (Athlete.run_ahead),
## at a height I can catch it, in the next 1.2 s (the ball's own path, without its homing).
func _pass_meets_run() -> bool:
	var b := m.ball
	var p := b.pos
	var v := b.vel
	var h := 1.0 / 30.0
	for i in 36:
		v.y -= Ball.GRAVITY * h
		p += v * h
		var at := me.pos + me.run_ahead((i + 1) * h)
		var y := p.y - at.y
		if y < 0.2:
			return false
		if _flat(p - at).length() < Match.GRAB_REACH + 0.3 and y < me.height() + 0.3 + Match.GRAB_REACH:
			return true
	return false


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
		var run := _flat(me.vel)
		if m.ball.kind == "pass" and m.ball.pass_target == me and run.length() > 2.0 and _pass_meets_run():
			# A pass led for my run (it homes in on where I'll be: Athlete.run_ahead): keep running and it comes to me.
			# Turning for the ball costs a run that takes seconds to build back up (the acceleration ramp).
			me.intent.move = run.normalized()
			me.intent.sprint = me.stamina > 0.1
		else:
			_go(spot, true, 0.4)
		if _jump_ball_jump():
			return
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


## Jump balls (Match.jump_balls): a pass on its way down with someone of theirs near where it comes down (JB_NEAR of
## where my hands meet it at the top of my jump). Get under that point and jump so the top of the jump meets it, as at
## the tip-off, off by skill (jb_err, drawn once a pass). True while it's such a ball (jumped, or waiting to); false
## leaves the jump to the usual rule.
func _jump_ball_jump() -> bool:
	if not m.jump_balls:
		return false
	var b := m.ball
	if b.holder != null or b.kind != "pass" or b.at_hole or b.tipoff:
		return false
	var jv := Athlete.JUMP_V * me.jump_mult
	var apex_t := jv / Athlete.GRAVITY
	var reach := me.pos.y + jv * jv / (2.0 * Athlete.GRAVITY) + me.height() + 0.3 + 0.8
	var meet_t := _ball_time_to(reach)
	if meet_t > 2.0:
		return false
	var at := b.pos + _flat(b.vel) * meet_t
	var contested := false
	for o in _opponents():
		if _flat(o.pos - at).length() < JB_NEAR:
			contested = true
	if not contested:
		return false
	if not me.grounded:
		return true
	_go(at, true, 0.3)
	if _flat(me.pos + _flat(me.vel) * apex_t - at).length() > 0.9 and _flat(me.pos - at).length() > 0.7:
		return true   # not under it (yet): a jump off to the side meets it on the way down, if at all
	var thrown := m.time - b.flight
	if absf(thrown - jb_ball) > 0.001:
		jb_ball = thrown
		jb_err = rng.randfn(0.0, lerpf(0.16, 0.04, skill))
	if meet_t - apex_t <= jb_err:
		me.intent.jump = true
	return true


# --- defensive calls ---
# A person calls a defence with the call keys without the ball (Match.DEF_CALLS: 1 / d-pad up BLITZ, 2 / left MAN,
# 3 / right ZONE, 4 / down SPY; their Defensive calls setting, on to start). Match keeps it as their team's
# (Match.defence, defence_by) until the team gets the ball, a score or a restart, or another call; the caller's bot
# teammates here (_def_crew: not the caller) play it while the other team has the ball:
#   blitz  everyone in the crew goes at the carrier wherever it is: no picking it up in front, the centre leaves its paint.
#   man    each marks the opponent matched to it (_man_marks, made at the call: by position, centre on centre, wing on
#          wing, guard on guard; two bots swap men when that's MAN_SWAP m nearer in all), tight (MAN_GAP), goal-side and
#          ball-side of him; on him when he has it. A man who's down: the usual defence till he's up. With the help
#          (_def_help): the centre sags into the paint as the ball comes near, and with nobody on the ball (the
#          caller off it) the nearest of the rest picks the carrier up, or steps up to a driver.
#   zone   two of the crew hold the lanes from the carrier to its two receivers (ZONE_K of the way out; the pairing
#          nearest in all), and when it's thrown go for the first point of the pass they can get to before it does
#          (_zone_spot: the interception) and jump for it. A third (no person on the team: a tool's) plays as ever.
#          The help as in man.
#   spy    one (the quickest that isn't the heavy, if there's a choice) shadows their most dangerous slasher (their
#          Vector nearest our hole, else their wing; _spy_target) goal-side, SPY_GAP off, and goes up with him; the
#          biggest of the rest protects the paint (the centre's home defence, _defend_rim); any others as ever.
# A loose ball is everyone's as ever (ZONE: their pass in the air is the interception). A team with no person never
# gets a call: today's defence (selfplay.gd --defcall / --autodef measure them).
const MAN_GAP := 1.4          # m off the man, toward our hole and the ball
const MAN_SWAP := 12.0        # m nearer in all: two bots swap men at the call
const ZONE_K := 0.55          # of the way from the carrier to a receiver: where the lane is held
const SPY_GAP := 2.2          # m off the slasher, goal-side
const JB_NEAR := 3.5          # m: someone of theirs this near where a pass meets my hands: a jump ball (_jump_ball_jump)
const MARK_HOLE_R := HOME_R - 0.5   # m: a marker follows its man up the mound, but no nearer the hole than this
const SAG_D := 18.0           # m: MAN and ZONE's centre sags home into our paint once the carrier is this near our hole
const ON_BALL_D := 4.0        # m: one of ours this near the carrier is on the ball (else MAN and ZONE pick him up)


## A spot to mark someone from: inside the glass, up the mound too (where a man goes, his marker goes), but not in
## the hole: no nearer it than MARK_HOLE_R.
func _mark_spot(p: Vector3) -> Vector3:
	var q := Vector3(clampf(p.x, -Arena.HALF_WID + 0.5, Arena.HALF_WID - 0.5), 0,
			clampf(p.z, -Arena.BACK_Z + 1.0, Arena.BACK_Z - 1.0))
	for side in [-1, 1]:
		var c := Arena.hole_center(side)
		var off := Vector3(q.x - c.x, 0, q.z - c.z)
		if off.length() < MARK_HOLE_R:
			off = (off if off.length() > 0.01 else Vector3(0, 0, -side)).normalized() * MARK_HOLE_R
			q = Vector3(c.x + off.x, 0, c.z + off.z)
	return q


## My part in my team's called defence with `carrier` on the ball, if I'm in its crew. True if it set the intent.
func _called_defence(side: int, carrier: Athlete, think: bool) -> bool:
	var call := String(m.defence[me.team])
	if call == "" or int(m.defence_by[me.team]) == me.id:
		return false
	match call:
		"blitz":
			doing = "blitz"
			_chase_carrier(carrier, think)
			return true
		"man":
			return _man(side, carrier, think)
		"zone":
			return _zone(side, carrier, think)
		"spy":
			return _spy(side, carrier, think)
	return false


## A loose ball while my team's ZONE is on: their pass in the air, the interception. True if it set the intent.
func _called_loose(side: int, think: bool) -> bool:
	if String(m.defence[me.team]) != "zone" or int(m.defence_by[me.team]) == me.id:
		return false
	var b := m.ball
	if b.kind != "pass" or b.thrower == null or b.thrower.team == me.team or b.at_hole:
		return false
	var spot := _zone_spot()
	if spot.x == INF:
		return false
	doing = "pick"
	_go(spot, true, 0.3)
	if not _jump_ball_jump() and me.grounded and b.vel.y < 0.0 and b.pos.y > 2.6 \
			and _flat(b.pos - me.pos).length() < 2.0:
		me.intent.jump = think
	return true


## The robots that play team t's called defence here: bots on this PC, up, not the caller; by id.
func _def_crew(t: int) -> Array[Athlete]:
	var out: Array[Athlete] = []
	for a in m.athletes:
		if a.team == t and a.id != int(m.defence_by[t]) and not a.is_down() and _driven(a):
			out.append(a)
	return out


## MAN: who marks whom on team t (athlete id -> the opponent's id), made once a call (kept in the book).
func _man_marks(t: int) -> Dictionary:
	var bk := book(m)
	if not bk.has("man"):
		bk["man"] = [{}, {}]
	var memo: Dictionary = bk.man[t]
	if memo.get("t", -1.0) == float(m.defence_t[t]) and memo.get("by", -2) == int(m.defence_by[t]):
		return memo.marks
	var mine := team_positions(m, t)
	var theirs := team_positions(m, 1 - t)
	var of_pos := {}
	for id in theirs:
		of_pos[theirs[id]] = id
	var marks := {}
	for id in mine:
		marks[id] = int(of_pos.get(mine[id], -1))
	var crew := _def_crew(t)
	for i in crew.size():
		for j in range(i + 1, crew.size()):
			var a := crew[i]
			var c := crew[j]
			if int(marks[a.id]) < 0 or int(marks[c.id]) < 0:
				continue
			var ma: Athlete = m.athletes[marks[a.id]]
			var mc: Athlete = m.athletes[marks[c.id]]
			var now := _flat(ma.pos - a.pos).length() + _flat(mc.pos - c.pos).length()
			var swap := _flat(mc.pos - a.pos).length() + _flat(ma.pos - c.pos).length()
			if now - swap > MAN_SWAP:
				marks[a.id] = mc.id
				marks[c.id] = ma.id
	bk.man[t] = {"t": float(m.defence_t[t]), "by": int(m.defence_by[t]), "marks": marks}
	return marks


## MAN and ZONE keep three rules of the usual defence: the centre sags home into our paint (_defend_rim) once the
## carrier is within SAG_D of our hole (not when its own man has the ball); and the nearest of the rest of the crew
## steps up to a carrier driving past everyone (_beat_driver: the help), or picks him up when nobody of ours is on the
## ball (within ON_BALL_D: the caller playing it is the scheme as called), in front while he's far off as in _defend.
## True if it set the intent.
func _def_help(side: int, carrier: Athlete, think: bool, man: Athlete = null) -> bool:
	var own := -side
	if position == "centre":
		if man == carrier or _hole_d(carrier.pos, own) >= SAG_D:
			return false
		_defend_rim(side, carrier, think)
		doing = "sag_" + doing
		return true
	var my_d := _flat(carrier.pos - me.pos).length()
	for a in _def_crew(me.team):
		if a != me and pos_of.get(a.id, "") != "centre" and _flat(carrier.pos - a.pos).length() < my_d:
			return false
	if _beat_driver(carrier, own):
		doing = "help"
		_chase_carrier(carrier, think)
		return true
	for t in _mates():
		if _flat(t.pos - carrier.pos).length() < ON_BALL_D:
			return false
	doing = "pick_up"
	if _hole_d(carrier.pos, own) > PICKUP_D and my_d > 2.5:
		_go(_on_pitch(carrier.pos + _flat(Arena.hole_center(own) - carrier.pos).normalized() * 5.5), true, 0.6)
		return true
	_chase_carrier(carrier, think)
	return true


func _man(side: int, carrier: Athlete, think: bool) -> bool:
	var mid := int(_man_marks(me.team).get(me.id, -1))
	if mid < 0:
		return false
	var man: Athlete = m.athletes[mid]
	if _def_help(side, carrier, think, man):
		return true
	if man == carrier:
		doing = "man_ball"
		_chase_carrier(carrier, think)
		return true
	if man.is_down():
		return false
	doing = "man"
	var hole := Arena.hole_center(-side)
	var way := (_flat(carrier.pos - man.pos).normalized() + _flat(hole - man.pos).normalized()).normalized()
	var spot := _mark_spot(man.pos + _flat(man.vel) * 0.25 + way * MAN_GAP)
	_go(spot, _flat(spot - me.pos).length() > 2.0, 0.4)
	return true


## ZONE: the lanes from the carrier to its receivers (the most dangerous first: nearest our hole), and which of the
## crew holds which: {athlete id: lane index}; the pairing nearest in all.
func _zone_lanes(t: int, carrier: Athlete) -> Array:
	var own := -Match.attack_side(t)
	var recv: Array[Athlete] = []
	for o in _foes(t):
		if o != carrier:
			recv.append(o)
	recv.sort_custom(func(a, b): return _hole_d(a.pos, own) < _hole_d(b.pos, own))
	var lanes := []
	for r in recv:
		lanes.append(_mark_spot(carrier.pos.lerp(r.pos, ZONE_K)))
	return lanes


func _zone(side: int, carrier: Athlete, think: bool) -> bool:
	var lanes := _zone_lanes(me.team, carrier)
	var crew := _def_crew(me.team)
	if lanes.is_empty() or crew.is_empty():
		return false
	# Every way of giving lanes to the crew (each lane one, at most as many as lanes), the nearest in all.
	var best := {}
	var best_d := INF
	var n := mini(lanes.size(), crew.size())
	for pick in _pairings(crew.size(), lanes.size(), n):
		var d := 0.0
		for k in pick.size():
			if int(pick[k]) >= 0:
				d += _flat((lanes[pick[k]] as Vector3) - crew[k].pos).length()
		if d < best_d - 0.001:
			best_d = d
			best = {}
			for k in pick.size():
				if int(pick[k]) >= 0:
					best[crew[k].id] = int(pick[k])
	if not best.has(me.id):
		return false
	if _def_help(side, carrier, think):
		return true
	doing = "zone"
	var spot: Vector3 = lanes[best[me.id]]
	_go(spot, _flat(spot - me.pos).length() > 3.0, 0.5)
	return true


## Every way to give each of `people` a lane (0..lanes-1) or none (-1), each lane at most once, exactly n of them given.
static func _pairings(people: int, lanes: int, n: int) -> Array:
	var out := []
	var cur := []
	cur.resize(people)
	_pair_step(0, people, lanes, n, cur, {}, out)
	return out


static func _pair_step(i: int, people: int, lanes: int, n: int, cur: Array, used: Dictionary, out: Array) -> void:
	if i == people:
		if used.size() == n:
			out.append(cur.duplicate())
		return
	for l in range(-1, lanes):
		if l >= 0 and used.has(l):
			continue
		cur[i] = l
		if l >= 0:
			used[l] = true
		_pair_step(i + 1, people, lanes, n, cur, used, out)
		if l >= 0:
			used.erase(l)


## ZONE, their pass in the air: the first point of its flight (sampled every 0.05 s for 2 s) where my hands reach it,
## standing or at the top of a jump, that I can sprint to before it gets there. INF if none.
func _zone_spot() -> Vector3:
	var b := m.ball
	var p := b.pos
	var v := b.vel
	var jv := Athlete.JUMP_V * me.jump_mult
	var top := me.height() + 0.3 + Match.GRAB_REACH + jv * jv / (2.0 * Athlete.GRAVITY)
	for i in 40:
		var t := 0.05 * (i + 1)
		v.y -= Ball.GRAVITY * 0.05
		p += v * 0.05
		var gy := Arena.ground_y(p.x, p.z)
		if p.y < gy + 0.4:
			break
		if p.y - gy > top or t < 0.15:
			continue
		var at := Vector3(p.x, gy, p.z)
		if sprint_eta(me, at) <= t:
			return at
	return Vector3(INF, 0, 0)


## SPY: their most dangerous slasher: their Vector nearest our hole, else their wing (by position).
func _spy_target(t: int) -> Athlete:
	var own := -Match.attack_side(t)
	var best: Athlete = null
	for o in _foes(t):
		if o.role == "dasher" and (best == null or _hole_d(o.pos, own) < _hole_d(best.pos, own)):
			best = o
	if best != null:
		return best
	var pos := team_positions(m, 1 - t)
	for id in pos:
		if pos[id] == "wing" and not m.athletes[id].is_down():
			return m.athletes[id]
	return null


func _spy(side: int, carrier: Athlete, think: bool) -> bool:
	var crew := _def_crew(me.team)
	var tgt := _spy_target(me.team)
	if tgt == null or crew.is_empty():
		return false
	# The spy: the quickest that isn't the heavy (if there's a choice), the nearer the slasher breaking a tie.
	var spy: Athlete = null
	var spy_sc := -INF
	for a in crew:
		var sc := (0.0 if a.role == "crusher" and crew.size() > 1 else 10.0) + a.speed_mult * a.sprint_mult * 5.0 \
				- _flat(a.pos - tgt.pos).length() * 0.01
		if sc > spy_sc:
			spy_sc = sc
			spy = a
	if me == spy:
		if tgt == carrier:
			doing = "spy_ball"
			_chase_carrier(carrier, think)
			return true
		doing = "spy"
		var hole := Arena.hole_center(-side)
		var way := (_flat(hole - tgt.pos).normalized() * 0.7 + _flat(carrier.pos - tgt.pos).normalized() * 0.3).normalized()
		var spot := _mark_spot(tgt.pos + _flat(tgt.vel) * 0.3 + way * SPY_GAP)
		_go(spot, _flat(spot - me.pos).length() > 2.0, 0.4)
		# Up with him when he goes up near me (an alley-oop's catch, a dunk).
		if not tgt.grounded and me.grounded and tgt.pos.y > me.pos.y + 0.8 and _flat(tgt.pos - me.pos).length() < 3.5:
			me.intent.jump = true
		return true
	# The paint: the biggest of the rest.
	var big: Athlete = null
	for a in crew:
		if a != spy and (big == null or a.size > big.size + 0.001):
			big = a
	if me != big:
		return false
	_defend_rim(side, carrier, think)
	doing = "paint_" + doing
	return true


# --- the kickoff (Match: "the kickoff") ---
# Lined up: the bots of a team with no person on it pick its formation once, with a play call as people do (the
# kickers now and then the onside set-up, more often trailing late, else cover; the receivers a return wall left or
# right or the middle wedge, now and then everyone deep), and everyone goes to its spot. The kicker waits a moment
# (longer with people in the match, so they can call and set), then kicks: deep, a little varied, or short in front of
# the returners when its team set up onside.
# The kick in the air: whichever receiver would get under it first takes it (a person counts: the bots leave it to
# them) and the rest set up their wall up the floor from it; the kickers run down their lanes, closing in once near,
# and chase a short one (theirs once it has gone kick_onside past the line).
# The return: the returner runs behind its wall for a moment (the formation's side), then plays it as any carrier;
# its teammates take on whoever comes at it (their melee moves shove or flatten them); the kickers come down their
# lanes and tackle. Once the returner is past halfway, or the return is over, it's ordinary play.
const KICK_WAIT := 1.0         # s the kicker waits with only bots in the match ...
const KICK_WAIT_PEOPLE := 2.4  # ... and with a person (up to 0.6 s more), time to call a formation and settle
const ONSIDE_TRY := 0.12       # a kicking team of bots sets up onside this often (and 0.35 more trailing in the last 45 s)
const RETURN_RUN := 1.6        # s the returner runs behind its wall before it plays it as any carrier
const LANE_NEAR := 11.0        # m: coverage keeps to its lane until this near the ball or the returner
# The receivers' wall, (right, up the floor) in m from where the kick comes down or the returner, by formation, for
# the blockers in kick_order's order after the returner.
const WALL := {"wedge": [Vector2(-2.5, 4.5), Vector2(2.5, 4.5), Vector2(-5, 7), Vector2(5, 7)],
		"deep": [Vector2(-2.0, 5.0), Vector2(2.0, 5.0), Vector2(-4, 8), Vector2(4, 8)],
		"left": [Vector2(-3, 4), Vector2(-7, 6), Vector2(-11, 8), Vector2(1, 6)],
		"right": [Vector2(3, 4), Vector2(7, 6), Vector2(11, 8), Vector2(-1, 6)]}


## The kickoff's parts this tick; false when it's ordinary play.
func _kick_part(side: int, think: bool) -> bool:
	var b := m.ball
	if b.kick == "set" and m.phase == Match.Phase.KICKOFF:
		_kick_lined_up(think)
		return true
	if b.kick == "air" and b.holder == null:
		_kick_in_air(think)
		return true
	var r := b.holder
	if b.kick_ret >= 0 and r != null and r.id == b.kick_ret and m.phase == Match.Phase.PLAY \
			and r.pos.z * m.kick_side() > 0.0:
		return _kick_return(side, think, r)
	return false


## A person (not a bot here) plays on team t.
func _people_on(t: int) -> bool:
	for a in m.athletes:
		if a.team == t and a.human and not _driven(a):
			return true
	return false


func _kick_lined_up(think: bool) -> void:
	var b := m.ball
	var kicking := me.team == b.kick_team
	var t0 := m.time - b.kick_t
	if absf(t0 - kick_seen) > 0.01:
		# A new line-up: my plan for it.
		kick_seen = t0
		var wait := KICK_WAIT
		if _people_on(0) or _people_on(1):
			wait = KICK_WAIT_PEOPLE + rng.randf_range(0.0, 0.6)
		kick_wait = minf(wait, m.kick_time - 0.25)
		# The first bot of a team with nobody on it to set up picks the formation.
		var bk := book(m)
		var picked: Array = bk.get("kick_picked", [-INF, -INF])
		if absf(float(picked[me.team]) - t0) > 0.01 and not _people_on(me.team):
			picked[me.team] = t0
			bk["kick_picked"] = picked
			me.intent.call = _kick_pick(kicking)
	if me.has_ball:
		doing = "kicker"
		if b.kick_t >= kick_wait and think:
			var short := m.kick_form(me.team) == "onside"
			me.intent.pass_ball = true
			me.intent.pass_at = Match.kick_spot(me.team, short, rng, m.kick_onside)
			me.intent.pass_time = Match.KICK_HANG_SHORT if short else Match.KICK_HANG
			doing = "kick"
		return
	var spot := m.kick_spot_of(me)
	if kicking:
		kick_lane = spot.x
	doing = "lineup"
	_go(spot, _flat(spot - me.pos).length() > 5.0, 0.8)


## The formation a team of bots calls when lined up (a play call: Match.KICK_FORMS).
func _kick_pick(kicking: bool) -> String:
	if kicking:
		var late: bool = m.score[me.team] < m.score[1 - me.team] and m.clock < 45.0 and not m.overtime
		return "lob" if rng.randf() < ONSIDE_TRY + (0.35 if late else 0.0) else "spread"
	var r := rng.randf()
	return "long" if r < 0.1 else ("lob" if r < 0.4 else ("screen" if r < 0.7 else "spread"))


## Where my place in the receivers' wall is, from p (where the kick comes down, or the returner): WALL by formation.
func _wall_spot(p: Vector3) -> Vector3:
	var s := m.kick_side()
	var order := m.kick_order(me.team)
	var offs: Array = WALL.get(m.kick_form(me.team), WALL.wedge)
	var o: Vector2 = offs[clampi(order.find(me) - 1, 0, offs.size() - 1)]
	# Their right is +s x; up the floor (toward the hole they attack) is -s z.
	return _on_pitch(p + Vector3(s * o.x, 0, -s * o.y), 1.5)


func _kick_in_air(think: bool) -> void:
	var b := m.ball
	var spot := _ball_spot()
	var s := m.kick_side()
	if me.team != b.kick_team:
		# The receiver who'd get there first takes it (a person among them, the bots leave it to them).
		var catcher: Athlete = null
		var best := INF
		for a in m.athletes:
			if a.team == me.team and not a.is_down():
				var eta := sprint_eta(a, spot)
				if eta < best:
					best = eta
					catcher = a
		if catcher == me:
			doing = "catch"
			_go(spot, true, 0.4)
			if b.pos.y > 2.6 and b.vel.y < 0.0 and _flat(b.pos - me.pos).length() < 2.0 and me.grounded:
				me.intent.jump = think
			return
		doing = "wall"
		for o in _opponents():
			if _flat(o.pos - spot).length() < 9.0 and _flat(o.pos - me.pos).length() < 4.0 \
					and _try_tackle(o, think and rng.randf() < 0.5):
				return
		_go(_wall_spot(spot), true)
		return
	# The kicking team: a short one is ours to chase (the two nearest; we may take it past kick_onside) ...
	if spot.z * s < m.kick_onside + 8.0:
		var mine := _mates()
		mine.append(me)
		mine.sort_custom(func(x, y): return _flat(x.pos - spot).length() < _flat(y.pos - spot).length())
		if mine.find(me) <= 1:
			doing = "onside"
			for o in _opponents():
				if _flat(o.pos - spot).length() < 2.0 and _flat(o.pos - me.pos).length() < 4.0 \
						and _try_tackle(o, think and rng.randf() < 0.6):
					return
			_go(spot, true, 0.4)
			return
	# ... else down the lanes, closing in once near.
	doing = "cover"
	var to_go := (spot.z - me.pos.z) * s
	var x := spot.x if to_go < LANE_NEAR else lerpf(kick_lane, spot.x, 0.2)
	_go(_on_pitch(Vector3(x, 0, spot.z - s * (2.0 if to_go > 4.0 else 0.0)), 1.0), true)


## The return (r has it, short of halfway). False: play it as ordinary play (the returner, once its run is over).
func _kick_return(side: int, think: bool, r: Athlete) -> bool:
	var s := m.kick_side()
	if r == me:
		if hold_t > RETURN_RUN:
			return false
		var opps := _opponents()
		var threat := _nearest(opps, me.pos)
		if threat != null and _flat(threat.pos - me.pos).length() < 3.0:
			return think and me.tackle_cd <= 0.0 and _melee_out(side, opps, Arena.hole_center(side))
		# Up the floor behind the wall, toward the formation's side.
		var form := m.kick_form(me.team)
		var lat := -1.0 if form == "left" else (1.0 if form == "right" else 0.0)
		doing = "return"
		_go(_on_pitch(me.pos + Vector3(s * lat * 5.0, 0, side * 10.0), 1.5), true)
		return true
	if me.team == r.team:
		# The wall: take on whoever's nearest coming at the returner.
		doing = "block"
		var foe: Athlete = null
		var fd := 12.0
		for o in _opponents():
			var d := _flat(r.pos - o.pos).length()
			if d < fd:
				fd = d
				foe = o
		if foe == null:
			_go(_wall_spot(r.pos), true)
			return true
		if _flat(foe.pos - me.pos).length() < 4.0 and _try_tackle(foe, think):
			return true
		_go(foe.pos.lerp(r.pos, 0.3), true)
		return true
	# Coverage: down the lane, then at him.
	doing = "cover"
	if _flat(r.pos - me.pos).length() < LANE_NEAR:
		_chase_carrier(r, think)
		return true
	_go(_on_pitch(Vector3(lerpf(kick_lane, r.pos.x, 0.35), 0, r.pos.z - s * 2.0), 1.0), true)
	return true


# --- the inbound chute (Match: "the inbound chute") ---
# After a score with restart "inbound" nobody is moved: the bots set up from where they are, walking through the goal
# pause, and play it out once the hatch opens. One plan per goal, on the book (_inbound_plan), the same for every bot.
# The inbounding team (the one scored on): whoever would get to the hatch first takes the ball (a person counts: the
# bots leave it to them, unless they haven't gone for it INBOUND_WAIT s after it's up). It waits beside the hatch on
# its own side as the ball comes up, takes it, and with the shield on runs it up the floor round the press, moving it
# on just before the shield goes if someone's on it (or early, to a mate wide open well up the floor). The others get
# open: a short outlet up the floor on the side the defence is thinner (the guard first), the other (not the centre)
# runs the floor long on the far side; a centre is a short outlet on the far side.
# The defence (the scorers) picks once per goal, as the goal pause starts: PRESS when two of them are near the hatch
# (more often trailing; always trailing late): the nearest stands at the ring's edge up the floor from the hatch, the
# next denies the short outlet (and hits it if it can), the centre goes home; while the carrier's shield is up they
# stay on it (their hits can't land) and hit the moment it's gone, and the press runs on INBOUND_PRESS s after that.
# Else BACK: the nearest picks the ball up in front well up the floor, the other drops into its own half on the long
# runner's side, the centre goes home; once it's picked up, ordinary defence (no full-court press: PICKUP_D).
const INBOUND_WAIT := 1.2      # s the ball is up before a bot takes it from a person who hasn't gone for it
const INBOUND_PRESS := 2.5     # s after the shield the press goes on chasing the carrier past PICKUP_D
const PRESS_NEAR := 16.0       # m from the hatch: a defender this near counts toward pressing


## The plan for the inbound after this goal (made by the first bot to ask, then the same for all): {key (the score),
## team (inbounding), at (the hatch), roles (athlete id -> pick / outlet / outlet2 / run; press / deny / contain / back
## / home), picker (id), press (bool), lat (+1 / -1: the side of the floor the outlets go to), seen (when a shield was
## last seen up on the carrier)}.
func _inbound_plan() -> Dictionary:
	var bk := book(m)
	var key: int = m.score[0] * 1000 + m.score[1]
	var p: Dictionary = bk.get("inbound", {})
	if int(p.get("key", -1)) == key:
		return p
	var t := m.restart_team
	var at := m.chute_spot(-Match.attack_side(t))
	p = {"key": key, "team": t, "at": at, "roles": {}, "picker": -1, "press": false, "lat": 1.0, "seen": -INF}
	# The outlets go to the side of the floor the defence is thinner on.
	var lean := 0.0
	var near := 0
	for o in m.athletes:
		if o.team != t and not o.is_down():
			lean += clampf(o.pos.x - at.x, -10.0, 10.0)
			if _flat(o.pos - at).length() < PRESS_NEAR:
				near += 1
	p.lat = -1.0 if lean > 0.0 else 1.0
	# The defence: press or back.
	var lead: int = m.score[1 - t] - m.score[t]   # the scorers'
	var chance := (0.25 + 0.3 * skill) if near >= 2 else 0.05
	if lead < 0:
		chance += 0.35
		if m.clock < 45.0 and not m.overtime:
			chance = 1.0
	p.press = rng.randf() < chance
	# Who does what. The inbounding team: the picker, then the outlets (the guard short, the other long; the centre
	# short on the far side). The defence: the two who aren't the centre by distance from the hatch.
	var pos_in := team_positions(m, t)
	var pos_def := team_positions(m, 1 - t)
	var pk := _inbound_picker(p)
	p.picker = pk.id if pk != null else -1
	var rest: Array[Athlete] = []
	var def: Array[Athlete] = []
	for a in m.athletes:
		if a.team == t and a.id != p.picker:
			rest.append(a)
		elif a.team != t and pos_def.get(a.id, "") != "centre":
			def.append(a)
		elif a.team != t:
			p.roles[a.id] = "home"
	rest.sort_custom(func(x, y): return _outlet_rank(pos_in.get(x.id, "")) < _outlet_rank(pos_in.get(y.id, "")))
	for i in rest.size():
		var pn: String = pos_in.get(rest[i].id, "")
		p.roles[rest[i].id] = "outlet2" if pn == "centre" else ("outlet" if i == 0 else "run")
	if p.picker >= 0:
		p.roles[p.picker] = "pick"
	def.sort_custom(func(x, y): return _flat(x.pos - at).length() < _flat(y.pos - at).length())
	for i in def.size():
		p.roles[def[i].id] = (["press", "deny"] if p.press else ["contain", "back"])[mini(i, 1)]
	bk["inbound"] = p
	return p


static func _outlet_rank(pos: String) -> int:
	return {"guard": 0, "wing": 1, "centre": 2}.get(pos, 1)


## Who takes the ball out of the chute: whoever of the inbounding team would get to the hatch first (the one picked
## already a little ahead: no swapping on a hair). A person counts, until the ball's been up INBOUND_WAIT s without
## them going for it: then the bots take it.
func _inbound_picker(p: Dictionary) -> Athlete:
	var b := m.ball
	var late := b.chute == "up" and b.chute_t > m.chute_rise + INBOUND_WAIT
	var best: Athlete = null
	var best_t := INF
	for a in m.athletes:
		if a.team != int(p.team) or a.is_down():
			continue
		if late and a.human and not _driven(a):
			continue
		var eta := sprint_eta(a, p.at) - (0.4 if a.id == int(p.picker) else 0.0)
		if eta < best_t:
			best_t = eta
			best = a
	return best


## Where a role stands for the inbound (the hatch at p.at; up: the way the inbounding team attacks).
func _inbound_spot(p: Dictionary, role: String) -> Vector3:
	var at: Vector3 = p.at
	var up := -signf(at.z)
	var lat := float(p.lat)
	match role:
		"pick":
			return at - Vector3(0, 0, up) * 1.1   # beside the hatch, on our own side: take it facing up the floor
		"outlet":
			return _on_pitch(at + Vector3(lat * 7.0, 0, up * 9.0), 1.5)
		"outlet2":
			return _on_pitch(at + Vector3(-lat * 8.0, 0, up * 5.0), 1.5)
		"run":
			return _on_pitch(Vector3(-lat * 10.0, 0, up * 6.0), 1.5)
		"press":
			return at + Vector3(0, 0, up) * (Match.CHUTE_RING + me.radius() + 0.3)
		"deny":
			var o := _inbound_role_of(p, "outlet")
			if o == null:
				o = _inbound_role_of(p, "outlet2")
			if o != null:
				var d := _flat(o.pos - at)
				return at + d * 0.55 if d.length() * 0.55 > Match.CHUTE_RING + 0.8 else at + d.normalized() * (Match.CHUTE_RING + 0.8)
			return at + Vector3(lat * 5.0, 0, up * 5.0)
		"contain":
			return _on_pitch(at + Vector3(0, 0, up * 13.0))
		"back":
			return _on_pitch(Vector3(-lat * 8.0, 0, up * 12.0), 1.5)
	return _round_hole(-Match.attack_side(me.team), 0.0, HOME_R)   # home


func _inbound_role_of(p: Dictionary, role: String) -> Athlete:
	for id in p.roles:
		if p.roles[id] == role and int(p.team) == m.athletes[id].team:
			return m.athletes[id]
	return null


## The goal pause with restart "inbound": walk to my spot for the inbound (nobody's moved when it opens). False when
## there won't be one (the goal ended the match).
func _inbound_setup(_side: int) -> bool:
	if m.overtime or (m.clock <= 0.0 and m.score[0] != m.score[1]):
		return false
	var p := _inbound_plan()
	var role: String = p.roles.get(me.id, "back")
	doing = "inbound_" + role
	_go(_inbound_spot(p, role), false, 0.6)
	return true


## The ball in the chute: the picker goes to take it as it comes up, the others to their spots (sprinting now).
func _chute_part(side: int, think: bool) -> void:
	var p := _inbound_plan()
	var b := m.ball
	var at: Vector3 = b.chute_at
	if me.team == b.chute_team:
		var pk := _inbound_picker(p)
		p.picker = pk.id if pk != null else -1
		if pk == me:
			doing = "inbound_pick"
			if b.chute == "rise" and b.chute_t < m.chute_rise - 0.35:
				var wait := _inbound_spot(p, "pick")
				_go(wait, _flat(wait - me.pos).length() > 3.0, 0.5)
			else:
				_go(at, true, 0.2)
			return
		var role: String = p.roles.get(me.id, "outlet")
		if role == "pick":
			role = "outlet"   # a person (or a nearer mate) has it
		doing = "inbound_" + role
		var spot := _inbound_spot(p, role)
		_go(spot, _flat(spot - me.pos).length() > 3.0)
		return
	# A person's defensive call (Match.DEF_CALLS) is played from the hatch on, the picker taken for the carrier (it
	# will be: BLITZ is the press at the ring's edge, the ring keeping them off till the pick-up).
	var pk := _inbound_picker(p)
	if pk != null and _called_defence(side, pk, think):
		return
	var role: String = p.roles.get(me.id, "back")
	doing = "inbound_" + role
	if role == "deny":
		var o := _inbound_role_of(p, "outlet")
		if o != null and _flat(o.pos - me.pos).length() < 3.0 and _try_tackle(o, think and rng.randf() < 0.3):
			return
	var spot := _inbound_spot(p, role)
	_go(spot, _flat(spot - me.pos).length() > 3.0, 0.5)


## Carrying it out of the chute with the shield on (Athlete.inv_t): nobody can touch me, and I can't hit anyone. Run it
## up the floor round the press; move it on just before the shield goes if someone's on me, or early to a mate wide
## open well up the floor. False: play it as any carrier.
func _carry_shielded(side: int, think: bool) -> bool:
	var opps := _opponents()
	var threat := _nearest(opps, me.pos)
	var threat_d := _flat(threat.pos - me.pos).length() if threat != null else 99.0
	if me.inv_t < 0.3 + 0.2 * (1.0 - skill) and threat_d < 3.0:
		if not think:
			return true
		var mate := _open_mate(side)
		if mate == null:
			return false   # nobody open: play it as any carrier (on its own in a moment anyway)
		doing = "inbound_pass"
		_pass_to(mate)
		return true
	if think and rng.randf() < 0.15 + 0.25 * skill:
		var fwd := _forward_mate(side)
		if fwd != null and (fwd.pos.z - me.pos.z) * side > 14.0:
			doing = "inbound_pass"
			_pass_to(fwd)
			return true
	doing = "inbound_run"
	var goal := Vector3(clampf(me.pos.x, -9.0, 9.0) * 0.7, 0, me.pos.z + side * 14.0)
	var dir := _flat(goal - me.pos).normalized()
	for o in opps:
		var away := _flat(me.pos - o.pos)
		var d := away.length()
		if d < 5.0 and d > 0.01 and (o.pos.z - me.pos.z) * side > -1.0:
			dir += away / d * (5.0 - d) / 5.0 * 1.5
	me.intent.move = dir.normalized()
	me.intent.sprint = me.stamina > 0.15
	return true


## On the press after an inbound: the carrier's shield is up, or went less than INBOUND_PRESS s ago (then the press
## chases it past PICKUP_D). Never outside restart "inbound" (no plan on the book).
func _pressing() -> bool:
	var p: Dictionary = book(m).get("inbound", {})
	if not p.get("press", false) or me.team == int(p.team):
		return false
	var h := m.ball.holder
	if h == null or h.team != int(p.team):
		return false
	if h.inv_t > 0.0:
		p.seen = m.time
	return m.time - float(p.seen) < INBOUND_PRESS
