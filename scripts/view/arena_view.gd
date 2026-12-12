class_name ArenaView
extends Node3D
## Builds the arena's look from Arena's numbers: the pitch and its lines, running right up to the glass; at each end a
## round mound (a curved ramp rising on every side to a small deck with the hole, its rim and glow) that the end glass
## cuts off at the back; the glass, lights and sky. Neon trim in team colours: each end is the colour of the team that
## defends it (orange defends -z, teal +z). The pitch stands on the roof of a skyscraper at night (Rooftop: the deck,
## the parapet, masts, helipad, billboard, machinery) high over a cyberpunk city (Skyline), under a night sky
## (SKY, a panorama) with fog that thickens with depth below the roof, so the city reads as far below.
##
## A mound is a surface of revolution round its hole's vertical axis. Its rings are laid out by s, from -1 on the
## glass at one side, round the front (s = 0, straight out toward the pitch), to 1 on the glass at the other, so every
## ring ends exactly on the glass and the cut there is clean.

const ORANGE := Color(1.0, 0.48, 0.1)
const TEAL := Color(0.1, 0.78, 0.78)
const ARC_STEPS := 28                # rings up the ramp's curve, foot to lip
const AROUND := 160                  # steps round a mound, glass to glass
const STRIPE_DEG := [0.0, -33.0, 33.0, -66.0, 66.0, -99.0, 99.0]   # lane stripes up the ramp: 0 is straight at the pitch
const STRIPE_W := 0.24
const FOOT_TRIM := 0.2               # width of the neon line round the mound's foot
const LIP_IN := 0.12                 # the neon bar round the lip: this far in over the deck (clear of the rim)...
const LIP_OUT := 0.02                # ...this far out over the ramp...
const LIP_DOWN := 0.05               # ...and from this far under the deck to...
const LIP_UP := 0.09                 # ...this far over it
const PAINT_LINE := 0.2              # width of the line round the paint's edge
const JET_DUNK_R := 12.0             # the faint outer ring: how far out a Vector can start a jet dunk (tools/dunk_reach.gd)
const JET_DASHES := 72               # its dashes, glass to glass

# The night: the sky panorama (tools/make_arena_textures.py) and the fog. The fog is thin across the roof (the pitch
# keeps its colours) and thickens below FOG_HEIGHT, so the streets far down melt into a violet haze. FOG_COLOR is
# the sky's colour under the horizon (make_arena_textures.FOG), so the far city fades into the sky with no seam.
const SKY := "res://assets/arena/sky.jpg"
const FOG_COLOR := Color8(52, 36, 80)
const FOG_DENSITY := 0.00025
const FOG_HEIGHT := -35.0
const FOG_HEIGHT_DENSITY := 0.009
const VIEW_FAR := 6000.0             # the cameras' far plane: out to the landmarks on the horizon

var _mats := {}
var rooftop: Rooftop
var skyline: Skyline


static func team_color(team: int) -> Color:
	return ORANGE if team == 0 else TEAL


func _ready() -> void:
	_environment()
	_pitch()
	for side in [-1, 1]:
		_end(side)
	_glass()
	rooftop = Rooftop.new()
	rooftop.name = "Rooftop"
	add_child(rooftop)
	rooftop.build(_mats["glass"])
	skyline = Skyline.new()
	skyline.name = "Skyline"
	add_child(skyline)
	skyline.build(Rooftop.footprint(), Rooftop.ROOF_Y)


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


## Gives a mesh its material both ways: as the node's override (what the game draws) and on the mesh itself (what a
## glTF export carries, for tools/render_shot.py).
static func _put(mi: MeshInstance3D, mat: Material) -> void:
	mi.material_override = mat
	if mi.mesh is PrimitiveMesh:
		(mi.mesh as PrimitiveMesh).material = mat
	elif mi.mesh != null:
		for i in mi.mesh.get_surface_count():
			mi.mesh.surface_set_material(i, mat)


func _mesh(mesh: Mesh, mat: Material, parent: Node3D, node_name: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if node_name != "":
		mi.name = node_name
	_put(mi, mat)
	parent.add_child(mi)
	return mi


func _box(size: Vector3, at: Vector3, mat: Material, parent: Node3D = self) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := _mesh(bm, mat, parent)
	mi.position = at
	return mi


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.08)
	var pano := Skyline.tex("sky.jpg", false)
	if pano != null:
		var sky_mat := PanoramaSkyMaterial.new()
		sky_mat.panorama = pano
		var sky := Sky.new()
		sky.sky_material = sky_mat
		sky.radiance_size = Sky.RADIANCE_SIZE_64
		env.sky = sky
		env.background_mode = Environment.BG_SKY
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = FOG_COLOR
	env.fog_light_energy = 1.0
	env.fog_density = FOG_DENSITY
	env.fog_sky_affect = 0.0
	env.fog_height = FOG_HEIGHT
	env.fog_height_density = FOG_HEIGHT_DENSITY
	env.fog_aerial_perspective = 0.0
	env.fog_sun_scatter = 0.0
	# The ambient light is the old stadium's, so the pitch and the robots look as they did.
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
	# Floodlights: four high over each side (above the broadcast camera, so they stay out of its shot), each aimed a
	# little across and out toward its end, so the far side, the corners and the decks are lit as well as the middle.
	# Unseen: the light masts' heads (Rooftop) are what you see.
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


# --- Mound geometry -------------------------------------------------------------------------------------------------


## How far behind the hole's centre the end glass stands.
static func _gap() -> float:
	return Arena.BACK_Z - Arena.HOLE_Q


## How far round from the front (radians) the circle of radius r round a hole reaches before the end glass cuts it
## (PI if the glass misses it).
static func _reach(r: float) -> float:
	var g := _gap()
	if r <= g:
		return PI
	return acos(-g / r)


## Half the width of the cut the end glass makes through the circle of radius r round a hole.
static func _glass_x(r: float) -> float:
	var g := _gap()
	return sqrt(maxf(r * r - g * g, 0.0))


## The floor-level point r from the hole at one end, at angle a round from straight out toward the pitch.
static func _round_a(side: int, r: float, a: float) -> Vector3:
	var c := Arena.hole_center(side)
	return Vector3(c.x + r * sin(a), 0.0, c.z - side * r * cos(a))


## The floor-level point r from the hole at one end, s of the way round (see the top): s = -1 and 1 are on the glass.
static func _round(side: int, r: float, s: float) -> Vector3:
	var p := _round_a(side, r, s * _reach(r))
	if absf(s) >= 1.0 and r > _gap():
		p.z = side * Arena.BACK_Z   # exactly on the glass
	return p


## The same point on the ground.
static func _on_ground(side: int, r: float, s: float) -> Vector3:
	var p := _round(side, r, s)
	p.y = Arena.ground_y(p.x, p.z)
	return p


static func _s(j: int) -> float:
	return -1.0 + 2.0 * float(j) / AROUND


## Radius of ring k up the ramp: 0 is the foot, ARC_STEPS the lip, evenly spaced along the curve.
static func _ring_r(k: int) -> float:
	if k <= 0:
		return Arena.FOOT_R
	if k >= ARC_STEPS:
		return Arena.DECK_R
	return Arena.FOOT_R - Arena.RAMP_R * sin(Arena.RAMP_MAX * float(k) / ARC_STEPS)


## The ramp's normal at (x, z) on it, r from the hole: Arena's, taken a hair down the ramp at the lip (where Arena
## already counts the deck, flat).
static func _ramp_normal(x: float, z: float, r: float) -> Vector3:
	var side := Arena.side_of(z)
	var c := Arena.hole_center(side)
	var lo := Arena.DECK_R + 0.002
	if r < lo:
		var d := Vector2(x - c.x, z - c.z)
		d = d.normalized() * lo if d.length() > 1e-6 else Vector2(0, -side * lo)
		x = c.x + d.x
		z = c.z + d.y
	return Arena.ground_normal(x, z)


# --- Building -------------------------------------------------------------------------------------------------------


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	var face := (b - a).cross(c - a)
	if face.length_squared() < 1e-14:
		return
	# Godot's front faces wind clockwise: wind so the face points along its normals.
	var tri := [[a, na], [b, nb], [c, nc]]
	if face.dot(na + nb + nc) > 0.0:
		tri = [[a, na], [c, nc], [b, nb]]
	for v in tri:
		st.set_normal(v[1])
		st.set_uv(Vector2(v[0].x * 0.25, v[0].z * 0.25))
		st.add_vertex(v[0])


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
		nd: Vector3) -> void:
	_tri(st, a, b, c, na, nb, nc)
	_tri(st, a, c, d, na, nc, nd)


func _pitch() -> void:
	var W := Arena.HALF_WID
	var B := Arena.BACK_Z
	# A slab under it all, its top a hair under the floor's so the two never fight.
	_box(Vector3(W * 2.0, 0.4, B * 2.0), Vector3(0, -0.21, 0), _mat("floor", Color(0.13, 0.15, 0.2), 0.0, 0.6))
	# The floor, in halves tinted faintly by who defends them, each running to the end glass round its mound's foot.
	for side in [-1, 1]:
		var team := 1 if side == 1 else 0
		_floor_half(side, _mat("half%d" % team, team_color(team).darkened(0.82), 0.0, 0.6))
	var line := _mat("line", Color(0.85, 0.9, 1.0), 1.2)
	_box(Vector3(W * 2.0, 0.02, 0.15), Vector3(0, 0.02, 0), line)
	for x in [-W + 0.1, W - 0.1]:
		_box(Vector3(0.15, 0.02, B * 2.0), Vector3(x, 0.02, 0), line)
	# Along the foot of each end glass, from the side line to the mound's foot.
	var x0 := _glass_x(Arena.FOOT_R + FOOT_TRIM * 0.5)
	for side in [-1, 1]:
		for sx in [-1.0, 1.0]:
			_box(Vector3(W - x0, 0.02, 0.15), Vector3(sx * (W + x0) * 0.5, 0.02, side * (B - 0.075)), line)
	var tm := TorusMesh.new()
	tm.inner_radius = 4.4
	tm.outer_radius = 4.6
	var circle := _mesh(tm, line, self)
	circle.scale = Vector3(1, 0.05, 1)
	circle.position = Vector3(0, 0.02, 0)


## One half of the floor: the pitch from the halfway line to the end glass, less the mound's footprint (a U).
func _floor_half(side: int, mat: Material) -> void:
	var W := Arena.HALF_WID
	var B := side * Arena.BACK_Z
	var poly := PackedVector2Array([Vector2(-W, 0.0), Vector2(W, 0.0), Vector2(W, B)])
	# Round the mound's foot, through the very points its ramp starts from, so the two meet with no seam.
	for j in range(AROUND, -1, -1):
		var p := _round(side, Arena.FOOT_R, _s(j))
		poly.append(Vector2(p.x, p.z))
	poly.append(Vector2(-W, B))
	var tris := Geometry2D.triangulate_polygon(poly)
	if tris.is_empty():
		push_error("ArenaView: couldn't triangulate the floor")
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.UP
	for i in range(0, tris.size(), 3):
		var a := poly[tris[i]]
		var b := poly[tris[i + 1]]
		var c := poly[tris[i + 2]]
		_tri(st, Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(c.x, 0, c.y), up, up, up)
	_mesh(st.commit(), mat, self, "Floor%s" % ("Plus" if side > 0 else "Minus"))


## The mound at one end with its hole and trim.
func _end(side: int) -> void:
	var team := 1 if side == 1 else 0      # the team that defends this end
	var col := team_color(team)
	var root := Node3D.new()
	root.name = "End%s" % ("Plus" if side > 0 else "Minus")
	add_child(root)
	var surface := _mat("ramp%d" % team, Color(0.22, 0.24, 0.3).lerp(col, 0.12), 0.0, 0.45, 0.2)
	var trim := _mat("trim%d" % team, col, 3.0)
	_ramp(root, side, surface)
	_stripes(root, side, _mat("stripe%d" % team, col.darkened(0.2), 1.2))
	_deck(root, side, surface)
	_lip_trim(root, side, trim)
	_foot_trim(root, side, trim)
	_paint(root, side, col)
	_cut_face(root, side, _mat("block", Color(0.08, 0.09, 0.12), 0.0, 0.9))
	# Rim round the hole, glowing; the shaft below it dark with a glowing floor so the hole reads from far off.
	var c := Arena.hole_center(side)
	var tm := TorusMesh.new()
	tm.inner_radius = Arena.HOLE_R - Arena.RIM_TUBE
	tm.outer_radius = Arena.HOLE_R + Arena.RIM_TUBE
	tm.rings = 48
	var rim := _mesh(tm, _mat("rim%d" % team, col, 4.0, 0.3, 0.6), root)
	rim.position = c + Vector3(0, Arena.RIM_TUBE, 0)
	var cm := CylinderMesh.new()
	cm.top_radius = Arena.HOLE_R
	cm.bottom_radius = Arena.HOLE_R * 0.8
	cm.height = 2.0
	cm.cap_top = false
	var shaft_mat := _mat("shaft", Color(0.02, 0.02, 0.03), 0.0, 1.0)
	shaft_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var shaft := _mesh(cm, shaft_mat, root)
	shaft.position = c + Vector3(0, -1.0, 0)
	var gm := CylinderMesh.new()
	gm.top_radius = Arena.HOLE_R * 0.78
	gm.bottom_radius = Arena.HOLE_R * 0.78
	gm.height = 0.05
	var glow := _mesh(gm, _mat("holeglow%d" % team, col, 5.0), root)
	glow.position = c + Vector3(0, -1.9, 0)
	var light := OmniLight3D.new()
	light.position = c + Vector3(0, 0.6, 0)
	light.light_color = col
	light.light_energy = 2.0
	light.omni_range = 5.0
	root.add_child(light)
	# A faint column of light rising out of the hole, so you can see where to aim from the far end.
	var bm := CylinderMesh.new()
	bm.top_radius = Arena.BEAM_R      # what you see is what blocks robots (scripts/sim/athlete.gd)
	bm.bottom_radius = Arena.BEAM_R
	bm.height = Arena.BEAM_TOP - Arena.HOLE_Y
	bm.cap_top = false
	bm.cap_bottom = false
	var beam_mat := _mat("beam%d" % team, col, 1.5, 1.0, 0.0, 0.16)   # a touch stronger: it blocks robots now
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var beam := _mesh(bm, beam_mat, root)
	beam.position = c + Vector3(0, (Arena.BEAM_TOP - Arena.HOLE_Y) * 0.5, 0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The ramp: ring after ring from the foot up to the lip, each from the glass round the front to the glass.
func _ramp(root: Node3D, side: int, mat: Material) -> void:
	var pts := []
	var nrm := []
	for k in ARC_STEPS + 1:
		var r := _ring_r(k)
		var row: Array[Vector3] = []
		var nrow: Array[Vector3] = []
		for j in AROUND + 1:
			var p := _on_ground(side, r, _s(j))
			row.append(p)
			nrow.append(_ramp_normal(p.x, p.z, r))
		pts.append(row)
		nrm.append(nrow)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in ARC_STEPS:
		for j in AROUND:
			_quad(st, pts[k][j], pts[k][j + 1], pts[k + 1][j + 1], pts[k + 1][j],
					nrm[k][j], nrm[k][j + 1], nrm[k + 1][j + 1], nrm[k + 1][j])
	_mesh(st.commit(), mat, root, "Ramp")


## Lane stripes running straight up the ramp, foot to lip, so its curve reads.
func _stripes(root: Node3D, side: int, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for deg in STRIPE_DEG:
		var a0 := deg_to_rad(deg)
		var rows := []
		for k in ARC_STEPS + 1:
			var r := _ring_r(k)
			var h := STRIPE_W * 0.5 / r
			var row := []
			for a in [a0 - h, a0 + h]:
				var p := _round_a(side, r, a)
				p.y = Arena.ground_y(p.x, p.z)
				var n := _ramp_normal(p.x, p.z, r)
				row.append([p + n * 0.02, n])
			rows.append(row)
		for k in ARC_STEPS:
			var l0: Array = rows[k][0]
			var r0: Array = rows[k][1]
			var l1: Array = rows[k + 1][0]
			var r1: Array = rows[k + 1][1]
			_quad(st, l0[0], r0[0], r1[0], l1[0], l0[1], r0[1], r1[1], l1[1])
	_mesh(st.commit(), mat, root, "Stripes")


## The deck: flat round the hole out to the lip, cut off straight behind by the glass.
func _deck(root: Node3D, side: int, mat: Material) -> void:
	var c := Arena.hole_center(side)
	var y := Arena.RAMP_H
	var reach := _reach(Arena.DECK_R)
	var outer: Array[Vector3] = []
	var angles: Array[float] = []
	# The lip, through the same points as the ramp's top ring.
	var n_lip := AROUND + 1 if reach < PI else AROUND
	for j in n_lip:
		var p := _round(side, Arena.DECK_R, _s(j))
		p.y = y
		outer.append(p)
		angles.append(_s(j) * reach)
	# Behind the hole, along the glass.
	if reach < PI:
		var back := 16
		for i in range(1, back):
			var a := lerpf(reach, TAU - reach, float(i) / back)
			var p := _round_a(side, _gap() / -cos(a), a)
			p.y = y
			p.z = side * Arena.BACK_Z
			outer.append(p)
			angles.append(a)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.UP
	for i in outer.size():
		var i1 := (i + 1) % outer.size()
		var in0 := _round_a(side, Arena.HOLE_R, angles[i]) + Vector3(0, y, 0)
		var in1 := _round_a(side, Arena.HOLE_R, angles[i1]) + Vector3(0, y, 0)
		_quad(st, in0, in1, outer[i1], outer[i], up, up, up, up)
	_mesh(st.commit(), mat, root, "Deck")


## A neon bar round the lip, glass to glass: top, inner and outer faces, and ends on the glass.
func _lip_trim(root: Node3D, side: int, mat: Material) -> void:
	var c := Arena.hole_center(side)
	var r_in := Arena.DECK_R - LIP_IN
	var r_out := Arena.DECK_R + LIP_OUT
	var y0 := Arena.RAMP_H - LIP_DOWN
	var y1 := Arena.RAMP_H + LIP_UP
	var reach := _reach(r_out)     # the outer edge meets the glass first; the bar ends square there
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.UP
	for j in AROUND:
		var a0 := _s(j) * reach
		var a1 := _s(j + 1) * reach
		var i0 := _round_a(side, r_in, a0)
		var i1 := _round_a(side, r_in, a1)
		var o0 := _round_a(side, r_out, a0)
		var o1 := _round_a(side, r_out, a1)
		var d0 := (o0 - c) * Vector3(1, 0, 1)
		var d1 := (o1 - c) * Vector3(1, 0, 1)
		d0 = d0.normalized()
		d1 = d1.normalized()
		var lift0 := Vector3(0, y0, 0)
		var lift1 := Vector3(0, y1, 0)
		_quad(st, i0 + lift1, i1 + lift1, o1 + lift1, o0 + lift1, up, up, up, up)
		_quad(st, o0 + lift0, o1 + lift0, o1 + lift1, o0 + lift1, d0, d1, d1, d0)
		_quad(st, i0 + lift0, i1 + lift0, i1 + lift1, i0 + lift1, -d0, -d1, -d1, -d0)
	for s in [-1.0, 1.0]:
		var a: float = s * reach
		var i := _round_a(side, r_in, a)
		var o := _round_a(side, r_out, a)
		var n: Vector3 = Vector3(cos(a), 0, side * sin(a)) * float(s)    # along the circle, out of the bar's end
		_quad(st, i + Vector3(0, y0, 0), o + Vector3(0, y0, 0), o + Vector3(0, y1, 0), i + Vector3(0, y1, 0), n, n, n, n)
	_mesh(st.commit(), mat, root, "LipTrim")


## A neon line on the floor round the mound's foot (a U against the glass), astride where the ramp begins.
func _foot_trim(root: Node3D, side: int, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in := Arena.FOOT_R - FOOT_TRIM * 0.5
	var r_out := Arena.FOOT_R + FOOT_TRIM * 0.5
	var lift := 0.015
	for j in AROUND:
		var p := [_on_ground(side, r_in, _s(j)), _on_ground(side, r_in, _s(j + 1)),
				_on_ground(side, r_out, _s(j + 1)), _on_ground(side, r_out, _s(j))]
		var n := []
		for q in p:
			n.append(_ramp_normal(q.x, q.z, Arena.mound_r(q.x, q.z)))
		var up := Vector3(0, lift, 0)     # straight up, so its ends stay on the glass
		_quad(st, p[0] + up, p[1] + up, p[2] + up, p[3] + up, n[0], n[1], n[2], n[3])
	_mesh(st.commit(), mat, root, "FootTrim")


## The paint round the hole (Match.PAINT_R from its centre, where a Sentinel owns the ground): the floor from the mound's
## foot to its edge tinted, a line along the edge; then a fainter band out to a dashed ring, JET_DUNK_R out, the
## farthest a Vector can take off and still jet in to dunk. All flat on the floor, glass to glass.
func _paint(root: Node3D, side: int, col: Color) -> void:
	var team := 1 if side == 1 else 0
	var r := Match.PAINT_R
	var h := PAINT_LINE * 0.5
	_band(root, side, Arena.FOOT_R + FOOT_TRIM * 0.5, r - h, AROUND, false,
			_mat("paint%d" % team, col, 0.35, 0.8, 0.0, 0.14), "Paint")
	_band(root, side, r - h, r + h, AROUND, false, _mat("paintline%d" % team, col.lerp(Color.WHITE, 0.35), 1.6), "PaintLine")
	_band(root, side, r + h, JET_DUNK_R, AROUND, false,
			_mat("jetzone%d" % team, col, 0.2, 0.8, 0.0, 0.05), "JetZone")
	_band(root, side, JET_DUNK_R - 0.06, JET_DUNK_R + 0.06, JET_DASHES, true,
			_mat("jetline%d" % team, col.lerp(Color.WHITE, 0.5), 0.9, 0.8, 0.0, 0.5), "JetLine")


## A flat band on the floor from r0 to r1 round the hole at one end, glass to glass, in n steps (dashed: every other).
func _band(root: Node3D, side: int, r0: float, r1: float, n: int, dashed: bool, mat: Material, node_name: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var up := Vector3.UP
	var lift := Vector3(0, 0.012, 0)   # a hair over the floor (its lines sit higher still)
	for j in n:
		if dashed and j % 2 == 1:
			continue
		var s0 := -1.0 + 2.0 * float(j) / n
		var s1 := -1.0 + 2.0 * float(j + 1) / n
		_quad(st, _round(side, r0, s0) + lift, _round(side, r0, s1) + lift, _round(side, r1, s1) + lift,
				_round(side, r1, s0) + lift, up, up, up, up)
	_mesh(st.commit(), mat, root, node_name)


## Where the end glass cuts the mound: its cross-section, solid, so you can't see into it from behind the glass.
func _cut_face(root: Node3D, side: int, mat: Material) -> void:
	var z := side * Arena.BACK_Z
	var top: Array[Vector3] = []     # along the top of the cut, left to right
	for k in ARC_STEPS + 1:
		if _ring_r(k) > _gap():
			top.append(_on_ground(side, _ring_r(k), -1.0))
	for k in range(ARC_STEPS, -1, -1):
		if _ring_r(k) > _gap():
			top.append(_on_ground(side, _ring_r(k), 1.0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := Vector3(0, 0, side)
	for i in top.size() - 1:
		var a := top[i]
		var b := top[i + 1]
		_quad(st, Vector3(a.x, 0, z), Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3(b.x, 0, z), n, n, n, n)
	_mesh(st.commit(), mat, root, "CutFace")


func _glass() -> void:
	var glass := _mat("glass", Color(0.6, 0.8, 1.0), 0.0, 0.05, 0.0, 0.07)
	var rail := _mat("rail", Color(0.75, 0.85, 1.0), 1.5)
	var W := Arena.HALF_WID
	var B := Arena.BACK_Z
	var top := Arena.GLASS_TOP
	# Side and end panes run on to each other's outer faces, so the corners close. All run from the floor up.
	for x in [-W - 0.1, W + 0.1]:
		_box(Vector3(0.08, top, B * 2.0 + 0.28), Vector3(x, top * 0.5, 0), glass)
		_box(Vector3(0.18, 0.18, B * 2.0 + 0.28), Vector3(x, top, 0), rail)
		_box(Vector3(0.14, 0.14, B * 2.0 + 0.28), Vector3(x, 1.2, 0), rail)
	# The end glass's low rail stops where the mound rises past it.
	var rise := Arena.RAMP_R - 1.2
	var x_in := _glass_x(Arena.FOOT_R - sqrt(Arena.RAMP_R * Arena.RAMP_R - rise * rise))
	for z in [-B - 0.1, B + 0.1]:
		_box(Vector3(W * 2.0 + 0.28, top, 0.08), Vector3(0, top * 0.5, z), glass)
		_box(Vector3(W * 2.0 + 0.28, 0.18, 0.18), Vector3(0, top, z), rail)
		for sx in [-1.0, 1.0]:
			var x_out := W + 0.14
			_box(Vector3(x_out - x_in, 0.14, 0.14), Vector3(sx * (x_out + x_in) * 0.5, 1.2, z), rail)


## For the shot tools (tools/arena_shot.gd, scene_shot.gd): what tools/render_shot.py needs to draw the night as the
## game does, besides the lights: the sky picture, the fog, the far plane, and the meshes that cast no shadow (glTF
## can't say so).
static func shot_info(world: Node) -> Dictionary:
	var no_shadow := []
	for n in world.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and g.is_visible_in_tree():
			no_shadow.append(String(g.name))
	var c := FOG_COLOR
	return {"sky": ProjectSettings.globalize_path(SKY) if FileAccess.file_exists(SKY) else "",
		"background": [0.03, 0.04, 0.08], "far": VIEW_FAR, "no_shadow": no_shadow,
		"fog": {"color": [c.r, c.g, c.b], "density": FOG_DENSITY, "height": FOG_HEIGHT,
			"height_density": FOG_HEIGHT_DENSITY}}
