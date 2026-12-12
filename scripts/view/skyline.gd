class_name Skyline
extends Node3D
## The city far below the roof (ArenaView puts the pitch on top of a skyscraper): thousands of towers on a street grid
## that thins out with distance, their lit windows an emission texture, neon signs and trims, haze lying between the
## tower tops, slow streams of flying traffic, and a few landmark towers on the horizon, the only things that rise
## near or past the roof. Built once from a fixed seed, so it is the same city every launch.
##
## Cheap to draw: the towers are merged into a few big meshes (SECTORS slices round the roof x 2 rings, each one mesh
## with a surface per material), no lights (the windows and neon are emission), fog (ArenaView) does the depth, and
## the only per-frame work is one UV offset for the traffic. Everything is a plain StandardMaterial3D with textures and
## vertex colours, so a glTF export (tools/arena_shot.gd) carries it to Blender as the game draws it.
##
## Heights are metres from the pitch (y = 0): the streets are at STREET_Y. Ordinary towers near the roof top out 60 m
## or more below it (the drop reads over the parapet); further out they climb to just under the roof, so from the
## pitch the far city shows as a band of lights over the glass. The haze lies at HAZE's heights between their tops.

const STREET_Y := -300.0
const SEED := 20261212
const LOT := 44.0            # the lot grid out to COARSE_R (streets on its lines, a tower in each lot)...
const FAR_LOT := 88.0        # ...and past it, bigger blocks, further apart
const COARSE_R := 1400.0
const CITY_R := 3400.0
const CLEAR := 14.0          # no neighbour within this of the host tower's walls (a street)
const SECTORS := 8
const RING_R := 900.0
const TEX := "res://assets/arena/"
# windows.png: 256 m across, 128 m tall (8 px a metre): four styles, each a 64 m stripe of 2 m columns and 4 m floors.
const TEX_W := 256.0
const TEX_H := 128.0
const STRIPE := 64.0
const COL := 2.0
const STYLE_WEIGHTS := [0.3, 0.3, 0.2, 0.2]   # offices, homes, dark glass, old blocks
# The haze: [height, tile size (m), turn (rad), alpha].
const HAZE := [[-58.0, 1100.0, 0.0, 0.5], [-125.0, 1500.0, 0.6, 0.6]]
const HAZE_SIZE := 9000.0
const HAZE_COLOR := Color(0.5, 0.36, 0.66)
const TRAFFIC_SPEED := 22.0  # m/s along a lane
const TRAFFIC_TILE := 60.0   # m of lane per repeat of traffic.png
# Landmarks: [x, z, half width, kind, top y]. The only towers that reach the roof's height, all far off.
const LANDMARKS := [
	[260.0, 1500.0, 26.0, "spire", 150.0],
	[2300.0, 260.0, 110.0, "slab", 240.0],
	[-700.0, -2000.0, 250.0, "arcology", 60.0],
	[-2400.0, 1100.0, 34.0, "twins", 170.0],
	[2700.0, 2500.0, 30.0, "needle", 380.0],
	[1500.0, -2300.0, 60.0, "slab", 120.0],
	[-250.0, -3000.0, 30.0, "needle", 300.0],
	[-2800.0, -2100.0, 28.0, "spire", 190.0],
	[3100.0, -700.0, 32.0, "twins", 140.0],
	[900.0, 3100.0, 230.0, "arcology", 80.0],
]
# Downtowns: taller towers round these, [x, z, radius, extra height].
const DOWNTOWNS := [[1500.0, 600.0, 500.0, 70.0], [-900.0, 1700.0, 450.0, 60.0], [300.0, -2000.0, 600.0, 60.0],
		[2300.0, -1100.0, 500.0, 50.0], [-2200.0, -800.0, 500.0, 80.0], [600.0, 2700.0, 500.0, 80.0],
		[-1600.0, 2600.0, 400.0, 70.0], [2900.0, 1300.0, 450.0, 80.0]]

# Light palette slots (lights.png, tools/make_arena_textures.py).
const L_FLOOD := 0
const L_RED := 1
const L_MAGENTA := 2
const L_CYAN := 3
const L_VIOLET := 4
const L_SODIUM := 5
const L_RAIL := 6
const L_LIME := 7
const L_PINK := 8
const L_WARM := 9
const L_TAIL := 10
const L_BLUE := 11
const L_DIM := 12
const NEONS := [L_MAGENTA, L_CYAN, L_VIOLET, L_PINK, L_SODIUM, L_BLUE]

static var _mats := {}
static var _texs := {}

var build_ms := 0.0
var towers := 0
var _rng := RandomNumberGenerator.new()
var _chunks := {}            # chunk key -> {"facade", "roofs", "lights", "signs": MeshPack}
var _host := Rect2()


## The UV of a palette slot.
static func light_uv(slot: int) -> Vector2:
	return Vector2((slot + 0.5) / 16.0, 0.5)


## A texture from assets/arena with mipmaps (the import doesn't make them, and far windows would shimmer without).
static func tex(file: String, mips := true) -> Texture2D:
	var key := "%s:%s" % [file, mips]
	if _texs.has(key):
		return _texs[key]
	var path := TEX + file
	var img: Image = null
	if ResourceLoader.exists(path):
		var t := load(path) as Texture2D
		if t != null:
			if not mips:
				_texs[key] = t
				return t
			img = t.get_image()
	if (img == null or img.is_empty()) and FileAccess.file_exists(path):   # not imported yet
		img = Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		push_warning("Skyline: no texture %s" % path)
		return null
	if img.is_compressed():
		img.decompress()
	if mips and not img.has_mipmaps():
		img.generate_mipmaps()
	var it := ImageTexture.create_from_image(img)
	_texs[key] = it
	return it


static func _glow(m: StandardMaterial3D, file: String, energy: float) -> void:
	m.emission_enabled = true
	m.emission = Color.WHITE
	m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY   # as glTF and Blender do it
	m.emission_texture = tex(file)
	m.emission_energy_multiplier = energy


## The city's and the roof's shared materials, made once.
static func mat(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	match key:
		"facade":
			m.albedo_color = Color(0.06, 0.065, 0.085)
			m.vertex_color_use_as_albedo = true
			m.roughness = 0.5
			m.metallic = 0.3
			_glow(m, "windows.png", 2.0)
		"roofs":
			m.albedo_color = Color(0.08, 0.082, 0.095)
			m.vertex_color_use_as_albedo = true
			m.roughness = 0.9
		"lights":
			m.albedo_color = Color.BLACK
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			_glow(m, "lights.png", 4.0)
		"signs":
			m.albedo_color = Color(0.02, 0.02, 0.03)
			m.roughness = 0.4
			_glow(m, "signs.png", 2.6)
		"haze":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.albedo_color = HAZE_COLOR
			m.albedo_texture = tex("haze.png")
		"traffic":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.albedo_color = Color.BLACK          # the texture's alpha says where a streak is; the light is emission
			m.albedo_texture = tex("traffic.png")
			_glow(m, "traffic.png", 3.5)
	_mats[key] = m
	return m


func _process(delta: float) -> void:
	var m := mat("traffic")
	m.uv1_offset.x = fposmod(m.uv1_offset.x - delta * TRAFFIC_SPEED / TRAFFIC_TILE, 1.0)


## Builds it all round the host tower (its roof's footprint in x, z; the roof's walls go down from wall_top). The
## meshes are made once a run and shared after that (a new match, a tool starting the game again).
func build(host: Rect2, wall_top: float) -> void:
	var t0 := Time.get_ticks_usec()
	var key := "%s %s" % [host, wall_top]
	if _cache_key != key:
		_cache = _make(host, wall_top)
		_cache_key = key
		_cache_towers = towers
	towers = _cache_towers
	for e in _cache:
		var mi := MeshInstance3D.new()
		mi.name = e[0]
		mi.mesh = e[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	build_ms = (Time.get_ticks_usec() - t0) / 1000.0


static var _cache := []           # [[node name, mesh], ...]
static var _cache_key := ""
static var _cache_towers := 0


func _make(host: Rect2, wall_top: float) -> Array:
	_host = host
	_rng.seed = SEED
	towers = 0
	# The host tower's own walls, down to the street.
	var hp := _chunk(host.get_center())
	_walls(hp, host.position.x, host.position.y, host.end.x, host.end.y, STREET_Y, wall_top, 0, 1.7, 0.0)
	_grid()
	for lm in LANDMARKS:
		_landmark(lm)
	var out := []
	var keys := _chunks.keys()
	keys.sort()
	for key in keys:
		var ch: Dictionary = _chunks[key]
		var mesh := ArrayMesh.new()
		for part in ["facade", "roofs", "lights", "signs"]:
			var p: MeshPack = ch[part]
			if not p.is_empty():
				p.commit(mat(part), mesh)
		out.append(["City%s" % key, mesh])
	out.append_array(_haze())
	out.append(["Traffic", _traffic()])
	_chunks.clear()
	return out


# --- the grid ---------------------------------------------------------------------------------------------------------


## Which merged mesh a point goes in: its slice round the roof and near or far ring.
func _chunk(p: Vector2) -> Dictionary:
	var s := posmod(int(floor((atan2(p.y, p.x) + PI) / TAU * SECTORS)), SECTORS)
	var key := "%s%d" % ["Near" if p.length() < RING_R else "Far", s]
	if not _chunks.has(key):
		_chunks[key] = {"facade": MeshPack.new(), "roofs": MeshPack.new(), "lights": MeshPack.new(),
				"signs": MeshPack.new()}
	return _chunks[key]


## How far (x, z) is from the host tower's walls (0 inside).
func _host_dist(p: Vector2) -> float:
	var dx := maxf(maxf(_host.position.x - p.x, p.x - _host.end.x), 0.0)
	var dz := maxf(maxf(_host.position.y - p.y, p.y - _host.end.y), 0.0)
	return Vector2(dx, dz).length()


func _grid() -> void:
	var n := int(CITY_R / LOT) + 1
	for i in range(-n, n):
		for j in range(-n, n):
			var c := Vector2((i + 0.5) * LOT, (j + 0.5) * LOT)
			var r := c.length()
			if r > CITY_R:
				continue
			var lot := LOT
			if r > COARSE_R:
				# Out here a block is 2 x 2 lots: only its first lot builds, bigger.
				if posmod(i, 2) != 0 or posmod(j, 2) != 0:
					continue
				lot = FAR_LOT
				c = Vector2(i * LOT + LOT, j * LOT + LOT)
			_lot(c, lot, r)


## One lot: maybe a tower, its size and height by how far out it is (and how near a downtown).
func _lot(c: Vector2, lot: float, r: float) -> void:
	var keep := 1.0 if r < 900.0 else lerpf(1.0, 0.7, clampf((r - 900.0) / (CITY_R - 900.0), 0.0, 1.0))
	# The rng runs the same way whether or not the lot builds, so a change out here can't reshuffle the near city.
	var roll := _rng.randf()
	var fw := _rng.randf_range(0.45, 0.8) * lot
	var fd := _rng.randf_range(0.45, 0.8) * lot
	var jx := _rng.randf_range(-0.5, 0.5) * (lot * 0.82 - fw)
	var jz := _rng.randf_range(-0.5, 0.5) * (lot * 0.82 - fd)
	var hroll := _rng.randf()
	var hroll2 := _rng.randf()
	var style := _pick_style(_rng.randf())
	var seed2 := _rng.randi()
	if roll > keep or roll < 0.06:   # a few empty lots (plazas, low blocks hidden in the haze)
		return
	var p := c + Vector2(jx, jz)
	var x0 := p.x - fw * 0.5
	var x1 := p.x + fw * 0.5
	var z0 := p.y - fd * 0.5
	var z1 := p.y + fd * 0.5
	var gx := maxf(maxf(_host.position.x - x1, x0 - _host.end.x), 0.0)
	var gz := maxf(maxf(_host.position.y - z1, z0 - _host.end.y), 0.0)
	if Vector2(gx, gz).length() < CLEAR:
		return
	var d := _host_dist(p)
	# Near the roof the towers stay well down (the drop reads from the roof's edge); further out they climb, so from
	# the pitch the far city makes a skyline over the parapet.
	var far := clampf((d - 250.0) / 1600.0, 0.0, 1.0)
	var h := lerpf(lerpf(95.0, 140.0, far), lerpf(235.0, 285.0, far), pow(hroll, 0.85))
	for dt in DOWNTOWNS:
		h += float(dt[3]) * exp(-pow(p.distance_to(Vector2(dt[0], dt[1])) / float(dt[2]), 2.0))
	if hroll2 < 0.14:
		h *= 0.5       # the odd low block: deep canyons between the towers
	var cap := lerpf(-62.0, -6.0, far) - hroll2 * 30.0
	var top := minf(STREET_Y + h, cap)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed2
	_tower(_chunk(p), x0, z0, x1, z1, top, style, rng, d)


func _pick_style(u: float) -> int:
	for k in STYLE_WEIGHTS.size():
		u -= STYLE_WEIGHTS[k]
		if u < 0.0:
			return k
	return 0


# --- towers -----------------------------------------------------------------------------------------------------------


## A tower: walls of lit windows, a roof, maybe a setback crown, roof clutter, a neon trim, corner strips, aviation
## lights and signs.
func _tower(ch: Dictionary, x0: float, z0: float, x1: float, z1: float, top: float, style: int,
		rng: RandomNumberGenerator, d: float) -> void:
	towers += 1
	var tint := Color.from_hsv(rng.randf_range(0.55, 0.75), rng.randf_range(0.05, 0.25), rng.randf_range(0.75, 1.15))
	var sx := rng.randf_range(0.9, 1.4)
	var v0 := float(rng.randi_range(0, 31)) * 4.0 / TEX_H
	var body_top := top
	var crown := rng.randf() < 0.4 and (top - STREET_Y) > 90.0
	if crown:
		body_top = top - rng.randf_range(8.0, 28.0)
	_walls(ch, x0, z0, x1, z1, STREET_Y, body_top, style, sx, v0, tint, rng)
	_roof(ch.roofs, x0, z0, x1, z1, body_top, tint)
	var cx0 := x0
	var cz0 := z0
	var cx1 := x1
	var cz1 := z1
	if crown:
		var ix := (x1 - x0) * rng.randf_range(0.12, 0.28)
		var iz := (z1 - z0) * rng.randf_range(0.12, 0.28)
		cx0 += ix
		cx1 -= ix
		cz0 += iz
		cz1 -= iz
		_walls(ch, cx0, cz0, cx1, cz1, body_top, top, rng.randi_range(0, 3), sx, v0, tint, rng)
		_roof(ch.roofs, cx0, cz0, cx1, cz1, top, tint)
	var lights: MeshPack = ch.lights
	# Roof clutter on the near towers (seen from above).
	if d < 700.0:
		for k in rng.randi_range(0, 3):
			var w := rng.randf_range(3.0, 9.0)
			var dd := rng.randf_range(3.0, 7.0)
			var hh := rng.randf_range(2.0, 6.0)
			var px := rng.randf_range(cx0 + w * 0.5 + 1.0, maxf(cx0 + w * 0.5 + 1.0, cx1 - w * 0.5 - 1.0))
			var pz := rng.randf_range(cz0 + dd * 0.5 + 1.0, maxf(cz0 + dd * 0.5 + 1.0, cz1 - dd * 0.5 - 1.0))
			(ch.roofs as MeshPack).box(Vector3(px, top + hh * 0.5, pz), Vector3(w, hh, dd), Basis.IDENTITY, 0.25,
					tint * 0.8)
	# A neon trim round the top.
	if rng.randf() < 0.22 and d < 2200.0:
		var slot: int = NEONS[rng.randi() % NEONS.size()]
		_trim(lights, cx0, cz0, cx1, cz1, top - 1.2, top - 0.4, slot)
		if crown and rng.randf() < 0.5:
			_trim(lights, x0, z0, x1, z1, body_top - 1.0, body_top - 0.4, slot)
	# Light strips down the corners of some tall towers.
	if rng.randf() < 0.1 and top > -120.0:
		var slot2: int = NEONS[rng.randi() % NEONS.size()]
		var y_lo := lerpf(top, STREET_Y, rng.randf_range(0.3, 0.6))
		for c in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]:
			var out := (Vector3(c.x, 0, c.y) - Vector3((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5)).normalized()
			var at := Vector3(c.x, (body_top + y_lo) * 0.5, c.y) + out * 0.3
			lights.panel(at, out, 0.7, body_top - y_lo, light_uv(slot2))
	# Aviation lights on the taller ones.
	if top > -90.0 and rng.randf() < 0.5:
		for c in [Vector2(cx0, cz0), Vector2(cx1, cz1)]:
			_beacon(lights, Vector3(c.x, top + 0.6, c.y), 1.0, L_RED)
	# Signs on the near and middle towers.
	if d < 1500.0 and rng.randf() < 0.28:
		_sign(ch.signs, x0, z0, x1, z1, body_top, rng)


## Four walls of windows from y0 up to y1 round the box (x0, z0)-(x1, z1). Wide walls are cut into pieces no wider
## than a style's stripe, each its own run of windows.
func _walls(ch: Dictionary, x0: float, z0: float, x1: float, z1: float, y0: float, y1: float, style: int, sx: float,
		v0: float, tint := Color.WHITE, rng: RandomNumberGenerator = null) -> void:
	walls(ch.facade, x0, z0, x1, z1, y0, y1, style, sx, v0, tint, rng if rng != null else _rng)


## The same into any pack (the roof's stair house uses it): style is windows.png's stripe, sx how much wider than
## 2 m its columns are, v0 where in the texture the top floor starts.
static func walls(facade: MeshPack, x0: float, z0: float, x1: float, z1: float, y0: float, y1: float, style: int,
		sx: float, v0: float, tint: Color, rng: RandomNumberGenerator) -> void:
	# Bottom-left to bottom-right of each wall, seen from outside.
	var sides := [[Vector2(x1, z0), Vector2(x0, z0)], [Vector2(x0, z1), Vector2(x1, z1)],
			[Vector2(x1, z1), Vector2(x1, z0)], [Vector2(x0, z0), Vector2(x0, z1)]]
	var sy := rng.randf_range(0.9, 1.2)
	var vt := v0
	var vb := v0 + (y1 - y0) / (sy * TEX_H)
	for w in sides:
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		var len := a.distance_to(b)
		var cols := maxi(1, roundi(len / (COL * sx)))
		var max_cols := int(STRIPE / COL) - 2
		var pieces := int(ceil(float(cols) / max_cols))
		var per := int(ceil(float(cols) / pieces))
		for k in pieces:
			var c0 := k * per
			var c1 := mini(cols, (k + 1) * per)
			if c1 <= c0:
				continue
			var pa := a.lerp(b, float(c0) / cols)
			var pb := a.lerp(b, float(c1) / cols)
			var off := rng.randi_range(0, int(STRIPE / COL) - (c1 - c0)) * COL
			var u0 := (style * STRIPE + off) / TEX_W
			var u1 := u0 + (c1 - c0) * COL / TEX_W
			facade.quad(Vector3(pa.x, y0, pa.y), Vector3(pb.x, y0, pb.y), Vector3(pb.x, y1, pb.y), Vector3(pa.x, y1, pa.y),
					Vector2(u0, vb), Vector2(u1, vb), Vector2(u1, vt), Vector2(u0, vt), tint)


func _roof(roofs: MeshPack, x0: float, z0: float, x1: float, z1: float, y: float, tint: Color) -> void:
	roofs.quad(Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0),
			Vector2(x0, z1) / 32.0, Vector2(x1, z1) / 32.0, Vector2(x1, z0) / 32.0, Vector2(x0, z0) / 32.0, tint)


## A glowing band round a box's walls from y0 to y1, a hair out from them.
func _trim(lights: MeshPack, x0: float, z0: float, x1: float, z1: float, y0: float, y1: float, slot: int) -> void:
	var e := 0.25
	var t := light_uv(slot)
	x0 -= e
	z0 -= e
	x1 += e
	z1 += e
	lights.quad_at(Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0), t)
	lights.quad_at(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), t)
	lights.quad_at(Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), t)
	lights.quad_at(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), t)


## A small light seen from every side: two crossed panels.
func _beacon(lights: MeshPack, at: Vector3, s: float, slot: int) -> void:
	lights.panel(at, Vector3.BACK, s, s, light_uv(slot))
	lights.panel(at, Vector3.RIGHT, s, s, light_uv(slot))


## A neon sign on one wall: a tall blade or a wide banner near the top.
func _sign(signs: MeshPack, x0: float, z0: float, x1: float, z1: float, top: float, rng: RandomNumberGenerator) -> void:
	var sides := [[Vector2(x1, z0), Vector2(x0, z0), Vector3.FORWARD], [Vector2(x0, z1), Vector2(x1, z1), Vector3.BACK],
			[Vector2(x1, z1), Vector2(x1, z0), Vector3.RIGHT], [Vector2(x0, z0), Vector2(x0, z1), Vector3.LEFT]]
	var w: Array = sides[rng.randi() % 4]
	var a: Vector2 = w[0]
	var b: Vector2 = w[1]
	var n: Vector3 = w[2]
	var len := a.distance_to(b)
	var along := (b - a).normalized()
	var blade := rng.randf() < 0.55
	var sw: float
	var sh: float
	var cell: int
	var t0: Vector2
	var t1: Vector2
	if blade:
		sw = rng.randf_range(3.5, 6.0)
		sh = sw * 4.0
		cell = rng.randi() % 8
		t0 = Vector2(cell * 0.125, 0.5)
		t1 = Vector2(cell * 0.125 + 0.125, 0.0)
	else:
		sw = minf(len * rng.randf_range(0.5, 0.85), 34.0)
		sh = sw * 0.25
		cell = rng.randi() % 8
		var cx := (cell % 2) * 0.5
		var cy := 0.5 + floorf(cell / 2.0) * 0.125
		t0 = Vector2(cx, cy + 0.125)
		t1 = Vector2(cx + 0.5, cy)
	if sw > len * 0.95:
		return
	var s := rng.randf_range(sw * 0.5, len - sw * 0.5)
	var y1 := top - rng.randf_range(2.0, 6.0) if not blade else top - rng.randf_range(4.0, 40.0)
	var y0 := y1 - sh
	if y0 < STREET_Y + 20.0:
		return
	var m := a + along * s
	var out := n * 0.4
	var pa := Vector3(m.x - along.x * sw * 0.5, 0, m.y - along.y * sw * 0.5) + out
	var pb := Vector3(m.x + along.x * sw * 0.5, 0, m.y + along.y * sw * 0.5) + out
	signs.quad(Vector3(pa.x, y0, pa.z), Vector3(pb.x, y0, pb.z), Vector3(pb.x, y1, pb.z), Vector3(pa.x, y1, pa.z),
			Vector2(t0.x, t0.y), Vector2(t1.x, t0.y), Vector2(t1.x, t1.y), Vector2(t0.x, t1.y))


# --- landmarks --------------------------------------------------------------------------------------------------------


func _landmark(lm: Array) -> void:
	var p := Vector2(lm[0], lm[1])
	var hw: float = lm[2]
	var kind: String = lm[3]
	var top: float = lm[4]
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + int(p.x) * 7 + int(p.y)
	var ch := _chunk(p)
	var lights: MeshPack = ch.lights
	towers += 1
	match kind:
		"spire", "needle":
			# Tapering tiers, a halo ring round the upper part, a mast with a light on top.
			var tiers := 4
			var y := STREET_Y
			var w := hw
			for k in tiers:
				var y1 := lerpf(STREET_Y, top, float(k + 1) / tiers)
				_walls(ch, p.x - w, p.y - w, p.x + w, p.y + w, y, y1, (k + 1) % 4, 1.2, rng.randf(), Color.WHITE, rng)
				_roof(ch.roofs, p.x - w, p.y - w, p.x + w, p.y + w, y1, Color.WHITE)
				_trim(lights, p.x - w, p.y - w, p.x + w, p.y + w, y1 - 1.5, y1 - 0.3, L_VIOLET if k % 2 else L_CYAN)
				y = y1
				w *= 0.72
			var ring_y := lerpf(STREET_Y, top, 0.8)
			_halo(lights, Vector3(p.x, ring_y, p.y), hw * 1.9, 3.0, L_MAGENTA if kind == "spire" else L_VIOLET)
			lights.box(Vector3(p.x, top + 30.0, p.y), Vector3(1.2, 60.0, 1.2), Basis.IDENTITY, 0.25, Color.WHITE,
					false, light_uv(L_DIM))
			_beacon(lights, Vector3(p.x, top + 61.0, p.y), 3.0, L_RED)
		"slab":
			var dz := hw * 0.38
			_walls(ch, p.x - dz, p.y - hw, p.x + dz, p.y + hw, STREET_Y, top - 20.0, 0, 1.3, rng.randf(), Color.WHITE, rng)
			_roof(ch.roofs, p.x - dz, p.y - hw, p.x + dz, p.y + hw, top - 20.0, Color.WHITE)
			_walls(ch, p.x - dz * 0.7, p.y - hw * 0.8, p.x + dz * 0.7, p.y + hw * 0.8, top - 20.0, top, 2, 1.3, 0.0,
					Color.WHITE, rng)
			_roof(ch.roofs, p.x - dz * 0.7, p.y - hw * 0.8, p.x + dz * 0.7, p.y + hw * 0.8, top, Color.WHITE)
			_trim(lights, p.x - dz, p.y - hw, p.x + dz, p.y + hw, top - 22.0, top - 20.5, L_CYAN)
			for s in [-1.0, 1.0]:   # light strips down the long faces
				for k in 3:
					var zz := p.y + (k - 1) * hw * 0.6
					lights.panel(Vector3(p.x + s * (dz + 0.4), (top + STREET_Y) * 0.5 + 40.0, zz), Vector3(s, 0, 0), 2.0,
							top - STREET_Y - 120.0, light_uv(L_CYAN if k == 1 else L_VIOLET))
			for c in [Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1)]:
				_beacon(lights, Vector3(p.x + c.x * dz * 0.7, top + 1.5, p.y + c.y * hw * 0.8), 2.5, L_RED)
		"arcology":
			var tiers := 6
			var y := STREET_Y
			for k in tiers:
				var w := hw * (1.0 - k * 0.15)
				var y1 := lerpf(STREET_Y, top, float(k + 1) / tiers)
				_walls(ch, p.x - w, p.y - w, p.x + w, p.y + w, y, y1, k % 4, 1.5, rng.randf(), Color.WHITE, rng)
				_roof(ch.roofs, p.x - w, p.y - w, p.x + w, p.y + w, y1, Color.WHITE)
				_trim(lights, p.x - w, p.y - w, p.x + w, p.y + w, y1 - 2.0, y1 - 0.5, L_SODIUM if k % 2 else L_MAGENTA)
				y = y1
			_beacon(lights, Vector3(p.x, top + 2.0, p.y), 4.0, L_RED)
		"twins":
			for s in [-1.0, 1.0]:
				var cx: float = p.x + s * hw * 1.9
				var t: float = top - (0.0 if s < 0.0 else 25.0)
				_walls(ch, cx - hw, p.y - hw, cx + hw, p.y + hw, STREET_Y, t, 2 if s < 0.0 else 0, 1.2, rng.randf(),
						Color.WHITE, rng)
				_roof(ch.roofs, cx - hw, p.y - hw, cx + hw, p.y + hw, t, Color.WHITE)
				_trim(lights, cx - hw, p.y - hw, cx + hw, p.y + hw, t - 1.5, t - 0.3, L_PINK)
				_beacon(lights, Vector3(cx, t + 1.5, p.y), 2.5, L_RED)
			# The skybridge between them, lit along its sides.
			var by := lerpf(STREET_Y, top, 0.62)
			(ch.roofs as MeshPack).box(Vector3(p.x, by, p.y), Vector3(hw * 1.8, 8.0, 14.0), Basis.IDENTITY)
			_trim(lights, p.x - hw * 0.9, p.y - 7.0, p.x + hw * 0.9, p.y + 7.0, by - 1.0, by + 1.0, L_CYAN)


## A glowing ring round a tower: a band of panels facing out, radius r, h tall.
func _halo(lights: MeshPack, c: Vector3, r: float, h: float, slot: int) -> void:
	var n := 40
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		var p0 := c + Vector3(sin(a0), 0, cos(a0)) * r
		var p1 := c + Vector3(sin(a1), 0, cos(a1)) * r
		var up := Vector3(0, h * 0.5, 0)
		lights.quad_at(p0 - up, p1 - up, p1 + up, p0 + up, light_uv(slot))


# --- haze and traffic -------------------------------------------------------------------------------------------------


## Layers of haze between the tower tops: big sheets of soft wisps, each tiled at its own size and turned its own way
## so the two never line up.
func _haze() -> Array:
	var out := []
	for k in HAZE.size():
		var spec: Array = HAZE[k]
		var y: float = spec[0]
		var tile: float = spec[1]
		var turn: float = spec[2]
		var p := MeshPack.new()
		var h := HAZE_SIZE * 0.5
		var corners := [Vector3(-h, y, h), Vector3(h, y, h), Vector3(h, y, -h), Vector3(-h, y, -h)]
		var t := []
		for c: Vector3 in corners:
			t.append(Vector2(c.x, c.z).rotated(turn) / tile)
		p.quad(corners[0], corners[1], corners[2], corners[3], t[0], t[1], t[2], t[3], Color(1, 1, 1, spec[3]))
		var m := mat("haze").duplicate() as StandardMaterial3D
		m.albedo_color = Color(HAZE_COLOR, spec[3])
		out.append(["Haze%d" % k, p.commit(m)])
	return out


## Lanes of flying traffic between the towers: ribbons along the streets at a few heights, headlights one way and
## tail lights the other, the texture sliding along them (_process).
func _traffic() -> ArrayMesh:
	var p := MeshPack.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 99
	var levels := [-105.0, -140.0, -180.0, -220.0]
	var made := 0
	var tries := 0
	while made < 34 and tries < 400:
		tries += 1
		var along_x := rng.randf() < 0.5
		var line := float(rng.randi_range(-40, 40)) * LOT
		var start := rng.randf_range(-2600.0, 1200.0)
		var length := rng.randf_range(900.0, 2200.0)
		var y: float = levels[rng.randi() % levels.size()] + rng.randf_range(-6.0, 6.0)
		# Not through the host tower or right past its walls.
		var near_line := absf(line - (_host.get_center().y if along_x else _host.get_center().x)) < 160.0
		var covers := start < 200.0 and start + length > -200.0
		if near_line and covers:
			continue
		made += 1
		for dir in [1.0, -1.0]:
			var off: float = dir * 3.0
			var v0 := 0.0 if dir > 0.0 else 0.5
			var u_len := length / TRAFFIC_TILE
			var a: Vector3
			var b: Vector3
			var side: Vector3
			if along_x:
				a = Vector3(start, y, line + off)
				b = Vector3(start + length, y, line + off)
				side = Vector3(0, 0, 1.2)
			else:
				a = Vector3(line + off, y, start)
				b = Vector3(line + off, y, start + length)
				side = Vector3(1.2, 0, 0)
			var ua := 0.0 if dir > 0.0 else u_len
			var ub := u_len if dir > 0.0 else 0.0
			# Flat ribbon, wound to face up.
			var q := [a - side, b - side, b + side, a + side]
			var n: Vector3 = (q[1] - q[0]).cross(q[2] - q[0])
			if n.y < 0.0:
				q = [a + side, b + side, b - side, a - side]
			p.quad(q[0], q[1], q[2], q[3], Vector2(ua, v0 + 0.5), Vector2(ub, v0 + 0.5), Vector2(ub, v0), Vector2(ua, v0))
	return p.commit(mat("traffic"))
