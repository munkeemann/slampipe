class_name Ball
extends RefCounted
## The ball while nobody holds it: gravity, bounces off the pitch, ramps, decks and glass, and the raised rims
## round both holes. It scores by dropping into a hole. Passes home in a little on their receiver.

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
var at_hole := false            # a person's throw aimed at the hole (an opponent taking it is a block)
var tipoff := false             # the opening drop: hanging over centre court or falling, nobody has touched it and it
								# hasn't hit the floor yet (the view marks the spot under it)
# The kickoff after a score (Match: "the kickoff"), kept on the ball so the views draw it, the bots play it, and it goes
# online and onto the replay's tape with the ball.
var kick := ""                  # "set": lined up, the kicker holding it; "air": kicked, nobody has had it yet; "" else
var kick_team := -1             # the last kickoff's kicking team (-1: none since the tip-off)
var kick_t := 0.0               # s since the line-up ("set") or the kick ("air")
var kick_far := false           # "air": it has gone Match.kick_onside past the line: the kicking team may take it
var kick_ret := -1              # the receivers' returner (athlete id) while the return runs; -1 none
var kick_call0 := ""            # orange's formation called while lined up (Match.KICK_FORMS); "" none called
var kick_call1 := ""            # teal's
# The inbound chute after a score (Match: "the inbound chute"), on the ball for the same reasons.
var chute := ""                 # "rise": coming up out of the hatch; "up": waiting there, live for chute_team; "" else
var chute_team := -1            # the inbounding team (-1: none since the tip-off)
var chute_t := 0.0              # s since the hatch opened
var chute_at := Vector3.ZERO    # the hatch: its point on the floor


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
			if scored == 0 and _through(before, pos, side):
				scored = side
		if Arena.hole_dist(pos) < Arena.HOLE_R and pos.y < Arena.HOLE_Y - 1.0:
			pos.y = Arena.HOLE_Y - 1.0   # down the hole: it rests there until the next kickoff
			vel = Vector3.ZERO
	return scored


func _home(h: float) -> void:
	var hv := Vector3(vel.x, 0, vel.z)
	var sp := hv.length()
	if sp < 0.1:
		return
	# Steer for where the receiver will be when the ball gets there, not where they are now.
	var c := pass_target.center()
	var left := Vector2(c.x - pos.x, c.z - pos.z).length() / sp
	var tgt := c + pass_target.run_ahead(left)   # (speeding up the ramp, maybe: Athlete.run_ahead)
	var to := Vector3(tgt.x - pos.x, 0, tgt.z - pos.z)
	if to.length() < 0.5:
		return
	# (x the pace: receivers change course that much quicker, Athlete.pace)
	var nv := hv.lerp(to.normalized() * sp, clampf(2.5 * Athlete.pace * h, 0.0, 1.0))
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
	var c := Arena.clearance(pos, RADIUS, true)
	if c.gap >= 0.0:
		return
	var n: Vector3 = c.n
	pos += n * (-c.gap)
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
	var c := Arena.hole_center(side) + Vector3(0, Arena.RIM_TUBE, 0)
	var d := pos - c
	var flat := Vector3(d.x, 0, d.z)
	var fl := flat.length()
	if fl > Arena.HOLE_R + 1.0:
		return
	var ring_pt := c + (flat / fl * Arena.HOLE_R if fl > 0.001 else Vector3(Arena.HOLE_R, 0, 0))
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


## True if the ball's centre dropped into the hole this substep.
func _through(a: Vector3, b: Vector3, side: int) -> bool:
	var y := Arena.HOLE_Y
	if not (a.y > y and b.y <= y):
		return false
	var f := (a.y - y) / (a.y - b.y)
	var p := a.lerp(b, f)
	var c := Arena.hole_center(side)
	return Vector2(p.x - c.x, p.z - c.z).length() < Arena.HOLE_R
