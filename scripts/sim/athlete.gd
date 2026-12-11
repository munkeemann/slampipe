class_name Athlete
extends RefCounted
## One player: running on the halfpipe surface, flying, and the timed states (tackling, juking, knocked down,
## getting up, dunking). Match decides contact, the ball and the rules.
##
## On the ground an athlete lives in surface coordinates (x across, s along; see Arena) so running up a ramp and
## off the lip needs no physics engine. In the air it is a point under gravity. pos is always the feet.

enum State { RUN, TACKLE, JUKE, DOWN, GETUP, DUNK }

const GRAVITY := 24.0
const RUN_SPEED := 8.0
const SPRINT_SPEED := 11.5
# Momentum: weight sets how quickly a robot gets going (ACCEL), stops (BRAKE) and kills its sideways speed when it
# changes direction (GRIP). Each is scaled per class: a heavy needs about 0.7 s to get to full speed and a metre or
# five to stop, and runs wide round a corner; a light is going in half a second and cuts nearly square.
const ACCEL := 26.0
const BRAKE := 22.0
const GRIP := 34.0
const RAMP_GRAVITY := 0.5      # share of gravity felt along a ramp while riding it (grippy boots)
const AIR_ACCEL := 7.0
const JUMP_V := 8.5
const TACKLE_SPEED := 15.5
const TACKLE_AIR_SPEED := 11.0
# A tackle lunges on top of the run-up: the speed you were already carrying its way, plus TACKLE_LUNGE, between
# TACKLE_MIN (from a standstill) and TACKLE_SPEED. Standing tackles bump; sprinting ones flatten.
const TACKLE_LUNGE := 3.0
const TACKLE_MIN := 6.5
const TACKLE_TIME := 0.28
const TACKLE_COOLDOWN := 1.3
const MISS_RECOVER := 0.45     # sluggish after a whiffed tackle
const JUKE_SPEED := 13.0
const JUKE_TIME := 0.24
const JUKE_COOLDOWN := 1.3
const DOWN_TIME := 0.9         # in bits after a big hit
const GETUP_TIME := 0.45       # flying back together
const GETUP_SHIELD := 0.6      # can't be flattened again straight after standing up
const STAMINA_DRAIN := 0.32
const STAMINA_REGEN := 0.22
const CARRY_SPEED := 0.85       # the ball slows you: it flies faster than anyone can carry it
const CARRY_DRAIN := 1.4        # and sprinting with it tires you sooner
const CHARGE_MAX := 1.4        # a bot's throw held this long goes anyway
const POWER_TIME := 0.75       # a person's throw: holding shoot this long is full power; held on, the power falls back
							   # at the same rate, and at the bottom (FAKE_TIME) the wind-up is called off: a fake
const FAKE_TIME := 2.0 * POWER_TIME
const BOOST_SPEED := 15.5
const BOOST_TIME := 1.6
const JET_UP := 10.0
const JET_FORWARD := 4.0

## Robot types. Each has its own build and one active ability (Intent.ability):
##   crusher: heavy, hits hardest, hardest to flatten. SLAM: ground pound that blows apart opponents close by.
##   dasher:  all-rounder. BOOST: rockets for a moment (faster, quicker to turn).
##   hopper:  light, jumps highest. JET: a thrust in mid-air (once per jump), up and forward.
const ROLES := {
	"crusher": {"size": 1.2, "speed": 0.82, "sprint": 1.0, "accel": 0.5, "brake": 0.42, "grip": 0.45, "turn": 8.0,
			"power": 1.6, "jump": 0.9, "stamina": 1.0,
			"arm": 18.0, "aoe": true, "ability": "slam", "cooldown": 12.0},
	"dasher": {"size": 1.0, "speed": 1.0, "sprint": 1.0, "accel": 0.8, "brake": 0.75, "grip": 0.75, "turn": 12.0,
			"power": 1.0, "jump": 1.0, "stamina": 1.0,
			"arm": 23.0, "aoe": false, "ability": "boost", "cooldown": 7.0},
	"hopper": {"size": 0.85, "speed": 1.12, "sprint": 1.1, "accel": 1.15, "brake": 1.25, "grip": 1.2, "turn": 16.0,
			"power": 0.65, "jump": 1.15, "stamina": 1.7,
			"arm": 18.0, "aoe": false, "ability": "jet", "cooldown": 3.0},
}

var id := 0
var team := 0
var label := ""
var role := "dasher"
var ability := "boost"
var ability_cooldown := 7.0
var size := 1.0
var speed_mult := 1.0
var accel_mult := 1.0
var brake_mult := 1.0
var grip_mult := 1.0
var turn_rate := 14.0
var sprint_mult := 1.0             # extra on top of speed_mult when sprinting (the light's legs)
var stamina_mult := 1.0            # how long a full tank of sprint lasts, x STAMINA_DRAIN's (the light's lungs)
var arm := 23.0                    # fastest throw, m/s: how far you can throw (the medium's arm)
var aoe_tackle := false            # tackles hit everyone round you at once (the heavy's shoulders)
var power := 1.0
var jump_mult := 1.0
var human := false
var intent := Intent.new()

var grounded := true
var x := 0.0
var s := 0.0
var vx := 0.0
var vs := 0.0
var pos := Vector3.ZERO
var prev_pos := Vector3.ZERO
var vel := Vector3.ZERO
var facing := Vector3(0, 0, 1)     # horizontal heading
var up := Vector3.UP               # body up: the surface normal on the ground, easing to world up in the air

var state := State.RUN
var timer := 0.0
var tackle_cd := 0.0
var grab_cd := 0.0
var shield := 0.0
var stagger := 0.0
var stamina := 1.0
var winded := false
var has_ball := false
var charge := -1.0                 # seconds a throw has been held; -1 when not charging (a person's power: Match.throw_power)
var air_time := 0.0
var dunk_side := 0
var dunk_t := 0.0
var dunk_from := Vector3.ZERO
var tackle_dir := Vector3.ZERO
var hit_someone := false
var ability_cd := 0.0              # seconds until the ability can be used again
var ability_t := 0.0               # seconds the ability's effect has left (boost; slam/jet flash for the view)
var jet_used := false              # hopper: the jet is spent until the next landing
var shoot_was := false             # shoot was held last tick (a person's throw goes on the press)
var rim_t := 0.0                  # sliding round the hole's rim: grip doesn't cancel it
var call_t := 0.0                 # a person calling for the ball: teammates pass to them while this runs
var boost_dir := Vector3.ZERO      # a person's boost keeps going this way while the stick is let go


func set_role(r: String) -> void:
	role = r
	var d: Dictionary = ROLES[r]
	size = d.size
	speed_mult = d.speed
	accel_mult = d.accel
	brake_mult = d.brake
	grip_mult = d.grip
	turn_rate = d.turn
	sprint_mult = d.sprint
	stamina_mult = d.stamina
	arm = d.arm
	aoe_tackle = d.aoe
	power = d.power
	jump_mult = d.jump
	ability = d.ability
	ability_cooldown = d.cooldown


func spawn(at_x: float, at_z: float, face: Vector3) -> void:
	grounded = true
	x = at_x
	s = Arena.s_at_z(at_z)
	vx = 0.0
	vs = 0.0
	pos = Arena.surface_point(x, s)
	prev_pos = pos
	vel = Vector3.ZERO
	facing = face
	up = Arena.surface_normal(s)
	state = State.RUN
	timer = 0.0
	tackle_cd = 0.0
	grab_cd = 0.0
	shield = 0.0
	stagger = 0.0
	stamina = 1.0
	winded = false
	has_ball = false
	charge = -1.0
	air_time = 0.0


func radius() -> float:
	return 0.45 * size


func height() -> float:
	return 1.9 * size


func center() -> Vector3:
	return pos + up * (0.95 * size)


## Where a carried ball sits: out in front of the chest.
func hand() -> Vector3:
	var fwd := (facing - up * facing.dot(up)).normalized()
	if fwd.length_squared() < 0.01:
		fwd = facing
	return pos + up * (1.15 * size) + fwd * (0.55 * size)


func is_down() -> bool:
	return state == State.DOWN or state == State.GETUP


func can_be_hit() -> bool:
	return not is_down() and shield <= 0.0 and state != State.JUKE


func can_grab() -> bool:
	return (state == State.RUN or state == State.TACKLE) and grab_cd <= 0.0


func boosting() -> bool:
	return ability == "boost" and ability_t > 0.0


## How far this robot slides before it stops if it lets go now.
func stop_dist() -> float:
	var v := Vector2(vx, vs).length()
	return v * v / (2.0 * BRAKE * brake_mult)


func top_speed() -> float:
	var sp := (SPRINT_SPEED * sprint_mult if intent.sprint and not winded else RUN_SPEED) * speed_mult
	if boosting():
		sp = BOOST_SPEED
	if has_ball:
		sp *= CARRY_SPEED
	return sp


# --- actions (Match calls these after its own checks) ---

func jump() -> void:
	var n := Arena.surface_normal(s)
	vel = Arena.surface_tangent(s) * vs + Vector3(vx, 0, 0) + n * (JUMP_V * jump_mult)
	_leave_ground()


func start_tackle(dir: Vector3) -> void:
	state = State.TACKLE
	timer = TACKLE_TIME
	tackle_cd = TACKLE_COOLDOWN
	tackle_dir = dir
	facing = dir
	hit_someone = false
	charge = -1.0
	var sp := lunge_speed(dir)
	if grounded:
		vx = dir.x * sp
		vs = dir.z * sp
	else:
		vel.x = dir.x * sp
		vel.z = dir.z * sp
		vel.y = maxf(vel.y, 1.5)


## How fast a tackle thrown this way would lunge: the run-up plus a kick. The lunge swings your speed round to the
## way you throw it, keeping all of it straight ahead and still 60% of it thrown square to your running (so a tackle
## aimed a little off your line still lands hard); thrown back the way you came it starts from nothing.
func lunge_speed(dir: Vector3) -> float:
	var flat := Vector3(vel.x, 0, vel.z)
	var run := 0.0
	if flat.length() > 0.01:
		var c := flat.normalized().dot(dir)
		run = flat.length() * (0.6 + 0.4 * c) if c > 0.0 else flat.length() * 0.6 * (1.0 + c)
	if grounded:
		return clampf(run + TACKLE_LUNGE, TACKLE_MIN, TACKLE_SPEED)
	return clampf(run + TACKLE_LUNGE * 0.6, TACKLE_MIN * 0.8, TACKLE_AIR_SPEED)


func start_juke(dir: Vector3) -> void:
	state = State.JUKE
	timer = JUKE_TIME
	tackle_cd = JUKE_COOLDOWN
	if grounded:
		vx = dir.x * JUKE_SPEED
		vs = dir.z * JUKE_SPEED
	else:
		vel.x = dir.x * JUKE_SPEED * 0.6
		vel.z = dir.z * JUKE_SPEED * 0.6


## A big hit: off your feet, flung along dir, down for a second.
func knock_down(dir: Vector3, impact: float) -> void:
	state = State.DOWN
	timer = DOWN_TIME
	charge = -1.0
	var v := vel if not grounded else Arena.surface_tangent(s) * vs + Vector3(vx, 0, 0)
	vel = v * 0.25 + dir * clampf(impact * 0.55, 4.0, 10.0) + Vector3.UP * clampf(impact * 0.35, 3.0, 6.0)
	_leave_ground()


## A glancing hit: shoved and slowed, but still on your feet.
func shove(dir: Vector3, impact: float) -> void:
	stagger = 0.45
	var push := clampf(impact * 0.5, 1.5, 5.0) / sqrt(power)   # heavier robots budge less
	if grounded:
		vx += dir.x * push
		vs += dir.z * push
	else:
		vel += dir * push


## The tackler after contact: a big hit carries on through, a weak one bounces off.
func after_hit(hard: bool) -> void:
	hit_someone = true
	state = State.RUN
	timer = 0.0
	if hard:
		stagger = 0.15
		vx *= 0.4
		vs *= 0.4
		vel *= 0.4
	else:
		stagger = 0.5
		vx *= -0.15
		vs *= -0.15
		vel *= -0.15


func _leave_ground() -> void:
	grounded = false
	air_time = 0.0


# --- per tick ---

func tick(dt: float) -> void:
	tackle_cd = maxf(tackle_cd - dt, 0.0)
	call_t = maxf(call_t - dt, 0.0)
	rim_t = maxf(rim_t - dt, 0.0)
	grab_cd = maxf(grab_cd - dt, 0.0)
	shield = maxf(shield - dt, 0.0)
	stagger = maxf(stagger - dt, 0.0)
	ability_cd = maxf(ability_cd - dt, 0.0)
	ability_t = maxf(ability_t - dt, 0.0)
	if ability_t <= 0.0:
		boost_dir = Vector3.ZERO
	if state != State.RUN and state != State.DUNK:
		timer -= dt
		if timer <= 0.0:
			match state:
				State.TACKLE:
					state = State.RUN
					stagger = MISS_RECOVER
				State.JUKE:
					state = State.RUN
				State.DOWN:
					state = State.GETUP
					timer = GETUP_TIME
				State.GETUP:
					state = State.RUN
					shield = GETUP_SHIELD
	var sprinting := intent.sprint and state == State.RUN and intent.move.length() > 0.2 and not winded and not boosting()
	var drain := STAMINA_DRAIN / stamina_mult * (CARRY_DRAIN if has_ball else 1.0)
	stamina = clampf(stamina + (-drain if sprinting else STAMINA_REGEN) * dt, 0.0, 1.0)
	if stamina <= 0.0:
		winded = true
	elif winded and stamina > 0.35:
		winded = false
	if state == State.DUNK:
		return  # Match moves a dunking athlete along the dunk path
	if grounded:
		_move_ground(dt)
	else:
		_move_air(dt)


func _control() -> float:
	if state != State.RUN:
		return 0.0
	return 0.35 if stagger > 0.0 else 1.0


func _turn_to(dir: Vector3, rate: float, dt: float) -> void:
	var d := Vector3(dir.x, 0, dir.z)
	if d.length_squared() < 0.0001:
		return
	d = d.normalized()
	var f := Vector3(facing.x, 0, facing.z).normalized()
	var ang := f.signed_angle_to(d, Vector3.UP)
	var stepped := clampf(ang, -rate * dt, rate * dt)
	facing = f.rotated(Vector3.UP, stepped)


## Which way to face: the way a person aims while they wind up a throw, else the way the robot moves.
func _face(want: Vector3) -> Vector3:
	if charge >= 0.0 and intent.aim.length_squared() > 0.5:
		return intent.aim
	return want


func _move_ground(dt: float) -> void:
	var want := intent.move
	if boosting() and boost_dir != Vector3.ZERO and want.length_squared() < 0.04:
		want = boost_dir
	var ctl := _control()
	var steep := Arena.steepness(s)
	var v2 := Vector2(vx, vs)
	if charge >= 0.0 and intent.aim.length_squared() > 0.5 and not (ctl > 0.0 and want.length_squared() > 0.01):
		_turn_to(intent.aim, 14.0, dt)   # standing and winding up: turn to the aim
	if ctl > 0.0 and want.length_squared() > 0.01:
		# Speed along the way you want to go builds at ACCEL (or drops at BRAKE if you're going faster than you want,
		# or backwards); speed across it bleeds off at GRIP. Heavier robots have less of all three: they carry on.
		var boost := 1.6 if boosting() else 1.0
		var dir := Vector2(want.x, want.z).normalized()
		var target := minf(Vector2(want.x, want.z).length(), 1.0) * top_speed()
		var par := v2.dot(dir)
		var perp := v2 - dir * par
		var rate := ACCEL * accel_mult * boost if par >= 0.0 and par < target else BRAKE * brake_mult
		par = move_toward(par, target, rate * ctl * dt)
		if rim_t <= 0.0:
			perp = perp.move_toward(Vector2.ZERO, GRIP * grip_mult * boost * ctl * dt)
		v2 = dir * par + perp
		_turn_to(_face(want), turn_rate * boost, dt)
	else:
		var brake := BRAKE * brake_mult
		match state:
			State.TACKLE, State.JUKE:
				brake = 3.0
			State.DOWN, State.GETUP:
				brake = 16.0
		brake *= 1.0 - steep    # no grip to stand still on the steep part
		v2 = v2.move_toward(Vector2.ZERO, brake * dt)
	vx = v2.x
	vs = v2.y
	var sg := 1.0 if s >= 0.0 else -1.0
	var g_share := 1.0 if is_down() else RAMP_GRAVITY
	vs -= sg * GRAVITY * g_share * steep * dt
	var u_before := absf(s)
	x += vx * dt
	s += vs * dt
	var lim := Arena.HALF_WID - radius()
	if absf(x) > lim:
		x = signf(x) * lim
		vx = 0.0
	var u := absf(s)
	if u_before <= Arena.U_LIP and u > Arena.U_LIP and absf(vs) > Arena.LAUNCH_MIN:
		# Over the lip fast: off it, up and out over the deck.
		pos = Arena.surface_point(x, sg * Arena.U_LIP)
		vel = Arena.surface_tangent(sg * Arena.U_LIP) * vs + Vector3(vx, 0, 0)
		up = Arena.surface_normal(sg * Arena.U_LIP)
		_leave_ground()
		return
	if u_before > Arena.U_LIP and u <= Arena.U_LIP:
		# Off the front edge of the deck: drop onto the ramp.
		pos = Arena.surface_point(x, sg * (Arena.U_LIP + 0.001))
		vel = Vector3(vx, 0, vs)
		_leave_ground()
		return
	if u > Arena.U_BACK - radius():
		s = sg * (Arena.U_BACK - radius())
		vs = 0.0
	if Arena.on_deck(s):
		_keep_out_of_hole(sg)
	pos = Arena.surface_point(x, s)
	vel = Arena.surface_tangent(s) * vs + Vector3(vx, 0, 0)
	up = Arena.surface_normal(s)


## Robots can't stand in the hole: pushed back out to its rim.
func _keep_out_of_hole(sg: float) -> void:
	var c := Arena.hole_center(int(sg))
	var z := Arena.surface_point(x, s).z
	var off := Vector2(x - c.x, z - c.z)
	var need := Arena.HOLE_R + 0.3
	if off.length() >= need:
		return
	# Off-centre a touch so a robot walking straight at it slides round the rim instead of sticking.
	if absf(off.x) < 0.3:
		off.x = 0.3 * (signf(x) if absf(x) > 0.001 else (1.0 if id % 2 == 0 else -1.0))
	off = off.normalized() * need
	x = c.x + off.x
	s = Arena.s_at_z(c.z + off.y)
	# The speed into the hole turns along its edge, so a robot pushing at it slides round the rim (and grip doesn't
	# fight that slide for a moment).
	var radial := off.normalized()
	var v2 := Vector2(vx, vs)
	var into := v2.dot(radial)
	if into < 0.0:
		var tangent := Vector2(-radial.y, radial.x)
		if tangent.x * off.x < 0.0:
			tangent = -tangent
		v2 += -radial * into + tangent * -into * 0.8
		vx = v2.x
		vs = v2.y
		rim_t = 0.15


func _move_air(dt: float) -> void:
	air_time += dt
	vel.y -= GRAVITY * dt
	var want := intent.move
	if _control() > 0.0 and want.length_squared() > 0.01:
		var h := Vector3(vel.x, 0, vel.z)
		var cap := maxf(top_speed(), h.length())
		h += Vector3(want.x, 0, want.z) * AIR_ACCEL * dt
		if h.length() > cap:
			h = h.normalized() * cap
		vel.x = h.x
		vel.z = h.z
		_turn_to(_face(want), 6.0, dt)
	pos += vel * dt
	var lim := Arena.HALF_WID - radius()
	if absf(pos.x) > lim:
		pos.x = signf(pos.x) * lim
		vel.x = -vel.x * 0.3
	var back := Arena.BACK_Z - radius()
	if absf(pos.z) > back:
		pos.z = signf(pos.z) * back
		vel.z = 0.0
	if pos.y > Arena.CEILING - height():
		pos.y = Arena.CEILING - height()
		vel.y = minf(vel.y, 0.0)
	up = up.slerp(Vector3.UP, clampf(5.0 * dt, 0.0, 1.0)).normalized()
	var c := Arena.clearance(pos, 0.0)
	if c.gap < 0.0 and absf(c.s) <= Arena.U_BACK and vel.dot(c.n) < 0.5:
		_land(c.s)


func _land(s_near: float) -> void:
	grounded = true
	s = s_near
	x = pos.x
	var t := Arena.surface_tangent(s)
	vs = vel.dot(t)
	vx = vel.x
	pos = Arena.surface_point(x, s)
	vel = t * vs + Vector3(vx, 0, 0)
	up = Arena.surface_normal(s)
	air_time = 0.0
	jet_used = false
	if state == State.TACKLE:
		timer = minf(timer, 0.08)
