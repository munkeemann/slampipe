class_name BallView
extends Node3D
## The ball: a dark armoured sphere with glowing seams, a soft shadow projected straight down onto whatever is
## under it (pitch, ramp or deck) so you can judge its height, and a short trail when it flies fast.
## At the opening tip-off (Ball.tipoff) a gold ring on the floor marks where it will come down, a faint line runs up
## from it to the ball hanging high over centre court, and the ball's own glow is turned up so it's easy to find.
## Lined up for a kickoff after a score (Ball.kick "set"), two glowing lines across the floor: the kick line across
## centre court in the kicking team's colour, and the receivers' line Match.KICK_NEUTRAL back from it in theirs.

const TRAIL := 10
const MARK_R := 1.3              # the tip-off ring on the floor: about where you can catch it from
const MARK_COLOR := Color(1.0, 0.82, 0.35)

var _body: Node3D
var _shadow: Decal
var _mark: MeshInstance3D
var _line: MeshInstance3D
var _light: OmniLight3D
var _seam_mat: StandardMaterial3D
var _team := -2                  # whose colour the seams glow in now (-1: nobody's yet, gold)
var _mark_t := 0.0
var _kick_lines: Array[MeshInstance3D] = []   # the kickoff's: [the kick line, the receivers' line]
var _kick_drawn := -2            # the kicking team they're drawn for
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
	_seam_mat = seam_mat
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
	_light = light
	var mark_mat := StandardMaterial3D.new()
	mark_mat.albedo_color = MARK_COLOR
	mark_mat.emission_enabled = true
	mark_mat.emission = MARK_COLOR
	mark_mat.emission_energy_multiplier = 2.0
	mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring := TorusMesh.new()
	ring.inner_radius = MARK_R - 0.12
	ring.outer_radius = MARK_R
	ring.rings = 48
	ring.ring_segments = 6
	ring.material = mark_mat
	_mark = MeshInstance3D.new()
	_mark.name = "TipoffMark"
	_mark.mesh = ring
	_mark.top_level = true
	_mark.visible = false
	add_child(_mark)
	var line_mat := StandardMaterial3D.new()
	line_mat.albedo_color = Color(MARK_COLOR, 0.22)
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.035
	cyl.bottom_radius = 0.035
	cyl.height = 1.0
	cyl.radial_segments = 8
	cyl.rings = 1
	cyl.material = line_mat
	_line = MeshInstance3D.new()
	_line.name = "TipoffLine"
	_line.mesh = cyl
	_line.top_level = true
	_line.visible = false
	add_child(_line)
	for i in 2:
		var bar := BoxMesh.new()
		bar.size = Vector3(Arena.HALF_WID * 2.0, 0.02, 0.3 if i == 0 else 0.2)
		var km := StandardMaterial3D.new()
		km.emission_enabled = true
		km.emission_energy_multiplier = 1.6
		km.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bar.material = km
		var line := MeshInstance3D.new()
		line.name = "KickLine" if i == 0 else "KickNeutral"
		line.mesh = bar
		line.top_level = true
		line.visible = false
		add_child(line)
		_kick_lines.append(line)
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


## The ball's spin as drawn (the replay records it every tick and puts it back).
func spin_quat() -> Quaternion:
	return _spin.orthonormalized().get_rotation_quaternion()


func set_spin(q: Quaternion) -> void:
	_spin = Basis(q.normalized())
	if _body != null:
		_body.basis = _spin


func sync(b: Ball, alpha: float, dt: float) -> void:
	var p := b.prev_pos.lerp(b.pos, alpha)
	if b.holder != null:
		# Drawn in the carry that robot uses (Athlete.CARRY), where its arm holds it (CarryDraw).
		p += b.holder.carry_point() - b.holder.ball_point() + CarryDraw.offset(b.holder)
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
	# The tip-off: the ring where it comes down (breathing slowly while it hangs, tightening as it falls) and the line
	# up to it; the ball glows brighter while it's up there.
	var tip := b.tipoff and b.holder == null
	# The seams glow in the colour of the team that has it, or had it last (who last let go of it); gold before anyone
	# has (the tip-off).
	var team := b.holder.team if b.holder != null else (b.thrower.team if b.thrower != null else -1)
	if tip:
		team = -1
	if team != _team:
		_team = team
		# (a team's colour glows less than the gold, so it stays that colour rather than washing out to white)
		var col := Color(1.0, 0.8, 0.3) if team < 0 else ArenaView.team_color(team)
		_seam_mat.albedo_color = col
		_seam_mat.emission = col
		_seam_mat.emission_energy_multiplier = 4.0 if team < 0 else 2.4
		_light.light_color = col.lightened(0.25)
	_mark.visible = tip
	_line.visible = tip and h > 2.5
	_light.light_energy = 3.0 if tip else 1.2
	_light.omni_range = 6.0 if tip else 3.0
	if tip:
		_mark_t += dt
		var fall := clampf(h / (Match.DROP_Y - 1.0), 0.0, 1.0)
		var k := (1.0 + 0.08 * sin(_mark_t * 5.0)) * lerpf(0.75, 1.0, fall)
		_mark.global_transform = Transform3D(Basis.from_scale(Vector3(k, 1.0, k)), Vector3(p.x, gy + 0.04, p.z))
		var top := p.y - Ball.RADIUS - 0.2
		_line.global_transform = Transform3D(Basis.from_scale(Vector3(1.0, maxf(top - gy, 0.01), 1.0)),
				Vector3(p.x, (top + gy) * 0.5, p.z))
	_kick_marks(b)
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


## The kickoff's lines while the teams are lined up (see the top).
func _kick_marks(b: Ball) -> void:
	var lined := b.kick == "set" and b.kick_team >= 0
	for line in _kick_lines:
		line.visible = lined
	if not lined:
		return
	if b.kick_team != _kick_drawn:
		_kick_drawn = b.kick_team
		for i in 2:
			var col := ArenaView.team_color(b.kick_team if i == 0 else 1 - b.kick_team)
			var km := (_kick_lines[i].mesh as BoxMesh).material as StandardMaterial3D
			km.albedo_color = col
			km.emission = col
	var s := Match.attack_side(b.kick_team)
	_kick_lines[0].global_position = Vector3(0.0, 0.03, 0.0)
	_kick_lines[1].global_position = Vector3(0.0, 0.03, s * Match.KICK_NEUTRAL)
