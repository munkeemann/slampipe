class_name Match
extends RefCounted
## One 3v3 game: the rules on top of Athlete and Ball. Pure logic, no nodes, so bots can play it headless.
##
## Orange (team 0) attacks the +z hole, teal (team 1) the -z hole. A throw that drops into the hole is worth 2,
## a dunk 3. Tackles that land hard blow the robot apart for a second (it reassembles) and knock the ball loose.
## Read what happened from `events` (Game drains it each frame; tools drain it each tick).

enum Phase { KICKOFF, PLAY, GOAL, OVER }

const LENGTH := 180.0
const KICKOFF_TIME := 1.2
const GOAL_TIME := 2.6
const POINTS_THROW := 2
const POINTS_DUNK := 3
const PASS_SPEED := 19.0
const HARD_HIT := 12.0         # impact (see hit_impact) a tackle needs to blow someone apart; less is a bump
const AIR_HIT := 1.2           # someone in the air is easier to flatten
const CALL_TIME := 1.5         # how long a person's call for the ball lasts
const TACKLE_AOE_R := 2.6      # a heavy's tackle goes off as soon as anyone is this close, and hits everyone this close
const AOE_SHARE := 0.65        # ...each at least this share of his speed, whichever way they stand
const TACKLE_REACH := 0.5     # on top of both bodies' radii
const GRAB_REACH := 0.95       # from the body's axis
const DUNK_REACH := 3.2        # horizontal distance to the hole a dunk can start from
const SLAM_R := 4.0            # crusher's ground pound reach: bumps everyone in it
const SLAM_HARD_R := 1.6       # and blows apart those this close
const SLAM_IMPACT := 9.0
const DUNK_TIME := 0.42
const PRESSURE_R := 2.5
const CATCH_GRACE := 0.18       # a fresh throw can't be picked off by the other team this soon (a defender standing
							   # beside the thrower doesn't get it for free; one out in front still does)
# People have one throw (shoot) and no help: no snapping to teammates, no leading, no forgiveness, no random spread.
# Where the crosshair is decides the throw. On something (a robot, the floor, a ramp, a deck, down into a hole you
# can see): the ball flies exactly through that point, at passing pace. On open air (above a deck, the glass, the
# roof): a real throw - hold shoot for power (THROW_MIN up to the thrower's arm, m/s, over Athlete.POWER_TIME), let go, and the
# ball leaves along the crosshair at that speed; gravity does the rest, so a long shot means aiming above the hole.
# That launch line is pointed from the hand to cross the crosshair's ray where the ray hits (no sideways parallax
# from the over-the-shoulder camera). Anyone can catch a person's throw; it's called a shot when it's headed at the
# hole they attack, else a pass.
const AIM_HOLE_R := 4.0        # how near the hole an exact throw's point must be to count as a shot
const AIM_RANGE := 100.0
const THROW_MIN := 6.0
const THROW_MAX := 26.0         # (unused by people now: each robot has its own arm, Athlete.arm)

var athletes: Array[Athlete] = []
var ball := Ball.new()
var score := [0, 0]
var clock := LENGTH
var overtime := false
var phase := Phase.KICKOFF
var restart_team := -1         # after a score the team that let it in restarts with the ball (-1: a jump ball)
var phase_t := KICKOFF_TIME
var time := 0.0
var rng := RandomNumberGenerator.new()
var events: Array[Dictionary] = []
var stats := {}
var shot_error_scale := 1.0    # tests set 0 for perfect throws
var possession := [0.0, 0.0]


static func attack_side(team: int) -> int:
	return 1 if team == 0 else -1


static func team_name(team: int) -> String:
	return "ORANGE" if team == 0 else "TEAL"


func _init(seed_value: int = 1, roles: Array = ["crusher", "dasher", "hopper"]) -> void:
	rng.seed = seed_value
	for team in 2:
		for i in roles.size():
			var a := Athlete.new()
			a.id = athletes.size()
			a.team = team
			a.set_role(roles[i])
			a.label = "%s %d" % [team_name(team).substr(0, 1), i + 1]
			athletes.append(a)
	kickoff()


# --- flow ---

func kickoff() -> void:
	var spots := [Vector2(0, -8), Vector2(-12, -15), Vector2(12, -15)]
	var count := [0, 0]
	for a in athletes:
		var sp: Vector2 = spots[count[a.team] % spots.size()]
		count[a.team] += 1
		var dir := attack_side(a.team)
		a.spawn(sp.x, sp.y * dir, Vector3(0, 0, dir))
	ball.holder = null
	ball.pos = Vector3(0, 6.0, 0)
	ball.prev_pos = ball.pos
	ball.vel = Vector3.ZERO
	ball.kind = ""
	ball.thrower = null
	ball.pass_target = null
	ball.shot_team = -1
	if restart_team >= 0:
		# The team that let one in restarts with the ball, from the front of its half: a person on that team if
		# there is one (they should get to play with it), else whoever stands at the front spot.
		var restarter: Athlete = null
		for a in athletes:
			if a.team == restart_team and (restarter == null or (a.human and not restarter.human)):
				restarter = a
		if restarter != null:
			for o in athletes:
				o.has_ball = false
			ball.holder = restarter
			restarter.has_ball = true
			ball.pos = restarter.hand()
			ball.prev_pos = ball.pos
	phase = Phase.KICKOFF
	phase_t = KICKOFF_TIME
	_event({"type": "kickoff", "team": restart_team})


func step(dt: float) -> void:
	time += dt
	for a in athletes:
		a.prev_pos = a.pos
	ball.prev_pos = ball.pos
	match phase:
		Phase.OVER:
			return
		Phase.KICKOFF:
			phase_t -= dt
			for a in athletes:
				a.tick(0.0)
			if phase_t > 0.0:
				return
			phase = Phase.PLAY
			if ball.holder == null:
				ball.vel = Vector3(rng.randf_range(-1.0, 1.0), 2.0, 0.0)
			_event({"type": "play"})
		Phase.GOAL:
			phase_t -= dt
			if phase_t <= 0.0:
				if overtime or (clock <= 0.0 and score[0] != score[1]):
					_end()
				else:
					kickoff()
				return
		Phase.PLAY:
			if not overtime:
				clock = maxf(clock - dt, 0.0)
				if clock <= 0.0:
					if score[0] == score[1]:
						overtime = true
						_event({"type": "overtime"})
					else:
						_end()
						return
			if ball.holder != null:
				possession[ball.holder.team] += dt
	_actions(dt)
	for a in athletes:
		if a.state == Athlete.State.DUNK:
			_dunk_step(a, dt)
		else:
			var was_grounded := a.grounded
			a.tick(dt)
			if was_grounded and not a.grounded and a.vel.y > 3.0 and absf(Arena.hole_dist(a.pos) - Arena.DECK_R) < 0.05:
				_count("lip_launches")
	_contacts()
	_ball_step(dt)


func _end() -> void:
	phase = Phase.OVER
	var w := -1
	if score[0] != score[1]:
		w = 0 if score[0] > score[1] else 1
	_event({"type": "over", "winner": w})


func _event(e: Dictionary) -> void:
	e["t"] = time
	events.append(e)


func take_events() -> Array[Dictionary]:
	var out := events
	events = []
	return out


func _count(key: String, n: float = 1.0) -> void:
	stats[key] = stats.get(key, 0.0) + n


# --- actions from intents ---

func _actions(dt: float) -> void:
	var ball_live := phase == Phase.PLAY
	for a in athletes:
		var it := a.intent
		var shoot_press := it.shoot and not a.shoot_was
		a.shoot_was = it.shoot
		if a.state != Athlete.State.RUN:
			if a.charge >= 0.0 and not a.has_ball:
				a.charge = -1.0
			continue
		if it.jump and a.grounded:
			a.jump()
			_event({"type": "jump", "who": a.id})
		if it.ability and a.ability_cd <= 0.0:
			use_ability(a)
		if it.tackle and a.tackle_cd <= 0.0:
			var dir := _aim_dir(a)
			if a.has_ball:
				dir = _move_dir(a)
				a.start_juke(dir)
				_count("jukes")
				_event({"type": "juke", "who": a.id})
			else:
				a.start_tackle(dir)
				_count("tackles")
				_event({"type": "tackle", "who": a.id})
			continue
		if not a.has_ball or not ball_live:
			a.charge = -1.0
			# A person pressing throw without the ball calls for it: a teammate carrying it passes if they can.
			if shoot_press and aiming(a) and ball_live and not a.has_ball:
				a.call_t = CALL_TIME
				_event({"type": "call", "who": a.id})
			continue
		if it.pass_ball:
			pass_ball(a)
		elif aiming(a):
			# A person's throw: press to start winding up, hold for power (it waits at full), let go to throw.
			# Pressed in the air near the hole it's a dunk.
			if shoot_press and not a.grounded and can_dunk(a):
				start_dunk(a)
			elif shoot_press and a.charge < 0.0:
				a.charge = 0.0
			elif a.charge >= 0.0:
				if it.shoot:
					a.charge = minf(a.charge + dt, Athlete.POWER_TIME)
				else:
					shoot(a)
		elif it.shoot:
			if not a.grounded and can_dunk(a):
				start_dunk(a)
			elif a.charge < 0.0:
				a.charge = 0.0
			else:
				a.charge += dt
				if a.charge >= Athlete.CHARGE_MAX:
					shoot(a)
		elif a.charge >= 0.0:
			shoot(a)


## What a person's aim (a.intent.aim / aim_from) points at right now, for their crosshair and for their throws.
## Empty when the athlete isn't aiming (bots). Keys:
##   hole: bool       a shot now would go at the hole they attack
##   on_target: bool  that shot is lined up to drop in (before the charge meter's spread)
##   mate: int        id of the teammate a pass now would go to, -1 for none (a pass into space)
##   point: Vector3   where the aim ray meets the arena (or a point far along it)
func aim_info(a: Athlete) -> Dictionary:
	if not aiming(a):
		return {}
	var it := a.intent
	var dir := it.aim.normalized()
	var miss := aim_miss(it.aim_from, dir, Arena.hole_center(attack_side(a.team)))
	var hole := miss.length() <= AIM_HOLE_R
	var hit := aim_point(it.aim_from, dir, a)
	var who: int = hit.who
	return {"hole": hole, "on_target": hole and miss.length() < Arena.HOLE_R - Ball.RADIUS - Arena.RIM_TUBE,
			"mate": who if who >= 0 and athletes[who].team == a.team else -1, "who": who,
			"point": hit.point, "surface": hit.surface, "miss": miss}


func aiming(a: Athlete) -> bool:
	return a.intent.aim.length_squared() > 0.5


## Where an aim ray "lands" against a hole centre c, on the hole's plane: the ray's sideways miss as is, and a miss
## above/below the centre (as seen down the ray) as long/short. Vector3.INF when the hole is behind the ray.
static func aim_miss(from: Vector3, dir: Vector3, c: Vector3) -> Vector3:
	var along := (c - from).dot(dir)
	if along <= 0.0:
		return Vector3.INF
	var d := from + dir * along - c
	var fwd := Vector3(dir.x, 0, dir.z)
	if fwd.length_squared() < 0.0001:
		fwd = Vector3(c.x - from.x, 0, c.z - from.z)
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	return right * d.dot(right) + fwd * d.y


## Where an aim ray first hits something: a robot standing in it (not `skip`, not one that's in bits), the floor,
## ramps or decks ("surface"), or where it leaves through the glass or the roof, or runs out of range.
## {point, surface: bool, who: athlete id or -1}.
func aim_point(from: Vector3, dir: Vector3, skip: Athlete = null) -> Dictionary:
	var best_t := INF
	var who := -1
	for t in athletes:
		if t == skip or t.is_down():
			continue
		var r := t.radius()
		var hit_t := _ray_capsule(from, dir, t.pos + t.up * r, t.pos + t.up * (t.height() - r), r)
		if hit_t < best_t:
			best_t = hit_t
			who = t.id
	var p := from
	var step := 0.25
	var walked := 0.0
	while walked < minf(AIM_RANGE, best_t):
		var nxt := p + dir * step
		if absf(nxt.x) > Arena.HALF_WID or absf(nxt.z) > Arena.BACK_Z or nxt.y > Arena.CEILING:
			return {"point": p, "surface": false, "who": -1}
		var gy := Arena.ground_y(nxt.x, nxt.z)
		if nxt.y <= gy:
			var above := p.y - Arena.ground_y(p.x, p.z)
			var t := clampf(above / maxf(above - (nxt.y - gy), 0.0001), 0.0, 1.0)
			var q := p.lerp(nxt, t)
			q.y = Arena.ground_y(q.x, q.z)
			return {"point": q, "surface": true, "who": -1}
		p = nxt
		walked += step
	if who >= 0:
		return {"point": from + dir * best_t, "surface": false, "who": who}
	return {"point": p, "surface": false, "who": -1}


## Distance along a ray (unit dir) to where it enters a capsule (segment p0-p1, radius r); INF if it misses.
static func _ray_capsule(o: Vector3, d: Vector3, p0: Vector3, p1: Vector3, r: float) -> float:
	var u := p1 - p0
	var w := o - p0
	var b := d.dot(u)
	var c := u.dot(u)
	var dd := d.dot(w)
	var e := u.dot(w)
	var den := c - b * b
	var t := clampf((e - b * dd) / den, 0.0, 1.0) if den > 0.000001 else 0.0
	var seg := p0 + u * t
	var s := maxf((seg - o).dot(d), 0.0)
	var dist := (o + d * s).distance_to(seg)
	if dist > r:
		return INF
	return maxf(s - sqrt(r * r - dist * dist), 0.0)


## Flat direction for a move-type action (juke, boost, jet): the stick if it's pushed, else where the person is
## aiming, else the way the robot faces.
func _move_dir(a: Athlete) -> Vector3:
	var d := Vector3(a.intent.move.x, 0, a.intent.move.z)
	if d.length_squared() >= 0.04:
		return d.normalized()
	if aiming(a):
		var f := Vector3(a.intent.aim.x, 0, a.intent.aim.z)
		if f.length_squared() > 0.0001:
			return f.normalized()
	return Vector3(a.facing.x, 0, a.facing.z).normalized()


## Flat direction a person's aim points (tackles go here); falls back like _move_dir.
func _aim_dir(a: Athlete) -> Vector3:
	if aiming(a):
		var f := Vector3(a.intent.aim.x, 0, a.intent.aim.z)
		if f.length_squared() > 0.0001:
			return f.normalized()
	return _move_dir(a)


func _aim(a: Athlete, move: Vector3) -> Vector3:
	var d := Vector3(move.x, 0, move.z)
	if d.length_squared() < 0.04:
		d = Vector3(a.facing.x, 0, a.facing.z)
	return d.normalized()


# --- passing, throwing, dunking ---

## The teammate a pass goes to: the one best lined up with the stick (or pass_dir), else the most open one ahead.
func pick_receiver(a: Athlete) -> Athlete:
	var aim := a.intent.pass_dir
	if aim.length_squared() < 0.04:
		aim = a.intent.move
	aim = Vector3(aim.x, 0, aim.z)
	var side := attack_side(a.team)
	var best: Athlete = null
	var best_score := -INF
	for t in athletes:
		if t == a or t.team != a.team or t.is_down():
			continue
		var to := Vector3(t.pos.x - a.pos.x, 0, t.pos.z - a.pos.z)
		var dist := to.length()
		var sc := 0.0
		if aim.length_squared() >= 0.04:
			sc = aim.normalized().dot(to / maxf(dist, 0.01)) * 10.0 - dist * 0.05
		else:
			sc = (t.pos.z - a.pos.z) * side * 0.2 + open_space(t) - dist * 0.08
		if sc > best_score:
			best_score = sc
			best = t
	return best


## Distance from an athlete to the nearest standing opponent.
func open_space(t: Athlete) -> float:
	var near := 99.0
	for o in athletes:
		if o.team != t.team and not o.is_down():
			near = minf(near, o.pos.distance_to(t.pos))
	return near


func pass_ball(a: Athlete) -> void:
	if aiming(a):
		_throw_person(a, a.hand())
		return
	var r := pick_receiver(a)
	var from := a.hand()
	var target: Vector3
	if r == null:
		target = a.pos + _aim(a, a.intent.move) * 10.0 + Vector3.UP
	else:
		var c := r.center()
		var rv := Vector3(r.vel.x, 0, r.vel.z)
		target = c
		for i in 4:   # lead the receiver: where they'll be when the ball arrives (the arm may make it a lob)
			var d0 := target - from
			var hd0 := Vector2(d0.x, d0.z).length()
			var t0 := clampf(hd0 / PASS_SPEED, 0.25, 1.6)
			var v0 := within_arm(from, target, Vector3(d0.x / t0, (d0.y + 0.5 * Ball.GRAVITY * t0 * t0) / t0, d0.z / t0), a.arm)
			var est := hd0 / maxf(Vector2(v0.x, v0.z).length(), 1.0)
			target = c + rv * est
		target.y = maxf(target.y, Arena.ground_y(target.x, target.z) + 1.1)
	var d := target - from
	var t := clampf(Vector2(d.x, d.z).length() / PASS_SPEED, 0.25, 1.6)
	var v := Vector3(d.x / t, (d.y + 0.5 * Ball.GRAVITY * t * t) / t, d.z / t)
	v = within_arm(from, target, v, a.arm)
	_release(a, from, v, "pass")
	ball.pass_target = r
	_count("passes")
	_event({"type": "pass", "who": a.id, "to": r.id if r != null else -1})


## A person's throw: see the note at the top. Released as a "pass" so anyone can catch it; the event says shot or
## pass.
## What a person's throw would do if they let go now from `from`: {v (launch velocity), real (open air: held
## power and the crosshair's angle), hit (the aim point), at_hole, power}. No side effects (the sandbox's arc uses it).
func person_throw(a: Athlete, from: Vector3) -> Dictionary:
	var dir := a.intent.aim.normalized()
	var hit := aim_point(a.intent.aim_from, dir, a)
	var side := attack_side(a.team)
	var c := Arena.hole_center(side)
	var real: bool = not (hit.surface or hit.who >= 0)
	var power := throw_power(a)
	var v: Vector3
	var at_hole := false
	if real:
		v = launch_dir(a, from) * lerpf(THROW_MIN, a.arm, power)
		at_hole = dir.z * side > 0.0 and dir.y > 0.0
	else:
		var target := _ball_at(hit)
		v = within_arm(from, target, through(from, target), a.arm)
		at_hole = hit.who < 0 and target.y > Arena.HOLE_Y - 0.5 \
				and Vector2(target.x - c.x, target.z - c.z).length() <= AIM_HOLE_R
	return {"v": v, "real": real, "hit": hit, "at_hole": at_hole, "power": power}


func _throw_person(a: Athlete, from: Vector3) -> void:
	var pt := person_throw(a, from)
	var hit: Dictionary = pt.hit
	var c := Arena.hole_center(attack_side(a.team))
	var real: bool = pt.real
	var power: float = pt.power
	var v: Vector3 = pt.v
	var at_hole: bool = pt.at_hole
	_face_throw(a)
	var want := v.length()
	_release(a, from, v, "pass")
	ball.shot_team = a.team
	ball.at_hole = at_hole
	var hd := Vector2(c.x - from.x, c.z - from.z).length()
	# For the play log: where from, how fast, where the crosshair was, and whether the arm fell short of it.
	var detail := {"from": from, "v": v, "point": hit.get("point", Vector3.ZERO), "arm": a.arm,
			"short": not real and (want >= a.arm - 0.01 and Match.through(from, _ball_at(hit)).length() > a.arm)}
	if at_hole:
		_count("shots")
		_count("shot_dist", hd)
		var e := {"type": "shot", "who": a.id, "quality": power if real else 1.0, "power": power, "real": real,
				"dist": hd}
		e.merge(detail)
		_event(e)
	else:
		_count("passes")
		var e := {"type": "pass", "who": a.id, "to": hit.who, "real": real, "power": power}
		e.merge(detail)
		_event(e)


## The launch velocity that carries a ball from `from` exactly through `to` at passing pace (a longer pass flies
## higher rather than faster than 24 m/s across).
static func through(from: Vector3, to: Vector3) -> Vector3:
	var d := to - from
	var hd := Vector2(d.x, d.z).length()
	var t := maxf(clampf(hd / PASS_SPEED, 0.25, 1.6), hd / 24.0)
	return Vector3(d.x / t, (d.y + 0.5 * Ball.GRAVITY * t * t) / t, d.z / t)


## A throw no faster than `arm`: the wanted launch if the arm can manage it, else the flattest launch at full arm
## that still gets there, else (out of reach) full arm at the angle that goes furthest, which falls short.
static func within_arm(from: Vector3, to: Vector3, want: Vector3, arm: float) -> Vector3:
	if want.length() <= arm:
		return want
	var d := to - from
	var flat := Vector2(d.x, d.z)
	var x := flat.length()
	if x < 0.01:
		return want.normalized() * arm
	var g := Ball.GRAVITY
	var v2 := arm * arm
	var disc := v2 * v2 - g * (g * x * x + 2.0 * d.y * v2)
	var ang: float
	if disc >= 0.0:
		ang = atan((v2 - sqrt(disc)) / (g * x))
	else:
		ang = PI / 4.0 + 0.5 * atan2(d.y, x)
	var h := flat / x
	return Vector3(h.x * cos(ang), sin(ang), h.y * cos(ang)) * arm


## How far (flat) a throw from `from` can reach the hole's height: the edge of someone's shooting range.
static func arm_reach(arm: float, from_y: float) -> float:
	var g := Ball.GRAVITY
	var v2 := arm * arm
	var h := Arena.HOLE_Y + 0.6 - from_y   # come down into the hole, not graze its rim
	var r2 := v2 * v2 / (g * g) - 2.0 * h * v2 / g
	return sqrt(maxf(r2, 0.0))


## Where the ball's centre should go for it to touch the aimed point: a ball's radius off a floor or deck.
func _ball_at(hit: Dictionary) -> Vector3:
	var p: Vector3 = hit.point
	if hit.surface:
		p += Arena.ground_normal(p.x, p.z) * Ball.RADIUS
	return p


func _face_throw(a: Athlete) -> void:
	var f := Vector3(a.intent.aim.x, 0, a.intent.aim.z)
	if f.length_squared() > 0.0001:
		a.facing = f.normalized()


## How well-timed a throw's release was, 0..1: best when let go in the sweet spot of the charge meter.
static func shot_quality(charge: float) -> float:
	if charge < 0.72:
		return lerpf(0.35, 1.0, clampf(charge / 0.72, 0.0, 1.0))
	if charge <= 0.92:
		return 1.0
	return maxf(0.2, 1.0 - (charge - 0.92) * 2.5)


func pressured(a: Athlete) -> bool:
	for o in athletes:
		if o.team != a.team and not o.is_down() and o.center().distance_to(a.center()) < PRESSURE_R:
			return true
	return false


## How spread a throw from here would be (metres, one standard deviation at the ring), for the HUD and bots.
func shot_spread(a: Athlete, quality: float) -> float:
	var c := Arena.hole_center(attack_side(a.team))
	var from := a.hand()
	var hd := Vector2(c.x - from.x, c.z - from.z).length()
	var sigma := (0.2 + 0.035 * hd) * (1.9 - 1.3 * quality)
	if pressured(a):
		sigma *= 1.5
	if not a.grounded:
		sigma *= 1.15
	return sigma


func shoot(a: Athlete) -> void:
	var side := attack_side(a.team)
	var c := Arena.hole_center(side)
	var from := a.hand()
	var q := shot_quality(a.charge)
	var sigma := shot_spread(a, q) * shot_error_scale
	var tgt := c + Vector3(rng.randfn(0.0, sigma), 0.0, rng.randfn(0.0, sigma))
	if aiming(a):
		_throw_person(a, from)
		return
	var hd := Vector2(c.x - from.x, c.z - from.z).length()
	var apex := maxf(from.y, Arena.HOLE_Y) + 2.2 + 0.16 * hd
	var vy := sqrt(2.0 * Ball.GRAVITY * (apex - from.y))
	var total := vy / Ball.GRAVITY + sqrt(2.0 * (apex - Arena.HOLE_Y) / Ball.GRAVITY)
	var v := Vector3((tgt.x - from.x) / total, vy, (tgt.z - from.z) / total)
	v = within_arm(from, tgt, v, a.arm)
	_release(a, from, v, "shot")
	ball.shot_team = a.team
	a.charge = -1.0
	_count("shots")
	_count("shot_dist", hd)
	_event({"type": "shot", "who": a.id, "quality": q, "dist": hd})


func can_dunk(a: Athlete) -> bool:
	if a.grounded or not a.has_ball:
		return false
	var c := Arena.hole_center(attack_side(a.team))
	var hd := Vector2(a.pos.x - c.x, a.pos.z - c.z).length()
	return hd < DUNK_REACH and a.pos.y > Arena.HOLE_Y - 0.4


func start_dunk(a: Athlete) -> void:
	a.state = Athlete.State.DUNK
	a.dunk_t = 0.0
	a.dunk_from = a.pos
	a.dunk_side = attack_side(a.team)
	a.charge = -1.0
	a.facing = -_dunk_out(a)
	_count("dunk_tries")
	_event({"type": "dunk_start", "who": a.id})


## Which way out from the hole the dunker came in from (the mound can be run up from any side).
func _dunk_out(a: Athlete) -> Vector3:
	var c := Arena.hole_center(a.dunk_side)
	var d := Vector3(a.dunk_from.x - c.x, 0, a.dunk_from.z - c.z)
	return d.normalized() if d.length() > 0.2 else Vector3(0, 0, -a.dunk_side)


## Where a dunker's feet come down: on the deck, on the side of the hole they came in from.
func _dunk_land(a: Athlete) -> Vector3:
	return Arena.hole_center(a.dunk_side) + _dunk_out(a) * (Arena.HOLE_R + 0.35)


## Where the ball is during a dunk: overhead on the way up, then slammed down into the hole.
func dunk_hand(a: Athlete) -> Vector3:
	var overhead := a.pos + Vector3.UP * (2.1 * a.size) - _dunk_out(a) * 0.5
	if a.dunk_t < 0.6:
		return overhead
	var k := minf((a.dunk_t - 0.6) / 0.4, 1.0)
	return overhead.lerp(Arena.hole_center(a.dunk_side) + Vector3(0, 0.45, 0), k)


func _dunk_step(a: Athlete, dt: float) -> void:
	a.dunk_t += dt / DUNK_TIME
	var c := Arena.hole_center(a.dunk_side)
	var land := _dunk_land(a)
	var top := land + Vector3(0, 1.4, 0)
	var t := a.dunk_t
	if t < 0.6:
		var k := t / 0.6
		k = 1.0 - (1.0 - k) * (1.0 - k)
		a.pos = a.dunk_from.lerp(top, k)
	else:
		var k := minf((t - 0.6) / 0.4, 1.0)
		a.pos = top.lerp(land, k * k)
	a.vel = (a.pos - a.prev_pos) / maxf(dt, 0.0001)
	a.up = a.up.slerp(Vector3.UP, clampf(10.0 * dt, 0.0, 1.0)).normalized()
	if t >= 1.0:
		# Slam: the ball goes down the hole and the dunker lands on the deck beside it.
		if a.has_ball:
			_release(a, c + Vector3(0, 0.45, 0), Vector3(0, -7.0, 0), "dunk")
			a.grab_cd = 0.8
		a.state = Athlete.State.RUN
		a.place(land.x, land.z)


# --- abilities ---

func use_ability(a: Athlete) -> void:
	match a.ability:
		"boost":
			a.ability_t = Athlete.BOOST_TIME
			if aiming(a):
				# A person's boost launches the way they push the stick, or the way they're looking.
				var bd := _move_dir(a)
				a.boost_dir = bd
				a.facing = bd
				if a.grounded:
					a.set_ground_vel(bd, Athlete.BOOST_SPEED)
		"jet":
			if not a.grounded and a.jet_used:
				return
			var fwd := _move_dir(a) if aiming(a) else _aim(a, a.intent.move)
			if a.grounded:
				a.jump()
				a.vel.y += 3.5
			else:
				a.vel.y = Athlete.JET_UP
			a.vel.x += fwd.x * Athlete.JET_FORWARD
			a.vel.z += fwd.z * Athlete.JET_FORWARD
			a.jet_used = true
			a.ability_t = 0.35
		"slam":
			if not a.grounded:
				return
			a.ability_t = 0.4
			for o in athletes:
				if o.team == a.team or not o.can_be_hit():
					continue
				var off := Vector3(o.pos.x - a.pos.x, 0, o.pos.z - a.pos.z)
				if off.length() > SLAM_R or o.pos.y - Arena.ground_y(o.pos.x, o.pos.z) > 1.2:
					continue
				var dir := (off.normalized() if off.length() > 0.01 else a.facing) + Vector3.UP * 0.3
				var had := o.has_ball
				var hard := off.length() <= SLAM_HARD_R
				if hard:
					o.knock_down(dir.normalized(), SLAM_IMPACT)
					if had:
						_fumble(o, dir.normalized())
						_count("fumbles")
					_count("slam_hits")
				else:
					o.shove(Vector3(dir.x, 0, dir.z).normalized(), SLAM_IMPACT * 0.6)
					_count("slam_bumps")
				_event({"type": "hit", "by": a.id, "on": o.id, "hard": hard, "impact": SLAM_IMPACT, "fumble": had and hard,
						"stuffed": false, "slam": true})
	a.ability_cd = a.ability_cooldown
	_count("ability_" + a.ability)
	_event({"type": "ability", "who": a.id, "ability": a.ability})


## 0..1: how much of a full-power throw a person's hold has built.
static func throw_power(a: Athlete) -> float:
	return clampf(a.charge / Athlete.POWER_TIME, 0.0, 1.0)


## Which way a person's throw leaves the hand: toward the crosshair's ray, crossing it where it hits something.
func launch_dir(a: Athlete, from: Vector3) -> Vector3:
	var dir := a.intent.aim.normalized()
	var hit := aim_point(a.intent.aim_from, dir, a)
	var dist := clampf((hit.point as Vector3).distance_to(a.intent.aim_from), 6.0, 45.0)
	var through := a.intent.aim_from + dir * dist
	return (through - from).normalized()


func _release(a: Athlete, from: Vector3, v: Vector3, kind: String) -> void:
	ball.holder = null
	a.has_ball = false
	a.charge = -1.0
	ball.pos = from
	ball.vel = v
	ball.thrower = a
	ball.kind = kind
	ball.flight = 0.0
	ball.pass_target = null
	ball.shot_team = -1
	ball.rimmed = false
	ball.at_hole = false
	a.grab_cd = maxf(a.grab_cd, 0.35)


# --- contact ---

func _contacts() -> void:
	# Find every tackle that connects first, then apply them, so neither team wins ties by going first.
	var hits := []
	for a in athletes:
		if a.state != Athlete.State.TACKLE:
			continue
		for b in athletes:
			if b.team == a.team:
				continue
			var d := b.center() - a.center()
			if a.aoe_tackle:
				if Vector2(d.x, d.z).length() > TACKLE_AOE_R or absf(d.y) > 1.8:
					continue
			elif d.length() > a.radius() + b.radius() + TACKLE_REACH:
				continue
			if not b.can_be_hit():
				if b.state == Athlete.State.JUKE and not b.intent.jump:
					_count("juked")
					_event({"type": "juked", "who": b.id, "by": a.id})
				continue
			hits.append([a, b, d.normalized() if d.length() > 0.01 else a.facing])
			if not a.aoe_tackle:
				break
	# Judge every hit from this moment's speeds before changing anything, so the order robots are listed in never
	# matters. Two robots tackling each other: the harder hit wins, close to even both bounce off (a clash).
	var impact := {}
	for h in hits:
		var a: Athlete = h[0]
		var b: Athlete = h[1]
		var imp := hit_impact(a, b, h[2])
		if a.aoe_tackle:
			var flat := Vector3(a.vel.x, 0, a.vel.z)
			imp = maxf(imp, AOE_SHARE * flat.length() * sqrt(a.power / b.power) * (AIR_HIT if not b.grounded else 1.0))
		impact[_pair(a, b)] = imp
	var dropped := {}
	var clashed := {}
	for h in hits:
		var a: Athlete = h[0]
		var b: Athlete = h[1]
		var back := _pair(b, a)
		if not impact.has(back) or a.id > b.id:
			continue
		var ia: float = impact[_pair(a, b)]
		var ib: float = impact[back]
		if absf(ia - ib) < 0.15 * maxf(ia, ib):
			dropped[_pair(a, b)] = true
			dropped[back] = true
			clashed[a.id] = true
			clashed[b.id] = true
			_count("clashes")
			_event({"type": "clash", "a": a.id, "b": b.id})
		elif ia > ib:
			dropped[back] = true
		else:
			dropped[_pair(a, b)] = true
	# Each robot takes only the hardest hit on it this tick; each tackler lands everything it still has.
	var strongest := {}
	for h in hits:
		var key := _pair(h[0], h[1])
		if dropped.has(key):
			continue
		var b: Athlete = h[1]
		if not strongest.has(b.id) or impact[key] > impact[_pair(strongest[b.id][0], b)]:
			strongest[b.id] = h
	var by := {}
	for id in strongest:
		var h: Array = strongest[id]
		var a: Athlete = h[0]
		if not by.has(a.id):
			by[a.id] = []
		by[a.id].append(h)
	for id in clashed:
		if not by.has(id):
			athletes[id].after_hit(false)
	for id in by:
		var a := athletes[id]
		var group: Array = by[id]
		if a.aoe_tackle:
			_count("shockwaves")
			_event({"type": "shockwave", "who": a.id, "pos": Arena.ground_point(a.pos.x, a.pos.z),
					"radius": TACKLE_AOE_R})
		var any_hard := false
		for h in group:
			var dir: Vector3 = h[2]
			if a.aoe_tackle:
				var fd := Vector3(dir.x, 0, dir.z)
				dir = fd.normalized() if fd.length() > 0.01 else dir
			any_hard = _land(a, h[1], dir, impact[_pair(a, h[1])], a.aoe_tackle) or any_hard
		a.after_hit(any_hard)
	# Bodies push each other apart (lying bodies and dunkers don't).
	for i in athletes.size():
		var a := athletes[i]
		if a.is_down() or a.state == Athlete.State.DUNK:
			continue
		for j in range(i + 1, athletes.size()):
			var b := athletes[j]
			if b.is_down() or b.state == Athlete.State.DUNK:
				continue
			var d := b.center() - a.center()
			var need := a.radius() + b.radius()
			var dist := d.length()
			if dist >= need or dist < 0.0001:
				continue
			var n := d / dist
			var overlap := need - dist
			var wa := b.power / (a.power + b.power)
			_nudge(a, -n * overlap * wa)
			_nudge(b, n * overlap * (1.0 - wa))


func _nudge(a: Athlete, push: Vector3) -> void:
	a.nudge(push)


## How hard a hit lands: the hitter's speed along the line between them (so a glancing hit counts for little and a
## square one from the side for a lot), less however fast the target is getting away along it (a chase from behind
## is soft), plus a little of the target's own speed when it runs into the hit; scaled by how much heavier the
## hitter is. The hitter's speed and angle decide it.
static func hit_impact(a: Athlete, b: Athlete, n: Vector3) -> float:
	var av := a.vel.dot(n)
	var bv := b.vel.dot(n)
	var closing := av - (bv if bv > 0.0 else bv * 0.3)
	var impact := maxf(closing, 0.0) * sqrt(a.power / b.power)
	if not b.grounded:
		impact *= AIR_HIT
	return impact


## A key for "a hits b".
static func _pair(a: Athlete, b: Athlete) -> int:
	return a.id * 100 + b.id


## The target's side of a hit: blown apart (and the ball loose) if hard enough, else bumped.
func _land(a: Athlete, b: Athlete, dir: Vector3, impact: float, aoe: bool) -> bool:
	var hard := impact >= HARD_HIT
	var had_ball := b.has_ball
	var was_dunking := b.state == Athlete.State.DUNK
	var winding := b.charge >= 0.0
	var av := Vector3(a.vel.x, 0, a.vel.z)
	var angle := rad_to_deg(av.angle_to(Vector3(dir.x, 0, dir.z))) if av.length() > 0.1 else -1.0
	# Where the hit came from relative to the target's own running: 0 from behind, 90 the side, 180 head on.
	var bv := Vector3(b.vel.x, 0, b.vel.z)
	var from_angle := rad_to_deg(bv.angle_to(Vector3(dir.x, 0, dir.z))) if bv.length() > 0.5 else -1.0
	if hard:
		b.knock_down(dir, impact)
		if had_ball:
			_fumble(b, dir)
		_count("hard_hits")
		if had_ball:
			_count("fumbles")
		if was_dunking:
			_count("dunks_stuffed")
		_count("hard_by_" + a.role)
	else:
		# A bump: knocked aside and the wind-up broken (start the throw again), but still on your feet with the ball.
		b.shove(dir, impact)
		b.charge = -1.0
		_count("soft_hits")
		_count("soft_by_" + a.role + ("_aoe" if aoe else ""))
	_event({"type": "hit", "by": a.id, "on": b.id, "hard": hard, "impact": impact, "fumble": had_ball and hard,
			"stuffed": was_dunking and hard, "aoe": aoe, "speed": av.length(), "angle": angle,
			"sprint": a.intent.sprint, "by_role": a.role, "on_role": b.role, "charge_lost": winding,
			"from_angle": from_angle})
	return hard


func _fumble(b: Athlete, dir: Vector3) -> void:
	var from := b.hand()
	_release(b, from, dir * 5.0 + Vector3.UP * 6.0 + Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-2, 2)), "fumble")
	b.grab_cd = 0.8


# --- the ball ---

func _ball_step(dt: float) -> void:
	if ball.holder != null:
		var h := ball.holder
		ball.pos = dunk_hand(h) if h.state == Athlete.State.DUNK else h.hand()
		ball.vel = h.vel
		return
	var side := ball.fly(dt)
	if side != 0 and phase == Phase.PLAY:
		_score(side)
	if phase == Phase.PLAY:
		_try_grab()


func _score(side: int) -> void:
	var team := 0 if side == 1 else 1
	var dunk := ball.kind == "dunk"
	var pts := POINTS_DUNK if dunk else POINTS_THROW
	score[team] += pts
	var by := ball.thrower
	var own := by != null and by.team != team
	var kind := "dunk" if dunk else ("own" if own else "throw")
	_count("goals_" + kind)
	_event({"type": "goal", "team": team, "points": pts, "kind": kind, "by": by.id if by != null else -1,
			"rimmed": ball.rimmed})
	phase = Phase.GOAL
	phase_t = GOAL_TIME
	restart_team = 1 - team


func _try_grab() -> void:
	if ball.kind == "dunk":
		return
	# Goaltending: a throw on its way down into the hole can't be touched.
	if (ball.kind == "shot" or ball.kind == "pass") and ball.vel.y < 0.0 and Arena.hole_dist(ball.pos) < Arena.HOLE_R + 0.6 			and ball.pos.y < Arena.HOLE_Y + 3.0:
		return
	var best: Athlete = null
	var best_d := GRAB_REACH
	for a in athletes:
		if not a.can_grab():
			continue
		if ball.kind == "shot" and a.team == ball.shot_team:
			continue
		if (ball.kind == "shot" or ball.kind == "pass") and ball.flight < CATCH_GRACE and ball.thrower != null \
				and a.team != ball.thrower.team:
			continue
		var d := _dist_to_body(a, ball.pos)
		# A dead heat (two robots reaching it on the same tick) is a coin toss, not whoever is listed first.
		if d < best_d - 0.001 or (best != null and absf(d - best_d) <= 0.001 and rng.randf() < 0.5):
			best_d = d
			best = a
	if best == null:
		return
	var how := "pickup"
	if ball.kind == "pass" and ball.thrower != null:
		how = "catch" if ball.thrower.team == best.team else ("block" if ball.at_hole else "intercept")
	elif ball.kind == "shot":
		how = "block"
	ball.holder = best
	best.has_ball = true
	best.charge = -1.0
	ball.kind = ""
	ball.pass_target = null
	ball.shot_team = -1
	_count(how + "s")
	_event({"type": how, "who": best.id})


func _dist_to_body(a: Athlete, p: Vector3) -> float:
	var lo := a.pos + a.up * 0.3
	var hi := a.pos + a.up * (a.height() + 0.3)
	var seg := hi - lo
	var t := clampf((p - lo).dot(seg) / seg.length_squared(), 0.0, 1.0)
	return p.distance_to(lo + seg * t)


# --- sandbox support (scripts/sandbox.gd) ---
# Practice mode runs an ordinary match on its own terms: Sandbox calls hold_clock every tick (no clock, no score
# limit), places robots with Athlete.spawn and hands the ball back with give_ball (no kickoff, no goal pause).

## Keeps the clock full, so it never runs out and there's no overtime.
func hold_clock() -> void:
	clock = LENGTH
	overtime = false


## Puts the ball in a's hands where a stands and plays on at once. Emits {"type": "give", "who"}.
func give_ball(a: Athlete) -> void:
	for o in athletes:
		o.has_ball = false
	ball.holder = a
	a.has_ball = true
	a.charge = -1.0
	ball.pos = a.hand()
	ball.prev_pos = ball.pos
	ball.vel = Vector3.ZERO
	ball.kind = ""
	ball.thrower = null
	ball.pass_target = null
	ball.shot_team = -1
	ball.flight = 0.0
	ball.rimmed = false
	ball.at_hole = false
	phase = Phase.PLAY
	phase_t = 0.0
	_event({"type": "give", "who": a.id})
