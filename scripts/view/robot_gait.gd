class_name RobotGait
extends RefCounted
## The robots' walk and run, from Meshy's animations of their rigs. tools/build_rigs.py writes
## assets/robots/gait.json: per role the rest skeleton and, for each clip, the joints at even steps round the cycle
## (Godot's frame, size-1 metres, +x the robot's left, +z its front). Each step becomes RobotView's pose channels, the
## inverse of how RobotView turns its channels into the skin's bones:
##   CROUCH / TWIST / TILT  the chest's turn at the waist (from the shoulder line and the spine);
##   arm P / Y / R   the upper arm's turn from hanging straight down (less the role's rest roll), its elbow axis across
##                   the plane of the bent arm; ELB the bend (negative: the forearm comes forward);
##   LEG / KNEE / FOOT  the thigh's, shin's and foot's pitch, each relative to the one above, from the rest pose;
##   SPLAY           the thigh swung out to the side, from the rest pose (RobotView turns it out, then pitches it);
## TILT and SPLAY only for a clip marked "full" (tools/edit_runs.py's runs, made with them in mind): Meshy's own walks
## and runs bring their legs in under the body from a wide rest pose, and play without them, as they always have.
##   BOB             the hips' rise from rest.
## Every cycle starts with the left thigh at its furthest forward, so the walk and the run blend in step. cycle is how
## far the robot goes in one (two steps), from how fast the planted foot slides back under it.

const PATH := "res://assets/robots/gait.json"
const CLIPS := ["walk", "run"]

static var _data := {}
static var _loaded := false


## {"walk": clip, "run": clip, "rest": joints, "hand_radius": [l, r]} for the role, or {} with no data. A clip is
## {"ch": Array[PackedFloat32Array] (RobotView.N_POSE each), "cycle": metres per cycle at size 1, "seconds": float}.
static func role_data(role: String) -> Dictionary:
	if not _loaded:
		_loaded = true
		_load()
	return _data.get(role, {})


## Adds weight x the clip's channels at phase (0..1 round the cycle, wrapping) into out.
static func blend_into(out: PackedFloat32Array, clip: Dictionary, phase: float, weight: float) -> void:
	if weight <= 0.0:
		return
	var ch: Array = clip.ch
	var n := ch.size()
	var f := fposmod(phase, 1.0) * n
	var i := int(f) % n
	var k := f - floorf(f)
	var a: PackedFloat32Array = ch[i]
	var b: PackedFloat32Array = ch[(i + 1) % n]
	for c in a.size():
		out[c] += lerpf(a[c], b[c], k) * weight


static func _load() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var raw = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not raw is Dictionary:
		push_warning("RobotGait: can't read " + PATH)
		return
	for role in raw:
		var d: Dictionary = raw[role]
		var roll := float(RobotView.REST_ROLL.get(role, 0.0))
		var out := {"rest": d.rest, "hand_radius": d.get("hand_radius", [0.0, 0.0])}
		for name in CLIPS:
			if not d.has(name):
				out = {}
				break
			out[name] = _clip(d.rest, d[name], roll)
		if not out.is_empty():
			_data[role] = out


static func _clip(rest: Dictionary, src: Dictionary, roll: float) -> Dictionary:
	var frames: Array = src.frames
	var chs: Array[PackedFloat32Array] = []
	var full: bool = src.get("full", false)
	for j in frames:
		chs.append(_channels(rest, j, roll, full))
	# Unwrap the angles so no channel jumps a whole turn between steps.
	for i in range(1, chs.size()):
		for c in RobotView.N_POSE:
			if c == RobotView.BOB:
				continue
			chs[i][c] = chs[i - 1][c] + wrapf(chs[i][c] - chs[i - 1][c], -PI, PI)
	# Start at the left thigh's furthest forward (its lowest LEG_L).
	var start := 0
	for i in chs.size():
		if chs[i][RobotView.LEG_L] < chs[start][RobotView.LEG_L]:
			start = i
	var ch: Array[PackedFloat32Array] = []
	for i in chs.size():
		ch.append(chs[(start + i) % chs.size()])
	var seconds := float(src.seconds)
	return {"ch": ch, "seconds": seconds, "cycle": _speed(frames, seconds) * seconds}


## How fast the clip's robot goes: the planted foot's slide back under the hips (the clips run on the spot).
static func _speed(frames: Array, seconds: float) -> float:
	var n := frames.size()
	var dt := seconds / n
	var sum := 0.0
	var cnt := 0
	for toe in ["LeftToeBase", "RightToeBase"]:
		var low := INF
		for j in frames:
			low = minf(low, _v(j, toe).y)
		for i in n:
			var a: Dictionary = frames[i]
			var b: Dictionary = frames[(i + 1) % n]
			if _v(a, toe).y > low + 0.03 or _v(b, toe).y > low + 0.03:
				continue
			var za := _v(a, toe).z - _v(a, "Hips").z
			var zb := _v(b, toe).z - _v(b, "Hips").z
			sum += (za - zb) / dt
			cnt += 1
	if cnt == 0 or sum <= 0.0:
		return 2.2 / maxf(seconds, 0.01)
	return sum / cnt


static func _channels(rest: Dictionary, j: Dictionary, roll: float, full: bool) -> PackedFloat32Array:
	var ch := PackedFloat32Array()
	ch.resize(RobotView.N_POSE)
	ch.fill(0.0)
	ch[RobotView.BOB] = _v(j, "Hips").y - _v(rest, "Hips").y
	var turn := _chest_frame(j) * _chest_frame(rest).inverse()
	var e := turn.get_euler(EULER_ORDER_YXZ)
	ch[RobotView.CROUCH] = e.x
	ch[RobotView.TWIST] = e.y
	if not full:
		e.z = 0.0
	ch[RobotView.TILT] = e.z
	var chest_inv := Basis.from_euler(e).inverse()   # the turn RobotView gives the chest
	var sides := [["Left", RobotView.ARM_L_P, RobotView.ARM_L_Y, RobotView.ARM_L_R, RobotView.ELB_L, roll],
			["Right", RobotView.ARM_R_P, RobotView.ARM_R_Y, RobotView.ARM_R_R, RobotView.ELB_R, -roll]]
	for s in sides:
		var side: String = s[0]
		var d := (chest_inv * (_v(j, side + "ForeArm") - _v(j, side + "Arm"))).normalized()
		var f := (chest_inv * (_v(j, side + "Hand") - _v(j, side + "ForeArm"))).normalized()
		var y := -d
		# The elbow axis is across the bent arm's plane; a nearly straight arm keeps its front to the front.
		var front := Vector3(0, 0, 1) - y * y.z
		var z := (f - d * f.dot(d)) + front * 0.05
		z = (z - y * z.dot(y)).normalized()
		var arm := Basis(y.cross(z), y, z).get_euler(EULER_ORDER_YXZ)
		ch[s[1]] = arm.x
		ch[s[2]] = arm.y
		ch[s[3]] = arm.z - float(s[5])
		ch[s[4]] = -d.angle_to(f)
	var legs := [["Left", RobotView.LEG_L, RobotView.KNEE_L, RobotView.FOOT_L, RobotView.SPLAY_L],
			["Right", RobotView.LEG_R, RobotView.KNEE_R, RobotView.FOOT_R, RobotView.SPLAY_R]]
	for s in legs:
		var side: String = s[0]
		var th := _pitch(j, rest, side + "UpLeg", side + "Leg")
		var sh := _pitch(j, rest, side + "Leg", side + "Foot")
		var ft := _pitch(j, rest, side + "Foot", side + "ToeBase")
		ch[s[1]] = th
		ch[s[2]] = wrapf(sh - th, -PI, PI)
		ch[s[3]] = wrapf(ft - sh, -PI, PI)
		ch[s[4]] = _splay(j, rest, side) if full else 0.0
	return ch


## The chest's frame: x along the shoulders (to the left), y up the spine to their middle.
static func _chest_frame(j: Dictionary) -> Basis:
	var l := _v(j, "LeftArm")
	var r := _v(j, "RightArm")
	var x := (l - r).normalized()
	var y := (l + r) * 0.5 - _v(j, "Spine02")
	y = (y - x * y.dot(x)).normalized()
	return Basis(x, y, x.cross(y))


## How far the bone from a to b has pitched forward-down from rest (RobotView's X turn: negative brings it forward).
static func _pitch(j: Dictionary, rest: Dictionary, a: String, b: String) -> float:
	var d := _v(j, b) - _v(j, a)
	var r := _v(rest, b) - _v(rest, a)
	return wrapf(atan2(-d.z, -d.y) - atan2(-r.z, -r.y), -PI, PI)


## How far the side's thigh has swung out from rest (+: away from the other leg). RobotView turns the thigh about
## the front axis by this before it pitches it, and the pitch keeps the thigh's sideways part, so it's read from that.
static func _splay(j: Dictionary, rest: Dictionary, side: String) -> float:
	var d := (_v(j, side + "Leg") - _v(j, side + "UpLeg")).normalized()
	var r := (_v(rest, side + "Leg") - _v(rest, side + "UpLeg")).normalized()
	var big := Vector2(r.x, r.y).length()
	if big < 0.001:
		return 0.0
	var s := atan2(-r.y, r.x) - acos(clampf(d.x / big, -1.0, 1.0))
	return s if side == "Left" else -s


static func _v(d: Dictionary, k: String) -> Vector3:
	var a: Array = d[k]
	return Vector3(a[0], a[1], a[2])
