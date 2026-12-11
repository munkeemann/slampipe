class_name Arena
extends RefCounted
## The playing surface as maths, so the simulation needs no physics engine and runs the same headless.
##
## A flat pitch whose two ends curve up into quarter pipes (the two walls of a skate halfpipe) that go vertical at
## the top, with glass above them and along the sides. Anything riding the surface uses a surface coordinate s
## along the length: s = z on the flat, arc length up each ramp, then height up the glass. x runs across the pitch.
## The goals are horizontal rings hanging out over each ramp from the top lip (the coping): the ball has to drop
## down through one.

const HALF_LEN := 22.0        # the flat runs z = -22..22
const RAMP_R := 6.0           # quarter pipe radius, which is also its height
const HALF_WID := 13.0        # side glass at x = +-13
const GLASS_TOP := 16.0
const CEILING := 26.0
const COPING_U := HALF_LEN + RAMP_R * PI * 0.5   # s at the top lip

const HOOP_Y := RAMP_R + 0.9  # ring height
const HOOP_IN := 1.9          # ring centre this far in from the end wall, over the ramp
const HOOP_R := 1.25          # ring radius, to the middle of the rim tube
const RIM_TUBE := 0.09


static func end_z() -> float:
	return HALF_LEN + RAMP_R


## The ring at one end: side +1 is the +z end, -1 the -z end.
static func hoop_center(side: int) -> Vector3:
	return Vector3(0.0, HOOP_Y, side * (end_z() - HOOP_IN))


static func _theta(u: float) -> float:
	return clampf((u - HALF_LEN) / RAMP_R, 0.0, PI * 0.5)


## World position of the surface point at (x, s).
static func surface_point(x: float, s: float) -> Vector3:
	var u := absf(s)
	var sg := 1.0 if s >= 0.0 else -1.0
	if u <= HALF_LEN:
		return Vector3(x, 0.0, s)
	if u <= COPING_U:
		var th := (u - HALF_LEN) / RAMP_R
		return Vector3(x, RAMP_R * (1.0 - cos(th)), sg * (HALF_LEN + RAMP_R * sin(th)))
	return Vector3(x, RAMP_R + (u - COPING_U), sg * end_z())


## Unit normal into the play space at s.
static func surface_normal(s: float) -> Vector3:
	var th := _theta(absf(s))
	var sg := 1.0 if s >= 0.0 else -1.0
	return Vector3(0.0, cos(th), -sg * sin(th))


## Unit tangent in the direction of increasing s (towards +z on the flat; up the +z ramp, down the -z ramp).
static func surface_tangent(s: float) -> Vector3:
	var th := _theta(absf(s))
	var sg := 1.0 if s >= 0.0 else -1.0
	return Vector3(0.0, sg * sin(th), cos(th))


## How steep the surface is at s: 0 on the flat, 1 on the vertical.
static func steepness(s: float) -> float:
	return sin(_theta(absf(s)))


## Gap between a ball of radius rad centred at p and the pitch/ramp/end glass (negative = sunk into it), plus the
## surface coordinate of the nearest surface point: Vector2(gap, s_near). Side glass and ceiling are separate.
static func clearance(p: Vector3, rad: float) -> Vector2:
	var az := absf(p.z)
	var sg := 1.0 if p.z >= 0.0 else -1.0
	if az <= HALF_LEN:
		return Vector2(p.y - rad, p.z)
	if p.y < RAMP_R:
		var dz := az - HALF_LEN
		var dy := RAMP_R - p.y
		var d := sqrt(dz * dz + dy * dy)
		var th := atan2(dz, dy)
		return Vector2(RAMP_R - d - rad, sg * (HALF_LEN + RAMP_R * th))
	return Vector2(end_z() - az - rad, sg * (COPING_U + (p.y - RAMP_R)))


## Height of the surface under a world (x, z) point, for shadows and bots.
static func ground_y(z: float) -> float:
	var az := absf(z)
	if az <= HALF_LEN:
		return 0.0
	var dz := minf(az - HALF_LEN, RAMP_R)
	return RAMP_R - sqrt(maxf(RAMP_R * RAMP_R - dz * dz, 0.0))


## Surface coordinate s of the ground under a world z (on the flat or a ramp).
static func s_at_z(z: float) -> float:
	var az := absf(z)
	if az <= HALF_LEN:
		return z
	var sg := 1.0 if z >= 0.0 else -1.0
	var th := asin(clampf((az - HALF_LEN) / RAMP_R, 0.0, 1.0))
	return sg * (HALF_LEN + RAMP_R * th)
