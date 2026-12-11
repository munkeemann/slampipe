class_name Arena
extends RefCounted
## The playing surface as maths, so the simulation needs no physics engine and runs the same headless.
##
## A flat pitch, 44 m wide, with glass along the sides and across each end. Near each end stands a round mound with
## the goal on top: a horizontal hole ringed by a raised rim, with only a thin lip round it, and a curved ramp
## falling away from the lip on every side (60 degrees at the top, easing out to the floor). A column of light rises
## out of the hole and robots can't enter it (the ball can), and the lip is too thin to stand on, so nobody camps up
## there: you get up only by running at it fast enough, launch off the lip, and have to time your dunk or block in
## the air. The mound backs onto the end glass, so seen from above its foot is a U round the hole; away from it the
## floor runs flat right up to the glass. The flat in front of the mounds is 66 m end to end; the whole thing 89 m.
##
## The mound is a surface of revolution round the hole's vertical axis, so everything about it is worked out in the
## plane through that axis: r is the horizontal distance from the hole's centre, and q = HOLE_Q - r is how far
## "in" a point is. In q the profile is the old full-width ramp's: flat up to q = HALF_LEN, the ramp's arc up to the
## lip at q = LIP_Z, then the deck to the hole's centre at q = HOLE_Q. On the centre line q is simply |z|.

const HALF_LEN := 33.2               # the flat runs to z = +-33.2 in front of each mound (where its foot crosses x = 0)
const RAMP_R := 8.0                  # radius of the ramp's curve
const RAMP_MAX := 1.0471975512       # 60 degrees: how steep the ramp is at the lip
const RAMP_H := 4.0                  # RAMP_R * (1 - cos RAMP_MAX): deck height
const RAMP_RUN := 6.92820323         # RAMP_R * sin RAMP_MAX: the ramp's horizontal run, foot to lip
const HOLE_IN := 1.6                 # the lip is this far from the hole's centre all round: just outside the rim
const DECK_R := HOLE_IN              # the "deck": the thin flat ring between the rim and the lip, too thin to stand on
const FOOT_R := DECK_R + RAMP_RUN    # the ramp's foot: this far from the hole's centre (about 8.5 m)
const LIP_Z := HALF_LEN + RAMP_RUN   # q (and |z| on the centre line) at the lip
const HOLE_Q := LIP_Z + HOLE_IN      # |z| of the hole's centre
const DECK_LEN := 4.3                # from the front lip to the end glass on the centre line
const BACK_Z := LIP_Z + DECK_LEN     # the end glass
const HALF_WID := 22.0               # side glass at x = +-22
const GLASS_TOP := 15.0
const CEILING := 26.0

const HOLE_R := 1.3                  # radius of the hole (to the middle of the rim)
const HOLE_Y := RAMP_H
const RIM_TUBE := 0.12               # the rim is a ring of this radius sitting on the deck round the hole
const BEAM_R := HOLE_R * 0.95        # the column of light over the hole: robots can't enter it (the ball can)
const BEAM_TOP := HOLE_Y + 7.0
const LAUNCH_MIN := 2.5              # slower than this (toward the hole) over the lip and you roll onto the deck


static func end_z() -> float:
	return BACK_Z


## Centre of the hole at one end (on the deck surface): side +1 is the +z end, -1 the -z end.
static func hole_center(side: int) -> Vector3:
	return Vector3(0.0, HOLE_Y, side * HOLE_Q)


## Which end a point is at: +1 or -1.
static func side_of(z: float) -> int:
	return 1 if z >= 0.0 else -1


## Horizontal distance from (x, z) to the centre of the hole at the end it's at.
static func mound_r(x: float, z: float) -> float:
	return Vector2(x, z - side_of(z) * HOLE_Q).length()


## Horizontal distance from p to the hole at the end p is at.
static func hole_dist(p: Vector3) -> float:
	return mound_r(p.x, p.z)


## Unit horizontal direction from the hole's centre out to (x, z) (toward the pitch when right over the centre).
static func out_dir(x: float, z: float) -> Vector3:
	var sg := side_of(z)
	var d := Vector3(x, 0.0, z - sg * HOLE_Q)
	if d.length_squared() < 1e-8:
		return Vector3(0, 0, -sg)
	return d.normalized()


## Height of the profile at q.
static func profile_y(q: float) -> float:
	if q <= HALF_LEN:
		return 0.0
	if q < LIP_Z:
		var dq := q - HALF_LEN
		return RAMP_R - sqrt(maxf(RAMP_R * RAMP_R - dq * dq, 0.0))
	return RAMP_H


## Slope angle of the profile at q: 0 on the flat and deck, up to 60 degrees at the lip.
static func profile_theta(q: float) -> float:
	if q <= HALF_LEN or q >= LIP_Z:
		return 0.0
	return asin(clampf((q - HALF_LEN) / RAMP_R, 0.0, 1.0))


static func _q(x: float, z: float) -> float:
	return HOLE_Q - mound_r(x, z)


## Height of the ground at (x, z): floor, ramp or deck. Ignores the hole.
static func ground_y(x: float, z: float) -> float:
	return profile_y(_q(x, z))


## The ground under (x, z) as a world point.
static func ground_point(x: float, z: float) -> Vector3:
	return Vector3(x, ground_y(x, z), z)


## Unit normal of the ground at (x, z): straight up on the floor and deck, leaning out from the hole on the ramp.
static func ground_normal(x: float, z: float) -> Vector3:
	var th := profile_theta(_q(x, z))
	if th <= 0.0:
		return Vector3.UP
	return out_dir(x, z) * sin(th) + Vector3.UP * cos(th)


## How steep the ground is at (x, z): sin of its slope, 0 on the floor and deck, up to sin 60 at the lip.
static func steepness(x: float, z: float) -> float:
	return sin(profile_theta(_q(x, z)))


## On top of a mound (the deck round the hole).
static func on_deck(x: float, z: float) -> bool:
	return mound_r(x, z) <= DECK_R


## On a mound at all: ramp or deck.
static func on_mound(x: float, z: float) -> bool:
	return mound_r(x, z) < FOOT_R


## Nearest surface to a ball of radius rad centred at p: {gap (negative = sunk in), at (the nearest surface point),
## n (world normal to push out along)}. The ground (floor, ramp, deck) and the end glass; the side glass and the
## ceiling are separate. With open_holes the holes in the decks are open (for the ball); otherwise they count as
## solid (robots can't fall in).
static func clearance(p: Vector3, rad: float, open_holes: bool = false) -> Dictionary:
	var sg := side_of(p.z)
	var r := mound_r(p.x, p.z)
	var q := HOLE_Q - r
	var y := p.y
	var in_hole := open_holes and r < HOLE_R
	var best := INF
	var near := Vector2.ZERO      # nearest profile point as (q, y)
	var piece_n := Vector2(0, 1)  # its normal as (q, y)
	# Floor.
	var fq := minf(q, HALF_LEN)
	var d := Vector2(q - fq, y).length()
	if d < best:
		best = d
		near = Vector2(fq, 0.0)
		piece_n = Vector2(0, 1)
	# Ramp arc, centre (HALF_LEN, RAMP_R) in (q, y).
	var phi := clampf(atan2(q - HALF_LEN, RAMP_R - y), 0.0, RAMP_MAX)
	var ap := Vector2(HALF_LEN + RAMP_R * sin(phi), RAMP_R - RAMP_R * cos(phi))
	d = Vector2(q, y).distance_to(ap)
	if d < best:
		best = d
		near = ap
		piece_n = Vector2(-sin(phi), cos(phi))
	# Deck (skipped right over an open hole).
	if not in_hole:
		var dq := clampf(q, LIP_Z, HOLE_Q)
		d = Vector2(q - dq, y - RAMP_H).length()
		if d < best:
			best = d
			near = Vector2(dq, RAMP_H)
			piece_n = Vector2(0, 1)
	var inside := y < 0.0
	if q > HALF_LEN and q < LIP_Z and y < profile_y(q):
		inside = true
	if q >= LIP_Z and y < RAMP_H and not in_hole:
		inside = true
	var off := Vector2(q, y) - near
	var n2 := piece_n
	if best > 0.0001:
		n2 = (-off if inside else off) / best
	var signed := -best if inside else best
	# Back to the world: q grows toward the hole's centre, against out_dir.
	var od := out_dir(p.x, p.z)
	var n := -od * n2.x + Vector3.UP * n2.y
	var at := Vector3(p.x, near.y, p.z) + od * (q - near.x)
	# The end glass, a wall at |z| = BACK_Z (taken as reaching all the way up).
	var g := BACK_Z - absf(p.z)
	if g < signed:
		return {"gap": g - rad, "at": Vector3(p.x, p.y, sg * BACK_Z), "n": Vector3(0, 0, -sg)}
	return {"gap": signed - rad, "at": at, "n": n}
