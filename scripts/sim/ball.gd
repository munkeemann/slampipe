class_name Ball
extends RefCounted
## The ball while nobody holds it: gravity, bounces off the pitch, ramps and glass, the rims of both rings, and
## the net under each ring (it only goes in from above). Passes home in a little on their receiver.

const RADIUS := 0.35
const GRAVITY := 18.0
const BOUNCE := 0.55
const RIM_BOUNCE := 0.6
const SUBSTEPS := 3

var pos := Vector3(0, 6, 0)
var prev_pos := pos
var vel := Vector3.ZERO
var holder: Athlete = null
var thrower: Athlete = null     # last athlete to let go of it
var kind := ""                  # "pass", "shot", "dunk", "fumble" until it first bounces, then ""
var pass_target: Athlete = null
var shot_team := -1             # a shot's own team can't catch it in the air
var flight := 0.0
var rimmed := false             # touched a rim since it was thrown


## Moves the loose ball one tick. Returns the side (+1 / -1) of a ring it dropped through, else 0.
func fly(dt: float) -> int:
	flight += dt
	var scored := 0
	var h := dt / SUBSTEPS
	for i in SUBSTEPS:
		var before := pos
		if pass_target != null and flight < 1.2 and not pass_target.is_down():
			_home(h)
		vel.y -= GRAVITY * h
		pos += vel * h
		_hit_walls()
		_hit_surface(h)
		for side in [-1, 1]:
			_hit_rim(side)
			var through := _through(before, pos, side)
			if through < 0:
				# Up into the net from below: knocked back down.
				pos.y = minf(pos.y, Arena.HOOP_Y - 0.05)
				vel.y = -absf(vel.y) * 0.3
			elif through > 0 and scored == 0:
				scored = side
	return scored


func _home(h: float) -> void:
	var hv := Vector3(vel.x, 0, vel.z)
	var sp := hv.length()
	if sp < 0.1:
		return
	# Steer for where the receiver will be when the ball gets there, not where they are now.
	var c := pass_target.center()
	var left := Vector2(c.x - pos.x, c.z - pos.z).length() / sp
	var tgt := c + Vector3(pass_target.vel.x, 0, pass_target.vel.z) * left
	var to := Vector3(tgt.x - pos.x, 0, tgt.z - pos.z)
	if to.length() < 0.5:
		return
	var nv := hv.lerp(to.normalized() * sp, clampf(2.5 * h, 0.0, 1.0))
	vel.x = nv.x
	vel.z = nv.z


func _hit_walls() -> void:
	var lim := Arena.HALF_WID - RADIUS
	if absf(pos.x) > lim:
		pos.x = signf(pos.x) * lim
		vel.x = -vel.x * 0.6
		_ended_flight()
	if pos.y > Arena.CEILING - RADIUS:
		pos.y = Arena.CEILING - RADIUS
		vel.y = -absf(vel.y) * 0.5


func _hit_surface(h: float) -> void:
	var c := Arena.clearance(pos, RADIUS)
	if c.x >= 0.0:
		return
	var n := Arena.surface_normal(c.y)
	pos += n * (-c.x)
	var vn := vel.dot(n)
	if vn >= 0.0:
		return
	var vt := vel - n * vn
	if -vn > 1.5:
		vel = vt * 0.88 + n * (-vn * BOUNCE)
		_ended_flight()
	else:
		vel = vt * maxf(0.0, 1.0 - 1.4 * h)   # rolling


func _ended_flight() -> void:
	kind = ""
	pass_target = null
	shot_team = -1


func _hit_rim(side: int) -> void:
	var c := Arena.hoop_center(side)
	var d := pos - c
	var flat := Vector3(d.x, 0, d.z)
	var fl := flat.length()
	var ring_pt := c + (flat / fl * Arena.HOOP_R if fl > 0.001 else Vector3(Arena.HOOP_R, 0, 0))
	var off := pos - ring_pt
	var dist := off.length()
	var min_d := RADIUS + Arena.RIM_TUBE
	if dist >= min_d or dist < 0.0001:
		return
	var n := off / dist
	pos = ring_pt + n * min_d
	var vn := vel.dot(n)
	if vn < 0.0:
		vel -= n * vn * (1.0 + RIM_BOUNCE)
	rimmed = true


## +1 if the ball's centre went down through the ring this substep, -1 if it went up into it, else 0.
func _through(a: Vector3, b: Vector3, side: int) -> int:
	var y := Arena.HOOP_Y
	var down := a.y > y and b.y <= y
	var upward := a.y < y and b.y >= y
	if not down and not upward:
		return 0
	var f := (a.y - y) / (a.y - b.y)
	var p := a.lerp(b, f)
	var c := Arena.hoop_center(side)
	if Vector2(p.x - c.x, p.z - c.z).length() >= Arena.HOOP_R - Arena.RIM_TUBE:
		return 0
	return 1 if down else -1
