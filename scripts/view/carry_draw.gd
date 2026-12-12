class_name CarryDraw
extends RefCounted
## Where the views draw a carried ball, on top of the sim's Athlete.carry_point(): some carries sit a little off the
## sim's spot (SHIFT) so the robot's arm can wrap the ball. The Sentinel's tuck comes 0.24 m in against its side and
## 0.12 m forward (0.27 m in all, at its size): its arm then goes round the outside of the ball and its claw round the
## front (RobotView.HOLD), with nothing through the ball. (Its arm is too short, and its forearm too thick, to get under
## a ball that big anywhere within 0.3 m of the sim's spot.) Drawing only: the sim's ball, and with it swipes, strips
## and throws, stays where it was.
##
## RobotView steps the shift's fade once a frame (step(); kept on the athlete as metadata, never sent or recorded) and
## both it and BallView draw the ball offset() from where the sim says, so the hand and the ball it holds agree, live,
## online and in replays (a replay's robots have their own views, which step their own). The shift fades in over
## FADE_IN after the robot gets the ball (a catch, a pickup, the inbound chute) and out over FADE_OUT when the carry
## stops (a truck's two-handed cover, a dunk, a windmill, a fumble); in a throw's wind-up it goes in step with the sim's
## own move to the throwing position (gone by Athlete.WIND_TIME, so a wound-up throw leaves the hand right where the
## sim throws it from); and through a cross-over it swings across with the ball (none at all in the middle).

## (out to the ball's side, forward, up) x size, as Athlete.CARRY has them, by the carry (Athlete.carry) it's for.
const SHIFT := {"tuck": Vector3(-0.2, 0.1, 0.0)}
const FADE_IN := 0.25           # s
const FADE_OUT := 0.12
const META := &"carry_draw_fade"


## What the fade heads for now: 1 carrying in a shifted carry, 0 otherwise.
static func target(a: Athlete) -> float:
	if not a.has_ball or a.charge >= 0.0 or a.state == Athlete.State.DUNK or a.dunk_lock >= 0.0 or a.is_down():
		return 0.0
	return 1.0 if a.carry_now() == a.carry and SHIFT.has(a.carry) else 0.0


## Moves a's fade dt seconds on (RobotView, once a frame, before it or the ball view draws the ball).
static func step(a: Athlete, dt: float) -> void:
	var want := target(a)
	var f: float = a.get_meta(META, want)
	a.set_meta(META, move_toward(f, want, dt / (FADE_IN if want > f else FADE_OUT)))


## How far (world) the views draw a's ball from Athlete.carry_point() now. With no view stepping a's fade it goes
## straight to where it's heading.
static func offset(a: Athlete) -> Vector3:
	var c: Vector3 = SHIFT.get(a.carry, Vector3.ZERO)
	if not a.has_ball or c == Vector3.ZERO:
		return Vector3.ZERO
	var f: float = a.get_meta(META, target(a))
	if a.charge >= 0.0:
		f = minf(f, 1.0 - smoothstep(0.0, Athlete.WIND_TIME, a.charge))
	if f <= 0.0:
		return Vector3.ZERO
	# The ball's side, swinging across in a cross-over as Athlete._hand_at does it.
	var s := a.ball_side
	if a.swap_t > 0.0:
		var k := 1.0 - a.swap_t / Athlete.SWAP_TIME
		s = lerpf(-a.ball_side, a.ball_side, k * k * (3.0 - 2.0 * k))
	var u := a.up.normalized() if a.up.length_squared() > 0.0001 else Vector3.UP
	var r := a.right()
	var off := (r * (c.x * s) + (u.cross(r) * c.y + u * c.z) * absf(s)) * (a.size * f)
	if a.state == Athlete.State.SPIN:
		off = off.rotated(u, a.spin_angle())   # the ball goes round with the body
	return off
