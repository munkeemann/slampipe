class_name Bot
extends RefCounted
## A computer player: fills an empty slot and plays the matches the tools run headless. Writes me.intent each tick.
##
## Carrier: run at the ramp and dunk if the lane is clear, throw if open within range, pass under pressure, and use
## the class's melee move on a defender close by: the heavy trucks through one in the way, the medium dashes past, the
## light spins away from one at its ball (which puts the ball in the other hand). Abilities: boosters (the light) boost into dunk runs and chases, jetters (the medium) jet to reach the hole or
## a flier, crushers slam when opponents crowd them. Teammates of the carrier get open ahead and flatten anyone closing on the carrier.
## Defending: the nearest chases and tackles at an angle (mediums and lights come at the carrier's ball side and go for
## the ball: a shoulder strips it, a swipe steals it), one marks the most dangerous receiver, one guards the ramp and
## jumps to stuff dunks. Loose ball: the nearest two go for where it will come down.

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


func _init(athlete: Athlete, match_ref: Match, skill_level: float = 0.6, seed_value: int = 0) -> void:
	me = athlete
	m = match_ref
	skill = skill_level
	rng.seed = seed_value * 7919 + athlete.id * 131 + 17
	side_pref = 1.0 if athlete.id % 2 == 0 else -1.0


func update(dt: float) -> void:
	var it := me.intent
	var keep_shoot := it.shoot
	it.clear()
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
		_go(Vector3(me.pos.x * 0.5, 0, -side * 10.0), false)
		return
	var holder := m.ball.holder
	if m.ball.tipoff and holder == null:
		_tipoff(side, think)
		return
	if me.has_ball:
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


func _carry(side: int, think: bool, keep_shoot: bool) -> void:
	var it := me.intent
	var hoop := Arena.hole_center(side)
	var to_hoop := _flat(hoop - me.pos)
	var hd := to_hoop.length()
	var opps := _opponents()
	var threat := _nearest(opps, me.pos)
	var threat_d := _flat(threat.pos - me.pos).length() if threat != null else 99.0
	# In the air off the lip: dunk (the medium jets closer if short).
	if not me.grounded:
		it.move = _flat(hoop - me.pos).normalized() * 0.5
		if m.can_dunk(me):
			it.shoot = true
		elif keep_shoot and me.charge >= 0.0:
			it.shoot = me.charge < release_at
		elif me.ability == "jet" and not me.jet_used and me.ability_cd <= 0.0 and hd < 7.0 and me.vel.y < 1.0:
			it.ability = true
			it.move = _flat(hoop - me.pos).normalized()
		return
	# Up on the deck with the ball: jump and slam it in.
	if Arena.on_deck(me.pos.x, me.pos.z) and signf(me.pos.z) == side:
		it.move = _flat(hoop - me.pos).normalized() * (0.6 if hd > 2.2 else 0.0)
		it.jump = think and hd < 3.0
		return
	# Mid-throw: let go at the chosen moment, or early if someone is about to hit.
	if me.charge >= 0.0:
		it.shoot = me.charge < release_at and threat_d > 1.8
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
					it.pass_dir = _flat(t.pos - me.pos)
					it.pass_ball = true
					t.call_t = 0.0
					return
	var lane_clear := true
	for o in opps:
		if _seg_dist(o.pos, me.pos, Vector3(0, 0, hoop.z)) < 3.0 and (o.pos.z - me.pos.z) * side > -1.0:
			lane_clear = false
	if think:
		if _on_ramp(side):
			going_for_dunk = true
		elif hd < 24.0 and lane_clear:
			# The long arm (the medium) would mostly rather shoot from range; the others go up the ramp.
			var in_range := hd < Match.arm_reach(me.arm, me.throw_point().y) * 0.85
			going_for_dunk = rng.randf() < (0.3 if in_range else 0.75)
		elif not lane_clear and not _on_ramp(side):
			going_for_dunk = false
	if think and not going_for_dunk:
		var max_range := Match.arm_reach(me.arm, me.throw_point().y) * lerpf(0.7, 0.92, skill)
		var spread := m.shot_spread(me, 1.0)
		if hd > 5.0 and hd < max_range and threat_d > 3.0 and spread < 0.75 + 0.3 * (1.0 - skill) \
				and not Arena.on_mound(me.pos.x, me.pos.z):
			it.shoot = true
			release_at = clampf(0.82 + rng.randfn(0.0, 0.16 * (1.0 - skill) + 0.03), 0.3, 1.3)
			return
	# Out of my range: move it on to someone open further up, or to someone who can shoot from where they are.
	if think and hd > Match.arm_reach(me.arm, me.throw_point().y) * 0.9 and rng.randf() < 0.25 + 0.4 * skill:
		var fwd := _forward_mate(side)
		if fwd != null:
			it.pass_dir = _flat(fwd.pos - me.pos)
			it.pass_ball = true
			return
	if think and threat_d < 4.0 + 2.0 * skill:
		var mate := _open_mate(side)
		if mate != null and rng.randf() < 0.45 + 0.5 * skill:
			it.pass_dir = _flat(mate.pos - me.pos)
			it.pass_ball = true
			return
	# Run: at the ramp under the ring when going for a dunk, otherwise towards the ring, around defenders.
	# (A dunk run goes straight up the mound at the hole and on past it, from whichever side you're on.)
	var goal := hoop + _flat(hoop - me.pos).normalized() * 5.0 if going_for_dunk else Vector3(hoop.x, 0, side * (Arena.HALF_LEN - 6.0))
	var dir := _flat(goal - me.pos).normalized()
	if not _on_ramp(side):
		for o in opps:
			var away := _flat(me.pos - o.pos)
			var d := away.length()
			if d < 7.0 and d > 0.01 and (o.pos.z - me.pos.z) * side > -1.5:
				dir += away / d * (7.0 - d) / 7.0 * 1.3
	it.move = dir.normalized()
	it.sprint = me.stamina > 0.2 or going_for_dunk
	if think and me.ability == "boost" and me.ability_cd <= 0.0 and going_for_dunk and hd < 22.0 and not _on_ramp(side):
		it.ability = true


func _open_mate(side: int) -> Athlete:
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
		var sc := minf(marked, 8.0) * 0.6 + minf(lane, 5.0) * 0.4 + ahead * 0.12 - dist * 0.04
		if t.human:
			sc += 2.0   # people get the ball: it's their game
		if sc > best_sc:
			best_sc = sc
			best = t
	return best


## How far I can pass on a flat-ish lob without it dying short.
func _pass_range() -> float:
	return me.arm * me.arm / Ball.GRAVITY * 0.85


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
		var sc := gain * 0.2 + (3.0 if in_range else 0.0) + minf(m.open_space(t), 8.0) * 0.3 + (2.0 if t.human else 0.0)
		if sc > best_sc:
			best_sc = sc
			best = t
	return best


# --- teammate has it ---

func _support(side: int, carrier: Athlete, think: bool) -> void:
	# Flatten whoever is closing in on the carrier.
	for o in _opponents():
		var to_carrier := _flat(carrier.pos - o.pos).length()
		var to_me := _flat(o.pos - me.pos).length()
		if to_carrier < 4.5 and to_me < 6.0 and to_me < to_carrier + 2.0:
			if _try_tackle(o, think and rng.randf() < 0.5):
				return
			_go(o.pos + o.vel * 0.3, true)
			return
	var mates := _mates()
	var idx := 0
	for t in mates:
		if t != carrier and t.id < me.id:
			idx += 1
	# Spread out across the width: a pass across the pitch beats a defender in the middle.
	var lateral := (-1.0 if idx == 0 else 1.0) * 11.0
	if absf(carrier.pos.x) > 7.0:
		lateral = -signf(carrier.pos.x) * (7.0 + idx * 7.0)
	var spot := carrier.pos + Vector3(lateral, 0, side * (7.0 + idx * 4.0))
	spot = _on_pitch(spot, 1.5)
	_go(spot, _flat(spot - me.pos).length() > 6.0)


# --- they have it ---

func _defend(side: int, carrier: Athlete, think: bool) -> void:
	var mine := _mates()
	mine.append(me)
	mine.sort_custom(func(a, b): return _flat(a.pos - carrier.pos).length() < _flat(b.pos - carrier.pos).length())
	var rank := mine.find(me)
	var own := -side
	var ramp_base := Vector3(clampf(carrier.pos.x * 0.4, -4.0, 4.0), 0, own * (Arena.HALF_LEN - 1.5))
	var carrier_near_ramp := signf(carrier.pos.z) == own and Arena.mound_r(carrier.pos.x, carrier.pos.z) < Arena.FOOT_R + 9.0
	if rank == 0 or (carrier_near_ramp and rank <= 1):
		# Chase and hit. Aim a little ahead to come at it from the side.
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
		if not carrier.grounded and me.grounded and _flat(carrier.pos - me.pos).length() < 4.0 and carrier.pos.y > me.pos.y + 1.0:
			me.intent.jump = think
		var lead_t := clampf(_flat(carrier.pos - me.pos).length() / 14.0, 0.0, 0.6)
		_go(_chase_spot(carrier, lead_t), true, 0.5)
		return
	if rank == 1 and not carrier_near_ramp:
		# Mark the receiver nearest our ring, staying between them and the carrier.
		var danger: Athlete = null
		var dz := INF
		for o in _opponents():
			if o == carrier:
				continue
			var zz := absf(o.pos.z - own * Arena.end_z())
			if zz < dz:
				dz = zz
				danger = o
		if danger != null:
			if _flat(danger.pos - me.pos).length() < 3.0 and _try_tackle(danger, think and rng.randf() < 0.25):
				return
			_go(_on_pitch(danger.pos.lerp(carrier.pos, 0.3)), true)
			return
	# Guard the ramp under our ring, and step up into a carrier coming at it: a hit needs speed, so meet them head on
	# at a run rather than waiting for them.
	var to_c := _flat(carrier.pos - me.pos)
	var coming := (carrier.pos.z - me.pos.z) * own < -1.0 and _flat(carrier.vel).dot(-to_c.normalized()) > 2.0
	if coming and to_c.length() < 11.0 and carrier.grounded:
		if _try_tackle(carrier, think):
			return
		_go(_chase_spot(carrier, 0.15), true)
		return
	_go(ramp_base, _flat(ramp_base - me.pos).length() > 4.0)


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
	mine.sort_custom(func(a, b): return _flat(a.pos - spot).length() < _flat(b.pos - spot).length())
	var rank := mine.find(me)
	# Someone on the other team about to pick it up: hit them.
	for o in _opponents():
		if _flat(o.pos - spot).length() < 2.0 and _flat(o.pos - me.pos).length() < 4.0:
			if _try_tackle(o, think and rng.randf() < 0.6):
				return
	if rank <= 1:
		_go(spot, true, 0.4)
		if m.ball.pos.y > 2.6 and m.ball.vel.y < 0.0 and _flat(m.ball.pos - me.pos).length() < 2.0 and me.grounded:
			me.intent.jump = think
		return
	var own := -side
	_go(Vector3(clampf(spot.x * 0.5, -9, 9), 0, own * (Arena.HALF_LEN - 4.0)), false)
