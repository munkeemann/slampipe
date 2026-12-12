class_name Replay
extends Node3D
## The replay after a score.
##
## Recording: while a match plays, record() keeps the last TAPE_SECS of it, one frame per sim tick: every athlete's,
## its intent's and the ball's plain script variables (read by name from their property lists, so a variable added to
## athlete.gd later comes along by itself: the state, its timer, blown apart or flying back together, the ball hand
## and the cross-over, the dunk, the charge, the spin move...), who holds the ball, the ball view's spin, and the
## events the views draw effects for (the heavy's shockwave).
##
## Playback: start(goal) builds its own robots, ball and camera (children of this node, fresh for each replay) and
## redraws the tape from PRE before the ball went in to POST after it. The robots are posed from stand-in Athletes and
## a stand-in Ball filled from the tape, so the match and the live views are never touched. The last second or so
## plays in slow motion: speed_at() eases from 1x down to SLOW, holds it through the ball going in and eases back up.
## The camera (camera_at()) is broadcast-style: high behind the play and off to one side, framing the scorer and the
## ball, then for the slow motion it swings down to a low angle beside the hole and slowly orbits it.
##
## Contract (Game; tools/scene_shot.gd and tools/replay_check.gd use it the same way): begin(tags) when a match
## starts; record(m, events, spin) after every Match.step with that step's events; start(goal_event) -> bool to play
## the goal at the end of the tape; advance(dt) every rendered frame while active (it poses its views and `cam` for
## the replay time it reaches); over() once it reached the end (it holds the last frame); finish() frees what it
## built. Making `cam` current and hiding the live views is the caller's job.

const TICK := 1.0 / 60.0
const TAPE_SECS := 6.0          # what the ring buffer keeps
const CAP := 360                # frames: TAPE_SECS at 60 Hz
const DELAY := 0.6              # play runs on this long after the ball goes in before the replay (>= POST)
const PRE := 4.0                # the replay starts this long before the ball went in...
const POST := 0.5               # ...and ends this long after
const PREROLL := 1.5            # the views are run through this much tape before PRE, unseen (robots already in bits)
const SLOW := 0.28              # slow-motion speed
const SLOW_FROM := -1.1         # full slow motion from this long before the ball goes in...
const SLOW_TO := 0.1            # ...to just after
const EASE_IN := 0.4            # recorded seconds easing from 1x down to SLOW (before SLOW_FROM)
const EASE_OUT := 0.4           # and back up to 1x (after SLOW_TO): back to full speed at POST
const CLOSE_DIST := 6.0         # the slow-motion camera: this far out to the side of the hole...
const CLOSE_UP := 2.0           # ...this high over the deck
const CLOSE_ORBIT := 0.22       # rad it swings round the hole through the slow motion
const FOLLOW_FOV := 40.0        # vertical degrees
const SMOOTH := 24              # frames either side the follow camera's focus is averaged over (0.4 s)

const COPY_TYPES := [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_STRING_NAME, TYPE_VECTOR2, TYPE_VECTOR2I,
		TYPE_VECTOR3, TYPE_VECTOR3I, TYPE_VECTOR4, TYPE_QUATERNION, TYPE_BASIS, TYPE_TRANSFORM3D, TYPE_COLOR,
		TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_VECTOR3_ARRAY]

signal sound(e: Dictionary, speed: float)   # a recorded match event the replay has reached (Audio.replay_event)

var cam: Camera3D
var goal := {}                  # the goal event being replayed

var _ring: Array = []
var _head := 0                  # the slot the next frame goes in
var _count := 0
var _tags := {}
var _a_props: Array[StringName] = []
var _i_props: Array[StringName] = []
var _b_props: Array[StringName] = []

var _active := false
var _frames: Array = []         # the stretch being played, oldest first (pre-roll included)
var _first := 0                 # index of the first frame shown (PRE before the goal)
var _k := 0                     # the frame at or just before _t
var _t := 0.0                   # recorded time now (Match.time)
var _t_goal := 0.0
var _t_end := 0.0
var _views: Array[RobotView] = []
var _ballv: BallView
var _ghosts: Array[Athlete] = []
var _gball: Ball
var _speed := 1.0
# The camera's plan, worked out in start(): per frame from _first, the smoothed point to follow and how far apart
# the ball and the scorer are; the close shot's ground.
var _focus := PackedVector3Array()
var _ball_s := PackedVector3Array()
var _scorer_s := PackedVector3Array()   # the scorer's middle (the ball's spot when nobody scored it)
var _span := PackedFloat32Array()
var _side := 1
var _lat := Vector3.LEFT
var _hole := Vector3.ZERO
var _close_dir := Vector3.RIGHT  # from the hole out to the slow-motion camera, flat
var _app := Vector3.FORWARD      # the way the ball comes in to the hole, flat


func _init() -> void:
	_ring.resize(CAP)


func _ready() -> void:
	cam = Camera3D.new()
	cam.name = "ReplayCam"
	cam.near = 0.1
	cam.far = ArenaView.VIEW_FAR
	cam.fov = FOLLOW_FOV
	add_child(cam)
	visible = false


# --- timing ---

static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


## Playback speed at recorded time tau (seconds from the ball going in): 1x, easing down to SLOW over EASE_IN, SLOW
## from SLOW_FROM to SLOW_TO, easing back up to 1x over EASE_OUT.
static func speed_at(tau: float) -> float:
	if tau <= SLOW_FROM - EASE_IN:
		return 1.0
	if tau < SLOW_FROM:
		return lerpf(1.0, SLOW, _smooth((tau - SLOW_FROM + EASE_IN) / EASE_IN))
	if tau <= SLOW_TO:
		return SLOW
	if tau < SLOW_TO + EASE_OUT:
		return lerpf(SLOW, 1.0, _smooth((tau - SLOW_TO) / EASE_OUT))
	return 1.0


## Real seconds it takes to play recorded time a..b (from the ball going in) at speed_at.
static func wall_time(a: float, b: float, step: float = 0.0005) -> float:
	var w := 0.0
	var t := a
	while t < b:
		var h := minf(step, b - t)
		w += h / speed_at(t + h * 0.5)
		t += h
	return w


# --- recording ---

## A new match: the tape starts empty. tags: athlete id -> "P1".. (drawn over the replay's robots like the live ones).
func begin(tags: Dictionary) -> void:
	finish()
	_ring.fill(null)
	_head = 0
	_count = 0
	_tags = tags.duplicate()


func frames_recorded() -> int:
	return _count


## After Match.step: the state the views need, and the step's events.
func record(m: Match, events: Array, spin: Quaternion = Quaternion.IDENTITY) -> void:
	if _a_props.is_empty():
		_a_props = _props_of(m.athletes[0])
		_i_props = _props_of(m.athletes[0].intent)
		_b_props = _props_of(m.ball)
	var aa := []
	var ii := []
	for a in m.athletes:
		aa.append(_grab(a, _a_props))
		ii.append(_grab(a.intent, _i_props))
	var f := {"t": m.time, "a": aa, "i": ii, "b": _grab(m.ball, _b_props),
			"h": m.ball.holder.id if m.ball.holder != null else -1, "spin": spin}
	for e in events:
		match e.type:
			"shockwave":
				if not f.has("fx"):
					f["fx"] = []
				f.fx.append(e.duplicate())
			"kickoff":
				if not e.get("inbound", false):
					f["kickoff"] = true   # (the inbound chute moves nobody: a replay may go back past it)
			"goal":
				f["goal"] = e.duplicate()
		if not f.has("ev"):
			f["ev"] = []
		f.ev.append(e.duplicate())   # for its sound when the replay reaches it
	_ring[_head] = f
	_head = (_head + 1) % CAP
	_count = mini(_count + 1, CAP)


## Frame i of the tape, 0 the oldest.
func frame(i: int) -> Dictionary:
	return _ring[posmod(_head - _count + i, CAP)]


## The plain values of an object's script variables (numbers, vectors, strings, flags: never other objects).
static func _props_of(o: Object) -> Array[StringName]:
	var out: Array[StringName] = []
	for p in o.get_property_list():
		if (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) and int(p.type) in COPY_TYPES:
			out.append(StringName(p.name))
	return out


static func _grab(o: Object, props: Array[StringName]) -> Array:
	var out := []
	out.resize(props.size())
	for i in props.size():
		out[i] = o.get(props[i])
	return out


static func _put(o: Object, props: Array[StringName], vals: Array) -> void:
	for i in props.size():
		o.set(props[i], vals[i])


## For tools: the names recorded for an athlete, its intent and the ball.
func recorded_props() -> Dictionary:
	return {"athlete": _a_props.duplicate(), "intent": _i_props.duplicate(), "ball": _b_props.duplicate()}


# --- playback ---

func active() -> bool:
	return _active


func over() -> bool:
	return _active and _t >= _t_end - 1e-6


## Recorded time now, from the ball going in.
func tau() -> float:
	return _t - _t_goal


func speed() -> float:
	return _speed


## Plays the last goal on the tape (the event `g`, as Match sent it). False (and nothing shown) if there's no goal
## on the tape to show.
func start(g: Dictionary) -> bool:
	finish()
	var gi := -1
	for i in range(_count - 1, -1, -1):
		if frame(i).has("goal"):
			gi = i
			break
	if gi < 0:
		return false
	goal = g if not g.is_empty() else frame(gi).goal
	var t_goal: float = frame(gi).t
	# Not back past the last kickoff (everyone jumps to their spots there).
	var floor_i := 0
	for i in range(gi, -1, -1):
		if frame(i).has("kickoff"):
			floor_i = i
			break
	var first := gi
	while first > floor_i and frame(first - 1).t >= t_goal - PRE - 1e-4:
		first -= 1
	var last := gi
	while last + 1 < _count and frame(last + 1).t <= t_goal + POST + 1e-4:
		last += 1
	var pre := maxi(floor_i, first - int(round(PREROLL / TICK)))
	_frames.clear()
	for i in range(pre, last + 1):
		_frames.append(frame(i))
	_first = first - pre
	_t_goal = t_goal
	_t_end = (_frames[_frames.size() - 1] as Dictionary).t
	# Stand-ins for the sim objects, and fresh views of them.
	_ghosts.clear()
	var f0: Dictionary = _frames[0]
	for i in f0.a.size():
		var g_a := Athlete.new()
		_put(g_a, _a_props, f0.a[i])
		_ghosts.append(g_a)
	_gball = Ball.new()
	for i in _ghosts.size():
		var rv := RobotView.new()
		add_child(rv)
		rv.setup(_ghosts[i].role, _ghosts[i].team, _tags.get(_ghosts[i].id, ""))
		_views.append(rv)
	_ballv = BallView.new()
	add_child(_ballv)
	_active = true
	visible = true
	# Run the views through the pre-roll unseen, so a robot already in bits or getting up is drawn that way.
	for i in range(0, _first + 1):
		_apply(_frames[i])
		_fire_fx(_frames[i])
		_sync(1.0, TICK, _frames[i], _frames[i])
	_k = _first
	_t = (_frames[_first] as Dictionary).t
	_plan_camera()
	_speed = speed_at(tau())
	_pose(0.0)
	return true


## Moves the replay on by dt real seconds (slowed by speed_at) and poses everything for where it got to.
func advance(dt: float) -> void:
	if not _active:
		return
	_speed = speed_at(tau())
	_t = minf(_t + dt * _speed, _t_end)
	_pose(dt * _speed)


## Puts the replay away: its views go, the camera stays (not current).
func finish() -> void:
	_active = false
	visible = false
	for v in _views:
		v.queue_free()
	_views.clear()
	if _ballv != null:
		_ballv.queue_free()
		_ballv = null
	_ghosts.clear()
	_gball = null
	_frames.clear()
	if cam != null:
		cam.current = false


## The views at recorded time _t; dt_rec: recorded seconds since the last pose.
func _pose(dt_rec: float) -> void:
	var n := _frames.size()
	while _k + 1 < n and (_frames[_k + 1] as Dictionary).t <= _t + 1e-6:
		_k += 1
		_fire_fx(_frames[_k])
		for e in (_frames[_k] as Dictionary).get("ev", []):
			sound.emit(e, _speed)
	var j := mini(_k + 1, n - 1)
	var f0: Dictionary = _frames[_k]
	var f1: Dictionary = _frames[j]
	var alpha := 1.0
	if j != _k:
		alpha = clampf((_t - float(f0.t)) / maxf(float(f1.t) - float(f0.t), 1e-6), 0.0, 1.0)
	# The later frame, drawn alpha of the way from where it started (its prev_pos: the earlier frame's pos).
	_apply(f1)
	_sync(alpha, dt_rec, f0, f1)
	for v in _views:
		v.set_time_scale(_speed)
	cam.global_transform = camera_at(_t)
	cam.fov = _fov


func _apply(f: Dictionary) -> void:
	for i in _ghosts.size():
		_put(_ghosts[i], _a_props, f.a[i])
		_put(_ghosts[i].intent, _i_props, f.i[i])
	_put(_gball, _b_props, f.b)
	var h: int = f.h
	_gball.holder = _ghosts[h] if h >= 0 and h < _ghosts.size() else null


func _sync(alpha: float, dt_rec: float, f0: Dictionary, f1: Dictionary) -> void:
	for i in _views.size():
		_views[i].sync(_ghosts[i], alpha, dt_rec)
	_ballv.sync(_gball, alpha, dt_rec)
	_ballv.set_spin((f0.spin as Quaternion).slerp(f1.spin as Quaternion, alpha))


func _fire_fx(f: Dictionary) -> void:
	for e in f.get("fx", []):
		var who: int = e.get("who", -1)
		if who >= 0 and who < _views.size():
			_views[who].shockwave(e.pos, e.get("radius", RobotView.WAVE_RADIUS))


# --- camera ---

var _fov := FOLLOW_FOV


## Works out the camera's path once the stretch to play is known: the follow camera's smoothed focus (the ball,
## pulled toward the scorer while they're close), and where the slow-motion camera sits beside the hole.
func _plan_camera() -> void:
	var team: int = goal.get("team", 0)
	_side = Match.attack_side(team)
	_hole = Arena.hole_center(_side)
	var by: int = goal.get("by", -1)
	var n := _frames.size() - _first
	var raw := PackedVector3Array()
	var span := PackedFloat32Array()
	raw.resize(n)
	span.resize(n)
	_ball_s.resize(n)
	var bi := _b_props.find(&"pos")
	var ai := _a_props.find(&"pos")
	for k in n:
		var f: Dictionary = _frames[_first + k]
		var b: Vector3 = f.b[bi]
		var p := b
		var s := 0.0
		if by >= 0 and by < f.a.size():
			var c: Vector3 = (f.a[by][ai] as Vector3) + Vector3.UP * 1.0
			s = c.distance_to(b)
			if s < 14.0:
				p = b.lerp(c, 0.4 * (1.0 - s / 14.0))
		raw[k] = p
		span[k] = s
	_focus.resize(n)
	_span.resize(n)
	_scorer_s.resize(n)
	for k in n:
		var acc := Vector3.ZERO
		var sp := 0.0
		var w := 0.0
		for j in range(maxi(0, k - SMOOTH), mini(n, k + SMOOTH + 1)):
			var wt := 1.0 - absf(j - k) / float(SMOOTH + 1)
			acc += raw[j] * wt
			sp += span[j] * wt
			w += wt
		_focus[k] = acc / w
		_span[k] = sp / w
		# The ball itself, only lightly smoothed (the close shot looks at it).
		var bacc := Vector3.ZERO
		var bw := 0.0
		for j in range(maxi(0, k - 4), mini(n, k + 5)):
			var f: Dictionary = _frames[_first + j]
			bacc += f.b[bi] as Vector3
			bw += 1.0
		_ball_s[k] = bacc / bw
		var sacc := Vector3.ZERO
		for j in range(maxi(0, k - 4), mini(n, k + 5)):
			var f: Dictionary = _frames[_first + j]
			sacc += (f.a[by][ai] as Vector3) + Vector3.UP * 1.1 if by >= 0 and by < f.a.size() else f.b[bi] as Vector3
		_scorer_s[k] = sacc / bw
	# The follow camera's side: away from the side glass the play is near (the broadcast side, -x, when central).
	var fx := _focus_at(_t_goal + SLOW_FROM).x
	_lat = Vector3(1, 0, 0) if fx < -2.0 else Vector3(-1, 0, 0)
	# The slow-motion camera: off to the side of the way the ball comes in, on the follow camera's side of it (so
	# the cut doesn't cross the line), leaning toward midfield (the end glass is close behind the hole).
	var from := _ball_at(_t_goal + SLOW_FROM)
	_app = Vector3(_hole.x - from.x, 0, _hole.z - from.z)
	if _app.length() < 1.5:
		_app = Vector3(0, 0, _side)
	_app = _app.normalized()
	# Round the hole, the spot that sees the ball come in side-on, on the follow camera's side, toward midfield (the
	# end glass is close behind the hole) and with no robot crowding the lens through the slow motion.
	var best := -INF
	for i in 24:
		var d := Vector3(sin(TAU * i / 24.0), 0, cos(TAU * i / 24.0))
		var at := _hole + d * CLOSE_DIST
		if absf(at.z) > Arena.BACK_Z - 1.0 or absf(at.x) > Arena.HALF_WID - 1.0:
			continue
		var sc := minf(_clearance(d), 4.5) - 1.6 * absf(d.dot(_app)) + 0.6 * d.dot(_lat) + 0.5 * d.dot(Vector3(0, 0, -_side))
		if d.dot(_app) > 0.3:
			sc -= 2.0   # looking back at the ball coming in over the hole: the beam in the way
		if sc > best:
			best = sc
			_close_dir = d


## How close any robot comes to the slow-motion camera on this side (dir: out from the hole) through the slow motion.
func _clearance(dir: Vector3) -> float:
	var at := _inside(_hole + dir * CLOSE_DIST + Vector3.UP * CLOSE_UP)
	var hole_top := _hole + Vector3.UP * 0.6
	var ai := _a_props.find(&"pos")
	var best := INF
	for f: Dictionary in _frames:
		var tau_f: float = float(f.t) - _t_goal
		if tau_f < SLOW_FROM or tau_f > POST:
			continue
		for a: Array in f.a:
			var c := (a[ai] as Vector3) + Vector3.UP * 1.0
			# How close to the lens, or to the line from it to the hole (in front of it), whichever is less.
			var seg := Geometry3D.get_closest_point_to_segment(c, at, at.lerp(hole_top, 0.75))
			best = minf(best, c.distance_to(seg) * 1.5 if seg.distance_to(at) > 1.0 else c.distance_to(at))
	return best


func _index_at(t: float) -> float:
	return clampf((t - float((_frames[_first] as Dictionary).t)) / TICK, 0.0, float(_focus.size() - 1))


func _focus_at(t: float) -> Vector3:
	var x := _index_at(t)
	var i := int(x)
	var j := mini(i + 1, _focus.size() - 1)
	return _focus[i].lerp(_focus[j], x - i)


func _ball_at(t: float) -> Vector3:
	return _pick_at(_ball_s, t)


func _pick_at(arr: PackedVector3Array, t: float) -> Vector3:
	var x := _index_at(t)
	var i := int(x)
	var j := mini(i + 1, arr.size() - 1)
	return arr[i].lerp(arr[j], x - i)


func _span_at(t: float) -> float:
	var x := _index_at(t)
	var i := int(x)
	var j := mini(i + 1, _span.size() - 1)
	return lerpf(_span[i], _span[j], x - i)


## Where the camera is at recorded time t (sets _fov too). A pure function of t: the same moment always gets the same
## shot, whatever the frame rate or a skip.
func camera_at(t: float) -> Transform3D:
	var tau_t := t - _t_goal
	# Broadcast follow: high, behind the play and off to the side, far enough back for the ball and the scorer.
	var focus := _focus_at(t)
	var dist := clampf(13.0 + _span_at(t) * 0.6, 13.0, 23.0)
	var back := (Vector3(0, 0, -_side) * 0.85 + _lat * 0.6).normalized()
	var f_pos := focus + back * dist + Vector3.UP * (dist * 0.42)
	var f_look := focus + Vector3.UP * 0.4
	# The close shot: low beside the hole, swinging slowly round it through the slow motion.
	var u := clampf((tau_t - SLOW_FROM) / (SLOW_TO + EASE_OUT - SLOW_FROM), 0.0, 1.0)
	var swing := lerpf(-0.5, 0.5, u) * CLOSE_ORBIT * signf(_close_dir.cross(_app).y + 0.001)
	var c_dir := _close_dir.rotated(Vector3.UP, swing)
	var c_pos := _hole + c_dir * CLOSE_DIST + Vector3.UP * CLOSE_UP
	var rim := _hole + Vector3.UP * 0.6
	var ball := _ball_at(t)
	# The rim, the ball and, while it's near the ball, the scorer (a dunker's whole body, not just the ball).
	var who := _pick_at(_scorer_s, t)
	var wk := clampf(1.0 - (who.distance_to(ball) - 2.0) / 4.0, 0.0, 1.0)
	var c_look := (rim + ball + who * wk) / (2.0 + wk)
	var c_fov := 0.0
	for q: Vector3 in [rim, ball, who if wk > 0.5 else ball]:
		c_fov = maxf(c_fov, rad_to_deg((q - c_pos).normalized().angle_to((c_look - c_pos).normalized())))
	c_fov = clampf(c_fov * 2.3 + 12.0, 44.0, 74.0)
	# The move between them, while the replay eases into the slow motion.
	var w := _smooth((tau_t - (SLOW_FROM - EASE_IN - 0.2)) / (EASE_IN + 0.3))
	var pos := f_pos.lerp(c_pos, w) + Vector3.UP * sin(PI * w) * 1.5
	var look := f_look.lerp(c_look, w)
	_fov = lerpf(FOLLOW_FOV, c_fov, w)
	# A little shake as it goes in.
	if tau_t > 0.0:
		var a := 0.07 * exp(-tau_t * 5.0)
		pos += Vector3(sin(t * 61.0), sin(t * 47.0 + 1.3), sin(t * 53.0 + 2.1)) * a
	pos = _inside(pos)
	if pos.distance_to(look) < 0.5:
		look = pos + Vector3(0, 0, _side)
	var up := Vector3.UP
	if absf((look - pos).normalized().dot(up)) > 0.98:
		up = Vector3(0, 0, _side)
	return Transform3D(Basis.looking_at(look - pos, up), pos)


## Inside the glass, under the roof and clear of the floor, ramps and the top of the mound.
static func _inside(p: Vector3) -> Vector3:
	p.x = clampf(p.x, -Arena.HALF_WID + 0.8, Arena.HALF_WID - 0.8)
	p.z = clampf(p.z, -Arena.BACK_Z + 0.8, Arena.BACK_Z - 0.8)
	p.y = clampf(p.y, Arena.ground_y(p.x, p.z) + 1.0, Arena.CEILING - 1.0)
	return p


# --- for tools ---

## The replay's own views (robots by athlete id, the ball).
func views() -> Array[RobotView]:
	return _views


func ball_view() -> BallView:
	return _ballv


## The stand-in athletes and ball as posed now.
func ghosts() -> Array[Athlete]:
	return _ghosts


func ghost_ball() -> Ball:
	return _gball


## Recorded times: the first frame shown, the ball going in, the last frame.
func times() -> Dictionary:
	return {"start": (_frames[_first] as Dictionary).t if _active else 0.0, "goal": _t_goal, "end": _t_end, "now": _t}
