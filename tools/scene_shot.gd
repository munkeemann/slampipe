extends SceneTree
## Dev tool (headless, no window): plays a bot match up to a moment, poses the views there and exports the scene as
## a GLB plus a JSON (camera, lights) for tools/render_shot.py to render in background Blender.
##   Godot_console --headless --path . --script res://tools/scene_shot.gd -- <out_dir> [--shot=dunk|hit|slam|play]
##       [--seed=3] [--cam=game|close] [--after=0.2]
## dunk: the first dunk, partway through. hit: just after the first hard hit (bits in the air). slam: a crusher's
## ground pound. play: --after seconds into the match.

const DT := 1.0 / 60.0


func _init() -> void:
	await process_frame
	var out := "user://shots"
	var flags := {"shot": "dunk", "seed": "3", "cam": "game", "after": "0.2"}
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
	await process_frame
	var shot: String = flags.shot
	var after := float(flags.after)
	var found := -1.0
	var focus := Vector3.ZERO
	var ticks := 0
	while ticks < int(300.0 / DT):
		for b in bots:
			b.update(DT)
		m.step(DT)
		ticks += 1
		for i in views.size():
			views[i].sync(m.athletes[i], 1.0, DT)
		ballv.sync(m.ball, 1.0, DT)
		cam.follow(m.ball.pos, DT)
		for e in m.take_events():
			if found >= 0.0:
				continue
			var hit: bool = e.type == "hit" and e.hard
			if (shot == "dunk" and e.type == "dunk_start") or (shot == "hit" and hit and not e.get("slam", false)) \
					or (shot == "slam" and hit and e.get("slam", false)):
				found = m.time
				var who: int = e.get("who", e.get("on", 0))
				focus = m.athletes[who].pos
		if shot == "play" and m.time >= after:
			found = m.time
			focus = m.ball.pos
			break
		if found >= 0.0 and m.time >= found + after:
			break
	if found < 0.0:
		print("SHOT none: no %s happened" % shot)
		quit(1)
		return
	var cam_pos := cam.global_position
	var cam_look := cam.focus
	if flags.cam == "close":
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
	# What glTF can't carry: drop decals, labels and particles from the export.
	for n in world.find_children("*", "", true, false):
		if n is Decal or n is Label3D or n is CPUParticles3D or n is GPUParticles3D:
			n.get_parent().remove_child(n)
			n.free()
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
		"fov": cam.fov, "lights": lights, "time": m.time, "score": m.score}
	var f := FileAccess.open(out.path_join(name + ".json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(info))
	f.close()
	print("SHOT %s at %.2f s -> %s err=%d" % [shot, m.time, path, err])
	quit()
