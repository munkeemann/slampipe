extends SceneTree
## How the ball fits each robot as drawn: builds every robot's RobotView, holds the ball the ways it does in a game
## (standing, and over a stride or two running and sprinting, with its carry; the heavy's two-handed cover in a truck, the locked-in dunk's windmill, the
## dunk itself, a throw's wind-up), and for each pose measures how deep the drawn ball (Ball.RADIUS, at
## Athlete.carry_point() + CarryDraw.offset()) sinks into each body part and how far each hand is from the ball's surface. Also prints each
## robot's size in metres next to the ball. For sizing new robot models.
##   Godot_console.exe --headless --path . --script res://tools/fit_check.gd -- --x

const DT := 1.0 / 60.0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	for role in ["crusher", "dasher", "hopper"]:
		_robot(role)
	quit(0)


func _robot(role: String) -> void:
	var a := Athlete.new()
	a.set_role(role)
	a.team = 0
	var v := RobotView.new()
	root.add_child(v)
	v.setup(role, 0, "P1")
	_place(a)
	a.has_ball = true
	a.ball_side = 1.0
	_run(a, v, 20, false)
	var dims := _dims(v)
	print("\n== %s (size %.2f): %.2f m tall, torso %.2f wide x %.2f deep, shoulder to hand %.2f m, hand %.2f m across; "
			% [role, a.size, dims.tall, dims.torso_w, dims.torso_d, dims.arm, dims.hand]
			+ "ball %.2f m across (%.0f%% of its torso's width)" % [Ball.RADIUS * 2.0, 200.0 * Ball.RADIUS / dims.torso_w])
	_pose(a, v, "carry, standing")
	# At its own top speeds with the ball (Athlete.top_speed: running, then sprinting).
	a.intent.sprint = false
	a.vel = a.facing * a.top_speed()
	_run(a, v, 40, true)
	_pose(a, v, "carry, running", 60)
	a.intent.sprint = true
	a.vel = a.facing * a.top_speed()
	_run(a, v, 30, true)
	_pose(a, v, "carry, sprinting", 60)
	a.intent.sprint = false
	a.vel = Vector3.ZERO
	if a.carry == "tuck":
		a.state = Athlete.State.TRUCK
		_run(a, v, 20, false)
		_pose(a, v, "cover (truck)")
		a.state = Athlete.State.RUN
	a.grounded = false
	a.pos.y += 2.0
	a.prev_pos = a.pos
	for t: float in [0.1, 0.25, 0.6]:
		a.dunk_lock = 0.0
		_run(a, v, int(t / DT), false, true)
		_pose(a, v, "windmill %.2f s" % t)
	a.dunk_lock = -1.0
	a.state = Athlete.State.DUNK
	a.dunk_t = 0.0
	a.dunk_from = a.pos
	_run(a, v, 10, false)
	_pose(a, v, "dunk")
	a.state = Athlete.State.RUN
	_place(a)
	a.has_ball = true
	a.charge = 0.5
	_run(a, v, 20, false)
	_pose(a, v, "wind-up")
	v.queue_free()


func _place(a: Athlete) -> void:
	a.grounded = true
	a.state = Athlete.State.RUN
	a.timer = 0.0
	a.place(0.0, -10.0)
	a.facing = Vector3(0, 0, 1)
	a.prev_pos = a.pos
	a.charge = -1.0
	a.dunk_lock = -1.0


func _run(a: Athlete, v: RobotView, n: int, move: bool, lock: bool = false) -> void:
	for i in n:
		a.prev_pos = a.pos
		if move:
			a.pos += Vector3(a.vel.x, 0, a.vel.z) * DT
		if lock:
			a.dunk_lock += DT
		v.sync(a, 1.0, DT)


## Each part's depth into the ball (> 0: through its surface) and each hand's gap to the surface. With ticks, it keeps
## running that many ticks (a stride or two) and reports each part's deepest and each hand's gap from least to most.
func _pose(a: Athlete, v: RobotView, what: String, ticks: int = 0) -> void:
	var worst := {}
	var gap_lo := [INF, INF]
	var gap_hi := [-INF, -INF]
	var c := a.carry_point() + CarryDraw.offset(a)
	for t in maxi(1, ticks):
		if ticks > 0:
			_run(a, v, 1, true)
			if t % 2 == 1:
				continue
		c = a.carry_point() + CarryDraw.offset(a)
		if v._skin != null and v._skin.visible:
			var deep := _skin_depths(v, c)
			for k in deep:
				worst[k] = maxf(float(worst.get(k, 0.0)), deep[k])
		else:
			for mi: MeshInstance3D in _parts(v):
				var k := _label(v, mi)
				worst[k] = maxf(float(worst.get(k, 0.0)), _depth(mi, c))
		for i in 2:
			var g := v.hand_tip(1.0 if i == 0 else -1.0).distance_to(c) - Ball.RADIUS
			gap_lo[i] = minf(gap_lo[i], g)
			gap_hi[i] = maxf(gap_hi[i], g)
	var hits: Array[String] = []
	for k in worst:
		if worst[k] > 0.02:
			hits.append("%s %.2f" % [k, worst[k]])
	var gaps: Array[String] = []
	for i in 2:
		var g := "%+.2f" % gap_lo[i] if ticks == 0 else "%+.2f..%+.2f" % [gap_lo[i], gap_hi[i]]
		gaps.append("%s %s" % ["right" if i == 0 else "left", g])
	print("  %-16s ball %.2f out to the side, %.2f in front, %.2f up | hands to its surface: %s | sinks into: %s" % [
			what, (c - a.pos).dot(a.right()), (c - a.pos).dot(a.facing), (c - a.pos).y, ", ".join(gaps),
			"nothing" if hits.is_empty() else ", ".join(hits)])


## The robot's parts. With a skin up the cut parts are hidden, but they follow the same pivots as the skin's joints, so
## they stand in for it (the skin itself, a mesh bent by its skeleton, is left out).
func _parts(v: RobotView) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var pieces := {}
	for i in v.piece_count():
		pieces[v.piece_node(i)] = true
	var stack: Array[Node] = [v._body]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == v._skin:
			continue
		if n is MeshInstance3D and ((n as MeshInstance3D).visible or pieces.has(n)) and (n as MeshInstance3D).mesh != null:
			var mesh := (n as MeshInstance3D).mesh
			if mesh is BoxMesh or mesh is SphereMesh or mesh is CapsuleMesh or mesh is CylinderMesh or mesh is ArrayMesh:
				out.append(n)
		for ch in n.get_children():
			stack.append(ch)
	return out


## How far the ball (centre c) reaches into the part: its radius less the distance to the part's surface (spheres and
## capsules exactly, boxes and cylinders by their box).
func _depth(mi: MeshInstance3D, c: Vector3) -> float:
	var xf := mi.global_transform
	var k := xf.basis.get_scale().x
	var mesh := mi.mesh
	if mesh is SphereMesh:
		return Ball.RADIUS - (c.distance_to(xf.origin) - (mesh as SphereMesh).radius * k)
	if mesh is CapsuleMesh:
		var cap := mesh as CapsuleMesh
		var half := maxf(cap.height * 0.5 - cap.radius, 0.0) * k
		var ax := xf.basis.y.normalized()
		var t := clampf((c - xf.origin).dot(ax), -half, half)
		return Ball.RADIUS - (c.distance_to(xf.origin + ax * t) - cap.radius * k)
	if mesh is ArrayMesh:
		# A model's part: the nearest point of its triangles.
		var faces := _faces(mesh)
		var lc := xf.affine_inverse() * c
		var best := INF
		for i in range(0, faces.size(), 3):
			best = minf(best, lc.distance_squared_to(_closest_on_tri(lc, faces[i], faces[i + 1], faces[i + 2])))
		return Ball.RADIUS - sqrt(best) * k
	var local := xf.affine_inverse() * c
	var box := mesh.get_aabb()
	var q := local.clamp(box.position, box.end)
	if q == local:
		# Centre inside the box: the radius plus how far in.
		var inside := minf(minf(local.x - box.position.x, box.end.x - local.x), minf(minf(local.y - box.position.y,
				box.end.y - local.y), minf(local.z - box.position.z, box.end.z - local.z)))
		return Ball.RADIUS + inside * k
	return Ball.RADIUS - c.distance_to(xf * q)


var _face_cache := {}


func _faces(mesh: Mesh) -> PackedVector3Array:
	if not _face_cache.has(mesh):
		_face_cache[mesh] = mesh.get_faces()
	return _face_cache[mesh]


## The point of triangle abc nearest p (Ericson, Real-Time Collision Detection 5.1.5).
static func _closest_on_tri(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denom := 1.0 / (va + vb + vc)
	return a + ab * (vb * denom) + ac * (vc * denom)


func _label(v: RobotView, mi: MeshInstance3D) -> String:
	var names := {v._chest: "chest", v._arm_l: "left arm", v._arm_r: "right arm", v._leg_l: "left leg", v._leg_r: "right leg"}
	if v._elb_l != null:
		names[v._elb_l] = "left forearm"
		names[v._elb_r] = "right forearm"
	var n: Node = mi
	var where := "body"
	while n != null and n != v._body:
		if names.has(n):
			where = names[n]
			break
		n = n.get_parent()
	var kind := mi.mesh.get_class().replace("Mesh", "").to_lower()
	var s := mi.mesh.get_aabb().size * mi.global_transform.basis.get_scale().x
	return "%s %s %.2fx%.2fx%.2f" % [where, kind, s.x, s.y, s.z]


func _dims(v: RobotView) -> Dictionary:
	var lo := INF
	var hi := -INF
	var torso: MeshInstance3D = null
	for mi: MeshInstance3D in _parts(v):
		var box := mi.global_transform * mi.mesh.get_aabb()
		lo = minf(lo, box.position.y)
		hi = maxf(hi, box.end.y)
		if mi.get_parent() == v._chest and (torso == null or mi.mesh.get_aabb().get_volume() > torso.mesh.get_aabb().get_volume()):
			torso = mi
	var ts := torso.mesh.get_aabb().size * torso.global_transform.basis.get_scale().x
	var hand := 0.0
	for ch in v._tip_r.get_parent().get_children():
		if ch is MeshInstance3D and ch.global_position.distance_to(v._tip_r.global_position) < 0.05:
			hand = (ch as MeshInstance3D).mesh.get_aabb().size.x * (ch as MeshInstance3D).global_transform.basis.get_scale().x
	if hand == 0.0:
		hand = 0.0
	return {"tall": hi - lo, "torso_w": ts.x, "torso_d": ts.z, "arm": v._arm_r.global_position.distance_to(v._tip_r.global_position),
			"hand": hand}


## With a skin: how far the ball (centre c) reaches into the skin as it's bent now, by the bone that moves each bit
## most (Left/Right as "left " / "right "), from its vertices skinned here (bone pose x bind pose, weighted: the headless
## renderer has no skinning of its own to bake).
func _skin_depths(v: RobotView, c: Vector3) -> Dictionary:
	v._skel.force_update_all_bone_transforms()
	var to_world := v._skel.global_transform
	var out := {}
	var stack: Array[Node] = [v._skin]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if not n is MeshInstance3D or (n as MeshInstance3D).skin == null:
			continue
		var mi := n as MeshInstance3D
		var sk := mi.skin
		var mats: Array[Transform3D] = []
		var names: Array[String] = []
		for b in sk.get_bind_count():
			var bone := sk.get_bind_bone(b)
			if bone < 0:
				bone = v._skel.find_bone(sk.get_bind_name(b))
			mats.append(to_world * v._skel.get_bone_global_pose(bone) * sk.get_bind_pose(b))
			names.append(v._skel.get_bone_name(bone).replace("Left", "left ").replace("Right", "right ").to_lower())
		for si in mi.mesh.get_surface_count():
			var arrs := mi.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arrs[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrs[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrs[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / maxi(1, verts.size())
			for i in verts.size():
				var at := Vector3.ZERO
				var best := 0
				for w in per:
					var k := i * per + w
					at += (mats[bones[k]] * verts[i]) * weights[k]
					if weights[k] > weights[i * per + best]:
						best = w
				var d := Ball.RADIUS - c.distance_to(at)
				if d > 0.0:
					var name := names[bones[i * per + best]]
					out[name] = maxf(float(out.get(name, 0.0)), d)
	return out
