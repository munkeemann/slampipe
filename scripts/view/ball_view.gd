class_name BallView
extends Node3D
## The ball: a dark armoured sphere with glowing seams, a soft shadow projected straight down onto whatever is
## under it (pitch, ramp or deck) so you can judge its height, and a short trail when it flies fast.

const TRAIL := 10

var _body: Node3D
var _shadow: Decal
var _trail: Array[MeshInstance3D] = []
var _trail_pos: Array[Vector3] = []
var _trail_t := 0.0
const BACKSPIN := 16.0           # rad/s in flight off a throw: about 2.5 turns a second
var _spin := Basis()


func _ready() -> void:
	_body = Node3D.new()
	add_child(_body)
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = Ball.RADIUS
	sm.height = Ball.RADIUS * 2.0
	core.mesh = sm
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color(0.12, 0.12, 0.15)
	shell.metallic = 0.6
	shell.roughness = 0.35
	core.material_override = shell
	_body.add_child(core)
	var seam_mat := StandardMaterial3D.new()
	seam_mat.albedo_color = Color(1.0, 0.85, 0.35)
	seam_mat.emission_enabled = true
	seam_mat.emission = Color(1.0, 0.8, 0.3)
	seam_mat.emission_energy_multiplier = 4.0
	for rot in [Vector3.ZERO, Vector3(90, 0, 0), Vector3(0, 0, 90)]:
		var seam := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = Ball.RADIUS * 0.97
		tm.outer_radius = Ball.RADIUS * 1.05
		seam.mesh = tm
		seam.rotation_degrees = rot
		seam.material_override = seam_mat
		_body.add_child(seam)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.85, 0.45)
	light.light_energy = 1.2
	light.omni_range = 3.0
	add_child(light)
	_shadow = Decal.new()
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.75))
	g.set_color(1, Color(0, 0, 0, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	_shadow.texture_albedo = tex
	_shadow.top_level = true
	add_child(_shadow)
	var ghost_mat := StandardMaterial3D.new()
	ghost_mat.albedo_color = Color(1.0, 0.8, 0.35, 0.35)
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in TRAIL:
		var gmesh := MeshInstance3D.new()
		var gs := SphereMesh.new()
		gs.radius = Ball.RADIUS * (1.0 - float(i) / TRAIL) * 0.8
		gs.height = gs.radius * 2.0
		gs.radial_segments = 8
		gs.rings = 4
		gmesh.mesh = gs
		gmesh.material_override = ghost_mat
		gmesh.top_level = true
		gmesh.visible = false
		add_child(gmesh)
		_trail.append(gmesh)


func sync(b: Ball, alpha: float, dt: float) -> void:
	var p := b.prev_pos.lerp(b.pos, alpha)
	position = p
	var v := b.vel
	if b.holder == null and v.length() > 0.2:
		var axis := Vector3.UP.cross(v).normalized()
		if axis.length_squared() > 0.5:
			if b.kind == "pass" or b.kind == "shot":
				# In flight off a throw: backspin, like a jump shot's (the top turns back toward the thrower).
				_spin = Basis(-axis, BACKSPIN * dt) * _spin
			else:
				# Bouncing and rolling: it turns the way it goes.
				_spin = Basis(axis, v.length() / Ball.RADIUS * dt) * _spin
	_body.basis = _spin.orthonormalized()
	# Shadow straight down on whatever is under the ball.
	var gy := Arena.ground_y(p.x, p.z)
	var h := maxf(p.y - gy, 0.0)
	var w := clampf(1.3 - h * 0.05, 0.5, 1.3)
	_shadow.global_position = Vector3(p.x, gy + 0.6, p.z)
	_shadow.size = Vector3(w, 3.0, w)
	_shadow.modulate = Color(1, 1, 1, clampf(1.0 - h * 0.06, 0.25, 1.0))
	_shadow.visible = Arena.hole_dist(p) > Arena.HOLE_R or p.y > Arena.HOLE_Y
	# Trail.
	_trail_t += dt
	if _trail_t > 0.025:
		_trail_t = 0.0
		_trail_pos.push_front(p)
		if _trail_pos.size() > TRAIL:
			_trail_pos.pop_back()
	var fast := b.holder == null and v.length() > 9.0
	for i in TRAIL:
		_trail[i].visible = fast and i < _trail_pos.size()
		if _trail[i].visible:
			_trail[i].global_position = _trail_pos[i]
