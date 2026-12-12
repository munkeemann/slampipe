class_name MeshPack
extends RefCounted
## Gathers many quads and boxes into one mesh surface (the city's towers, the roof's machinery), so a whole district
## or every bolt of the roof is a single draw. Plain arrays, no SurfaceTool: thousands of towers build in a blink.
## Quads are given counter-clockwise as seen from their front; Godot wants clockwise fronts, so they're wound here.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var uvs := PackedVector2Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()

# A box's faces: [normal, right, up] with right x up = normal, so the corners -r-u, +r-u, +r+u, -r+u go round
# counter-clockwise from the front.
const FACES := [
	[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP],     # +x (FORWARD is -z)
	[Vector3.LEFT, Vector3.BACK, Vector3.UP],         # -x
	[Vector3.BACK, Vector3.RIGHT, Vector3.UP],        # +z
	[Vector3.FORWARD, Vector3.LEFT, Vector3.UP],      # -z
	[Vector3.UP, Vector3.RIGHT, Vector3.FORWARD],     # top
	[Vector3.DOWN, Vector3.RIGHT, Vector3.BACK],      # bottom
]


func is_empty() -> bool:
	return verts.is_empty()


func tris() -> int:
	return idx.size() / 3


## A flat quad, p0..p3 counter-clockwise from its front, each corner with its own UV.
func quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t0: Vector2, t1: Vector2, t2: Vector2, t3: Vector2,
		c := Color.WHITE) -> void:
	var n := (p1 - p0).cross(p2 - p0).normalized()
	var b := verts.size()
	verts.append_array([p0, p1, p2, p3])
	norms.append_array([n, n, n, n])
	uvs.append_array([t0, t1, t2, t3])
	cols.append_array([c, c, c, c])
	idx.append_array([b, b + 2, b + 1, b, b + 3, b + 2])


## A quad with one UV on every corner: a palette light (all of it one texel, so no mip level ever blends colours).
func quad_at(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: Vector2, c := Color.WHITE) -> void:
	quad(p0, p1, p2, p3, t, t, t, t, c)


## A rectangle centred at `at`, facing `n` (its up as close to world up as the facing allows), w wide and h tall.
func panel(at: Vector3, n: Vector3, w: float, h: float, t: Vector2, c := Color.WHITE) -> void:
	var up := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var r := up.cross(n).normalized() * (w * 0.5)
	var u := n.cross(r).normalized() * (h * 0.5)
	quad_at(at - r - u, at + r - u, at + r + u, at - r + u, t, c)


## A box at `center` (turned by `basis`), its faces box-mapped in world metres times `scale` (or every corner at `at`
## when at.x >= 0: a palette light). No bottom unless asked: most boxes stand on something.
func box(center: Vector3, size: Vector3, basis := Basis.IDENTITY, scale := 0.25, c := Color.WHITE, bottom := false,
		at := Vector2(-1, -1)) -> void:
	var h := size * 0.5
	for k in FACES.size():
		if k == 5 and not bottom:
			continue
		var f: Array = FACES[k]
		var n: Vector3 = f[0]
		var r: Vector3 = f[1]
		var u: Vector3 = f[2]
		var hn := absf(n.dot(h))
		var hr := absf(r.dot(h))
		var hu := absf(u.dot(h))
		var wn := basis * n
		var wr := basis * r
		var wu := basis * u
		var mid := center + wn * hn
		var p := [mid - wr * hr - wu * hu, mid + wr * hr - wu * hu, mid + wr * hr + wu * hu, mid - wr * hr + wu * hu]
		if at.x >= 0.0:
			quad_at(p[0], p[1], p[2], p[3], at, c)
		else:
			var t := []
			for q: Vector3 in p:
				t.append(Vector2(q.dot(wr), -q.dot(wu)) * scale)
			quad(p[0], p[1], p[2], p[3], t[0], t[1], t[2], t[3], c)


## An upright prism (a cylinder of `sides`) standing on `base`: radius r, height h, with its top (not its bottom).
## UVs wrap round it, `scale` per metre.
func prism(base: Vector3, r: float, h: float, sides := 12, scale := 0.25, c := Color.WHITE, at := Vector2(-1, -1),
		top := true) -> void:
	var circ := TAU * r
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := Vector3(sin(a0), 0, cos(a0))
		var d1 := Vector3(sin(a1), 0, cos(a1))
		var p0 := base + d0 * r
		var p1 := base + d1 * r
		var up := Vector3(0, h, 0)
		if at.x >= 0.0:
			quad_at(p0, p1, p1 + up, p0 + up, at, c)
		else:
			var u0 := circ * i / sides * scale
			var u1 := circ * (i + 1) / sides * scale
			quad(p0, p1, p1 + up, p0 + up, Vector2(u0, h * scale), Vector2(u1, h * scale), Vector2(u1, 0), Vector2(u0, 0), c)
	if top:
		var cen := base + Vector3(0, h, 0)
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var p0 := cen + Vector3(sin(a0), 0, cos(a0)) * r
			var p1 := cen + Vector3(sin(a1), 0, cos(a1)) * r
			var t := at if at.x >= 0.0 else Vector2(0.5, 0.5)
			# A fan triangle as a degenerate quad (the centre twice).
			quad(cen, p0, p1, cen, t if at.x >= 0.0 else Vector2(cen.x, cen.z) * scale,
					t if at.x >= 0.0 else Vector2(p0.x, p0.z) * scale, t if at.x >= 0.0 else Vector2(p1.x, p1.z) * scale,
					t if at.x >= 0.0 else Vector2(cen.x, cen.z) * scale, c)


## A square bar t thick from a to b (struts, braces, cable runs).
func strut(a: Vector3, b: Vector3, t: float, c := Color.WHITE, at := Vector2(-1, -1)) -> void:
	var y := b - a
	var len := y.length()
	if len < 1e-4:
		return
	y /= len
	var x := Vector3.UP.cross(y) if absf(y.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT.cross(y)
	x = x.normalized()
	var z := x.cross(y).normalized()
	box((a + b) * 0.5, Vector3(t, len, t), Basis(x, y, z), 0.25, c, true, at)


## A cone (or a cut-off cone up to r_top) standing on `base`.
func cone(base: Vector3, r: float, h: float, r_top := 0.0, sides := 12, c := Color.WHITE) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var d0 := Vector3(sin(a0), 0, cos(a0))
		var d1 := Vector3(sin(a1), 0, cos(a1))
		var up := Vector3(0, h, 0)
		var p0 := base + d0 * r
		var p1 := base + d1 * r
		var q1 := base + up + d1 * r_top
		var q0 := base + up + d0 * r_top
		# To a point, the top two corners are one (a triangle and a degenerate one).
		quad(p0, p1, q1, q0, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0), c)


## The mesh so far as one surface with `mat`.
func commit(mat: Material, mesh: ArrayMesh = null) -> ArrayMesh:
	if mesh == null:
		mesh = ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh
