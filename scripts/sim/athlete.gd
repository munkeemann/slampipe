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
const ACCEL := 42.0
const BRAKE := 34.0
const RAMP_GRAVITY := 0.5      # share of gravity felt along a ramp while riding it (grippy boots)
const AIR_ACCEL := 7.0
const JUMP_V := 8.5
const TACKLE_SPEED := 15.5
const TACKLE_AIR_SPEED := 11.0
const TACKLE_TIME := 0.28
const TACKLE_COOLDOWN := 1.3
const MISS_RECOVER := 0.45     # sluggish after a whiffed tackle
const JUKE_SPEED := 13.0
const JUKE_TIME := 0.24
const JUKE_COOLDOWN := 1.3
const DOWN_TIME := 1.0         # on the ground after a big hit
const GETUP_TIME := 0.3
const GETUP_SHIELD := 0.6      # can't be flattened again straight after standing up
const STAMINA_DRAIN := 0.32
const STAMINA_REGEN := 0.22
const CARRY_SPEED := 0.93
const CHARGE_MAX := 1.4        # a throw held this long goes anyway

## Robot types. Each has its own build and one active ability (Intent.ability):
##   crusher: heavy, hits hardest, hardest to flatten. SLAM: ground pound that blows apart opponents close by.
##   dasher:  all-rounder. BOOST: rockets for a moment (faster, quicker to turn).
##   hopper:  light, jumps highest. JET: a thrust in mid-air (once per jump), up and forward.
const ROLES := {
	"crusher": {"size": 1.2, "speed": 0.9, "power": 1.4, "jump": 0.9, "ability": "slam", "cooldown": 9.0},
	"dasher": {"size": 1.0, "speed": 1.03, "power": 1.0, "jump": 1.0, "ability": "boost", "cooldown": 7.0},
	"hopper": {"size": 0.85, "speed": 1.06, "power": 0.75, "jump": 1.15, "ability": "jet", "cooldown": 3.0},
}

var id := 0
var team := 0
var label := ""
var role := "dasher"
var ability := "boost"
var ability_cooldown := 7.0
var size := 1.0
var speed_mult := 1.0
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
var charge := -1.0                 # seconds a throw has been held; -1 when not charging
var air_time := 0.0
var dunk_side := 0
var dunk_t := 0.0
var dunk_from := Vector3.ZERO
var tackle_dir := Vector3.ZERO
var hit_someone := false
var ability_cd := 0.0              # seconds until the ability can be used again
var ability_t := 0.0               # seconds the ability's effect has left (boost; slam/jet flash for the view)
var jet_used := false              # hopper: the jet is spent until the next landing


func set_role(r: String) -> void:
	role = r
	var d: Dictionary = ROLES[r]
	size = d.size
	speed_mult = d.speed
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


func top_speed() -> float:
	var sp := (SPRINT_SPEED if intent.sprint and not winded else RUN_SPEED) * speed_mult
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
	if grounded:
		vx = dir.x * TACKLE_SPEED
		vs = dir.z * TACKLE_SPEED
	else:
		vel.x = dir.x * TACKLE_AIR_SPEED
		vel.z = dir.z * TACKLE_AIR_SPEED
		vel.y = maxf(vel.y, 1.5)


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
	var push := clampf(impact * 0.5, 1.5, 5.0)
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
	grab_cd = maxf(grab_cd - dt, 0.0)
	shield = maxf(shield - dt, 0.0)
	stagger = maxf(stagger - dt, 0.0)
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
	var sprinting := intent.sprint and state == State.RUN and intent.move.length() > 0.2 and not winded
	stamina = clampf(stamina + (-STAMINA_DRAIN if sprinting else STAMINA_REGEN) * dt, 0.0, 1.0)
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


func _move_ground(dt: float) -> void:
	var want := intent.move
	var ctl := _control()
	var steep := Arena.steepness(s)
	var v2 := Vector2(vx, vs)
	if ctl > 0.0 and want.length_squared() > 0.01:
		var target := Vector2(want.x, want.z) * top_speed()
		v2 = v2.move_toward(target, ACCEL * ctl * dt)
		_turn_to(want, 14.0, dt)
	else:
		var brake := BRAKE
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
	x += vx * dt
	s += vs * dt
	var lim := Arena.HALF_WID - radius()
	if absf(x) > lim:
		x = signf(x) * lim
		vx = 0.0
	if absf(s) > Arena.COPING_U:
		# Off the lip: straight up beside the glass.
		s = sg * Arena.COPING_U
		pos = Arena.surface_point(x, s)
		vel = Arena.surface_tangent(s) * vs + Vector3(vx, 0, 0)
		up = Arena.surface_normal(s)
		_leave_ground()
		return
	pos = Arena.surface_point(x, s)
	vel = Arena.surface_tangent(s) * vs + Vector3(vx, 0, 0)
	up = Arena.surface_normal(s)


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
		_turn_to(want, 6.0, dt)
	pos += vel * dt
	var lim := Arena.HALF_WID - radius()
	if absf(pos.x) > lim:
		pos.x = signf(pos.x) * lim
		vel.x = -vel.x * 0.3
	var ez := Arena.end_z()
	if pos.y >= Arena.RAMP_R and absf(pos.z) > ez:
		pos.z = signf(pos.z) * ez
		vel.z = 0.0
	if pos.y > Arena.CEILING - height():
		pos.y = Arena.CEILING - height()
		vel.y = minf(vel.y, 0.0)
	# Body up: lying along the glass while riding up past the lip, otherwise easing back to upright.
	var hugging := pos.y > Arena.RAMP_R - 0.3 and absf(pos.z) > ez - 0.2
	var want_up := Vector3(0, 0, -signf(pos.z)) if hugging else Vector3.UP
	up = up.slerp(want_up, clampf(5.0 * dt, 0.0, 1.0)).normalized()
	var c := Arena.clearance(pos, 0.0)
	if c.x < 0.0 and absf(c.y) <= Arena.COPING_U:
		var n := Arena.surface_normal(c.y)
		if vel.dot(n) < 0.5:
			_land(c.y)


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
	if state == State.TACKLE:
		timer = minf(timer, 0.08)
