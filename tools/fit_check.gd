extends SceneTree
## How the ball fits each robot as drawn: builds every robot's RobotView, holds the ball the ways it does in a game
## (standing and running with its carry, the heavy's two-handed cover in a truck, the locked-in dunk's windmill, the
## dunk itself, a throw's wind-up), and for each pose measures how deep the drawn ball (Ball.RADIUS, at
## Athlete.carry_point()) sinks into each body part and how far each hand is from the ball's surface. Also prints each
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
	a.vel = a.facing * Athlete.RUN_SPEED
	_run(a, v, 40, true)
	_pose(a, v, "carry, running")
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


## Each part's depth into the ball (> 0: through its surface) and each hand's gap to the surface.
func _pose(a: Athlete, v: RobotView, what: String) -> void:
	var c := a.carry_point()
	var hits: Array[String] = []
	for mi: MeshInstance3D in _parts(v):
		var d := _depth(mi, c)
		if d > 0.02:
			hits.append("%s %.2f" % [_label(v, mi), d])
	var gaps: Array[String] = []
	for side: float in [1.0, -1.0]:
		var g := v.hand_tip(side).distance_to(c) - Ball.RADIUS
		gaps.append("%s %+.2f" % ["right" if side > 0.0 else "left", g])
	print("  %-16s ball %.2f out to the side, %.2f in front, %.2f up | hands to its surface: %s | sinks into: %s" % [
			what, (c - a.pos).dot(a.right()), (c - a.pos).dot(a.facing), (c - a.pos).y, ", ".join(gaps),
			"nothing" if hits.is_empty() else ", ".join(hits)])


func _parts(v: RobotView) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	var stack: Array[Node] = [v._body]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).visible and (n as MeshInstance3D).mesh != null:
			var mesh := (n as MeshInstance3D).mesh
			if mesh is BoxMesh or mesh is SphereMesh or mesh is CapsuleMesh or mesh is CylinderMesh:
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
	var local := xf.affine_inverse() * c
	var box := mesh.get_aabb()
	var q := local.clamp(box.position, box.end)
	if q == local:
		# Centre inside the box: the radius plus how far in.
		var inside := minf(minf(local.x - box.position.x, box.end.x - local.x), minf(minf(local.y - box.position.y,
				box.end.y - local.y), minf(local.z - box.position.z, box.end.z - local.z)))
		return Ball.RADIUS + inside * k
	return Ball.RADIUS - c.distance_to(xf * q)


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
