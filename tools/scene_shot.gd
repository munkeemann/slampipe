extends SceneTree
## Dev tool (headless, no window): plays a bot match up to a moment, poses the views there and exports the scene as
## a GLB plus a JSON (camera, lights) for tools/render_shot.py to render in background Blender.
##   Godot_console --headless --path . --script res://tools/scene_shot.gd -- <out_dir> [--shot=dunk|hit|slam|play|attack]
##       [--seed=3] [--cam=game|close|player] [--who=1] [--after=0.2]
## dunk: the first dunk, partway through. hit: just after the first hard hit (bits in the air). slam: a crusher's
## ground pound. play: --after seconds into the match. attack: --who carrying the ball within 18 m of the hole.
## --cam=player: athlete --who's third-person camera (scripts/view/player_cam.gd), as its player would see it: it
## turns like a person would (the way the robot runs; at the hole while carrying the ball), the dunk, hit and slam
## shots wait for a moment --who is in, and the render gets the plain crosshair in the middle.
## sandbox: --who alone with the ball --back=22 m out from the hole it attacks, aiming a held, full-power throw (the
## pitch that drops it in, else the one that flies furthest; --pitch=deg forces one), with the sandbox guides: the arc
## and the reach line.

const DT := 1.0 / 60.0


## The sandbox shot: the others off on the far deck, `who` with the ball `back` m from the hole, the camera's pitch
## picked so a full-power held throw drops in (the middle of the pitches that do), else flies furthest. Returns the arc.
func _sandbox_pose(m: Match, who: int, back: float, views: Array[RobotView], ballv: BallView, pc: PlayerCam,
		force_pitch: float) -> Dictionary:
	var me := m.athletes[who]
	var side := Match.attack_side(me.team)
	var c := Arena.hole_center(side)
	m.phase = Match.Phase.PLAY
	var bx := [-18.0, -14.0, 10.0, 14.0, 18.0]
	var k := 0
	for o in m.athletes:
		if o != me:
			o.spawn(bx[k], -side * (Arena.LIP_Z + 2.5), Vector3(0, 0, side))
			k += 1
	me.spawn(0.0, c.z - side * back, Vector3(0, 0, side))
	m.give_ball(me)
	for i in 30:
		m.step(DT)
		for j in views.size():
			views[j].sync(m.athletes[j], 1.0, DT)
		ballv.sync(m.ball, 1.0, DT)
	m.take_events()
	me.charge = Athlete.POWER_TIME
	pc.reset_behind(me)
	var ins: Array[float] = []
	var far_p := PlayerCam.PITCH_START
	var far := -INF
	for i in 120:
		var p := lerpf(PlayerCam.PITCH_START, PlayerCam.PITCH_MAX, i / 119.0)
		Sandbox.look_at_hole(pc, me, p)
		var arc := Sandbox.arc_for(m, me)
		if arc.in:
			ins.append(p)
		if (arc.end as Vector3).z * side > far:
			far = (arc.end as Vector3).z * side
			far_p = p
	var pick: float = ins[ins.size() / 2] if not ins.is_empty() else far_p
	Sandbox.look_at_hole(pc, me, force_pitch if not is_nan(force_pitch) else pick)
	for j in views.size():
		views[j].sync(m.athletes[j], 1.0, DT)
	ballv.sync(m.ball, 1.0, DT)
	var arc := Sandbox.arc_for(m, me)
	print("SANDBOX %s %.1f m out, reach %.1f m: the arc %s (%d dots, ends %.1f m from the hole)" % [me.role, back,
			Sandbox.reach_of(me.arm, me.size), "goes IN" if arc.in else "falls short", arc.points.size(),
			Vector2((arc.end as Vector3).x - c.x, (arc.end as Vector3).z - c.z).length()])
	return arc


## The sandbox guides as plain meshes glTF can carry: the reach line and the arc's dots, glowing a little.
func _add_guides(world: Node3D, me: Athlete, arc: Dictionary) -> void:
	var line := MeshInstance3D.new()
	line.name = "ReachLine"
	line.mesh = Sandbox.range_mesh(me.arm, me.size, Match.attack_side(me.team))
	line.mesh.surface_set_material(0, _glow(Sandbox.RANGE_COLOR))   # glTF carries surface materials, not overrides
	world.add_child(line)
	var dot := SphereMesh.new()
	dot.radius = Sandbox.ARC_DOT * 1.6
	dot.height = Sandbox.ARC_DOT * 3.2
	dot.radial_segments = 8
	dot.rings = 4
	var src := dot.get_mesh_arrays()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array = arc.points
	for i in range(2, pts.size(), 2):
		for j in (src[Mesh.ARRAY_INDEX] as PackedInt32Array):
			st.set_normal(src[Mesh.ARRAY_NORMAL][j])
			st.add_vertex((src[Mesh.ARRAY_VERTEX][j] as Vector3) + (pts[i] as Vector3))
	var dots := MeshInstance3D.new()
	dots.name = "Arc"
	dots.mesh = st.commit()
	dots.mesh.surface_set_material(0, _glow(Sandbox.ARC_IN if arc.in else Sandbox.ARC_COLOR))
	world.add_child(dots)


func _glow(c: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = 1.5
	return mat


func _init() -> void:
	await process_frame
	var out := "user://shots"
	var flags := {"shot": "dunk", "seed": "3", "cam": "game", "after": "0.2", "who": "1"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var kv := a.substr(2).split("=", true, 1)
			flags[kv[0]] = kv[1]
		elif not a.begins_with("--"):
			out = a
	DirAccess.make_dir_recursive_absolute(out)
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var arena := ArenaView.new()
	world.add_child(arena)
	var cam := CameraRig.new()
	world.add_child(cam)
	var ballv := BallView.new()
	world.add_child(ballv)
	var m := Match.new(int(flags.seed))
	var bots: Array[Bot] = []
	for a in m.athletes:
		bots.append(Bot.new(a, m, 0.6, int(flags.seed)))
	var views: Array[RobotView] = []
	for a in m.athletes:
		var rv := RobotView.new()
		world.add_child(rv)
		rv.setup(a.role, a.team, "P1" if a.id == 1 else "")
		views.append(rv)
	var who := int(flags.who)
	var player: bool = flags.cam == "player"
	var pc: PlayerCam = null
	if player:
		pc = PlayerCam.new()
		pc.athlete_id = who
		root.add_child(pc)   # not under World: the export leaves it out
		pc.fit_aspect(16.0 / 9.0)
		pc.reset_behind(m.athletes[who])
	await process_frame
	var shot: String = flags.shot
	var after := float(flags.after)
	var found := -1.0
	var focus := Vector3.ZERO
	var ticks := 0
	var guide := {}
	if shot == "sandbox":
		guide = _sandbox_pose(m, who, float(flags.get("back", "22")), views, ballv, pc,
				deg_to_rad(float(flags.pitch)) if flags.has("pitch") else NAN)
		found = m.time
		focus = m.athletes[who].pos
	while shot != "sandbox" and ticks < int(300.0 / DT):
		for b in bots:
			b.update(DT)
		m.step(DT)
		ticks += 1
		for i in views.size():
			views[i].sync(m.athletes[i], 1.0, DT)
		ballv.sync(m.ball, 1.0, DT)
		cam.follow(m.ball.pos, DT)
		if pc != null:
			pc.auto_look(m.athletes[who], DT)
			pc.follow(m.athletes[who], 1.0, DT)
		for e in m.take_events():
			if e.type == "kickoff" and pc != null:
				pc.reset_behind(m.athletes[who])
			if found >= 0.0:
				continue
			var hit: bool = e.type == "hit" and e.hard
			if player and e.get("who", -2) != who and e.get("by", -2) != who and e.get("on", -2) != who:
				continue
			if (shot == "dunk" and e.type == "dunk_start") or (shot == "hit" and hit and not e.get("slam", false)) \
					or (shot == "slam" and hit and e.get("slam", false)):
				found = m.time
				var actor: int = e.get("who", e.get("on", 0))
				focus = m.athletes[actor].pos
		if shot == "play" and m.time >= after:
			found = m.time
			focus = m.ball.pos
			break
		var me := m.athletes[who]
		if shot == "attack" and found < 0.0 and me.has_ball and m.phase == Match.Phase.PLAY \
				and Arena.hole_center(Match.attack_side(me.team)).distance_to(me.pos) < 18.0:
			found = m.time
			focus = me.pos
		if found >= 0.0 and m.time >= found + after:
			break
	if found < 0.0:
		print("SHOT none: no %s happened" % shot)
		quit(1)
		return
	var cam_pos := cam.global_position
	var cam_look := cam.focus
	var fov := cam.fov
	if pc != null:
		cam_pos = pc.global_position
		cam_look = cam_pos + pc.aim_dir() * 10.0
		fov = pc.fov
	elif flags.cam == "close":
		var sg := signf(focus.z) if absf(focus.z) > 1.0 else 1.0
		cam_pos = focus + Vector3(-11.0, 5.5, -sg * 7.0)
		cam_look = focus + Vector3(0, 1.5, 0)
	# glTF export writes a MultiMesh as one copy of its mesh at the origin (a stray box on the centre spot): bake the
	# crowd's instances into one real mesh, with their colours, so the stands are full in the render.
	for n in world.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		var mm := mmi.multimesh
		var src := mm.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
		var idxs: PackedInt32Array = src[Mesh.ARRAY_INDEX]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Headless the renderer is a dummy that hands back blank instances, so read the layout the arena kept.
		var xforms: Array = mmi.get_meta("xforms", [])
		var cols: Array = mmi.get_meta("colors", [])
		for i in xforms.size():
			var t: Transform3D = xforms[i]
			var c: Color = cols[i] if i < cols.size() else Color.WHITE
			for j in idxs:
				st.set_color(c)
				st.set_normal((t.basis * norms[j]).normalized())
				st.add_vertex(t * verts[j])
		if mmi.material_override:
			st.set_material(mmi.material_override)
		var baked := MeshInstance3D.new()
		baked.name = mmi.name + "_baked"
		baked.mesh = st.commit()
		baked.transform = mmi.transform
		mmi.get_parent().add_child(baked)
		mmi.get_parent().remove_child(mmi)
		mmi.free()
	if shot == "sandbox":
		_add_guides(world, m.athletes[who], guide)
	# What glTF can't carry: drop decals, labels and particles from the export.
	for n in world.find_children("*", "", true, false):
		if n is Decal or n is Label3D or n is CPUParticles3D or n is GPUParticles3D:
			n.get_parent().remove_child(n)
			n.free()
	# Nodes placed in world space (top_level: a blown-apart robot's pieces, effect rings) would get their parent's
	# transform a second time in glTF, which has no such flag: hang them straight off the world root where they are.
	for n in world.find_children("*", "Node3D", true, false):
		var n3 := n as Node3D
		if n3.top_level and n3.get_parent() != world and n3.is_visible_in_tree():
			var g := n3.global_transform
			n3.get_parent().remove_child(n3)
			world.add_child(n3)
			n3.top_level = false
			n3.global_transform = g
	var lights := []
	for n in world.find_children("*", "Light3D", true, false):
		var l := n as Light3D
		if not l.is_visible_in_tree():
			continue
		var d := {"pos": [l.global_position.x, l.global_position.y, l.global_position.z],
			"color": [l.light_color.r, l.light_color.g, l.light_color.b], "energy": l.light_energy}
		if l is DirectionalLight3D:
			var f := -l.global_basis.z
			d["type"] = "sun"
			d["dir"] = [f.x, f.y, f.z]
		elif l is SpotLight3D:
			var f := -l.global_basis.z
			d["type"] = "spot"
			d["dir"] = [f.x, f.y, f.z]
			d["range"] = (l as SpotLight3D).spot_range
			d["angle"] = (l as SpotLight3D).spot_angle
		else:
			d["type"] = "omni"
			d["range"] = (l as OmniLight3D).omni_range
		lights.append(d)
		l.get_parent().remove_child(l)
		l.free()
	var doc := GLTFDocument.new()
	doc.visibility_mode = GLTFDocument.VISIBILITY_MODE_EXCLUDE
	var state := GLTFState.new()
	var err := doc.append_from_scene(world, state)
	var name := "%s_%s" % [shot, flags.cam]
	var path := out.path_join(name + ".glb")
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	var info := {"cam_pos": [cam_pos.x, cam_pos.y, cam_pos.z], "cam_look": [cam_look.x, cam_look.y, cam_look.z],
		"fov": fov, "lights": lights, "time": m.time, "score": m.score}
	var aim := {}
	if pc != null:
		var me := m.athletes[who]
		me.intent.aim = pc.aim_dir()   # where its crosshair points (printed below, not drawn)
		me.intent.aim_from = cam_pos
		aim = m.aim_info(me)
		info["crosshair"] = [CrossHair.WHITE.r, CrossHair.WHITE.g, CrossHair.WHITE.b]
	var f := FileAccess.open(out.path_join(name + ".json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()
	print("SHOT %s at %.2f s -> %s err=%d" % [shot, m.time, path, err])
	if pc != null:
		var a := m.athletes[who]
		print("PLAYER CAM athlete %d (%s %s): at %s looking %s, yaw %.0f pitch %.0f deg, fov %.1f, %.2f m from its head, boom %.1f/%.1f, crosshair %s" % [
				who, Match.team_name(a.team), a.role, cam_pos, pc.aim_dir(), rad_to_deg(pc.yaw), rad_to_deg(pc.pitch), fov,
				cam_pos.distance_to(pc.head_point(a)), pc.boom_out(), pc.boom_full(), str(aim)])
		print("  (the aim info is for judging the framing only: the game shows a plain crosshair)")
	quit()
