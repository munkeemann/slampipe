class_name ArenaView
extends Node3D
## Builds the arena's look from Arena's numbers: pitch and lines, the two curved ramps, the decks with their holes
## and rims, glass, bleachers with a crowd, lights and sky. Night stadium with neon trim in team colours: each end
## is the colour of the team that defends it (orange defends -z, teal +z).

const ORANGE := Color(1.0, 0.48, 0.1)
const TEAL := Color(0.1, 0.78, 0.78)
const ARC_STEPS := 28

var _mats := {}


static func team_color(team: int) -> Color:
	return ORANGE if team == 0 else TEAL


func _ready() -> void:
	_environment()
	_pitch()
	for side in [-1, 1]:
		_end(side)
	_glass()
	_stands()


func _mat(key: String, color: Color, emit: float = 0.0, rough: float = 0.8, metal: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emit
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = m
	return m


func _box(size: Vector3, at: Vector3, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.5, 0.65)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -30, 0)
	sun.light_energy = 1.1
	sun.light_color = Color(0.92, 0.95, 1.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)
	# Floodlights: four high over each side's stands (above the broadcast camera, so they stay out of its shot), each
	# aimed a little across and out toward its end, so the far side, the corners and the decks are lit as well as the
	# middle.
	var lamp_x := Arena.HALF_WID + 10.0
	var lamp_y := 32.0
	var lamp_z := [-Arena.BACK_Z * 0.75, -Arena.BACK_Z * 0.25, Arena.BACK_Z * 0.25, Arena.BACK_Z * 0.75]
	for z in lamp_z:
		for x in [-1.0, 1.0]:
			var spot := SpotLight3D.new()
			spot.position = Vector3(x * lamp_x, lamp_y, z)
			spot.look_at_from_position(spot.position, Vector3(-x * 4.0, 0, z * 1.15))
			spot.spot_range = 75.0
			spot.spot_angle = 40.0
			spot.light_energy = 5.0
			spot.light_color = Color(1.0, 0.97, 0.9)
			add_child(spot)
			var lamp := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.9
			sm.height = 1.8
			lamp.mesh = sm
			lamp.material_override = _mat("lamp", Color(1.0, 0.97, 0.85), 6.0)
			lamp.position = spot.position
			# A floating lamp would drop a sun shadow on the pitch. (The name tells tools/render_shot.py the same.)
			lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			lamp.name = "Floodlamp%d" % get_child_count()
			add_child(lamp)


func _pitch() -> void:
	var W := Arena.HALF_WID
	var L := Arena.HALF_LEN
	_box(Vector3(W * 2.0, 0.4, L * 2.0), Vector3(0, -0.2, 0), _mat("floor", Color(0.13, 0.15, 0.2), 0.0, 0.6))
	# Halves tinted faintly by who defends them.
	_box(Vector3(W * 2.0 - 0.2, 0.01, L - 0.1), Vector3(0, 0.005, -L * 0.5), _mat("half0", ORANGE.darkened(0.82), 0.0, 0.6))
	_box(Vector3(W * 2.0 - 0.2, 0.01, L - 0.1), Vector3(0, 0.005, L * 0.5), _mat("half1", TEAL.darkened(0.82), 0.0, 0.6))
	var line := _mat("line", Color(0.85, 0.9, 1.0), 1.2)
	_box(Vector3(W * 2.0, 0.02, 0.15), Vector3(0, 0.02, 0), line)
	for x in [-W + 0.1, W - 0.1]:
		_box(Vector3(0.15, 0.02, L * 2.0), Vector3(x, 0.02, 0), line)
	var circle := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 4.4
	tm.outer_radius = 4.6
	circle.mesh = tm
	circle.scale = Vector3(1, 0.05, 1)
	circle.position = Vector3(0, 0.02, 0)
	circle.material_override = line
	add_child(circle)


## Ramp, deck with its hole and rim, and the solid block under them, for one end.
func _end(side: int) -> void:
	var team := 1 if side == 1 else 0      # the team that defends this end
	var col := team_color(team)
	var root := Node3D.new()
	root.name = "End%s" % ("Plus" if side > 0 else "Minus")
	add_child(root)
	var surface := _mat("ramp%d" % team, Color(0.22, 0.24, 0.3).lerp(col, 0.12), 0.0, 0.45, 0.2)
	var trim := _mat("trim%d" % team, col, 3.0)
	var W := Arena.HALF_WID
	# Ramp surface: a strip across the width following the arc.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ARC_STEPS:
		var u0 := Arena.HALF_LEN + Arena.RAMP_R * Arena.RAMP_MAX * float(i) / ARC_STEPS
		var u1 := Arena.HALF_LEN + Arena.RAMP_R * Arena.RAMP_MAX * float(i + 1) / ARC_STEPS
		var a0 := Arena.surface_point(-W, side * u0)
		var b0 := Arena.surface_point(W, side * u0)
		var a1 := Arena.surface_point(-W, side * u1)
		var b1 := Arena.surface_point(W, side * u1)
		var n0 := Arena.surface_normal(side * u0)
		var n1 := Arena.surface_normal(side * u1)
		_quad(st, a0, b0, b1, a1, n0, n0, n1, n1, side)
	st.generate_tangents()
	var ramp := MeshInstance3D.new()
	ramp.mesh = st.commit()
	ramp.material_override = surface
	root.add_child(ramp)
	# Stripes up the ramp so its curve reads, spread across its width.
	for x in [-W * 0.72, -W * 0.36, 0.0, W * 0.36, W * 0.72]:
		var sst := SurfaceTool.new()
		sst.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in ARC_STEPS:
			var u0 := Arena.HALF_LEN + Arena.RAMP_R * Arena.RAMP_MAX * float(i) / ARC_STEPS
			var u1 := Arena.HALF_LEN + Arena.RAMP_R * Arena.RAMP_MAX * float(i + 1) / ARC_STEPS
			var n0 := Arena.surface_normal(side * u0)
			var n1 := Arena.surface_normal(side * u1)
			var a0 := Arena.surface_point(x - 0.12, side * u0) + n0 * 0.02
			var b0 := Arena.surface_point(x + 0.12, side * u0) + n0 * 0.02
			var a1 := Arena.surface_point(x - 0.12, side * u1) + n1 * 0.02
			var b1 := Arena.surface_point(x + 0.12, side * u1) + n1 * 0.02
			_quad(sst, a0, b0, b1, a1, n0, n0, n1, n1, side)
		var stripe := MeshInstance3D.new()
		stripe.mesh = sst.commit()
		stripe.material_override = _mat("stripe%d" % team, col.darkened(0.2), 1.2)
		root.add_child(stripe)
	# Neon line along the lip, and where the ramp meets the pitch.
	var lip := Arena.surface_point(0, side * Arena.U_LIP)
	_box(Vector3(W * 2.0, 0.12, 0.25), lip + Vector3(0, 0.03, 0), trim, root)
	_box(Vector3(W * 2.0, 0.03, 0.2), Vector3(0, 0.02, side * Arena.HALF_LEN), trim, root)
	# Deck top with a round hole: fan of quads between the hole's edge and the deck's outline.
	_deck(root, side, surface)
	# The block under the ramp and deck: side faces plus a back face.
	_block_sides(root, side)
	# Rim round the hole, glowing; the shaft below it dark with a glowing floor so the hole reads from far off.
	var c := Arena.hole_center(side)
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = Arena.HOLE_R - Arena.RIM_TUBE
	tm.outer_radius = Arena.HOLE_R + Arena.RIM_TUBE
	tm.rings = 48
	rim.mesh = tm
	rim.position = c + Vector3(0, Arena.RIM_TUBE, 0)
	rim.material_override = _mat("rim%d" % team, col, 4.0, 0.3, 0.6)
	root.add_child(rim)
	var shaft := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = Arena.HOLE_R
	cm.bottom_radius = Arena.HOLE_R * 0.8
	cm.height = 2.0
	cm.cap_top = false
	shaft.mesh = cm
	shaft.position = c + Vector3(0, -1.0, 0)
	var shaft_mat := _mat("shaft", Color(0.02, 0.02, 0.03), 0.0, 1.0)
	shaft_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shaft.material_override = shaft_mat
	root.add_child(shaft)
	var glow := MeshInstance3D.new()
	var gm := CylinderMesh.new()
	gm.top_radius = Arena.HOLE_R * 0.78
	gm.bottom_radius = Arena.HOLE_R * 0.78
	gm.height = 0.05
	glow.mesh = gm
	glow.position = c + Vector3(0, -1.9, 0)
	glow.material_override = _mat("holeglow%d" % team, col, 5.0)
	root.add_child(glow)
	var light := OmniLight3D.new()
	light.position = c + Vector3(0, 0.6, 0)
	light.light_color = col
	light.light_energy = 2.0
	light.omni_range = 5.0
	root.add_child(light)
	# A faint column of light rising out of the hole, so you can see where to aim from the far end.
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = Arena.HOLE_R * 0.95
	bm.bottom_radius = Arena.HOLE_R * 0.95
	bm.height = 7.0
	bm.cap_top = false
	bm.cap_bottom = false
	beam.mesh = bm
	beam.position = c + Vector3(0, 3.5, 0)
	var beam_mat := _mat("beam%d" % team, col, 1.5, 1.0, 0.0, 0.1)
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam.material_override = beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
		nd: Vector3, side: int) -> void:
	# Wind so the face points along its normals whichever end it is on.
	var tri := [[a, na], [b, nb], [c, nc], [a, na], [c, nc], [d, nd]]
	var face := (b - a).cross(c - a)
	if face.dot(na) > 0.0:
		tri = [[a, na], [c, nc], [b, nb], [a, na], [d, nd], [c, nc]]
	for v in tri:
		st.set_normal(v[1])
		st.set_uv(Vector2(v[0].x * 0.25, v[0].z * 0.25))
		st.add_vertex(v[0])


func _deck(root: Node3D, side: int, mat: Material) -> void:
	var W := Arena.HALF_WID
	var c := Arena.hole_center(side)
	var z0 := Arena.LIP_Z * side
	var z1 := Arena.BACK_Z * side
	var zmin := minf(z0, z1)
	var zmax := maxf(z0, z1)
	# Angles to march round: evenly spaced plus the four corners, so the outline hits them.
	var angles: Array[float] = []
	var n := 64
	for i in n:
		angles.append(TAU * i / n)
	for corner in [Vector2(-W, zmin), Vector2(W, zmin), Vector2(-W, zmax), Vector2(W, zmax)]:
		var a := atan2(corner.y - c.z, corner.x - c.x)
		angles.append(fposmod(a, TAU))
	angles.sort()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y := Arena.RAMP_H
	for i in angles.size():
		var a0: float = angles[i]
		var a1: float = angles[(i + 1) % angles.size()]
		if i == angles.size() - 1:
			a1 += TAU
		if a1 - a0 < 0.00001:
			continue
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var in0 := Vector3(c.x + d0.x * Arena.HOLE_R, y, c.z + d0.y * Arena.HOLE_R)
		var in1 := Vector3(c.x + d1.x * Arena.HOLE_R, y, c.z + d1.y * Arena.HOLE_R)
		var o0 := _rect_hit(Vector2(c.x, c.z), d0, -W, W, zmin, zmax)
		var o1 := _rect_hit(Vector2(c.x, c.z), d1, -W, W, zmin, zmax)
		var out0 := Vector3(o0.x, y, o0.y)
		var out1 := Vector3(o1.x, y, o1.y)
		_quad(st, in0, in1, out1, out0, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, side)
	var deck := MeshInstance3D.new()
	deck.mesh = st.commit()
	deck.material_override = mat
	root.add_child(deck)


## Where a ray from p along d leaves the rectangle.
static func _rect_hit(p: Vector2, d: Vector2, x0: float, x1: float, z0: float, z1: float) -> Vector2:
	var t := INF
	if d.x > 0.00001:
		t = minf(t, (x1 - p.x) / d.x)
	elif d.x < -0.00001:
		t = minf(t, (x0 - p.x) / d.x)
	if d.y > 0.00001:
		t = minf(t, (z1 - p.y) / d.y)
	elif d.y < -0.00001:
		t = minf(t, (z0 - p.y) / d.y)
	return p + d * t


func _block_sides(root: Node3D, side: int) -> void:
	var W := Arena.HALF_WID
	var mat := _mat("block", Color(0.08, 0.09, 0.12), 0.0, 0.9)
	# Profile from the bottom of the ramp, up the arc, along the deck; fill down to the ground on both side faces.
	var prof: Array[Vector2] = []
	for i in ARC_STEPS + 1:
		var u := Arena.HALF_LEN + Arena.RAMP_R * Arena.RAMP_MAX * float(i) / ARC_STEPS
		var p := Arena.surface_point(0, side * u)
		prof.append(Vector2(p.z, p.y))
	prof.append(Vector2(side * Arena.BACK_Z, Arena.RAMP_H))
	for x in [-W - 0.02, W + 0.02]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var nrm := Vector3(signf(x), 0, 0)
		for i in prof.size() - 1:
			var a := Vector3(x, prof[i].y, prof[i].x)
			var b := Vector3(x, prof[i + 1].y, prof[i + 1].x)
			var a0 := Vector3(x, 0, prof[i].x)
			var b0 := Vector3(x, 0, prof[i + 1].x)
			_quad(st, a0, b0, b, a, nrm, nrm, nrm, nrm, side)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		root.add_child(mi)
	# Back face under the deck, and the stand behind it.
	_box(Vector3(W * 2.0, Arena.RAMP_H, 0.3), Vector3(0, Arena.RAMP_H * 0.5, side * (Arena.BACK_Z + 0.15)), mat, root)
	_box(Vector3(W * 2.0 + 8.0, 12.0, 6.0), Vector3(0, 6.0, side * (Arena.BACK_Z + 6.0)), _mat("stand", Color(0.06, 0.07, 0.1)), root)


func _glass() -> void:
	var glass := _mat("glass", Color(0.6, 0.8, 1.0), 0.0, 0.05, 0.0, 0.07)
	var rail := _mat("rail", Color(0.75, 0.85, 1.0), 1.5)
	var W := Arena.HALF_WID
	var B := Arena.BACK_Z
	var top := Arena.GLASS_TOP
	# Side and back panes run on to each other's outer faces, so the corners close.
	for x in [-W - 0.1, W + 0.1]:
		_box(Vector3(0.08, top, B * 2.0 + 0.28), Vector3(x, top * 0.5, 0), glass)
		_box(Vector3(0.18, 0.18, B * 2.0 + 0.28), Vector3(x, top, 0), rail)
		_box(Vector3(0.14, 0.14, B * 2.0 + 0.28), Vector3(x, 1.2, 0), rail)
	for z in [-B - 0.1, B + 0.1]:
		_box(Vector3(W * 2.0 + 0.28, top - Arena.RAMP_H, 0.08), Vector3(0, (top + Arena.RAMP_H) * 0.5, z), glass)
		_box(Vector3(W * 2.0 + 0.28, 0.18, 0.18), Vector3(0, top, z), rail)


func _stands() -> void:
	# Bleachers along both long sides, with a crowd of little coloured blocks.
	var step_mat := _mat("bleacher", Color(0.1, 0.11, 0.15))
	var rows := 12
	var crowd := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.8, 0.45)
	mm.mesh = bm
	var per_row := int(Arena.BACK_Z * 2.0 / 1.1)   # about one per 1.1 m of row, whatever the length
	mm.instance_count = rows * per_row * 2
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var idx := 0
	var xforms: Array[Transform3D] = []   # kept on the node for tools: a headless renderer can't read instances back
	var cols: Array[Color] = []
	for s in [-1.0, 1.0]:
		for r in rows:
			var x: float = s * (Arena.HALF_WID + 3.0 + r * 1.3)
			var y := r * 0.9
			_box(Vector3(1.3, 0.9, Arena.BACK_Z * 2.0 + 6.0), Vector3(x, y, 0), step_mat)
			for k in per_row:
				var z := lerpf(-Arena.BACK_Z, Arena.BACK_Z, (k + rng.randf_range(0.1, 0.9)) / per_row)
				var sc := rng.randf_range(0.85, 1.15)
				# Standing on the step (its top is y + 0.45), not hovering over it.
				var t := Transform3D(Basis().scaled(Vector3.ONE * sc), Vector3(x, y + 0.45 + 0.4 * sc, z))
				mm.set_instance_transform(idx, t)
				var roll := rng.randf()
				var col := ORANGE if roll < 0.35 else (TEAL if roll < 0.7 else Color.from_hsv(rng.randf(), 0.2, rng.randf_range(0.3, 0.8)))
				col = col.darkened(rng.randf_range(0.1, 0.5))
				mm.set_instance_color(idx, col)
				xforms.append(t)
				cols.append(col)
				idx += 1
	crowd.multimesh = mm
	crowd.set_meta("xforms", xforms)
	crowd.set_meta("colors", cols)
	var cmat := StandardMaterial3D.new()
	cmat.vertex_color_use_as_albedo = true
	cmat.roughness = 0.9
	crowd.material_override = cmat
	add_child(crowd)
	var ground := _box(Vector3(200, 0.2, 200), Vector3(0, -0.6, 0), _mat("outside", Color(0.04, 0.045, 0.06)))
	ground.name = "Outside"
