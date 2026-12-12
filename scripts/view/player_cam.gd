class_name PlayerCam
extends Camera3D
## One person's third-person camera: over the right shoulder of their robot, turned by their mouse or right stick.
## yaw / pitch are the person's aim. Looking about level the crosshair is the middle of the screen and the camera
## looks exactly where they aim; aiming up past VIEW_UP the view tilts less than the aim and the crosshair climbs the
## screen instead (toward RETICLE_MAX of the way to the top), so aiming a long shot the camera stays up and back and
## the floor, the robots and the hole stay in the picture. Either way the aim ray (aim_dir from the camera's position:
## Game copies it into Intent.aim / aim_from every tick) passes exactly through the crosshair.
##
## Yaw and pitch go straight onto the camera (no smoothing: aim must feel direct). The point it orbits (the robot's
## head) follows the robot with a little smoothing. The boom pulls in when the glass, the floor, a ramp or a deck is in
## the way and eases back out, and the camera never leaves the box inside the glass, above the surfaces.

const DIST := 6.0              # boom length, metres
const SHOULDER := 1.0          # boom starts this far right of the head...
const RISE := 0.6              # ...and this far above it (the robot sits low left, the aim point stays clear)
const HEAD := 1.6              # head height at size 1 (Athlete.height() is 1.9)
const PITCH_MIN := -0.87       # about -50 degrees: looking down
const PITCH_MAX := 0.96        # 55 degrees: looking up. A held throw leaves 20 degrees above the crosshair (Match.LOFT,
                               # the small ring over the crosshair), so this reaches about the steepest arc there is (80)
const PITCH_START := -0.14
const VIEW_UP := 0.1           # aiming up past this (6 degrees), the crosshair starts to climb the screen: the view
const RETICLE_MAX := 0.6       # tilts by what's left. The climb eases out toward RETICLE_MAX of the way from the middle
                               # to the top edge (whatever the field of view), so aiming a long shot (25-35 up) the view
                               # only tilts about 12-20 up and the crosshair sits a third to half way up the screen
const BOOM_UP := 0.12          # the view tilting up past this (7 degrees), the boom swings down only 40% as fast as it
const BOOM_FOLLOW := 0.4       # tilts, and it stops before the camera would sink under CAM_MIN_UP over the ground:
const CAM_MIN_UP := 1.2        # it comes in instead (to no closer than BOOM_MIN past the shoulder), so looking up the
const BOOM_MIN := 1.6          # camera stays about chest high. All of this goes by the view's own tilt (view_pitch),
                               # which with the crosshair climbing the screen stays under about 20 up for long shots
const GLASS_GAP := 0.4         # keep this far inside the side and back glass (more than FLOOR_GAP: Arena.clearance
const FLOOR_GAP := 0.35        # counts the back glass too) and this far off the floor, ramps and decks
const ROOF_GAP := 0.5
const FOLLOW := 14.0           # 1/s: how fast the head point catches the robot across the ground (x Athlete.pace:
                               # the same lag behind a faster robot)
const FOLLOW_Y := 9.0          # ... and up and down
const FOLLOW_DOWN := 4.0       # ... while the robot is in bits
const MAX_LAG := 0.7           # never further behind the head than this (falling off a launch, sprinting)...
const MAX_LAG_DOWN := 1.5      # ... or this while the robot is in bits
const BOOM_OUT := 3.0          # 1/s: easing back out after a pull-in
const BOOM_STEP := 0.1
const SNAP := 8.0              # further than this from the robot (kickoff teleport): jump there
const HFOV := 95.0             # horizontal field of view to aim for; vertical is kept within VFOV_MIN..VFOV_MAX
const VFOV_MIN := 42.0
const VFOV_MAX := 70.0
const AUTO_YAW_RATE := 3.0     # bot-driven cameras (--humans, scene_shot): how fast they turn
const AUTO_PITCH_RATE := 2.0

static var fov_scale := 1.0    # the field of view setting (Game.apply_settings): 1.0 is HFOV
var athlete_id := -1
var yaw := 0.0                 # 0 looks down +z; turning right lowers it
var pitch := PITCH_START       # up is positive
var pivot := Vector3.ZERO      # smoothed head point
var reach := 99.0              # how far out along the boom the camera is (pulled in when blocked)
var auto := false              # turned by auto_look (no person on it)
var _shake := 0.0
var _rng := RandomNumberGenerator.new()
var _first := true


func _ready() -> void:
	_rng.seed = 7919 + athlete_id   # shake is part of the aim ray: keep runs repeatable
	near = 0.1
	far = ArenaView.VIEW_FAR   # out to the city's horizon
	fit_aspect(16.0 / 9.0)


## Picks the vertical field of view for a screen (or split cell) of this width / height.
func fit_aspect(aspect: float) -> void:
	keep_aspect = Camera3D.KEEP_HEIGHT
	var v := rad_to_deg(2.0 * atan(tan(deg_to_rad(HFOV) * 0.5) / maxf(aspect, 0.1)))
	fov = clampf(clampf(v, VFOV_MIN, VFOV_MAX) * fov_scale, 30.0, 100.0)


static func yaw_for_team(team: int) -> float:
	return 0.0 if Match.attack_side(team) > 0 else PI


## The aim's direction (yaw, pitch): through the crosshair.
func forward() -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))


## How far the aim is above the middle of the view (radians): 0 up to VIEW_UP, then climbing and easing out toward the
## angle RETICLE_MAX of the way up the screen.
func reticle_offset() -> float:
	var e := maxf(pitch - VIEW_UP, 0.0)
	var omax := atan(RETICLE_MAX * tan(deg_to_rad(fov) * 0.5))
	return omax * (1.0 - exp(-e / omax))


## The view's own tilt: the aim less the crosshair's climb.
func view_pitch() -> float:
	return pitch - reticle_offset()


## Where the crosshair is: the fraction of the way from the middle of the picture to its top edge (0: the middle).
func reticle_frac() -> float:
	return tan(reticle_offset()) / tan(deg_to_rad(fov) * 0.5)


## The camera's right and forward directions on the ground, for turning stick / WASD input into movement.
func ground_axes() -> Array[Vector3]:
	return [Vector3(-cos(yaw), 0.0, sin(yaw)), Vector3(sin(yaw), 0.0, cos(yaw))]


## The aim ray: where the crosshair points (reticle_frac up the middle of the picture), and where it starts.
func aim_dir() -> Vector3:
	return forward()


func aim_from() -> Vector3:
	return global_position


## Turn by d radians: x to the right, y up.
func turn(d: Vector2) -> void:
	yaw = wrapf(yaw - d.x, -PI, PI)
	pitch = clampf(pitch + d.y, PITCH_MIN, PITCH_MAX)


func set_look(p_yaw: float, p_pitch: float) -> void:
	yaw = wrapf(p_yaw, -PI, PI)
	pitch = clampf(p_pitch, PITCH_MIN, PITCH_MAX)


## For tools: put the camera at `from` aiming along `dir` (the aim ray from there), the view tilted as the game would.
func aim_along(from: Vector3, dir: Vector3) -> void:
	set_look(atan2(dir.x, dir.z), asin(clampf(dir.normalized().y, -1.0, 1.0)))
	var vp := view_pitch()
	global_transform = Transform3D(Basis.looking_at(Vector3(sin(yaw) * cos(vp), sin(vp), cos(yaw) * cos(vp)), Vector3.UP), from)


## Kickoff: behind the robot, looking down the pitch the way its team attacks.
func reset_behind(a: Athlete) -> void:
	set_look(yaw_for_team(a.team), PITCH_START)
	_first = true
	reach = 99.0


func kick(amount: float) -> void:
	_shake = maxf(_shake, amount)


func head_point(a: Athlete, alpha: float = 1.0) -> Vector3:
	var p := a.prev_pos.lerp(a.pos, clampf(alpha, 0.0, 1.0))
	return p + Vector3.UP * (HEAD * a.size)


## Move the camera with its robot (call every rendered frame after turning it).
func follow(a: Athlete, alpha: float, dt: float) -> void:
	var target := safe(head_point(a, alpha), 0.05)
	if _first or pivot.distance_to(target) > SNAP:
		pivot = target
		_first = false
	else:
		var kx := 1.0 - exp(-(FOLLOW_DOWN if a.is_down() else FOLLOW * Athlete.pace) * dt)
		var ky := 1.0 - exp(-(FOLLOW_DOWN if a.is_down() else FOLLOW_Y) * dt)
		pivot = Vector3(lerpf(pivot.x, target.x, kx), lerpf(pivot.y, target.y, ky), lerpf(pivot.z, target.z, kx))
		var lag := MAX_LAG_DOWN if a.is_down() else MAX_LAG
		if pivot.distance_to(target) > lag:
			pivot = target + (pivot - target).normalized() * lag
	place(dt)


## Puts the camera on its boom, looking along yaw / pitch. The boom runs from the head point out to the shoulder
## anchor, then DIST back from there; where something is in the way the camera comes in along it toward the head.
func place(dt: float) -> void:
	var vp := view_pitch()
	var f := Vector3(sin(yaw) * cos(vp), sin(vp), cos(yaw) * cos(vp))   # the view's line (the aim is reticle_offset above)
	var bp := vp if vp <= BOOM_UP else BOOM_UP + (vp - BOOM_UP) * BOOM_FOLLOW
	var back := Vector3(sin(yaw) * cos(bp), sin(bp), cos(yaw) * cos(bp))   # the boom's line: f, but not steeper up
	var right := Vector3(-cos(yaw), 0.0, sin(yaw))
	var anchor := safe(pivot + right * SHOULDER + Vector3.UP * RISE)
	var s0 := pivot.distance_to(anchor)
	var total := s0 + DIST
	var free := total
	var t := BOOM_STEP
	while t <= total + 0.001:
		if not _boom_ok(anchor, back, t, s0, bp):
			# Narrow it down between the last clear step and this one, so a camera sliding along a ramp moves
			# smoothly instead of in BOOM_STEP jumps.
			var lo := maxf(t - BOOM_STEP, 0.0)
			var hi := t
			for i in 6:
				var mid := (lo + hi) * 0.5
				if _boom_ok(anchor, back, mid, s0, bp):
					lo = mid
				else:
					hi = mid
			free = lo
			break
		t += BOOM_STEP
	if free < reach or dt <= 0.0:
		reach = free
	else:
		reach = minf(lerpf(reach, free, 1.0 - exp(-BOOM_OUT * dt)), free)
	var p := _boom(anchor, back, reach)
	if _shake > 0.0:
		p += Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * _shake * 0.18
		_shake = maxf(_shake - dt * 3.0, 0.0)
	global_transform = Transform3D(Basis.looking_at(f, Vector3.UP), safe(p))


## The camera can sit t metres along the boom: in the clear, and (looking up, past BOOM_MIN) not under CAM_MIN_UP.
func _boom_ok(anchor: Vector3, back: Vector3, t: float, s0: float, bp: float) -> bool:
	var p := _boom(anchor, back, t)
	if not is_clear(p):
		return false
	return bp <= 0.0 or t <= s0 + BOOM_MIN or p.y >= Arena.ground_y(p.x, p.z) + CAM_MIN_UP


## The point t metres along the boom: pivot -> anchor, then back from the anchor along -f.
func _boom(anchor: Vector3, f: Vector3, t: float) -> Vector3:
	var arm := anchor - pivot
	var s0 := arm.length()
	if t <= s0:
		return pivot + (arm / s0 * t if s0 > 0.0001 else Vector3.ZERO)
	return anchor - f * (t - s0)


## How far the boom is out now, and how far it would be with nothing in the way.
func boom_out() -> float:
	return reach


func boom_full() -> float:
	return Vector2(SHOULDER, RISE).length() + DIST


## Inside the glass with room to spare, under the roof, and clear of the floor, ramps and decks.
static func is_clear(p: Vector3, gap: float = 0.0) -> bool:
	if absf(p.x) > Arena.HALF_WID - GLASS_GAP - gap or absf(p.z) > Arena.BACK_Z - GLASS_GAP - gap:
		return false
	if p.y > Arena.CEILING - ROOF_GAP or p.y < Arena.ground_y(p.x, p.z) + FLOOR_GAP + gap:
		return false
	return Arena.clearance(p, 0.0).gap > FLOOR_GAP + gap


## p moved into the clear space (the nearest fix along x, z, then up off the surface).
static func safe(p: Vector3, extra: float = 0.02) -> Vector3:
	var lim_x := Arena.HALF_WID - GLASS_GAP - extra
	var lim_z := Arena.BACK_Z - GLASS_GAP - extra
	var q := Vector3(clampf(p.x, -lim_x, lim_x), p.y, clampf(p.z, -lim_z, lim_z))
	q.y = minf(q.y, Arena.CEILING - ROOF_GAP - extra)
	q.y = maxf(q.y, Arena.ground_y(q.x, q.z) + FLOOR_GAP + extra)
	# On a ramp the vertical gap is not the distance to the slope: lift until the real clearance is there too.
	for i in 12:
		var c := Arena.clearance(q, 0.0)
		if c.gap > FLOOR_GAP + extra:
			break
		q.y += maxf(FLOOR_GAP + extra - c.gap, 0.02) * 1.2
	return q


## No person on this camera (bot-driven --humans players, shot renders): look where a player would. Carrying the ball
## in the attacking half (about the centre line or nearer the hole), at the hole; otherwise the way the robot runs, a
## little down.
func auto_look(a: Athlete, dt: float) -> void:
	var want_yaw := yaw
	var want_pitch := PITCH_START
	var f := Vector3(a.facing.x, 0, a.facing.z)
	if a.has_ball:
		var hole := Arena.hole_center(Match.attack_side(a.team))
		var to := hole - global_position
		if Vector2(to.x, to.z).length() < Arena.HOLE_Q - 2.0:
			f = Vector3(to.x, 0, to.z)
			want_pitch = atan2(to.y, Vector2(to.x, to.z).length())
	if f.length_squared() > 0.0001:
		want_yaw = atan2(f.x, f.z)
	var dy := wrapf(want_yaw - yaw, -PI, PI)
	yaw = wrapf(yaw + clampf(dy, -AUTO_YAW_RATE * dt, AUTO_YAW_RATE * dt), -PI, PI)
	pitch = clampf(move_toward(pitch, want_pitch, AUTO_PITCH_RATE * dt), PITCH_MIN, PITCH_MAX)
