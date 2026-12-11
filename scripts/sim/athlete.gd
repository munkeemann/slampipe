class_name Athlete
extends RefCounted
## One player: running on the halfpipe surface, flying, and the timed states (tackling, juking, knocked down,
## getting up, dunking). Match decides contact, the ball and the rules.
##
## On the ground an athlete slides over Arena's surface: pos sits on the ground and vel lies along it (so running up
## a mound and off its lip needs no physics engine). In the air it is a point under gravity. pos is always the feet.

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
# No grip near the top of a mound: from GRIP_FADE (45 degrees) the boots lose hold, and past NO_GRIP (57) you can't
# push, brake or turn at all - you only get up there on the speed you brought, then slide back. Walking up slowly you
# stall well short of the lip (a heavy about 0.75 m below it, a light 0.25 m); a heavy carrying the ball at full tilt
# only just gets off the lip, a light flies 2 m above it.
const GRIP_FADE := 0.707
const NO_GRIP := 0.839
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
	pos = Arena.ground_point(at_x, at_z)
	prev_pos = pos
	vel = Vector3.ZERO
	facing = face
	up = Arena.ground_normal(at_x, at_z)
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
	var v := vel.length()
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
	vel += Arena.ground_normal(pos.x, pos.z) * (JUMP_V * jump_mult)
	_leave_ground()


## On the ground: the robot's speed set to go `speed` along the ground the way a horizontal dir points.
func set_ground_vel(dir: Vector3, speed: float) -> void:
	vel = along_ground(dir) * speed


## A horizontal direction turned to lie along the ground here (up or down a slope as needed), unit length.
func along_ground(dir: Vector3) -> Vector3:
	var n := Arena.ground_normal(pos.x, pos.z)
	var d := Vector3(dir.x, 0, dir.z)
	var t := d - n * d.dot(n)
	return t.normalized() if t.length_squared() > 1e-8 else Vector3.ZERO


## Put a robot down on its feet at (x, z), standing still.
func place(at_x: float, at_z: float) -> void:
	grounded = true
	pos = Arena.ground_point(at_x, at_z)
	vel = Vector3.ZERO
	up = Arena.ground_normal(at_x, at_z)


## Shift a robot sideways (overlap pushes): along the ground while it's on it.
func nudge(push: Vector3) -> void:
	if grounded:
		pos = Arena.ground_point(pos.x + push.x, pos.z + push.z)
	else:
		pos += push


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
		set_ground_vel(dir, sp)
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
		set_ground_vel(dir, JUKE_SPEED)
	else:
		vel.x = dir.x * JUKE_SPEED * 0.6
		vel.z = dir.z * JUKE_SPEED * 0.6


## A big hit: off your feet, flung along dir, down for a second.
func knock_down(dir: Vector3, impact: float) -> void:
	state = State.DOWN
	timer = DOWN_TIME
	charge = -1.0
	vel = vel * 0.25 + dir * clampf(impact * 0.55, 4.0, 10.0) + Vector3.UP * clampf(impact * 0.35, 3.0, 6.0)
	_leave_ground()


## A glancing hit: shoved and slowed, but still on your feet.
func shove(dir: Vector3, impact: float) -> void:
	stagger = 0.45
	var push := clampf(impact * 0.5, 1.5, 5.0) / sqrt(power)   # heavier robots budge less
	if grounded:
		vel += along_ground(dir) * push
	else:
		vel += dir * push


## The tackler after contact: a big hit carries on through, a weak one bounces off.
func after_hit(hard: bool) -> void:
	hit_someone = true
	state = State.RUN
	timer = 0.0
	if hard:
		stagger = 0.15
		vel *= 0.4
	else:
		stagger = 0.5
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
	var n := Arena.ground_normal(pos.x, pos.z)
	var steep := sqrt(maxf(1.0 - n.y * n.y, 0.0))
	var hold := clampf((NO_GRIP - steep) / (NO_GRIP - GRIP_FADE), 0.0, 1.0)
	ctl *= hold
	var v := vel - n * vel.dot(n)
	if charge >= 0.0 and intent.aim.length_squared() > 0.5 and not (ctl > 0.0 and want.length_squared() > 0.01):
		_turn_to(intent.aim, 14.0, dt)   # standing and winding up: turn to the aim
	if ctl > 0.0 and want.length_squared() > 0.01:
		# Speed along the way you want to go builds at ACCEL (or drops at BRAKE if you're going faster than you want,
		# or backwards); speed across it bleeds off at GRIP. Heavier robots have less of all three: they carry on.
		# On a slope "the way you want to go" is the stick's direction laid along the ground.
		var boost := 1.6 if boosting() else 1.0
		var dir := along_ground(want)
		var target := minf(Vector2(want.x, want.z).length(), 1.0) * top_speed()
		var par := v.dot(dir)
		var perp := v - dir * par
		var rate := ACCEL * accel_mult * boost if par >= 0.0 and par < target else BRAKE * brake_mult
		par = move_toward(par, target, rate * ctl * dt)
		if rim_t <= 0.0:
			perp = perp.move_toward(Vector3.ZERO, GRIP * grip_mult * boost * ctl * dt)
		v = dir * par + perp
		_turn_to(_face(want), turn_rate * boost, dt)
	else:
		var brake := BRAKE * brake_mult
		match state:
			State.TACKLE, State.JUKE:
				brake = 3.0
			State.DOWN, State.GETUP:
				brake = 16.0
		brake *= (1.0 - steep) * hold    # no grip to stand still on the steep part
		v = v.move_toward(Vector3.ZERO, brake * dt)
	# Downhill pull on a slope: gravity's share along the ground.
	var g_share := 1.0 if is_down() else RAMP_GRAVITY
	v -= (Vector3.UP - n * n.y) * GRAVITY * g_share * dt
	var r_before := Arena.mound_r(pos.x, pos.z)
	var np := pos + v * dt
	var lim := Arena.HALF_WID - radius()
	if absf(np.x) > lim:
		np.x = signf(np.x) * lim
		v.x = 0.0
	var back := Arena.BACK_Z - radius()
	if absf(np.z) > back:
		np.z = signf(np.z) * back
		v.z = 0.0
	var r_after := Arena.mound_r(np.x, np.z)
	if r_before > Arena.DECK_R and r_after <= Arena.DECK_R:
		var lip := _lip_point(pos, np, r_before, r_after)
		var od := Arena.out_dir(lip.x, lip.z)
		var up_ramp := -od * cos(Arena.RAMP_MAX) + Vector3.UP * sin(Arena.RAMP_MAX)
		if v.dot(up_ramp) > Arena.LAUNCH_MIN:
			# Over the lip fast: off it, up and in over the deck, at the lip's 60 degrees.
			var n_lip := od * sin(Arena.RAMP_MAX) + Vector3.UP * cos(Arena.RAMP_MAX)
			pos = lip
			vel = (v - n_lip * v.dot(n_lip)).normalized() * v.length()
			up = n_lip
			_leave_ground()
			return
	elif r_before <= Arena.DECK_R and r_after > Arena.DECK_R:
		# Off the edge of the deck: drop onto the ramp.
		pos = _lip_point(pos, np, r_before, r_after)
		vel = Vector3(v.x, 0.0, v.z)
		_leave_ground()
		return
	pos = Arena.ground_point(np.x, np.z)
	if Arena.on_deck(pos.x, pos.z):
		v = _keep_out_of_hole(v)
		if not Arena.on_deck(pos.x, pos.z):
			# Pushed off the thin lip by the beam: drop back onto the ramp.
			vel = Vector3(v.x, 0.0, v.z)
			_leave_ground()
			return
	n = Arena.ground_normal(pos.x, pos.z)
	# Keep the speed as the ground bends under it.
	var sp := v.length()
	v -= n * v.dot(n)
	vel = v.normalized() * sp if v.length_squared() > 1e-10 else Vector3.ZERO
	up = n


## Where a step from a to b crosses the lip (the deck's edge), on the deck's height.
static func _lip_point(a: Vector3, b: Vector3, ra: float, rb: float) -> Vector3:
	var f := clampf((ra - Arena.DECK_R) / (ra - rb), 0.0, 1.0) if absf(ra - rb) > 1e-6 else 0.0
	var p := a.lerp(b, f)
	return Vector3(p.x, Arena.RAMP_H, p.z)


## How close a robot's middle can get to the beam's axis: the beam plus the robot's own radius.
func beam_clear() -> float:
	return Arena.BEAM_R + radius()


## Robots can't stand in the hole or the beam over it: pushed back out. Returns the velocity, turned along the edge.
func _keep_out_of_hole(v: Vector3) -> Vector3:
	var c := Arena.hole_center(Arena.side_of(pos.z))
	var off := Vector2(pos.x - c.x, pos.z - c.z)
	var need := beam_clear()
	if off.length() >= need:
		return v
	# Off-centre a touch so a robot walking straight at it slides round the rim instead of sticking.
	if absf(off.x) < 0.3:
		off.x = 0.3 * (signf(pos.x) if absf(pos.x) > 0.001 else (1.0 if id % 2 == 0 else -1.0))
	off = off.normalized() * need
	pos = Vector3(c.x + off.x, Arena.RAMP_H, c.z + off.y)
	# The speed into the hole turns along its edge, so a robot pushing at it slides round the rim (and grip doesn't
	# fight that slide for a moment).
	var radial := off.normalized()
	var v2 := Vector2(v.x, v.z)
	var into := v2.dot(radial)
	if into < 0.0:
		var tangent := Vector2(-radial.y, radial.x)
		if tangent.x * off.x < 0.0:
			tangent = -tangent
		v2 += -radial * into + tangent * -into * 0.8
		rim_t = 0.15
	return Vector3(v2.x, v.y, v2.y)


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
	_keep_out_of_beam()
	var c := Arena.clearance(pos, 0.0)
	var cn: Vector3 = c.n
	if c.gap < 0.0 and cn.y > 0.3 and vel.dot(cn) < 0.5:
		_land(c.at)


## In the air at deck height or above, the beam over the hole is a wall: pushed back out, the speed into it gone (a
## launch off the lip carries you up beside it, not over the hole).
func _keep_out_of_beam() -> void:
	if pos.y < Arena.HOLE_Y - 0.05 or pos.y > Arena.BEAM_TOP:
		return
	var c := Arena.hole_center(Arena.side_of(pos.z))
	var off := Vector2(pos.x - c.x, pos.z - c.z)
	var need := beam_clear()
	if off.length() >= need:
		return
	if off.length() < 0.001:
		off = Vector2(0, -Arena.side_of(pos.z))
	var out := off.normalized()
	pos.x = c.x + out.x * need
	pos.z = c.z + out.y * need
	var into := vel.x * out.x + vel.z * out.y
	if into < 0.0:
		vel.x -= out.x * into * 1.15
		vel.z -= out.y * into * 1.15


func _land(at: Vector3) -> void:
	grounded = true
	pos = Arena.ground_point(at.x, at.z)
	var n := Arena.ground_normal(pos.x, pos.z)
	vel -= n * vel.dot(n)
	up = n
	air_time = 0.0
	jet_used = false
	if state == State.TACKLE:
		timer = minf(timer, 0.08)
