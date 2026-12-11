class_name Arena
extends RefCounted
## The playing surface as maths, so the simulation needs no physics engine and runs the same headless.
##
## A flat pitch. At each end a curved ramp rises (steepening to 60 degrees) to a raised deck, and the goal is a
## horizontal hole cut into that deck a few metres past the lip, ringed by a raised rim. Run up the ramp fast and
## you launch off the lip, up and over the hole, and can slam the ball down into it; or throw it in from afar.
## Glass along the sides and behind each deck. The flat is 64 m long and 44 m wide (the whole thing, decks included,
## about 89 m end to end): room to go round a defender and to switch play across with a pass.
##
## Anything riding the surface uses a surface coordinate s along the length: s = z on the flat, arc length up each
## ramp, then distance along the deck (all signed by end). x runs across the pitch. The lip is a kink: fast riders
## fly off it, slow ones carry on onto the deck, and walking off the deck's front edge drops you onto the ramp.

const HALF_LEN := 32.0               # the flat runs z = -32..32
const RAMP_R := 8.0                  # radius of the ramp's curve
const RAMP_MAX := 1.0471975512       # 60 degrees: how steep the ramp is at the lip
const RAMP_H := 4.0                  # RAMP_R * (1 - cos RAMP_MAX): deck height
const RAMP_RUN := 6.92820323         # RAMP_R * sin RAMP_MAX: the ramp's length along z
const LIP_Z := HALF_LEN + RAMP_RUN
const DECK_LEN := 5.5
const BACK_Z := LIP_Z + DECK_LEN      # glass behind the deck
const HALF_WID := 22.0               # side glass at x = +-22: the ramps and decks run the full width
const GLASS_TOP := 15.0
const CEILING := 26.0
const U_LIP := HALF_LEN + RAMP_R * RAMP_MAX   # |s| at the lip
const U_BACK := U_LIP + DECK_LEN              # |s| at the back glass

const HOLE_IN := 2.8                 # hole centre this far past the lip
const HOLE_R := 1.3                  # radius of the hole (to the middle of the rim)
const HOLE_Y := RAMP_H
const RIM_TUBE := 0.12               # the rim is a ring of this radius sitting on the deck round the hole
const LAUNCH_MIN := 2.5              # slower than this over the lip and you roll onto the deck instead of flying


static func end_z() -> float:
	return BACK_Z


## Centre of the hole at one end (on the deck surface): side +1 is the +z end, -1 the -z end.
static func hole_center(side: int) -> Vector3:
	return Vector3(0.0, HOLE_Y, side * (LIP_Z + HOLE_IN))


## Horizontal distance from p to the hole at the end p is on (INF on the flat).
static func hole_dist(p: Vector3) -> float:
	if absf(p.z) < LIP_Z:
		return INF
	var c := hole_center(1 if p.z > 0.0 else -1)
	return Vector2(p.x - c.x, p.z - c.z).length()


## World position of the surface point at (x, s).
static func surface_point(x: float, s: float) -> Vector3:
	var u := absf(s)
	var sg := 1.0 if s >= 0.0 else -1.0
	if u <= HALF_LEN:
		return Vector3(x, 0.0, s)
	if u <= U_LIP:
		var th := (u - HALF_LEN) / RAMP_R
		return Vector3(x, RAMP_R * (1.0 - cos(th)), sg * (HALF_LEN + RAMP_R * sin(th)))
	if u <= U_BACK:
		return Vector3(x, RAMP_H, sg * (LIP_Z + u - U_LIP))
	return Vector3(x, RAMP_H + (u - U_BACK), sg * BACK_Z)


static func _theta(u: float) -> float:
	if u <= HALF_LEN or u > U_LIP:
		return 0.0
	return (u - HALF_LEN) / RAMP_R


static func on_deck(s: float) -> bool:
	return absf(s) > U_LIP


## Unit normal into the play space at s.
static func surface_normal(s: float) -> Vector3:
	var u := absf(s)
	var sg := 1.0 if s >= 0.0 else -1.0
	if u > U_BACK:
		return Vector3(0.0, 0.0, -sg)
	var th := _theta(u)
	return Vector3(0.0, cos(th), -sg * sin(th))


## Unit tangent in the direction of increasing s (towards +z on the flat and decks; up the +z ramp, down the -z one).
static func surface_tangent(s: float) -> Vector3:
	var u := absf(s)
	var sg := 1.0 if s >= 0.0 else -1.0
	if u > U_BACK:
		return Vector3(0.0, sg, 0.0)
	var th := _theta(u)
	return Vector3(0.0, sg * sin(th), cos(th))


## How steep the surface is at s: 0 on the flat and decks, up to sin 60 at the lip.
static func steepness(s: float) -> float:
	return sin(_theta(absf(s)))


## Height of the ramp at a distance az along z (az between HALF_LEN and LIP_Z).
static func _ramp_y(az: float) -> float:
	var dz := clampf(az - HALF_LEN, 0.0, RAMP_RUN)
	return RAMP_R - sqrt(RAMP_R * RAMP_R - dz * dz)


## Height of the surface under a world z (flat, ramp or deck), for shadows, bits and bots. Ignores the hole.
static func ground_y(z: float) -> float:
	var az := absf(z)
	if az <= HALF_LEN:
		return 0.0
	if az < LIP_Z:
		return _ramp_y(az)
	return RAMP_H


## Surface coordinate s of the ground under a world z.
static func s_at_z(z: float) -> float:
	var az := absf(z)
	var sg := 1.0 if z >= 0.0 else -1.0
	if az <= HALF_LEN:
		return z
	if az < LIP_Z:
		return sg * (HALF_LEN + RAMP_R * asin(clampf((az - HALF_LEN) / RAMP_R, 0.0, 1.0)))
	return sg * (U_LIP + minf(az, BACK_Z) - LIP_Z)


## Nearest surface to a ball of radius rad centred at p: {gap (negative = sunk in), s (of the nearest surface
## point), n (world normal to push out along)}. The side glass and the ceiling are separate. With open_holes the
## holes in the decks are open (for the ball); otherwise they count as solid (robots can't fall in).
static func clearance(p: Vector3, rad: float, open_holes: bool = false) -> Dictionary:
	var az := absf(p.z)
	var sg := 1.0 if p.z >= 0.0 else -1.0
	var y := p.y
	var in_hole := open_holes and hole_dist(p) < HOLE_R
	var best := INF
	var near := Vector2.ZERO      # nearest point as (az, y)
	var near_s := 0.0
	var piece_n := Vector2(0, 1)  # piece normal as (z, y) in az terms
	# Flat floor.
	var fz := clampf(az, 0.0, HALF_LEN)
	var d := Vector2(az - fz, y).length()
	if d < best:
		best = d
		near = Vector2(fz, 0.0)
		near_s = fz
		piece_n = Vector2(0, 1)
	# Ramp arc, centre (HALF_LEN, RAMP_R).
	var phi := clampf(atan2(az - HALF_LEN, RAMP_R - y), 0.0, RAMP_MAX)
	var ap := Vector2(HALF_LEN + RAMP_R * sin(phi), RAMP_R - RAMP_R * cos(phi))
	d = Vector2(az, y).distance_to(ap)
	if d < best:
		best = d
		near = ap
		near_s = HALF_LEN + RAMP_R * phi
		piece_n = Vector2(-sin(phi), cos(phi))
	# Deck (skipped right over an open hole).
	if not in_hole:
		var dz := clampf(az, LIP_Z, BACK_Z)
		d = Vector2(az - dz, y - RAMP_H).length()
		if d < best:
			best = d
			near = Vector2(dz, RAMP_H)
			near_s = U_LIP + dz - LIP_Z
			piece_n = Vector2(0, 1)
	# Back glass.
	var wy := clampf(y, RAMP_H, GLASS_TOP)
	d = Vector2(az - BACK_Z, y - wy).length()
	if d < best:
		best = d
		near = Vector2(BACK_Z, wy)
		near_s = U_BACK + wy - RAMP_H
		piece_n = Vector2(-1, 0)
	var inside := az > BACK_Z or y < 0.0
	if az > HALF_LEN and az < LIP_Z and y < _ramp_y(az):
		inside = true
	if az >= LIP_Z and y < RAMP_H and not in_hole:
		inside = true
	var off := Vector2(az, y) - near
	var n2 := piece_n
	if best > 0.0001:
		n2 = (-off if inside else off) / best
	var gap := (-best if inside else best) - rad
	return {"gap": gap, "s": sg * near_s, "n": Vector3(0.0, n2.y, sg * n2.x)}
