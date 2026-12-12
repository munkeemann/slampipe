extends SceneTree
## Dev tool (headless, no window): builds just the arena (ArenaView: pitch, mounds, glass, the rooftop and the city
## round it, its environment and lights; no match, robots or ball) and exports it as one GLB plus a JSON per camera
## (camera, lights, the sky and fog), the format tools/render_shot.py renders in background Blender.
##   Godot_console --headless --path . --script res://tools/arena_shot.gd -- <out_dir> [--cams=overview,player,deck]
##       [--cam=name:px,py,pz:lx,ly,lz[:fov]] [--hide=RoofMasts,...]
## --hide leaves out the nodes with those names (the roof: RoofDeck, RoofMetal, RoofMasts, Helipad, StairHouse,
## Parapet, RoofLights, BillboardScreen; the city: CityNear0-7, CityFar0-7, Haze0, Haze1, Traffic). Before exporting
## it checks the mound meshes against Arena and prints CHECK lines: every face turned the way its normals point, the
## ramp on Arena's ground, nothing through the end glass, the cut face on it, and the floor plus the mounds'
## footprints covering the pitch exactly. Then STATS lines: what the arena draws (mesh nodes, MultiMesh instances,
## triangles, materials, lights) and the city alone (towers, meshes, triangles, how long it took to build).
## Writes <out_dir>/arena.glb and <out_dir>/<name>.json for each camera; render one with
##   blender -b --factory-startup --python tools/render_shot.py -- <out_dir>/arena.glb <out_dir>/<name>.json <out.png>
## The named cameras look at the +z (teal) end:
##   overview  high over the end: the U round the mound and the flat floor running to the glass beside it
##   player    from midfield at about a player's eye height, toward the mound
##   deck      close three-quarter view of the deck, the hole and the lip
##   cut       from just behind the end glass, off to the side: the mound's cut face at the glass
##   back      further back behind the end glass, out past the roof's end: the whole cut face, square on
##   flank     inside, low beside the mound where its ramp meets the end glass
##   broadcast where the broadcast camera rests (camera_rig.gd: 22 m up on the -x side): the whole pitch, both mounds
##   edge      from inside the near side glass, looking down over the roof's edge into the city
##   skyline   a player's eye height in the orange half, looking out over the near corner at the city's skyline

const CAMS := {
	# name: [position, look at, vertical fov]
	"overview": [Vector3(-9.0, 36.0, 15.0), Vector3(0.0, 0.0, 37.5), 50.0],
	"player": [Vector3(2.5, 2.3, 6.0), Vector3(0.0, 2.6, 41.7), 63.0],
	"deck": [Vector3(6.5, 7.2, 35.5), Vector3(0.0, 3.6, 41.9), 50.0],
	"cut": [Vector3(15.5, 5.5, 46.9), Vector3(0.0, 1.8, 44.4), 55.0],
	"back": [Vector3(14.0, 9.0, 58.0), Vector3(0.0, 2.0, 44.4), 45.0],
	"flank": [Vector3(15.0, 2.2, 41.5), Vector3(4.0, 1.6, 44.4), 63.0],
	"broadcast": [Vector3(-50.0, 22.0, 0.0), Vector3(0.0, 1.5, 0.0), 40.0],
	"edge": [Vector3(-20.0, 4.0, 8.0), Vector3(-160.0, -110.0, 40.0), 60.0],
	"skyline": [Vector3(0.0, 2.3, -20.0), Vector3(-60.0, 4.0, 60.0), 63.0],
}


func _v3(s: String) -> Vector3:
	var p := s.split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2]))


## Triangles of a mesh's first surface as flat lists of positions and normals (SurfaceTool meshes are unindexed).
func _tris(mi: MeshInstance3D) -> Array:
	var arr := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx = arr[Mesh.ARRAY_INDEX]
	if idx != null and (idx as PackedInt32Array).size() > 0:
		var vv := PackedVector3Array()
		var nn := PackedVector3Array()
		for i in idx:
			vv.append(v[i])
			nn.append(n[i])
		return [vv, nn]
	return [v, n]


func _check(arena: ArenaView) -> bool:
	var ok := true
	var B := Arena.BACK_Z
	var W := Arena.HALF_WID
	var floor_area := 0.0
	for nm in ["Ramp", "Stripes", "Deck", "LipTrim", "FootTrim", "CutFace", "FloorPlus", "FloorMinus"]:
		for n in arena.find_children(nm, "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var t := _tris(mi)
			var v: PackedVector3Array = t[0]
			var nr: PackedVector3Array = t[1]
			var flipped := 0
			var off_ground := 0.0
			var past_glass := 0.0
			var off_glass := 0.0
			for i in range(0, v.size(), 3):
				# Godot's front faces wind clockwise: seen from the front, a -> b -> c turns clockwise.
				var front := (v[i + 2] - v[i]).cross(v[i + 1] - v[i])
				if front.dot(nr[i] + nr[i + 1] + nr[i + 2]) <= 0.0:
					flipped += 1
				if nm.begins_with("Floor"):
					floor_area += front.length() * 0.5
			for i in v.size():
				past_glass = maxf(past_glass, absf(v[i].z) - B)
				if nm == "Ramp":
					off_ground = maxf(off_ground, absf(v[i].y - Arena.ground_y(v[i].x, v[i].z)))
				if nm == "CutFace":
					off_glass = maxf(off_glass, absf(absf(v[i].z) - B))
			var good := flipped == 0 and past_glass < 1e-4 and off_ground < 1e-3 and off_glass < 1e-4
			ok = ok and good
			print("CHECK %s %-10s %5d tris, %d facing the wrong way, %.5f m past the glass%s%s" % [
					"ok  " if good else "FAIL", "%s/%s" % [mi.get_parent().name, nm], v.size() / 3, flipped, maxf(past_glass, 0.0),
					", %.5f m off the ground" % off_ground if nm == "Ramp" else "",
					", %.5f m off the glass plane" % off_glass if nm == "CutFace" else ""])
	# Floor + footprints = the pitch. A footprint is the foot's circle less the slice of it behind the glass.
	var R := Arena.FOOT_R
	var g := B - Arena.HOLE_Q
	var foot := PI * R * R - (R * R * acos(g / R) - g * sqrt(R * R - g * g))
	var want := 2.0 * W * 2.0 * B - 2.0 * foot
	var good := absf(floor_area - want) < 0.05
	ok = ok and good
	print("CHECK %s floor %.2f m2 + two footprints of %.2f m2 = %.2f, pitch %.2f m2" % ["ok  " if good else "FAIL",
			floor_area, foot, floor_area + 2.0 * foot, 2.0 * W * 2.0 * B])
	return ok


## Triangles in a mesh (all surfaces).
func _mesh_tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var idx = arr[Mesh.ARRAY_INDEX]
		if idx != null and (idx as PackedInt32Array).size() > 0:
			n += (idx as PackedInt32Array).size() / 3
		else:
			n += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


## What the arena costs to draw: mesh nodes, MultiMesh instances, triangles, distinct materials, lights. Printed as a
## STATS line (before the export bakes anything).
func _stats(arena: Node) -> void:
	var meshes := 0
	var mm_nodes := 0
	var instances := 0
	var tris := 0
	var mats := {}
	for n in arena.find_children("*", "GeometryInstance3D", true, false):
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			meshes += 1
			tris += _mesh_tris(mi.mesh)
			if mi.material_override:
				mats[mi.material_override] = true
			else:
				for s in mi.mesh.get_surface_count():
					var m := mi.mesh.surface_get_material(s)
					if m:
						mats[m] = true
		elif n is MultiMeshInstance3D:
			var mmi := n as MultiMeshInstance3D
			mm_nodes += 1
			instances += mmi.multimesh.instance_count
			tris += mmi.multimesh.instance_count * _mesh_tris(mmi.multimesh.mesh)
			if mmi.material_override:
				mats[mmi.material_override] = true
	var lights := arena.find_children("*", "Light3D", true, false)
	var spots := 0
	var omnis := 0
	for l in lights:
		if l is SpotLight3D:
			spots += 1
		elif l is OmniLight3D:
			omnis += 1
	print("STATS %d mesh nodes, %d MultiMesh nodes with %d instances, %d triangles, %d materials, %d lights (%d spot, %d omni)" % [
			meshes, mm_nodes, instances, tris, mats.size(), lights.size(), spots, omnis])
	var city := arena.get_node_or_null("Skyline") as Skyline
	if city != null:
		var ctris := 0
		for n in city.find_children("*", "MeshInstance3D", true, false):
			ctris += _mesh_tris((n as MeshInstance3D).mesh)
		print("STATS city: %d towers, %d mesh nodes, %d triangles, built in %.0f ms" % [city.towers,
				city.find_children("*", "MeshInstance3D", true, false).size(), ctris, city.build_ms])


func _init() -> void:
	await process_frame
	var out := "user://shots"
	var names := ["overview", "player", "deck", "cut"]
	var cams := CAMS.duplicate()
	var hide: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hide="):
			hide = Array(a.substr(7).split(","))
		elif a.begins_with("--cams="):
			names = Array(a.substr(7).split(","))
		elif a.begins_with("--cam="):
			var p := a.substr(6).split(":")
			cams[p[0]] = [_v3(p[1]), _v3(p[2]), float(p[3]) if p.size() > 3 else 50.0]
			if not names.has(p[0]):
				names.append(p[0])
		elif not a.begins_with("--"):
			out = a
	DirAccess.make_dir_recursive_absolute(out)
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var arena := ArenaView.new()
	world.add_child(arena)
	await process_frame
	var checked := _check(arena)
	print("CHECKS %s" % ("ALL PASS" if checked else "FAILED"))
	_stats(arena)
	for nm in hide:
		for n in world.find_children(nm, "", true, false):
			n.get_parent().remove_child(n)
			n.free()
	# glTF export writes a MultiMesh as one copy of its mesh at the origin: bake any into one real mesh, with its colours
	# (as tools/scene_shot.gd does; headless the instances can't be read back, so it uses the layout kept on it). The
	# arena has none now.
	for n in world.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		var src := mmi.multimesh.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = src[Mesh.ARRAY_NORMAL]
		var idxs: PackedInt32Array = src[Mesh.ARRAY_INDEX]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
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
	var env := ArenaView.shot_info(world)
	var lights := []
	for n in world.find_children("*", "Light3D", true, false):
		var l := n as Light3D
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
	var path := out.path_join("arena.glb")
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	print("ARENA -> %s err=%d" % [path, err])
	for nm in names:
		if not cams.has(nm):
			print("CAM %s: no such camera" % nm)
			continue
		var c: Array = cams[nm]
		var p: Vector3 = c[0]
		var look: Vector3 = c[1]
		var info := {"cam_pos": [p.x, p.y, p.z], "cam_look": [look.x, look.y, look.z], "fov": c[2], "lights": lights,
			"env": env}
		var f := FileAccess.open(out.path_join(nm + ".json"), FileAccess.WRITE)
		f.store_string(JSON.stringify(info))
		f.close()
		print("CAM %s -> %s" % [nm, out.path_join(nm + ".json")])
	quit(0 if err == OK and checked else 1)
