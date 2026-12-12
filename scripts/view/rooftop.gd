class_name Rooftop
extends Node3D
## The roof of the skyscraper the pitch stands on (ArenaView), round the pitch's glass: the deck, a curb the glass
## stands on, an open glass parapet with a glowing rail round the edge, slim light masts with floodlight heads, a
## helipad, a parked car, a big neon billboard on a lattice mast, the stair house, air handlers, a water tank, antennas
## and cable runs. All of it merged into a few meshes by material.
##
## The roof is lopsided on purpose: on the -x side (the broadcast camera's, camera_rig.gd) it ends a few metres past
## the glass, so nothing stands between that camera and the pitch, and the city drops away right there; the wide deck
## with the helipad, the car and the billboard is on the far (+x) side, where the broadcast camera looks across at it.
## Light masts stand along the far side and at the corners only, out of the broadcast shot.
##
## Props a model could replace later (a Meshy GLB, say): the car, the billboard's lattice mast, the water tank and the
## air handlers are built by their builders (_car, _lattice, _water_tank, _air_handler) unless
## res://assets/arena/props/<name>.glb exists (car, billboard_mast, water_tank, air_handler), in which case that model
## stands there instead, scaled to fit the same box and set on the deck.

const ROOF_Y := -0.3          # the deck, a step under the pitch
const X0 := -26.5             # the roof's edge on the near (-x) side...
const X1 := 64.0              # ...on the far side...
const Z1 := 52.0              # ...and at the ends (+-)
const CURB := 1.2             # the curb round the pitch the glass stands on
const PARAPET_H := 1.3
const MAST_H := 15.0
const PAD := Vector3(44.0, 0.0, -4.0)    # the helipad's centre (x, z)
const PAD_R := 9.6
const BILLBOARD_AT := Vector3(57.0, 0.0, 45.0)
const BOARD_W := 22.0
const BOARD_H := 11.0
const BOARD_LOW := 12.0       # the board's bottom edge, above the deck
const CAR_AT := Vector3(48.0, 0.0, 22.0)
const PROP_DIR := "res://assets/arena/props/"
const BILLBOARD_SCROLL := 0.012   # the billboard's art slides this much of its width a second

var _metal := MeshPack.new()      # painted metal: machinery, the curb, the car (vertex colours tint it)
var _tall := MeshPack.new()       # the same metal on tall things whose sun shadow would fall on the pitch: masts, antennas
var _lights := MeshPack.new()     # every small light (Skyline's palette)
var _glass := MeshPack.new()
var _paint := MeshPack.new()      # the helipad's markings
var _deck := MeshPack.new()
var _house := MeshPack.new()      # the stair house's lit windows (the city's facade material)
var _screen_mat: StandardMaterial3D
var _mats := {}

const METAL := Color(0.55, 0.58, 0.68)      # tints for the metal pack
const DARK := Color(0.32, 0.33, 0.38)
const STEEL := Color(0.75, 0.78, 0.85)


func _mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	match key:
		"metal":
			m.albedo_color = Color(0.2, 0.21, 0.25)
			m.vertex_color_use_as_albedo = true
			m.roughness = 0.45
			m.metallic = 0.5
		"deck":
			m.albedo_texture = Skyline.tex("deck.jpg")
			m.roughness = 0.42
			m.metallic = 0.15
		"paint":
			m.albedo_color = Color(0.62, 0.64, 0.7)
			m.roughness = 0.8
			m.emission_enabled = true
			m.emission = Color(0.62, 0.64, 0.7)
			m.emission_energy_multiplier = 0.25
		"screen":
			m.albedo_color = Color.BLACK
			m.emission_enabled = true
			m.emission = Color.WHITE
			m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			m.emission_texture = Skyline.tex("billboard.png")
			m.emission_energy_multiplier = 1.5
	_mats[key] = m
	return m


func _process(delta: float) -> void:
	if _screen_mat != null:
		_screen_mat.uv1_offset.x = fposmod(_screen_mat.uv1_offset.x + delta * BILLBOARD_SCROLL, 1.0)


## The host tower's footprint (x, z), for Skyline.
static func footprint() -> Rect2:
	return Rect2(X0, -Z1, X1 - X0, Z1 * 2.0)


func build(glass_mat: Material) -> void:
	_deck_and_curb()
	_parapet()
	_masts()
	_helipad()
	_billboard()
	_machinery()
	_prop("car", Transform3D(Basis(Vector3.UP, deg_to_rad(-35.0)), CAR_AT + Vector3(0, ROOF_Y, 0)),
			Vector3(4.8, 1.45, 2.0), _car)
	_emit(_deck, _mat("deck"), "RoofDeck", false)   # flat under everything: nothing for it to shade
	_emit(_metal, _mat("metal"), "RoofMetal", true)
	_emit(_tall, _mat("metal"), "RoofMasts", false)
	_emit(_paint, _mat("paint"), "Helipad", false)
	_emit(_house, Skyline.mat("facade"), "StairHouse", true)
	_emit(_glass, glass_mat, "Parapet", false)
	_emit(_lights, Skyline.mat("lights"), "RoofLights", false)


func _emit(p: MeshPack, m: Material, node_name: String, shadow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = p.commit(m)
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


static func _lit(slot: int) -> Vector2:
	return Skyline.light_uv(slot)


# --- deck, curb, parapet ----------------------------------------------------------------------------------------------


func _deck_and_curb() -> void:
	var y := ROOF_Y
	# One sheet under everything: under the pitch the floor's slab hides it.
	var c := [Vector3(X0, y, Z1), Vector3(X1, y, Z1), Vector3(X1, y, -Z1), Vector3(X0, y, -Z1)]
	var t := []
	for p: Vector3 in c:
		t.append(Vector2(p.x, p.z) / 8.0)     # deck.jpg is 8 m of plates
	_deck.quad(c[0], c[1], c[2], c[3], t[0], t[1], t[2], t[3])
	# The curb round the pitch, from the deck up to a hair under the floor (the glass stands on it).
	var W := Arena.HALF_WID
	var B := Arena.BACK_Z
	var top := -0.005
	var h := top - y
	for s in [-1.0, 1.0]:
		_metal.box(Vector3(s * (W + CURB * 0.5), y + h * 0.5, 0), Vector3(CURB, h, B * 2.0 + CURB * 2.0), Basis.IDENTITY,
				0.25, DARK)
		_metal.box(Vector3(0, y + h * 0.5, s * (B + CURB * 0.5)), Vector3(W * 2.0, h, CURB), Basis.IDENTITY, 0.25, DARK)
		# A thin light along the curb's outer faces.
		var ly := y + h * 0.45
		_lights.quad_at(Vector3(s * (W + CURB) + s * 0.01, ly - 0.03, -s * (B + CURB)),
				Vector3(s * (W + CURB) + s * 0.01, ly - 0.03, s * (B + CURB)),
				Vector3(s * (W + CURB) + s * 0.01, ly + 0.03, s * (B + CURB)),
				Vector3(s * (W + CURB) + s * 0.01, ly + 0.03, -s * (B + CURB)), _lit(Skyline.L_VIOLET))
		_lights.quad_at(Vector3(s * (W + CURB), ly - 0.03, s * (B + CURB) + s * 0.01),
				Vector3(-s * (W + CURB), ly - 0.03, s * (B + CURB) + s * 0.01),
				Vector3(-s * (W + CURB), ly + 0.03, s * (B + CURB) + s * 0.01),
				Vector3(s * (W + CURB), ly + 0.03, s * (B + CURB) + s * 0.01), _lit(Skyline.L_VIOLET))


## The open edge: a low kerb, glass panes on slim posts, a glowing rail along the top, all the way round.
func _parapet() -> void:
	var y := ROOF_Y
	var kerb := 0.3
	var corners := [Vector2(X0, -Z1), Vector2(X1, -Z1), Vector2(X1, Z1), Vector2(X0, Z1)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var len := a.distance_to(b)
		var d := (b - a) / len
		var inward := Vector2(-d.y, d.x)       # the roof is on the left going round
		var mid := (a + b) * 0.5 + inward * 0.25
		var along := Vector3(d.x, 0, d.y)
		var basis := Basis(along, Vector3.UP, along.cross(Vector3.UP))
		_metal.box(Vector3(mid.x, y + kerb * 0.5, mid.y), Vector3(len + 0.5, kerb, 0.5), basis, 0.25, DARK)
		_glass.box(Vector3(mid.x, y + kerb + (PARAPET_H - kerb) * 0.5, mid.y), Vector3(len + 0.5, PARAPET_H - kerb, 0.05),
				basis)
		_lights.box(Vector3(mid.x, y + PARAPET_H + 0.04, mid.y), Vector3(len + 0.56, 0.08, 0.12), basis, 0.25,
				Color.WHITE, true, _lit(Skyline.L_RAIL))
		var posts := int(len / 3.0)
		for k in posts + 1:
			var p := a.lerp(b, float(k) / posts) + inward * 0.25
			_metal.box(Vector3(p.x, y + PARAPET_H * 0.5, p.y), Vector3(0.09, PARAPET_H, 0.09), Basis.IDENTITY, 0.25, STEEL)


# --- light masts ------------------------------------------------------------------------------------------------------


## Slim masts with floodlight heads, along the far side and at the four corners (the near side's middle is the
## broadcast camera's view). The pitch's real lights are ArenaView's spots; these heads are their faces.
func _masts() -> void:
	var W := Arena.HALF_WID
	var B := Arena.BACK_Z
	var x_far := W + CURB + 2.6
	var spots := []
	for z in [-B * 0.75, -B * 0.25, B * 0.25, B * 0.75]:
		spots.append(Vector2(x_far, z))
	for s in [-1.0, 1.0]:
		spots.append(Vector2(x_far, s * (B + CURB + 2.2)))
		spots.append(Vector2(-(W + CURB + 2.0), s * (B + CURB + 2.2)))
	for p: Vector2 in spots:
		var base := Vector3(p.x, ROOF_Y, p.y)
		var top := base + Vector3(0, MAST_H, 0)
		_tall.box(base + Vector3(0, 0.15, 0), Vector3(0.9, 0.3, 0.9), Basis.IDENTITY, 0.25, DARK)
		_tall.box(base + Vector3(0, MAST_H * 0.5, 0), Vector3(0.26, MAST_H, 0.26), Basis.IDENTITY, 0.25, STEEL)
		# The head leans in over the pitch, aimed at the middle of the floor in front of it.
		var aim := Vector3(0.0, 0.0, clampf(p.y, -B + 8.0, B - 8.0) * 0.7)
		var fwd := (aim - top).normalized()
		var right := fwd.cross(Vector3.UP).normalized()
		var up := right.cross(fwd).normalized()
		var head := top + Vector3(fwd.x, 0, fwd.z).normalized() * 0.8
		var hb := Basis(right, up, -fwd)
		_tall.strut(top - Vector3(0, 0.3, 0), head, 0.16, STEEL)
		_tall.box(head, Vector3(2.4, 1.1, 0.45), hb, 0.25, DARK)
		# The lit face: a grid of lamps (one panel, a hair in front of the housing).
		for i in 4:
			for j in 2:
				var at := head + fwd * 0.24 + right * (-0.84 + i * 0.56) + up * (-0.24 + j * 0.48)
				_lights.panel(at, fwd, 0.44, 0.36, _lit(Skyline.L_FLOOD))


# --- helipad ----------------------------------------------------------------------------------------------------------


func _helipad() -> void:
	var c := Vector3(PAD.x, ROOF_Y, PAD.z)
	var h := 0.15
	_metal.prism(c, PAD_R, h, 40, 0.25, DARK * 0.8)
	var cp := Vector3(PAD.x, ROOF_Y + h + 0.01, PAD.z)   # the paint, a centimetre over the pad
	# The ring, and an H.
	var n := 64
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var d0 := Vector3(sin(a0), 0, cos(a0))
		var d1 := Vector3(sin(a1), 0, cos(a1))
		_flat(_paint, cp + d0 * 7.6, cp + d1 * 7.6, cp + d1 * 8.2, cp + d0 * 8.2)
	var hb := [[Vector2(-2.2, 0.0), Vector2(0.6, 6.4)], [Vector2(2.2, 0.0), Vector2(0.6, 6.4)],
			[Vector2(0.0, 0.0), Vector2(3.8, 0.6)]]
	for r in hb:
		var at: Vector2 = r[0]
		var sz: Vector2 = r[1]
		_flat(_paint, cp + Vector3(at.x - sz.x * 0.5, 0, at.y - sz.y * 0.5), cp + Vector3(at.x + sz.x * 0.5, 0, at.y - sz.y * 0.5),
				cp + Vector3(at.x + sz.x * 0.5, 0, at.y + sz.y * 0.5), cp + Vector3(at.x - sz.x * 0.5, 0, at.y + sz.y * 0.5))
	# Edge lights.
	for i in 20:
		var a := TAU * i / 20.0
		var at := c + Vector3(sin(a), 0, cos(a)) * (PAD_R - 0.4) + Vector3(0, h + 0.08, 0)
		_lights.box(at, Vector3(0.22, 0.16, 0.22), Basis.IDENTITY, 0.25, Color.WHITE, false, _lit(Skyline.L_LIME))


## A flat quad on the deck, wound to face up whatever order its corners come in.
func _flat(p: MeshPack, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	if (b - a).cross(c - a).y < 0.0:
		p.quad(d, c, b, a, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	else:
		p.quad(a, b, c, d, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)


# --- billboard --------------------------------------------------------------------------------------------------------


## A big neon billboard on a lattice mast in the far corner, turned to face the middle of the pitch. Its art scrolls.
func _billboard() -> void:
	var base := BILLBOARD_AT + Vector3(0, ROOF_Y, 0)
	var f := (Vector3(0, 0, 0) - base) * Vector3(1, 0, 1)
	f = f.normalized()
	var right := Vector3.UP.cross(f).normalized()   # the viewer's right, facing the board (right x up = f)
	var bb := Basis(right, Vector3.UP, f)
	_prop("billboard_mast", Transform3D(bb, base), Vector3(3.0, BOARD_LOW + 0.6, 3.0), _lattice)
	var mid := base + Vector3(0, BOARD_LOW + BOARD_H * 0.5, 0)
	# The board's back box, a catwalk under it.
	_metal.box(mid - f * 0.35, Vector3(BOARD_W + 0.8, BOARD_H + 0.8, 0.6), bb, 0.25, DARK)
	_metal.box(base + Vector3(0, BOARD_LOW - 0.3, 0) + f * 0.5, Vector3(BOARD_W, 0.12, 1.4), bb, 0.25, STEEL)
	# The screen.
	var hw := right * (BOARD_W * 0.5)
	var hh := Vector3(0, BOARD_H * 0.5, 0)
	var s := MeshPack.new()
	var o := mid + f * 0.02
	# Counter-clockwise from the front (the viewer's side): bottom-left, bottom-right, top-right, top-left.
	s.quad(o - hw - hh, o + hw - hh, o + hw + hh, o - hw + hh, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	if (hw * 2.0).cross(hh * 2.0).dot(f) < 0.0:
		s = MeshPack.new()
		s.quad(o + hw - hh, o - hw - hh, o - hw + hh, o + hw + hh, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0))
	_screen_mat = _mat("screen")
	var screen := _emit(s, _screen_mat, "BillboardScreen", false)
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Its neon frame.
	var e := 0.3
	var fr := o + f * 0.03
	for k in [[hh + Vector3(0, e * 0.5, 0), BOARD_W + e * 2.0, e, Skyline.L_MAGENTA],
			[-hh - Vector3(0, e * 0.5, 0), BOARD_W + e * 2.0, e, Skyline.L_MAGENTA],
			[hw + right * e * 0.5, e, BOARD_H, Skyline.L_CYAN], [-hw - right * e * 0.5, e, BOARD_H, Skyline.L_CYAN]]:
		var off: Vector3 = k[0]
		var w: float = k[1]
		var h: float = k[2]
		_lights.box(fr + off, Vector3(w, h, 0.08), bb, 0.25, Color.WHITE, true, _lit(k[3]))
	# Two lamps under the catwalk lighting the deck.
	for sx in [-0.3, 0.3]:
		_lights.panel(base + Vector3(0, BOARD_LOW - 0.38, 0) + right * BOARD_W * sx + f * 0.8, Vector3.DOWN, 0.8, 0.4,
				_lit(Skyline.L_WARM))


## The billboard's lattice mast (local: y up, standing at the origin, `size` tall): four chords, rings and diagonals.
func _lattice(p: MeshPack, xf: Transform3D, size: Vector3) -> void:
	var hx := size.x * 0.5 - 0.2
	var hz := size.z * 0.5 - 0.2
	var h := size.y
	var cs := [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz)]
	for c: Vector3 in cs:
		p.strut(xf * c, xf * (c + Vector3(0, h, 0)), 0.22, STEEL)
	var bay := 2.4
	var n := int(h / bay)
	for k in n + 1:
		var y := minf(k * bay, h)
		for i in 4:
			var a: Vector3 = cs[i] + Vector3(0, y, 0)
			var b: Vector3 = cs[(i + 1) % 4] + Vector3(0, y, 0)
			p.strut(xf * a, xf * b, 0.1, STEEL)
			if k < n:
				var b2: Vector3 = cs[(i + 1) % 4] + Vector3(0, minf(y + bay, h), 0)
				p.strut(xf * (a if k % 2 == 0 else b), xf * (b2 if k % 2 == 0 else a + Vector3(0, minf(y + bay, h) - y, 0)),
						0.07, STEEL)


# --- machinery --------------------------------------------------------------------------------------------------------


func _machinery() -> void:
	var y := ROOF_Y
	# The stair house: lit windows, a door light facing the pitch, a dish and a vent on its roof.
	var hx0 := 46.0
	var hx1 := 58.0
	var hz0 := -45.0
	var hz1 := -35.5
	var hh := 7.0
	var rng := RandomNumberGenerator.new()
	rng.seed = Skyline.SEED + 5
	Skyline.walls(_house, hx0, hz0, hx1, hz1, y, y + hh, 1, 1.0, 0.25, Color(0.8, 0.82, 0.9), rng)
	_metal.box(Vector3((hx0 + hx1) * 0.5, y + hh + 0.15, (hz0 + hz1) * 0.5), Vector3(hx1 - hx0 + 0.4, 0.3, hz1 - hz0 + 0.4),
			Basis.IDENTITY, 0.25, DARK)
	_lights.panel(Vector3(hx0 - 0.02, y + 1.1, -40.0), Vector3.LEFT, 1.4, 2.2, _lit(Skyline.L_WARM))
	_lights.panel(Vector3(hx0 - 0.05, y + 2.6, -40.0), Vector3.LEFT, 1.8, 0.12, _lit(Skyline.L_CYAN))
	_metal.prism(Vector3(55.0, y + hh + 0.3, -38.0), 0.5, 2.5, 10, 0.25, METAL)
	var dish_at := Vector3(49.5, y + hh + 0.3, -42.5)
	_metal.box(dish_at + Vector3(0, 0.8, 0), Vector3(0.2, 1.6, 0.2), Basis.IDENTITY, 0.25, STEEL)
	var db := Basis(Vector3.RIGHT, deg_to_rad(-55.0)) * Basis(Vector3.UP, deg_to_rad(-40.0))
	_metal.box(dish_at + Vector3(0, 1.9, 0), Vector3(2.2, 0.2, 2.2), db.orthonormalized(), 0.25, STEEL)
	# Air handlers by the stair house, fans on top.
	for k in 4:
		var c := Vector3(31.0 + (k % 2) * 6.5, y, -46.0 + floorf(k / 2.0) * 5.0)
		_prop("air_handler", Transform3D(Basis.IDENTITY, c), Vector3(5.2, 2.75, 3.6), _air_handler)
	# Vent stacks.
	for v in [Vector3(28.5, 0, -32.0), Vector3(40.0, 0, -31.0), Vector3(61.0, 0, -30.0), Vector3(28.5, 0, 48.5),
			Vector3(-25.0, 0, -49.5)]:
		_metal.prism(v + Vector3(0, y, 0), 0.45, 3.0, 10, 0.25, METAL)
		_metal.prism(v + Vector3(0, y + 3.0, 0), 0.6, 0.35, 10, 0.25, DARK)
	# The water tank on its legs, a neon strip on the side facing the pitch.
	var wt := Vector3(58.5, y, -21.0)
	_prop("water_tank", Transform3D(Basis.IDENTITY, wt), Vector3(5.5, 11.4, 5.5), _water_tank)
	_lights.panel(wt + Vector3(-2.66, 7.0, 0), Vector3.LEFT, 0.5, 4.5, _lit(Skyline.L_MAGENTA))
	# Antennas with red lights.
	for a in [[Vector3(61.5, 0, -49.0), 26.0], [Vector3(-25.2, 0, 49.8), 18.0], [Vector3(61.0, 0, 49.0), 14.0]]:
		var at: Vector3 = a[0] + Vector3(0, y, 0)
		var h: float = a[1]
		_tall.box(at + Vector3(0, h * 0.5, 0), Vector3(0.3, h, 0.3), Basis.IDENTITY, 0.25, STEEL)
		for k in int(h / 4.0):
			_tall.box(at + Vector3(0, 3.0 + k * 4.0, 0), Vector3(1.6 - k * 0.15, 0.08, 0.08), Basis.IDENTITY, 0.25, STEEL)
		_lights.box(at + Vector3(0, h + 0.2, 0), Vector3(0.45, 0.45, 0.45), Basis.IDENTITY, 0.25, Color.WHITE, false,
				_lit(Skyline.L_RED))
		_lights.box(at + Vector3(0, h * 0.55, 0), Vector3(0.35, 0.35, 0.35), Basis.IDENTITY, 0.25, Color.WHITE, false,
				_lit(Skyline.L_RED))
	# Cable runs on the deck between them.
	var runs := [[Vector2(31.0, -40.0), Vector2(31.0, -28.0), Vector2(62.0, -28.0), Vector2(62.0, -23.0)],
			[Vector2(44.0, -41.0), Vector2(44.0, -47.0), Vector2(61.5, -47.0)],
			[Vector2(26.5, -30.0), Vector2(26.5, 30.0)],
			[Vector2(58.0, -18.0), Vector2(62.5, -18.0), Vector2(62.5, 43.0), Vector2(58.5, 43.0)]]
	for r in runs:
		for i in r.size() - 1:
			var a: Vector2 = r[i]
			var b: Vector2 = r[i + 1]
			for off in [0.0, 0.32]:
				var o := Vector2(off, off)
				_metal.strut(Vector3(a.x + o.x, y + 0.09, a.y + o.y), Vector3(b.x + o.x, y + 0.09, b.y + o.y), 0.16, DARK * 0.7)
	# Small deck lights along the far parapet.
	for k in 12:
		var z := lerpf(-46.0, 46.0, k / 11.0)
		_lights.box(Vector3(X1 - 0.9, y + 0.12, z), Vector3(0.25, 0.24, 0.25), Basis.IDENTITY, 0.25, Color.WHITE, false,
				_lit(Skyline.L_WARM))


# --- props ------------------------------------------------------------------------------------------------------------


## A prop: res://assets/arena/props/<name>.glb if there is one (scaled to fit `size`, standing on the transform's
## origin), else build(pack, transform, size) into the metal and lights packs.
func _prop(prop_name: String, xf: Transform3D, size: Vector3, builder: Callable) -> void:
	var path := PROP_DIR + prop_name + ".glb"
	if ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		if scene != null:
			var n := scene.instantiate() as Node3D
			n.name = prop_name.to_pascal_case()
			add_child(n)
			var box := _bounds(n)
			if box.size.x > 0.0:
				var k := minf(minf(size.x / box.size.x, size.y / box.size.y), size.z / box.size.z)
				n.transform = xf * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k),
						-Vector3(box.get_center().x, box.position.y, box.get_center().z) * k)
			return
	builder.call(_metal, xf, size)


static func _bounds(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var b := mi.global_transform * mi.get_aabb() if mi.is_inside_tree() else mi.transform * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


## The parked car (local: x forward, y up, standing on the origin).
## An air handler: a box with two fans on top (size: its footprint and height, fans included).
func _air_handler(p: MeshPack, xf: Transform3D, size: Vector3) -> void:
	var b := xf.basis
	var body := size.y - 0.25
	p.box(xf * Vector3(0, body * 0.5, 0), Vector3(size.x, body, size.z), b, 0.25, METAL)
	var turn := xf.origin.x * 0.7 + xf.origin.z
	for fx in [-0.23, 0.23]:
		var fc := xf * Vector3(fx * size.x, body, 0)
		p.prism(fc, size.z * 0.29, 0.25, 16, 0.25, DARK * 0.6)
		var fb := b * Basis(Vector3.UP, turn)
		p.box(fc + Vector3(0, 0.27, 0), Vector3(size.z * 0.53, 0.04, 0.12), fb, 0.25, STEEL)
		p.box(fc + Vector3(0, 0.27, 0), Vector3(0.12, 0.04, size.z * 0.53), fb, 0.25, STEEL)


## The water tank: four legs with cross braces, a platform, the barrel and its cone cap (size: about 5.5 x 11.4 x 5.5).
func _water_tank(p: MeshPack, xf: Transform3D, _size: Vector3) -> void:
	var wt := xf.origin
	for c in [Vector2(-1.6, -1.6), Vector2(1.6, -1.6), Vector2(1.6, 1.6), Vector2(-1.6, 1.6)]:
		p.box(wt + Vector3(c.x, 2.2, c.y), Vector3(0.3, 4.4, 0.3), Basis.IDENTITY, 0.25, STEEL)
	p.strut(wt + Vector3(-1.6, 0.4, -1.6), wt + Vector3(1.6, 4.0, -1.6), 0.12, STEEL)
	p.strut(wt + Vector3(-1.6, 0.4, 1.6), wt + Vector3(1.6, 4.0, 1.6), 0.12, STEEL)
	p.box(wt + Vector3(0, 4.5, 0), Vector3(4.2, 0.2, 4.2), Basis.IDENTITY, 0.25, DARK)
	p.prism(wt + Vector3(0, 4.6, 0), 2.6, 5.4, 18, 0.25, METAL * 0.9, Vector2(-1, -1), false)
	p.cone(wt + Vector3(0, 10.0, 0), 2.75, 1.4, 0.0, 18, DARK)


func _car(p: MeshPack, xf: Transform3D, size: Vector3) -> void:
	var L := size.x
	var Wd := size.z
	var paint := Color(0.5, 0.6, 1.0)
	var b := xf.basis
	p.box(xf * Vector3(0, 0.6, 0), Vector3(L, 0.62, Wd), b, 0.25, paint)
	p.box(xf * Vector3(0.12 * L, 0.28, 0), Vector3(L * 0.96, 0.18, Wd * 0.92), b, 0.25, DARK * 0.5)
	p.box(xf * Vector3(-0.06 * L, 1.15, 0), Vector3(L * 0.5, 0.5, Wd * 0.86), b, 0.25, Color(0.15, 0.17, 0.26))
	for wx in [-0.32, 0.32]:
		for wz in [-1.0, 1.0]:
			p.box(xf * Vector3(wx * L, 0.33, wz * (Wd * 0.5 - 0.12)), Vector3(0.66, 0.66, 0.26), b, 0.25, DARK * 0.4)
	var fwd := b.x.normalized()
	var side := b.z.normalized()
	for s in [-1.0, 1.0]:
		_lights.panel(xf * Vector3(L * 0.5 + 0.01, 0.72, s * Wd * 0.33), fwd, 0.4, 0.12, _lit(Skyline.L_WARM))
		_lights.panel(xf * Vector3(-L * 0.5 - 0.01, 0.74, s * Wd * 0.33), -fwd, 0.45, 0.1, _lit(Skyline.L_TAIL))
		# A neon strip along each sill.
		_lights.panel(xf * Vector3(0, 0.36, s * (Wd * 0.5 + 0.005)), side * s, L * 0.8, 0.05, _lit(Skyline.L_MAGENTA))
