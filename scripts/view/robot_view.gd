class_name RobotView
extends Node3D
## One robot player, drawn from an Athlete's state every frame. Each role is its Meshy model: a skinned mesh bent by
## its skeleton while it plays (SKIN_DRIVE, walking and running from Meshy's clips: RobotGait; the Relay bounds), and
## the same model cut at the joints into parts that fly off when it blows apart (_build_model). With no model files the
## role is built from primitive meshes instead:
##   crusher: wide and heavy, block torso, huge shoulder blocks, piston arms, stubby legs. SLAM: a shockwave ring.
##   dasher:  athletic and sleek, round head with a visor band, two rocket nozzles on the back. BOOST: nozzle flames.
##   hopper:  small and round, long spring legs, antenna, a little jetpack. JET: a thrust burst.
## A hard hit (state DOWN) blows the robot apart into world-space pieces that bounce around the arena; during GETUP
## every piece arcs back to its slot and the visor boots up again.
##
## A heavy's tackle that lands hits everyone round him: a ground ring races out to the radius it reached, with dust
## rolling out behind it (shockwave()).
##
## Invincible (Athlete.inv_t: just picked the ball up out of the inbound chute) the robot is in a shield in its team's
## glow: a see-through shell with three bright bands sliding up and down it, fading out over the second as it runs
## out (and flickering in its last moments). Standing in the open chute's ring (Athlete.in_ring) a faint one.
##
## Carrying, one arm holds the ball where the sim has it (Athlete.ball_side's hand: on a model, the palm laid on the
## ball's surface each frame, HOLD; the Sentinel's tuck drawn a little in from the sim's spot so its arm wraps it,
## CarryDraw) and the other runs free; winding up a throw both arms go round it and the right winds back. The melee
## moves each have a pose: the tackle and the shoulder lead with a dropped left shoulder, the swipe reaches across, the
## spin turns the whole body round once (Athlete.spin_angle), the dash leans hard into it and the truck puts its head
## down.
##
## Contract with Game: add as a child of the world, setup(role, team, tag) once, then sync(athlete, alpha, dt) every
## rendered frame; shockwave(pos, radius) on Match's "shockwave" event. Needs no camera and no other nodes. The feet
## are at this node's origin.

const ORANGE := Color(1.0, 0.48, 0.1)
const TEAL := Color(0.1, 0.78, 0.78)
const ORANGE_GLOW := Color(1.0, 0.5, 0.12)
const TEAL_GLOW := Color(0.25, 0.85, 0.85)
const FRAME := Color(0.16, 0.17, 0.19)       # dark gunmetal
const METAL := Color(0.46, 0.48, 0.52)       # piston rods, springs
const JOINT := Color(0.07, 0.07, 0.08)
const ACCENT := Color(0.88, 0.9, 0.92)
const GLOW_ENERGY := 1.6   # x the tints above: clips to a bright amber / cyan, not white

const GRAVITY := 24.0           # pieces fall like the athletes do
const BOUNCE := 0.35
const FRICTION := 0.3
const SUBSTEP := 1.0 / 120.0
const CORE_FALL := 0.7          # seconds for the core to tumble over and lie flat
const SHOCK_TIME := 0.45
const SHOCK_RADIUS := 4.0
const PUFF_TIME := 0.3
const TRAIL_N := 7              # a pick-six burst (Athlete.burst_t): glowing after-images at the robot's last spots
const TRAIL_EVERY := 0.04       # s between them
const FLASH_TIME := 0.16
const BOOT_TIME := 0.45
const POSE_RATE := 18.0
const METER_PX := 16.0          # charge meter texture width in pixels
const METER_W := 0.9            # charge meter width in metres
const POWER_UP := Color(0.95, 0.97, 1.0)      # a person's power meter on its way up...
const POWER_DOWN := Color(1.0, 0.5, 0.32)     # ...and falling back (let go now, or hold to the bottom: a fake)
const WAVE_RADIUS := 2.6        # tackle shockwave: how far it reaches when the event doesn't say
const WAVE_TIME := 0.28         # the ring's race out to the radius
const WAVE_DUST_TIME := 0.65    # the dust rolling out behind it and settling
const WAVE_PUFFS := 16
const WAVE_DUST := Color(0.74, 0.7, 0.63)
const MODEL_DIR := "res://assets/robots/"   # <role>.glb + textures, from tools/build_robots.py; else the robot is built
                                            # from boxes and spheres (_build_crusher ...)
## How far each robot's arms roll out at rest: the models' arms hang straight down from the shoulder, which would put
## them into the hips and thighs.
const REST_ROLL := {"crusher": 0.34, "dasher": 0.14, "hopper": 0.36}
## The skin (MODEL_DIR + <role>_skin.glb, from tools/build_rigs.py): Meshy's rig of the same mesh, bent by its skeleton.
## While it's up the cut parts are hidden; they still follow the pivots and fly off when the robot blows apart. Its
## bones follow the pivots (the chest at Spine02, the arms from hanging straight down, the legs from rest) and its gait
## comes from Meshy's walk and run (RobotGait). The Relay bounds instead, both feet together (_hop_pose).
const SKIN_DRIVE := {"Spine02": 0, "LeftArm": 1, "RightArm": 2, "LeftForeArm": 3, "RightForeArm": 4, "LeftUpLeg": 5,
		"RightUpLeg": 6, "LeftLeg": 7, "RightLeg": 8, "LeftFoot": 9, "RightFoot": 10, "LeftHand": 11, "RightHand": 12}
## Each model's right hand, in its forearm's frame (the elbow pivot: +x toward the body, +z the front, -y down the
## forearm to the wrist) at size 1, measured from the skin's hand vertices with the arm hanging; the left hand is its
## mirror (x the other way). palm: the way the palm faces (all three face in toward the thighs at rest); fingers: from
## the wrist toward the fingertips; at: the middle of the palm's face, where it goes onto the ball.
const HAND := {
	"crusher": {"palm": Vector3(0.683, 0.413, -0.603), "fingers": Vector3(0.563, -0.785, 0.254),
			"at": Vector3(0.219, -0.519, 0.008)},
	"dasher": {"palm": Vector3(0.853, 0.332, -0.402), "fingers": Vector3(0.39, -0.919, 0.058),
			"at": Vector3(0.088, -0.441, 0.005)},
	"hopper": {"palm": Vector3(0.958, 0.172, -0.227), "fingers": Vector3(0.238, -0.97, 0.04),
			"at": Vector3(0.067, -0.412, 0.008)},
}
## How a hand holds the ball in each carry (Athlete.CARRY), in the robot's frame relative to the ball's centre (x out to
## the ball's side, y up, z forward): on: where on the ball the middle of the palm goes (the palm facing the centre);
## fingers: which way along the ball the fingers point (bent toward the way the forearm comes in, by follow, default
## FINGERS_FOLLOW, so the wrist doesn't kink); elbow: which way from the shoulder the elbow points. "cover" is the
## truck's two hands: the holding one, then the other. Each spot is one the arm reaches without its forearm in the ball
## (found by search against the drawn ball, Ball.RADIUS at Athlete.carry_point() + CarryDraw.offset()): the Sentinel's
## tuck wraps its arm round the outside, the claw on the front; the Vector's cradle and the Relay's palm lay the palm
## on top, toward the body.
const HOLD := {
	"tuck": {"on": Vector3(0.88, 0.33, 0.32), "fingers": Vector3(-0.3, -0.3, 0.9), "elbow": Vector3(0.1, -1.0, 0.3),
			"follow": 0.3},
	"cradle": {"on": Vector3(0.1, 0.93, 0.36), "fingers": Vector3(0.0, -0.6, 0.6), "elbow": Vector3(0.7, -0.2, -0.7)},
	"palm": {"on": Vector3(0.2, 0.98, 0.02), "fingers": Vector3(1.0, -0.5, 0.2), "elbow": Vector3(0.6, 0.0, -0.8)},
	"cover": {"on": Vector3(0.2, -0.4, 0.9), "fingers": Vector3(-0.8, -0.3, 0.0), "elbow": Vector3(0.6, -0.3, -0.75)},
	"cover_2": {"on": Vector3(-0.1, 0.5, 0.85), "fingers": Vector3(-0.3, -0.5, 0.6), "elbow": Vector3(0.6, -0.2, -0.75)},
}
const FINGERS_FOLLOW := 0.6     # how much the fingers follow the forearm's way in over the hint (HOLD.fingers)
const TWIST_MAX := 1.7          # radians the forearm turns about itself, either way (pronation / supination)
const WRIST_MAX := 1.1          # radians the wrist bends
const GAIT_STRETCH := 1.25      # the clips' strides are a person's: the robots go a bit further each one
const HOP_RATE := 2.6           # the Relay's bounds a second at speed (they get longer, not quicker)
## Carrying the ball (_gait_pose), how much a running robot keeps of: the turn and roll that bring the shoulder on the
## ball's side in toward it (the other way is kept whole), its chest's pitch, its drop onto each footfall; and how far
## forward the thigh on the ball's side swings before it eases off.
const CARRY_SWING := 0.0
const CARRY_CROUCH := 0.5
const CARRY_DROP := 0.25
const CARRY_KNEE := 0.6

# Pose channels (radians, except BOB in metres at size 1). TILT: the chest's roll at the waist (+: the left shoulder
# up); SPLAY_*: a thigh swung out to its side (+: away from the other leg).
enum { ARM_L_P, ARM_L_Y, ARM_L_R, ARM_R_P, ARM_R_Y, ARM_R_R, ELB_L, ELB_R, LEG_L, LEG_R, KNEE_L, KNEE_R,
		LEAN, TWIST, ROLL, BOB, CROUCH, FOOT_L, FOOT_R, TILT, SPLAY_L, SPLAY_R, N_POSE }


## A part of the robot that flies off when it blows apart. Its node is a leaf-ish MeshInstance3D (it may carry small
## detail meshes) whose origin is the mesh centre; rest is its transform in its pivot.
class Piece:
	var node: MeshInstance3D
	var rest := Transform3D.IDENTITY
	var half := Vector3.ONE * 0.1   # mesh half extents at size 1
	var core := false               # the torso: follows the athlete instead of flying free
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var rot := Quaternion.IDENTITY
	var spin := Vector3.ZERO        # angular velocity, world space
	var from_pos := Vector3.ZERO
	var from_rot := Quaternion.IDENTITY
	var arc := 0.5


static var _white_tex: ImageTexture

var role := "dasher"
var team := 0
var tag := ""

var _size := 1.0
var _scale3 := Vector3.ONE
var _rng := RandomNumberGenerator.new()
var _glow_c := ORANGE_GLOW

var _m_panel: StandardMaterial3D
var _m_frame: StandardMaterial3D
var _m_metal: StandardMaterial3D
var _m_joint: StandardMaterial3D
var _m_accent: StandardMaterial3D
var _m_glow: StandardMaterial3D
var _m_flame: StandardMaterial3D
var _m_flame_core: StandardMaterial3D

var _body: Node3D               # at the feet; lean, the spin move, wobble; scaled by size
var _chest: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _elb_l: Node3D
var _elb_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _knee_l: Node3D
var _knee_r: Node3D
var _wr_l: Node3D               # a model's wrists (the hand turns here; null for the shapes)
var _wr_r: Node3D
var _tip_l: Node3D              # the end of each arm (the fist / hand), for posing it onto the ball
var _tip_r: Node3D
var _arm_len := PackedFloat32Array([0.6, 0.0])   # shoulder to elbow and elbow to hand (0: no elbow), size 1
var _rest_roll := 0.0           # REST_ROLL: the arms' roll out at rest (a model's)
var _hand_r := 0.0              # a model's hand: its radius (size 1); _tip_l / _tip_r are its middle
var _fore_r := 0.0              # a model's forearm: how thick it is, as a radius (size 1)
var _model := false             # built from the role's model (MODEL_DIR), not from shapes
var _skin: Node3D               # the skinned model (null: the cut parts are the robot)
var _skel: Skeleton3D
var _gait := {}                 # RobotGait.role_data(role)
var _bone_order := PackedInt32Array()     # parents before children
var _bone_parent := PackedInt32Array()
var _bone_drive := PackedInt32Array()     # SKIN_DRIVE's pivot turn, or -1: rides on its parent
var _bone_pre: Array[Quaternion] = []     # driven: the hang (arms) times its rest turn, skeleton space
var _bone_local: Array[Quaternion] = []   # its rest turn in its parent
var _bone_g: Array[Quaternion] = []
var _kq := Quaternion.IDENTITY  # the skeleton's turn in the body
var _gait_tmp := PackedFloat32Array()
var _grip := PackedFloat32Array([0.0, 0.0])      # how much the left / right arm holds the ball, easing 0..1
var _pieces: Array[Piece] = []
var _core: Piece
var _visors: Array[MeshInstance3D] = []
var _flames: Array[Node3D] = []

var _overlay: Node3D
var _label: Label3D
var _ring: MeshInstance3D
var _meter_bg: Sprite3D
var _meter_zone: Sprite3D
var _meter_fill: Sprite3D
var _shock: MeshInstance3D
var _shock_mat: StandardMaterial3D
var _puff: MeshInstance3D
var _puff_mat: StandardMaterial3D
var _sparks: CPUParticles3D
var _flash: OmniLight3D

var _first := true
var _q := Quaternion.IDENTITY   # smoothed body orientation
var _last_fwd := Vector3(0, 0, 1)
var _last_p := Vector3.ZERO
var _pose := PackedFloat32Array()
var _want := PackedFloat32Array()
var _phase := 0.0
var _amp := 0.0
var _spin := 0.0
var _clock := 0.0
var _prev_state := Athlete.State.RUN
var _prev_timer := 0.0
var _prev_ability := 0.0
var _state_t := 0.0

var _exploded := false
var _reassembling := false
var _down_t := 0.0
var _re_t := 0.0
var _core_axis := Vector3.RIGHT
var _core_q_start := Quaternion.IDENTITY
var _core_h0 := 1.0
var _boot_t := -1.0
var _slam_t := -1.0
var _shock_t := -1.0
var _puff_t := -1.0
var _trail: Array[MeshInstance3D] = []   # the burst's after-images (built the first time it bursts)
var _trail_pts: Array[Vector3] = []      # where they stand, newest first
var _trail_dirs: Array[Vector3] = []     # which way it was going there
var _trail_t := 0.0
var _flash_t := -1.0
var _shield: Node3D             # the inbound's shield (built the first time it's needed)
var _shield_shell: StandardMaterial3D
var _shield_band: StandardMaterial3D
var _shield_bands: Array[MeshInstance3D] = []
var _shield_k := 0.0            # how much of it shows now, eased

var _wave: Node3D               # tackle shockwave, built on first use; world space, flat on the ground
var _wave_ring: MeshInstance3D
var _wave_ring_mat: StandardMaterial3D
var _wave_dust_mat: StandardMaterial3D
var _wave_puffs: Array[MeshInstance3D] = []
var _wave_dirs := PackedVector2Array()     # each puff's way out, in the ground plane
var _wave_sizes := PackedFloat32Array()
var _wave_t := -1.0
var _wave_r := WAVE_RADIUS


# --- contract ---

func setup(p_role: String, p_team: int, p_tag: String) -> void:
	if _body != null:
		return
	role = p_role if Athlete.ROLES.has(p_role) else "dasher"
	team = p_team
	tag = p_tag
	_size = float(Athlete.ROLES[role].size)
	_scale3 = Vector3.ONE * _size
	_rng.seed = hash("%s/%d/%s/%d" % [role, team, tag, get_instance_id()])
	_pose.resize(N_POSE)
	_want.resize(N_POSE)
	_pose.fill(0.0)
	_want.fill(0.0)
	_make_materials()
	_body = Node3D.new()
	_body.name = "Body"
	_body.scale = _scale3
	add_child(_body)
	_model = _build_model()
	if not _model:
		match role:
			"crusher":
				_build_crusher()
			"hopper":
				_build_hopper()
			_:
				_build_dasher()
	_build_fx()


func sync(a: Athlete, alpha: float, dt: float) -> void:
	if _body == null or a == null or not is_inside_tree():
		return
	dt = clampf(dt, 0.0, 0.1)
	_clock += dt
	CarryDraw.step(a, dt)
	if not is_equal_approx(a.size, _size) and a.size > 0.0:
		_size = a.size
		_scale3 = Vector3.ONE * _size
		_body.scale = _scale3
	var p := a.prev_pos.lerp(a.pos, clampf(alpha, 0.0, 1.0))
	if _first:
		_last_p = p
	_place_root(a, p, dt)
	if a.state != _prev_state:
		_state_t = 0.0
	else:
		_state_t += dt
	_events(a, p)
	if _exploded:
		_pose.fill(0.0)
		_spin = 0.0
	else:
		_animate(a, p, dt)
	_apply_pose()
	_grip_arms(a, p, dt)
	if _exploded:
		_update_pieces(a, p, dt)
	_pose_skin()
	_update_fx(a, p, dt)
	_prev_state = a.state
	_prev_timer = a.timer
	_prev_ability = a.ability_t
	_last_p = p
	_first = false


## The heavy's tackle landed and hit everyone round him (Match's "shockwave" event): at is the ground point under
## him, radius how far it reached. A ring races out over the ground to the radius and dust rolls out behind it; it
## plays out over the next sync() frames. Firing again restarts it.
func shockwave(at: Vector3, radius: float = WAVE_RADIUS) -> void:
	if not is_inside_tree():
		return
	if _wave == null:
		_build_wave()
	_wave_r = maxf(radius, 0.5)
	_wave_t = 0.0
	var n := _wave_puffs.size()
	for i in n:
		var ang := TAU * (i + _rng.randf_range(-0.3, 0.3)) / n
		_wave_dirs[i] = Vector2(cos(ang), sin(ang))
		_wave_sizes[i] = _rng.randf_range(0.6, 1.0)
	var b := _ground_basis(at.x, at.z)
	_wave.global_transform = Transform3D(b, at + b.y * 0.05)
	_wave.visible = true
	_pose_wave()


## How fast the effects that run on their own clock (the blow-apart sparks) play: the replay's slow motion.
func set_time_scale(k: float) -> void:
	if _sparks != null:
		_sparks.speed_scale = maxf(k, 0.01)


# --- for tools and tests ---

func piece_count() -> int:
	return _pieces.size()


func piece_node(i: int) -> MeshInstance3D:
	return _pieces[i].node


func piece_rest(i: int) -> Transform3D:
	return _pieces[i].rest


func is_exploded() -> bool:
	return _exploded


## For tools: where the end of the right (side > 0) or left arm is, in the world.
func hand_tip(side: float) -> Vector3:
	return (_tip_r if side > 0.0 else _tip_l).global_position


## For tools: the middle of a model's palm (HAND.at) and the way it faces, in the world, side +1 the right hand;
## empty for a robot without a skinned model.
func palm(side: float) -> Dictionary:
	var wr := _wr_r if side > 0.0 else _wr_l
	if _skel == null or wr == null or not HAND.has(role):
		return {}
	var hd: Dictionary = HAND[role]
	var mir := Vector3(side, 1.0, 1.0)
	return {"at": wr.global_transform * ((hd.at as Vector3) * mir - wr.position),
			"n": (wr.global_basis * ((hd.palm as Vector3) * mir)).normalized()}


## For tools: which arm holds the ball now: +1 right, -1 left, 0 neither.
func holding_side() -> float:
	if _grip[1] > 0.5:
		return 1.0
	if _grip[0] > 0.5:
		return -1.0
	return 0.0


func debug_info() -> Dictionary:
	var flames_on := false
	for f in _flames:
		flames_on = flames_on or f.visible
	return {
		"exploded": _exploded,
		"reassembling": _reassembling,
		"meter_visible": _meter_fill.visible,
		"meter_color": _meter_fill.modulate,
		"meter_fill": _meter_fill.region_rect.size.x / METER_PX,
		"meter_zone": _meter_zone.visible,
		"flames": flames_on,
		"shock_visible": _shock != null and _shock.visible,
		"shock_radius": _shock.scale.x if _shock != null else 0.0,
		"puff_visible": _puff != null and _puff.visible,
		"label": _label != null,
		"ring": _ring != null,
		"glow": _m_glow.emission_energy_multiplier,
	}


## For tools: the tackle shockwave now. ring: the ring's outer radius (0 once it's gone); dust: how far out the
## furthest dust puff's edge is; both in metres in the ground plane. center / up: where it sits and its up.
func shockwave_info() -> Dictionary:
	var on := _wave != null and _wave.visible
	var dust := 0.0
	if on:
		for p in _wave_puffs:
			dust = maxf(dust, Vector2(p.position.x, p.position.z).length() + p.scale.x * 0.5)
	return {
		"visible": on,
		"ring": _wave_ring.scale.x if on and _wave_ring.visible else 0.0,
		"ring_alpha": _wave_ring_mat.albedo_color.a if on and _wave_ring.visible else 0.0,
		"dust": dust,
		"dust_alpha": _wave_dust_mat.albedo_color.a if on else 0.0,
		"radius": _wave_r,
		"center": _wave.global_position if _wave != null else Vector3.ZERO,
		"up": _wave.global_basis.y if _wave != null else Vector3.UP,
	}


# --- materials and mesh helpers ---

func _make_materials() -> void:
	var panel := ORANGE if team == 0 else TEAL
	_glow_c = ORANGE_GLOW if team == 0 else TEAL_GLOW
	_m_panel = _mat(panel, 0.15, 0.45)
	_m_frame = _mat(FRAME, 0.65, 0.4)
	_m_metal = _mat(METAL, 0.85, 0.3)
	_m_joint = _mat(JOINT, 0.3, 0.6)
	_m_accent = _mat(ACCENT, 0.2, 0.4)
	_m_glow = StandardMaterial3D.new()
	_m_glow.albedo_color = Color(_glow_c.r * 0.35, _glow_c.g * 0.35, _glow_c.b * 0.35)
	_m_glow.emission_enabled = true
	_m_glow.emission = _glow_c
	_m_glow.emission_energy_multiplier = GLOW_ENERGY
	_m_flame = _fx_mat(Color(1.0, 0.5, 0.1, 0.8))
	_m_flame_core = _fx_mat(Color(1.0, 0.93, 0.65, 0.95))


static func _mat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


static func _fx_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = c
	return m


static func _box(x: float, y: float, z: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(x, y, z)
	return m


static func _cyl(top: float, bottom: float, h: float, segs: int = 16) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = segs
	m.rings = 1
	return m


static func _sph(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 20
	m.rings = 10
	return m


static func _cap(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 12
	m.rings = 4
	return m


static func _tor(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 24
	m.ring_segments = 8
	return m


func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	return n


## A mesh part. Pieces fly off in an explosion; details (is_piece false) ride along with the piece they sit on.
func _part(parent: Node3D, mesh: PrimitiveMesh, mat: Material, at: Vector3, rot: Vector3 = Vector3.ZERO,
		is_piece: bool = true, core: bool = false) -> MeshInstance3D:
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	if is_piece:
		var pc := Piece.new()
		pc.node = mi
		pc.rest = mi.transform
		pc.half = mesh.get_aabb().size * 0.5
		pc.core = core
		_pieces.append(pc)
		if core:
			_core = pc
	return mi


func _visor(parent: Node3D, mesh: PrimitiveMesh, at: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var v := _part(parent, mesh, _m_glow, at, rot, false)
	v.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visors.append(v)


## A rocket flame hanging out of a nozzle's mouth (the nozzle's -Y end). Scaled along Y to flicker.
func _flame(nozzle: MeshInstance3D, nozzle_h: float, mouth_r: float, length: float) -> void:
	_flame_at(nozzle, Vector3(0, -nozzle_h * 0.5, 0), mouth_r, length)


## A jet's flame out of parent at `at`, pointing down; hidden until the ability fires.
func _flame_at(parent: Node3D, at: Vector3, mouth_r: float, length: float) -> void:
	var fp := _pivot(parent, at)
	var outer := _cyl(mouth_r * 1.15, 0.0, length, 12)
	outer.material = _m_flame
	var inner := _cyl(mouth_r * 0.6, 0.0, length * 0.55, 10)
	inner.material = _m_flame_core
	for m: CylinderMesh in [outer, inner]:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.position = Vector3(0, -m.height * 0.5, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fp.add_child(mi)
	fp.visible = false
	_flames.append(fp)


# --- the three builds (size 1, standing height about 1.9; +Z is forward, +X is the robot's left) ---

func _build_crusher() -> void:
	# Stubby legs: one block each plus a big flat foot.
	_leg_l = _pivot(_body, Vector3(0.27, 0.62, 0))
	_leg_r = _pivot(_body, Vector3(-0.27, 0.62, 0))
	for leg: Node3D in [_leg_l, _leg_r]:
		_part(leg, _box(0.32, 0.46, 0.36), _m_frame, Vector3(0, -0.25, 0))
		_part(leg, _box(0.42, 0.16, 0.58), _m_joint, Vector3(0, -0.54, 0.07))
	_part(_body, _box(0.74, 0.22, 0.46), _m_joint, Vector3(0, 0.7, 0))
	_chest = _pivot(_body, Vector3(0, 0.8, 0))
	# Block torso with a light stripe over the top and a dark grille.
	var torso := _part(_chest, _box(1.0, 0.72, 0.64), _m_panel, Vector3(0, 0.38, 0), Vector3.ZERO, true, true)
	_part(torso, _box(0.18, 0.74, 0.66), _m_accent, Vector3.ZERO, Vector3.ZERO, false)
	_part(torso, _box(0.62, 0.16, 0.04), _m_joint, Vector3(0, -0.15, 0.33), Vector3.ZERO, false)
	# Bucket head sunk between the shoulders, a glowing slit visor.
	var head := _part(_chest, _box(0.44, 0.32, 0.42), _m_frame, Vector3(0, 0.86, 0.06))
	_visor(head, _box(0.38, 0.09, 0.05), Vector3(0, 0.02, 0.215))
	# Huge shoulder blocks.
	_part(_chest, _box(0.42, 0.4, 0.6), _m_panel, Vector3(0.68, 0.74, 0), Vector3(0, 0, -0.12))
	_part(_chest, _box(0.42, 0.4, 0.6), _m_panel, Vector3(-0.68, 0.74, 0), Vector3(0, 0, 0.12))
	# Piston arms: a steel rod and a big fist block.
	_arm_l = _pivot(_chest, Vector3(0.7, 0.52, 0))
	_arm_r = _pivot(_chest, Vector3(-0.7, 0.52, 0))
	for arm: Node3D in [_arm_l, _arm_r]:
		_part(arm, _cyl(0.09, 0.09, 0.5), _m_metal, Vector3(0, -0.26, 0))
		_part(arm, _box(0.34, 0.4, 0.36), _m_panel, Vector3(0, -0.66, 0))
	_tip_l = _pivot(_arm_l, Vector3(0, -0.66, 0))
	_tip_r = _pivot(_arm_r, Vector3(0, -0.66, 0))
	_arm_len = PackedFloat32Array([0.66, 0.0])
	# Exhaust vent on the back.
	_part(_chest, _box(0.5, 0.36, 0.14), _m_frame, Vector3(0, 0.42, -0.38))


## The role's model (tools/build_robots.py): its parts hung on the same pivots the shapes use (body at the feet, chest
## at the waist, arms at the shoulders, forearms at the elbows, legs at the hips, shins at the knees; the hand tips and
## jet nozzles from its markers), textured in the team's colours with the glowing bits on _m_glow's dial. False when
## the role has no model.
func _build_model() -> bool:
	var path := MODEL_DIR + role + ".glb"
	if not ResourceLoader.exists(path):
		return false
	var scene := load(path) as PackedScene
	if scene == null:
		return false
	var root := scene.instantiate() as Node3D
	var meshes := {}
	var marks := {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n == root or not n is Node3D:
			continue
		var xf := Transform3D.IDENTITY
		var up: Node = n
		while up != root and up is Node3D:
			xf = (up as Node3D).transform * xf
			up = up.get_parent()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			meshes[String(n.name)] = [(n as MeshInstance3D).mesh, xf.origin]
		else:
			marks[String(n.name)] = xf.origin
			if String(n.name) == "tip_l":
				_hand_r = xf.basis.get_scale().x
	root.free()
	var need := ["pivot_chest", "pivot_arm_l", "pivot_arm_r", "pivot_fore_l", "pivot_fore_r", "pivot_leg_l", "pivot_leg_r",
			"pivot_shin_l", "pivot_shin_r", "tip_l", "tip_r"]
	for k in need:
		if not marks.has(k):
			push_warning("robot model %s has no %s" % [path, k])
			return false
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(MODEL_DIR + "%s_%d.jpg" % [role, team])
	mat.metallic = 0.3
	mat.roughness = 0.5
	var glow_path := MODEL_DIR + "%s_glow_%d.png" % [role, team]
	if ResourceLoader.exists(glow_path):
		mat.emission_enabled = true
		# Godot ADDS the emission colour to the texture (glTF and Blender multiply): black, so only the mask glows.
		mat.emission = Color.BLACK
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
		mat.emission_texture = load(glow_path)
		mat.emission_energy_multiplier = GLOW_ENERGY
	_m_glow = mat   # the visor dims and flickers with the robot (_update_fx)
	var piv := {"body": Vector3.ZERO}
	for k in ["chest", "arm_l", "arm_r", "fore_l", "fore_r", "leg_l", "leg_r", "shin_l", "shin_r"]:
		piv[k] = marks["pivot_" + k]
	# With a skin the pivots go on its joints, so the hands the grip poses are the skin's (the cut parts keep their
	# places: each hangs off its pivot by what's left).
	var joints := _load_skin(mat)
	for k in joints:
		if String(k).begins_with("tip"):
			marks[k] = joints[k]
		else:
			piv[k] = joints[k]
	_chest = _pivot(_body, piv.chest)
	_arm_l = _pivot(_chest, piv.arm_l - piv.chest)
	_arm_r = _pivot(_chest, piv.arm_r - piv.chest)
	_elb_l = _pivot(_arm_l, piv.fore_l - piv.arm_l)
	_elb_r = _pivot(_arm_r, piv.fore_r - piv.arm_r)
	# The wrists: the skin's (its hand bones turn there), else at the hand's middle.
	for k in ["wrist_l", "wrist_r"]:
		if not piv.has(k):
			piv[k] = marks["tip" + k.substr(5)]
	_wr_l = _pivot(_elb_l, piv.wrist_l - piv.fore_l)
	_wr_r = _pivot(_elb_r, piv.wrist_r - piv.fore_r)
	_tip_l = _pivot(_wr_l, marks.tip_l - piv.wrist_l)
	_tip_r = _pivot(_wr_r, marks.tip_r - piv.wrist_r)
	_leg_l = _pivot(_body, piv.leg_l)
	_leg_r = _pivot(_body, piv.leg_r)
	_knee_l = _pivot(_leg_l, piv.shin_l - piv.leg_l)
	_knee_r = _pivot(_leg_r, piv.shin_r - piv.leg_r)
	var holder := {"body": _body, "chest": _chest, "arm_l": _arm_l, "arm_r": _arm_r, "fore_l": _elb_l, "fore_r": _elb_r,
			"hand_l": _wr_l, "hand_r": _wr_r, "leg_l": _leg_l, "leg_r": _leg_r, "shin_l": _knee_l, "shin_r": _knee_r}
	piv["hand_l"] = piv.wrist_l
	piv["hand_r"] = piv.wrist_r
	for k in meshes:
		if not holder.has(k):
			continue
		var mesh: Mesh = meshes[k][0]
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = (meshes[k][1] as Vector3) - (piv[k] as Vector3)
		(holder[k] as Node3D).add_child(mi)
		var pc := Piece.new()
		pc.node = mi
		pc.rest = mi.transform
		pc.half = mesh.get_aabb().size * 0.5
		pc.core = k == "chest"
		mi.visible = _skin == null
		if k == "fore_l":
			_fore_r = minf(pc.half.x, pc.half.z) * 0.8
		_pieces.append(pc)
		if pc.core:
			_core = pc
	_arm_len = PackedFloat32Array([(piv.fore_l - piv.arm_l).length(), (marks.tip_l - piv.fore_l).length()])
	var i := 0
	while marks.has("jet_%d" % i):
		_flame_at(_chest, marks["jet_%d" % i] - piv.chest, 0.09, 0.9)
		i += 1
	_rest_roll = float(REST_ROLL.get(role, 0.0))
	return true


## Loads the role's skin (SKIN_DRIVE) under the body in the material mat and readies its bones; returns where its
## joints put the pivots (body space, size 1; the arms hanging straight down): chest, arm_*, fore_*, tip_*, leg_*,
## shin_*. {} with no skin or no gait for it.
func _load_skin(mat: Material) -> Dictionary:
	var path := MODEL_DIR + role + "_skin.glb"
	_gait = RobotGait.role_data(role)
	if _gait.is_empty() or not ResourceLoader.exists(path):
		return {}
	var scene := load(path) as PackedScene
	if scene == null:
		return {}
	var root := scene.instantiate() as Node3D
	var skel: Skeleton3D = null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is Skeleton3D and skel == null:
			skel = n
		elif n is MeshInstance3D:
			(n as MeshInstance3D).material_override = mat
		elif n is AnimationPlayer:
			n.queue_free()
	var need := ["Hips", "Spine02", "LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand",
			"LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]
	for b in need:
		if skel == null or skel.find_bone(b) < 0:
			push_warning("robot skin %s has no bone %s" % [path, b])
			root.free()
			return {}
	var k := Transform3D.IDENTITY   # skeleton space to body space
	var up: Node = skel
	while up is Node3D:
		k = (up as Node3D).transform * k
		if up == root:
			break
		up = up.get_parent()
	_kq = k.basis.get_rotation_quaternion()
	var nb := skel.get_bone_count()
	_bone_parent.resize(nb)
	_bone_drive.resize(nb)
	_bone_pre.resize(nb)
	_bone_local.resize(nb)
	_bone_g.resize(nb)
	var rest: Array[Transform3D] = []
	rest.resize(nb)
	var queue: Array[int] = []
	for b in nb:
		_bone_parent[b] = skel.get_bone_parent(b)
		if _bone_parent[b] < 0:
			queue.append(b)
	_bone_order.clear()
	while not queue.is_empty():
		var b: int = queue.pop_front()
		_bone_order.append(b)
		var lr := skel.get_bone_rest(b)
		rest[b] = lr if _bone_parent[b] < 0 else rest[_bone_parent[b]] * lr
		_bone_local[b] = lr.basis.get_rotation_quaternion()
		for c in skel.get_bone_children(b):
			queue.append(c)
	var at := func(bone: String) -> Vector3: return k * rest[skel.find_bone(bone)].origin
	var down := (_kq.inverse() * Vector3.DOWN).normalized()
	var joints := {"chest": at.call("Spine02")}
	for b in nb:
		var name := skel.get_bone_name(b)
		_bone_drive[b] = int(SKIN_DRIVE.get(name, -1))
		_bone_pre[b] = rest[b].basis.get_rotation_quaternion()
	for side in [["Left", "_l", "hand_l"], ["Right", "_r", "hand_r"]]:
		var arm := skel.find_bone(side[0] + "Arm")
		var fore := skel.find_bone(side[0] + "ForeArm")
		var hand := skel.find_bone(side[0] + "Hand")
		# The arms hang straight down at rest, as the cut model's do (REST_ROLL rolls them out).
		var hang_arm := Quaternion((rest[fore].origin - rest[arm].origin).normalized(), down)
		var hang_fore := Quaternion((rest[hand].origin - rest[fore].origin).normalized(), down)
		_bone_pre[arm] = hang_arm * _bone_pre[arm]
		_bone_pre[fore] = hang_fore * _bone_pre[fore]
		_bone_pre[hand] = hang_fore * _bone_pre[hand]   # the hand rides on the forearm, then turns at the wrist
		var shoulder: Vector3 = at.call(side[0] + "Arm")
		var elbow0: Vector3 = at.call(side[0] + "ForeArm")
		var elbow := shoulder + Vector3.DOWN * shoulder.distance_to(elbow0)
		var mid: Array = _gait.rest.get(side[2], [])
		var hand_mid: Vector3 = Vector3(mid[0], mid[1], mid[2]) if mid.size() == 3 else at.call(side[0] + "Hand")
		joints["arm" + side[1]] = shoulder
		joints["fore" + side[1]] = elbow
		joints["tip" + side[1]] = elbow + (_kq * hang_fore * _kq.inverse()) * (hand_mid - elbow0)
		joints["wrist" + side[1]] = elbow + (_kq * hang_fore * _kq.inverse()) * (at.call(side[0] + "Hand") - elbow0)
		joints["leg" + side[1]] = at.call(side[0] + "UpLeg")
		joints["shin" + side[1]] = at.call(side[0] + "Leg")
	for b in nb:
		skel.set_bone_pose_position(b, skel.get_bone_rest(b).origin)
		skel.set_bone_pose_scale(b, Vector3.ONE)
	_body.add_child(root)
	_skin = root
	_skel = skel
	_gait_tmp.resize(N_POSE)
	return joints


## Bends the skin's bones to the pivots (after the pose and the grip): see SKIN_DRIVE.
func _pose_skin() -> void:
	if _skel == null or not _skin.visible:
		return
	var qc := _chest.quaternion
	var qal := qc * _arm_l.quaternion
	var qar := qc * _arm_r.quaternion
	var qkl := _leg_l.quaternion * _knee_l.quaternion
	var qkr := _leg_r.quaternion * _knee_r.quaternion
	var qfl := qal * _elb_l.quaternion
	var qfr := qar * _elb_r.quaternion
	var drive := [qc, qal, qar, qfl, qfr, _leg_l.quaternion, _leg_r.quaternion, qkl, qkr,
			qkl * Quaternion(Vector3.RIGHT, _pose[FOOT_L]), qkr * Quaternion(Vector3.RIGHT, _pose[FOOT_R]),
			qfl * _wr_l.quaternion, qfr * _wr_r.quaternion]
	var kqi := _kq.inverse()
	for b in _bone_order:
		var parent := _bone_parent[b]
		var d := _bone_drive[b]
		var g: Quaternion
		if d >= 0:
			g = kqi * (drive[d] as Quaternion) * _kq * _bone_pre[b]
		elif parent >= 0:
			g = _bone_g[parent] * _bone_local[b]
		else:
			g = _bone_local[b]
		_bone_g[b] = g
		_skel.set_bone_pose_rotation(b, (g if parent < 0 else _bone_g[parent].inverse() * g).normalized())


func _build_dasher() -> void:
	_leg_l = _pivot(_body, Vector3(0.14, 0.92, 0))
	_leg_r = _pivot(_body, Vector3(-0.14, 0.92, 0))
	_knee_l = _dasher_leg(_leg_l)
	_knee_r = _dasher_leg(_leg_r)
	_part(_body, _box(0.36, 0.16, 0.22), _m_joint, Vector3(0, 0.96, 0))
	_chest = _pivot(_body, Vector3(0, 1.0, 0))
	# V-shaped torso, round head with a glowing band all the way round.
	var torso := _part(_chest, _cyl(0.28, 0.17, 0.58), _m_panel, Vector3(0, 0.3, 0), Vector3.ZERO, true, true)
	_part(torso, _box(0.3, 0.24, 0.08), _m_accent, Vector3(0, 0.07, 0.215), Vector3(-0.19, 0, 0), false)
	var head := _part(_chest, _sph(0.19), _m_frame, Vector3(0, 0.72, 0))
	_visor(head, _cyl(0.2, 0.2, 0.08, 20), Vector3(0, 0.02, 0))
	_arm_l = _pivot(_chest, Vector3(0.38, 0.5, 0))
	_arm_r = _pivot(_chest, Vector3(-0.38, 0.5, 0))
	_elb_l = _dasher_arm(_arm_l)
	_elb_r = _dasher_arm(_arm_r)
	_tip_l = _pivot(_elb_l, Vector3(0, -0.31, 0))
	_tip_r = _pivot(_elb_r, Vector3(0, -0.31, 0))
	_arm_len = PackedFloat32Array([0.29, 0.31])
	# Backpack with two rocket nozzles pointing down and back.
	_part(_chest, _box(0.3, 0.3, 0.12), _m_frame, Vector3(0, 0.38, -0.24))
	for sd: float in [1.0, -1.0]:
		var nz := _part(_chest, _cyl(0.06, 0.085, 0.2), _m_joint, Vector3(0.1 * sd, 0.2, -0.29), Vector3(0.4, 0, 0))
		_flame(nz, 0.2, 0.09, 0.9)


func _dasher_leg(hip: Node3D) -> Node3D:
	_part(hip, _cap(0.105, 0.46), _m_frame, Vector3(0, -0.2, 0))
	var knee := _pivot(hip, Vector3(0, -0.42, 0))
	var shin := _part(knee, _cap(0.11, 0.46), _m_panel, Vector3(0, -0.22, 0))
	_part(shin, _box(0.17, 0.09, 0.3), _m_joint, Vector3(0, -0.21, 0.05), Vector3.ZERO, false)
	return knee


func _dasher_arm(shoulder: Node3D) -> Node3D:
	_part(shoulder, _cap(0.1, 0.36), _m_panel, Vector3(0, -0.13, 0))
	var elbow := _pivot(shoulder, Vector3(0, -0.29, 0))
	_part(elbow, _cap(0.085, 0.36), _m_frame, Vector3(0, -0.15, 0))
	return elbow


func _build_hopper() -> void:
	# Long spring legs: a steel strut with two coils and a round foot pad.
	_leg_l = _pivot(_body, Vector3(0.17, 0.95, 0))
	_leg_r = _pivot(_body, Vector3(-0.17, 0.95, 0))
	for leg: Node3D in [_leg_l, _leg_r]:
		var strut := _part(leg, _cyl(0.045, 0.045, 0.8, 10), _m_metal, Vector3(0, -0.42, 0))
		_part(strut, _tor(0.05, 0.12), _m_frame, Vector3(0, 0.14, 0), Vector3.ZERO, false)
		_part(strut, _tor(0.05, 0.12), _m_frame, Vector3(0, -0.1, 0), Vector3.ZERO, false)
		_part(leg, _cyl(0.12, 0.15, 0.1), _m_panel, Vector3(0, -0.88, 0.04))
	# Round body with a dark belly band and a glowing pill visor.
	_chest = _pivot(_body, Vector3(0, 1.32, 0))
	var ball := _part(_chest, _sph(0.42), _m_panel, Vector3.ZERO, Vector3.ZERO, true, true)
	_part(ball, _cyl(0.428, 0.428, 0.1, 20), _m_frame, Vector3(0, -0.1, 0), Vector3.ZERO, false)
	_visor(ball, _cap(0.065, 0.42), Vector3(0, 0.13, 0.37), Vector3(0, 0, PI * 0.5))
	# Antenna with a glowing tip.
	var ant := _part(_chest, _cyl(0.022, 0.022, 0.44, 8), _m_metal, Vector3(0.12, 0.6, -0.04), Vector3(0, 0, -0.25))
	_visor(ant, _sph(0.065), Vector3(0, 0.24, 0))
	# Stubby arms.
	_arm_l = _pivot(_chest, Vector3(0.44, -0.04, 0))
	_arm_r = _pivot(_chest, Vector3(-0.44, -0.04, 0))
	for arm: Node3D in [_arm_l, _arm_r]:
		_part(arm, _cap(0.065, 0.34), _m_frame, Vector3(0, -0.13, 0))
	_tip_l = _pivot(_arm_l, Vector3(0, -0.3, 0))
	_tip_r = _pivot(_arm_r, Vector3(0, -0.3, 0))
	_arm_len = PackedFloat32Array([0.3, 0.0])
	# Little jetpack: two tanks and a nozzle.
	_part(_chest, _cap(0.09, 0.38), _m_accent, Vector3(0.11, 0.02, -0.44))
	_part(_chest, _cap(0.09, 0.38), _m_accent, Vector3(-0.11, 0.02, -0.44))
	var nz := _part(_chest, _cyl(0.05, 0.08, 0.12), _m_joint, Vector3(0, -0.22, -0.44), Vector3(0.25, 0, 0))
	_flame(nz, 0.12, 0.09, 0.9)


# --- effects and overlays ---

func _build_fx() -> void:
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overlay = _pivot(self, Vector3(0, 1.9 * _size + 0.35, 0))
	_overlay.name = "Overlay"
	# Charge meter: dark back, the sweet spot marked (bots' timing meter only), and a fill that changes colour.
	_meter_bg = _bar(Color(0.05, 0.05, 0.06, 0.85), 0, 0.0, METER_PX + 1.0, 3.0)
	_meter_zone = _bar(Color(0.15, 0.42, 0.15, 0.95), 1, METER_PX * 0.72 / Athlete.CHARGE_MAX,
			METER_PX * 0.2 / Athlete.CHARGE_MAX, 2.0)
	_meter_fill = _bar(Color.YELLOW, 2, 0.0, METER_PX, 2.0)
	_meter_bg.position = Vector3.ZERO
	_set_meter(false)
	if tag != "":
		var team_c := ORANGE if team == 0 else TEAL
		_label = Label3D.new()
		_label.text = tag
		_label.font_size = 56
		_label.outline_size = 14
		_label.pixel_size = 0.011
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.no_depth_test = true
		_label.modulate = team_c
		_label.outline_modulate = Color(0.02, 0.02, 0.03)
		_label.render_priority = 3
		_label.outline_render_priority = 2
		_label.position = Vector3(0, 0.4, 0)
		_overlay.add_child(_label)
		_ring = MeshInstance3D.new()
		_ring.mesh = _fx_mesh(_tor(0.6, 0.78), _fx_mat(Color(team_c.r, team_c.g, team_c.b, 0.9)))
		_ring.cast_shadow = off
		_ring.top_level = true
		add_child(_ring)
	if role == "crusher":
		_shock = MeshInstance3D.new()
		_shock_mat = _fx_mat(_glow_c)
		_shock.mesh = _fx_mesh(_tor(0.84, 1.0), _shock_mat)
		_shock.cast_shadow = off
		_shock.top_level = true
		_shock.visible = false
		add_child(_shock)
	if Athlete.ROLES.get(role, {}).get("ability", "") == "jet":
		_puff = MeshInstance3D.new()
		_puff_mat = _fx_mat(Color(1.0, 0.85, 0.6, 0.8))
		_puff.mesh = _fx_mesh(_tor(0.7, 1.0), _puff_mat)
		_puff.cast_shadow = off
		_puff.top_level = true
		_puff.visible = false
		add_child(_puff)
	# Blow-apart sparks and flash.
	_sparks = CPUParticles3D.new()
	_sparks.top_level = true
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.amount = 40
	_sparks.lifetime = 0.7
	_sparks.explosiveness = 1.0
	_sparks.local_coords = false
	var spark_mesh := _box(0.05, 0.3, 0.05)
	spark_mesh.material = _fx_mat(Color(1.0, 0.82, 0.4))
	_sparks.mesh = spark_mesh
	_sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_sparks.emission_sphere_radius = 0.35
	_sparks.direction = Vector3.UP
	_sparks.spread = 180.0
	_sparks.initial_velocity_min = 5.0
	_sparks.initial_velocity_max = 13.0
	_sparks.gravity = Vector3(0, -GRAVITY, 0)
	_sparks.particle_flag_align_y = true
	_sparks.scale_amount_min = 0.6
	_sparks.scale_amount_max = 1.3
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0))
	_sparks.scale_amount_curve = shrink
	_sparks.cast_shadow = off
	add_child(_sparks)
	_flash = OmniLight3D.new()
	_flash.top_level = true
	_flash.light_color = Color(1.0, 0.72, 0.4)
	_flash.omni_range = 7.0
	_flash.light_energy = 0.0
	_flash.shadow_enabled = false
	_flash.visible = false
	add_child(_flash)


static func _fx_mesh(m: PrimitiveMesh, mat: Material) -> PrimitiveMesh:
	m.material = mat
	return m


func _bar(c: Color, prio: int, from_px: float, width_px: float, height_px: float) -> Sprite3D:
	if _white_tex == null:
		var img := Image.create_empty(16, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white_tex = ImageTexture.create_from_image(img)
	var s := Sprite3D.new()
	s.texture = _white_tex
	s.pixel_size = METER_W / METER_PX
	s.centered = false
	s.offset = Vector2(-METER_PX * 0.5 + from_px - (0.5 if prio == 0 else 0.0), -height_px * 0.5)
	s.region_enabled = true
	s.region_rect = Rect2(0, 0, width_px, height_px)
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.no_depth_test = true
	s.shaded = false
	s.modulate = c
	s.render_priority = prio
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overlay.add_child(s)
	return s


func _set_meter(on: bool, zone: bool = true) -> void:
	_meter_bg.visible = on
	_meter_zone.visible = on and zone
	_meter_fill.visible = on


# --- per frame ---

func _place_root(a: Athlete, p: Vector3, dt: float) -> void:
	var up := a.up
	if up.length_squared() < 0.0001:
		up = Vector3.UP
	up = up.normalized()
	var f := a.facing - up * a.facing.dot(up)
	if f.length_squared() < 0.0001:
		f = _last_fwd - up * _last_fwd.dot(up)
		if f.length_squared() < 0.0001:
			f = up.cross(Vector3.RIGHT)
	f = f.normalized()
	_last_fwd = f
	var x := up.cross(f).normalized()
	var target := Basis(x, up, x.cross(up)).get_rotation_quaternion()
	if _first:
		_q = target
	else:
		_q = _q.slerp(target, 1.0 - exp(-POSE_RATE * dt)).normalized()
	transform = Transform3D(Basis(_q), p)


func _events(a: Athlete, p: Vector3) -> void:
	match a.state:
		Athlete.State.DOWN:
			if _prev_state != Athlete.State.DOWN or a.timer > _prev_timer + 0.05:
				_explode(a, p)
		Athlete.State.GETUP:
			if _exploded and not _reassembling:
				_begin_reassembly()
		_:
			if _exploded:
				_snap_home()   # back up early: a reset or kickoff
	if a.ability_t > 0.0 and _prev_ability <= 0.0 and not _exploded:
		_ability_fired(a, p)


func _animate(a: Athlete, p: Vector3, dt: float) -> void:
	var spd := Vector2(a.vel.x, a.vel.z).length()
	var moved := Vector2(p.x - _last_p.x, p.z - _last_p.z).length()
	if moved > 3.0:
		moved = 0.0   # teleported (kickoff)
	var gait := not _gait.is_empty()
	var hop := gait and role == "hopper"   # the Relay bounds along, both feet together
	var cycle := 2.2 * _size      # metres a cycle (two strides; one bound)
	var wr := 0.0                 # the run's share of the gait (the walk has the rest)
	if hop:
		cycle = maxf(0.9 * _size, spd / HOP_RATE)
	elif gait:
		wr = smoothstep(2.5, 5.0, spd)
		cycle = lerpf(_gait.walk.cycle, _gait.run.cycle, wr) * _size * GAIT_STRETCH
	if a.grounded:
		_phase = fmod(_phase + moved / cycle * TAU, TAU)
	var run := clampf(spd / (2.0 if gait else Athlete.RUN_SPEED), 0.0, 1.0) if a.grounded else 0.0
	_amp = move_toward(_amp, run, dt * 6.0)
	var sprint := clampf((spd - Athlete.RUN_SPEED) / (Athlete.SPRINT_SPEED - Athlete.RUN_SPEED), 0.0, 1.0)
	if not a.grounded:
		sprint = 0.0
	var s := sin(_phase)
	var c := cos(_phase)
	var leg_amp := 0.75
	var arm_amp := 0.7
	var bob_amp := 0.06
	match role:
		"crusher":
			leg_amp = 0.55
			arm_amp = 0.45
			bob_amp = 0.08
		"hopper":
			leg_amp = 0.45
			arm_amp = 0.5
			bob_amp = 0.14
	# (writes straight into _want: no per-frame copies)
	_want.fill(0.0)
	if hop:
		_hop_pose(a, cycle / _size)
	elif gait:
		_gait_pose(wr, sprint, a)
	else:
		_sine_gait(s, c, leg_amp, arm_amp, bob_amp, sprint)
	if not a.grounded:
		_want[LEG_L] = -0.45
		_want[LEG_R] = 0.3
		_want[KNEE_L] = 0.6
		_want[KNEE_R] = 0.4
		_want[ARM_L_P] = -0.4
		_want[ARM_R_P] = -0.4
		_want[ARM_L_R] = 0.5
		_want[ARM_R_R] = -0.5
		_want[BOB] = 0.0
		_want[LEAN] = 0.05
		_want[FOOT_L] = 0.35
		_want[FOOT_R] = 0.25
		if a.dunk_lock >= 0.0:
			# A locked-in dunk: knees tucked up, leaning in, the free arm out for balance (the ball arm windmills).
			_want[LEG_L] = -1.1
			_want[LEG_R] = -0.5
			_want[KNEE_L] = 1.5
			_want[KNEE_R] = 1.0
			_want[LEAN] = 0.25
			_want[ARM_L_R] = 0.9
			_want[ARM_R_R] = -0.9
	# Abilities (before the ball so carrying still wins the arms).
	if a.ability_t > 0.0:
		match a.ability:
			"boost":
				_want[LEAN] += 0.15
				_want[ARM_L_P] = 0.8
				_want[ARM_R_P] = 0.8
				_want[ELB_L] = -0.4
				_want[ELB_R] = -0.4
			"jet":
				_want[LEG_L] = 0.3
				_want[LEG_R] = 0.3
				_want[ARM_L_P] = 0.8
				_want[ARM_R_P] = 0.8
	if _slam_t >= 0.0:
		_slam_t += dt
		if _slam_t < 0.14:
			_want[ARM_L_P] = -2.8
			_want[ARM_R_P] = -2.8
			_want[CROUCH] = -0.1
			_want[BOB] = 0.06
		elif _slam_t < 0.55:
			_want[ARM_L_P] = -0.45
			_want[ARM_R_P] = -0.45
			_want[CROUCH] = 0.4
			_want[LEAN] = 0.2
			_want[BOB] = -0.16
		else:
			_slam_t = -1.0
	# Carrying: one arm on the ball (posed onto it after this, in _grip_arms), the other free and held out a little.
	# Winding up a throw (the ball at the throwing position) or dunking: both arms round it, the right winds back.
	if a.has_ball and a.charge < 0.0 and a.state != Athlete.State.DUNK:
		var right := _hold_side(a) > 0.0
		_want[ARM_R_R if right else ARM_L_R] = 0.0
		_want[ARM_L_R if right else ARM_R_R] += 0.3 if right else -0.3
		if right:
			_want[ARM_R_P] = -0.9
			_want[ARM_R_Y] = 0.4
		else:
			_want[ARM_L_P] = -0.9
			_want[ARM_L_Y] = -0.4
	elif a.has_ball:
		var pitch := -1.0
		var inward := 0.45
		var elbow := -0.8
		match role:
			"crusher":
				pitch = -1.3
				inward = 0.5
			"hopper":
				pitch = -1.45
				inward = 0.65
			_:
				pitch = -0.8
		_want[ARM_L_P] = pitch
		_want[ARM_R_P] = pitch
		_want[ARM_L_Y] = -inward
		_want[ARM_R_Y] = inward
		_want[ARM_L_R] = 0.0
		_want[ARM_R_R] = 0.0
		_want[ELB_L] = elbow
		_want[ELB_R] = elbow
		if a.charge >= 0.0:
			# A person's arm winds back with the power and comes forward again as it falls (a fake is a pump).
			var k := Match.throw_power(a) if a.intent.aim.length_squared() > 0.5 \
					else clampf(a.charge / Athlete.CHARGE_MAX, 0.0, 1.0)
			k = k * (2.0 - k)
			_want[ARM_R_P] = lerpf(pitch, -3.7, k)
			_want[ARM_R_Y] = lerpf(inward, 0.0, k)
			_want[ARM_R_R] = -0.2 * k
			_want[ELB_R] = lerpf(elbow, -1.5, k)
			_want[TWIST] = -0.45 * k
			_want[LEAN] -= 0.1 * k
	var held := a.has_ball and a.charge < 0.0
	var free_r := held and _hold_side(a) < 0.0     # the free arm, when one hand is on the ball
	match a.state:
		Athlete.State.TACKLE:
			# Shoulder first: the left shoulder leads, the right arm swings back. The medium drops it lower.
			if role == "dasher":
				_want[ROLL] = -0.24
				_want[TWIST] = -0.8
			_want[LEAN] = 0.5
			_want[TWIST] = -0.65
			_want[CROUCH] = 0.15
			_want[ARM_L_P] = -0.5
			_want[ARM_L_Y] = 0.0
			_want[ARM_L_R] = -0.25
			_want[ELB_L] = -1.4
			_want[ARM_R_P] = 0.6
			_want[ARM_R_R] = -0.2
			_want[LEG_L] = -0.7
			_want[LEG_R] = 0.6
			_want[KNEE_L] = 0.4
			_want[KNEE_R] = 0.9
			_want[BOB] = -0.05
			if role == "dasher":
				_want[CROUCH] = 0.3
		Athlete.State.SWIPE:
			# A quick reach: the right arm sweeps across in front, the body leaning and turning into it.
			var t := clampf(_state_t / Athlete.SWIPE_TIME, 0.0, 1.0)
			_want[LEAN] = 0.35
			_want[CROUCH] = 0.1
			_want[TWIST] = lerpf(0.35, -0.35, t)
			_want[ARM_R_P] = -1.55
			_want[ARM_R_Y] = lerpf(-0.8, 0.6, t)
			_want[ARM_R_R] = 0.0
			_want[ELB_R] = -0.1
			_want[ARM_L_P] = 0.5
			_want[ARM_L_R] = 0.4
			_want[LEG_L] = -0.6
			_want[LEG_R] = 0.5
			_want[KNEE_R] = 0.6
		Athlete.State.SPIN:
			# Arms in tight while the body goes round (the spin itself is _spin, below).
			_want[LEAN] = 0.05
			_want[CROUCH] = 0.1
			_want[ARM_L_R] = 0.15
			_want[ARM_R_R] = -0.15
			_want[ARM_L_P] = -0.6
			_want[ARM_R_P] = -0.6
			_want[LEG_L] = -0.25
			_want[LEG_R] = 0.25
		Athlete.State.DASH:
			# Lean hard into the burst, a long stride, the free arm driving back.
			_want[LEAN] = 0.5
			_want[CROUCH] = 0.12
			_want[LEG_L] = -0.95
			_want[LEG_R] = 0.75
			_want[KNEE_L] = 0.25
			_want[KNEE_R] = 1.1
			_want[BOB] = -0.06
			_want[ARM_R_P if free_r or not held else ARM_L_P] = 0.95
			_want[ELB_R if free_r or not held else ELB_L] = -0.5
		Athlete.State.TRUCK:
			# Head down, chest pitched over, the free forearm up in front like a battering ram.
			_want[LEAN] = 0.3
			_want[CROUCH] = 0.24
			_want[BOB] = -0.08
			if free_r:
				_want[ARM_R_P] = -1.25
				_want[ARM_R_Y] = 0.55
				_want[ARM_R_R] = 0.0
				_want[ELB_R] = -1.3
			else:
				_want[ARM_L_P] = -1.25
				_want[ARM_L_Y] = -0.55
				_want[ARM_L_R] = 0.0
				_want[ELB_L] = -1.3
		Athlete.State.BLOCK:
			# A lead block's lunge: low, both arms punching out in front, driving off the back leg.
			_want[LEAN] = 0.45
			_want[CROUCH] = 0.22
			_want[TWIST] = 0.0
			_want[ARM_L_P] = -1.35
			_want[ARM_R_P] = -1.35
			_want[ARM_L_Y] = 0.25
			_want[ARM_R_Y] = -0.25
			_want[ARM_L_R] = 0.0
			_want[ARM_R_R] = 0.0
			_want[ELB_L] = -0.45
			_want[ELB_R] = -0.45
			_want[LEG_L] = -0.75
			_want[LEG_R] = 0.65
			_want[KNEE_L] = 0.5
			_want[KNEE_R] = 0.8
			_want[BOB] = -0.06
		Athlete.State.DUNK:
			_want[ARM_L_P] = -2.95
			_want[ARM_R_P] = -2.95
			_want[ARM_L_Y] = 0.0
			_want[ARM_R_Y] = 0.0
			_want[ARM_L_R] = 0.0
			_want[ARM_R_R] = 0.0
			_want[ELB_L] = -0.2
			_want[ELB_R] = -0.2
			_want[LEG_L] = -0.5
			_want[LEG_R] = 0.25
			_want[KNEE_L] = 0.9
			_want[KNEE_R] = 0.5
			var t := clampf(_state_t / 0.42, 0.0, 1.0)
			_want[LEAN] = -0.2 + 0.7 * t * t
			_want[CROUCH] = -0.1
	if a.lock_t > 0.0 and a.state == Athlete.State.RUN:
		_locked_pose(a)
	# Staggered: a wobble and flailing arms.
	if a.stagger > 0.0:
		var st := clampf(a.stagger / 0.45, 0.0, 1.0)
		_want[ROLL] += sin(_clock * 26.0) * 0.22 * st
		_want[LEAN] += sin(_clock * 19.0) * 0.12 * st
		_want[ARM_L_R] += 0.5 * st
		_want[ARM_R_R] -= 0.5 * st
		_want[ARM_L_P] += sin(_clock * 23.0) * 0.5 * st
		_want[ARM_R_P] -= sin(_clock * 23.0) * 0.5 * st
	var kk := 1.0 - exp(-POSE_RATE * dt)
	for i in N_POSE:
		_pose[i] = lerpf(_pose[i], _want[i], kk)
	# Spin: the whole body goes round once (the sim's angle, so the ball in its hand goes round with it).
	_spin = a.spin_angle()


## The old gait, made up of sines: for robots with no skin.
func _sine_gait(s: float, c: float, leg_amp: float, arm_amp: float, bob_amp: float, sprint: float) -> void:
	_want[LEG_L] = -s * leg_amp * _amp
	_want[LEG_R] = s * leg_amp * _amp
	_want[KNEE_L] = _amp * (0.2 + 0.9 * maxf(0.0, c))
	_want[KNEE_R] = _amp * (0.2 + 0.9 * maxf(0.0, -c))
	_want[ARM_L_P] = s * arm_amp * _amp
	_want[ARM_R_P] = -s * arm_amp * _amp
	_want[ELB_L] = -(0.3 + 0.9 * _amp)
	_want[ELB_R] = -(0.3 + 0.9 * _amp)
	_want[BOB] = (absf(c) - 0.6) * bob_amp * _amp
	_want[LEAN] = 0.08 * _amp + 0.2 * sprint
	match role:
		"crusher":
			_want[ROLL] = s * 0.07 * _amp
		"hopper":
			_want[ROLL] = s * 0.1 * _amp
			_want[ARM_L_R] = 0.3 + 0.3 * _amp
			_want[ARM_R_R] = -(0.3 + 0.3 * _amp)


## Meshy's walk blended into its run (wr: the run's share) at the stride's phase, eased in from standing (_amp).
func _gait_pose(wr: float, sprint: float, a: Athlete) -> void:
	_gait_tmp.fill(0.0)
	RobotGait.blend_into(_gait_tmp, _gait.walk, _phase / TAU, 1.0 - wr)
	RobotGait.blend_into(_gait_tmp, _gait.run, _phase / TAU, wr)
	for i in N_POSE:
		_want[i] = _gait_tmp[i] * _amp
	_want[ELB_L] = lerpf(-0.3, _want[ELB_L], _amp)
	_want[ELB_R] = lerpf(-0.3, _want[ELB_R], _amp)
	_want[LEAN] = 0.15 * sprint
	if a.has_ball and wr > 0.0:
		# Carrying, it runs a little guarded (the walk is left as it is): the shoulder on the ball's side doesn't swing
		# or roll in toward it (the other shoulder still swings round), the chest is more upright, the body drops less
		# onto each footfall and the knee on the ball's side doesn't drive up as high. Each of those would bring that
		# shoulder or thigh into the ball (the hand on it can't follow the body down).
		var side := 1.0 if _hold_side(a) > 0.0 else -1.0   # the right hand: + turn and roll bring its shoulder in
		if _want[TWIST] * side > 0.0:
			_want[TWIST] *= lerpf(1.0, CARRY_SWING, wr)
		if _want[TILT] * side > 0.0:
			_want[TILT] *= lerpf(1.0, CARRY_SWING, wr)
		_want[CROUCH] *= lerpf(1.0, CARRY_CROUCH, wr)
		if _want[BOB] < 0.0:
			_want[BOB] *= lerpf(1.0, CARRY_DROP, wr)
		var leg := LEG_R if side > 0.0 else LEG_L
		var top := -CARRY_KNEE * _amp
		if _want[leg] < top:
			_want[leg] = lerpf(_want[leg], top + (_want[leg] - top) * 0.3, wr)


## The Relay's bound, both feet together: planted (the first STANCE of the cycle) the legs sweep back under it and the
## knees give, then it pushes off toes first, tucks its feet up and swings them forward to land. cycle: metres a bound
## at size 1 (longer bounds go higher). The arms stay tucked up in front, kangaroo style.
func _hop_pose(a: Athlete, cycle: float) -> void:
	const STANCE := 0.35
	var p := _phase / TAU
	var lift := (0.05 + 0.05 * cycle) * (0.5 if a.has_ball else 1.0)
	var leg: float
	var knee: float
	var foot: float
	var bob: float
	if p < STANCE:
		var t := p / STANCE
		leg = lerpf(-0.55, 0.6, t)
		knee = 0.35 + 0.5 * sin(PI * t)
		foot = lerpf(-0.15, 0.55, t)
		bob = -0.03 - 0.07 * sin(PI * t)
	else:
		var u := (p - STANCE) / (1.0 - STANCE)
		leg = lerpf(0.6, -0.55, smoothstep(0.0, 1.0, u))
		knee = 0.35 + 0.7 * sin(PI * u)
		foot = lerpf(0.55, -0.15, u)
		bob = lift * sin(PI * u)
	_want[LEG_L] = leg * _amp
	_want[LEG_R] = leg * _amp
	_want[KNEE_L] = knee * _amp
	_want[KNEE_R] = knee * _amp
	_want[FOOT_L] = foot * _amp
	_want[FOOT_R] = foot * _amp
	_want[BOB] = bob * _amp
	# Carrying, it stays more upright: leaning in would bring the ball hand's shoulder down onto the ball.
	var hold := 0.4 if a.has_ball else 1.0
	_want[LEAN] = 0.2 * _amp * hold
	_want[CROUCH] = (0.06 + 0.06 * sin(TAU * p)) * _amp * hold
	# Upper arms close to the body, forearms level in front of the belly, bobbing a little with the bound.
	var arm := (-0.12 - 0.08 * sin(TAU * p)) * _amp
	_want[ARM_L_P] = arm
	_want[ARM_R_P] = arm
	_want[ARM_L_R] = -0.25 * _amp
	_want[ARM_R_R] = 0.25 * _amp
	_want[ELB_L] = -(0.3 + 1.05 * _amp)
	_want[ELB_R] = -(0.3 + 1.05 * _amp)


func _apply_pose() -> void:
	_body.position = Vector3(0, _pose[BOB] * _size, 0)
	_body.rotation = Vector3(_pose[LEAN], _spin, _pose[ROLL])
	_chest.rotation = Vector3(_pose[CROUCH], _pose[TWIST], _pose[TILT])
	_arm_l.rotation = Vector3(_pose[ARM_L_P], _pose[ARM_L_Y], _pose[ARM_L_R] + _rest_roll)
	_arm_r.rotation = Vector3(_pose[ARM_R_P], _pose[ARM_R_Y], _pose[ARM_R_R] - _rest_roll)
	_leg_l.rotation = Vector3(_pose[LEG_L], 0, _pose[SPLAY_L])
	_leg_r.rotation = Vector3(_pose[LEG_R], 0, -_pose[SPLAY_R])
	if _elb_l != null:
		_elb_l.rotation = Vector3(_pose[ELB_L], 0, 0)
		_elb_r.rotation = Vector3(_pose[ELB_R], 0, 0)
	if _wr_l != null:
		_wr_l.quaternion = Quaternion.IDENTITY   # (only the grip turns the wrists)
		_wr_r.quaternion = Quaternion.IDENTITY
	if _knee_l != null:
		_knee_l.rotation = Vector3(_pose[KNEE_L], 0, 0)
		_knee_r.rotation = Vector3(_pose[KNEE_R], 0, 0)


## Which hand the ball is in now, as drawn: during a cross-over the old hand gives it up half way.
func _hold_side(a: Athlete) -> float:
	return -a.ball_side if a.swap_t > Athlete.SWAP_TIME * 0.5 else a.ball_side


## Poses the arm holding the ball onto it (over whatever the pose channels said, by how much it holds: _grip): a
## model's hand goes onto the ball palm first (_hold, HOLD); otherwise (the shapes, and a windmill) the arm turns to
## point at a spot on the ball and an arm with an elbow bends so its hand lands there.
func _grip_arms(a: Athlete, p: Vector3, dt: float) -> void:
	if _exploded:
		_grip.fill(0.0)
		return
	var want := [0.0, 0.0]
	var how := "windmill" if a.dunk_lock >= 0.0 else a.carry_now()
	if a.has_ball and a.charge < 0.0 and a.state != Athlete.State.DUNK:
		want[1 if _hold_side(a) > 0.0 else 0] = 1.0
		if how == "cover":
			want = [1.0, 1.0]   # a truck: both hands over the ball
	var k := 1.0 - exp(-POSE_RATE * 1.4 * dt)
	for i in 2:
		_grip[i] = move_toward(lerpf(_grip[i], want[i], k), want[i], dt * 0.5)
	if _grip[0] < 0.001 and _grip[1] < 0.001:
		return
	var ball := p + (a.carry_point() - a.pos) + CarryDraw.offset(a)
	var up := Basis(_q).y
	var fwd := a.facing - up * a.facing.dot(up)
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else -Basis(_q).z
	var r_ball := Ball.RADIUS
	var holder := 1 if _hold_side(a) > 0.0 else 0
	for i in 2:
		if _grip[i] < 0.001:
			continue
		var arm := _arm_r if i == 1 else _arm_l
		var elbow := _elb_r if i == 1 else _elb_l
		var out := (arm.global_position - _chest.global_position)
		out = (out - up * out.dot(up)).normalized()
		if _skel != null and HAND.has(role) and HOLD.has(how):
			# A model's hand goes onto the ball palm first (_hold).
			_hold(arm, elbow, _wr_r if i == 1 else _wr_l, 1.0 if i == 1 else -1.0, ball, up, fwd, out,
					HOLD["cover_2" if how == "cover" and i != holder else how], _grip[i])
			continue
		# Where its hand goes on the ball: palmed, on top; carried (tucked or cradled), cupping the front underneath
		# so the forearm runs along it; in a truck the other hand comes over the front and top.
		var spot := ball + (-up * 0.5 + out * 0.45) * r_ball
		match how:
			"palm":
				spot = ball + (up * 0.6 + out * 0.25) * r_ball
			"tuck", "cradle":
				spot = ball + (-up * 0.45 + fwd * 0.6 + out * 0.2) * r_ball
			"cover":
				spot = ball + ((-up * 0.4 + fwd * 0.65) if i == holder else (up * 0.45 + fwd * 0.6)) * r_ball
			"windmill":
				# A straight arm: the hand on the ball's near side, toward the shoulder.
				spot = ball + (arm.global_position - ball).normalized() * (0.7 * r_ball)
		if _model:
			spot = _model_spot(arm, ball, spot, up)
		_reach(arm, elbow, spot, _grip[i])


## Puts a model's hand on the ball (centre `ball`, world), blended in by w: the middle of its palm (HAND.at) on the
## ball's surface where `hold` says (HOLD), the palm facing the ball's centre and the fingers running along it; the arm
## reaches it with its elbow pointing hold's way (as near that as keeps the forearm out of the ball), the forearm turns
## about itself and the wrist bends to lay the palm on (each only so far: TWIST_MAX, WRIST_MAX). Where the arm can't
## reach that spot the hand comes round toward the shoulder's side of the ball until it can. side: +1 the right arm.
## up / fwd / out: the robot's up, its front and out toward this arm's side, in the world.
func _hold(arm: Node3D, elbow: Node3D, wrist: Node3D, side: float, ball: Vector3, up: Vector3, fwd: Vector3,
		out: Vector3, hold: Dictionary, w: float) -> void:
	var chest := arm.get_parent() as Node3D
	var cx := chest.global_transform
	var cq := cx.basis.get_rotation_quaternion()
	var k := _size
	var hd: Dictionary = HAND[role]
	var mir := Vector3(side, 1.0, 1.0)   # HAND is the right hand's; the left's is its mirror
	var n0: Vector3 = ((hd.palm as Vector3) * mir).normalized()
	var g0: Vector3 = (hd.fingers as Vector3) * mir
	g0 = (g0 - n0 * g0.dot(n0)).normalized()
	var h0 := Basis(n0, g0, n0.cross(g0))           # the hand in the forearm's frame
	var palm_off: Vector3 = (hd.at as Vector3) * mir - wrist.position   # wrist to palm, forearm frame, size 1
	var l1 := _arm_len[0]
	var l2 := wrist.position.length()
	var shoulder := arm.global_position
	var fz := (fwd - out * fwd.dot(out)).normalized()
	var on: Vector3 = hold.on
	var fh: Vector3 = hold.fingers
	var eh: Vector3 = hold.elbow
	var u := (out * on.x + up * on.y + fz * on.z).normalized()
	var hint := out * fh.x + up * fh.y + fz * fh.z
	var pole := cq.inverse() * (out * eh.x + up * eh.y + fz * eh.z).normalized()   # chest frame
	var home := (shoulder - ball).normalized()
	var reach := (l1 + l2) * k * 0.995
	var clear := Ball.RADIUS + _fore_r * k
	var best := {}
	var fingers := hint
	for _pass in 3:
		# Where the hand goes: u, slid round toward the shoulder until the wrist is in reach.
		var bw := Basis()
		var wr := Vector3.ZERO
		var uu := u
		for s in 9:
			uu = u.slerp(home, s / 8.0).normalized()
			var hv := fingers - uu * fingers.dot(uu)
			if hv.length_squared() < 1e-6:
				hv = up.cross(uu)
			hv = hv.normalized()
			bw = Basis(-uu, hv, (-uu).cross(hv)) * h0.transposed()   # the wrist's turn in the world
			wr = ball + uu * Ball.RADIUS - bw * (palm_off * k)
			if wr.distance_to(shoulder) <= reach:
				break
		# The arm, shoulder to wrist (chest frame, size 1), its elbow toward the pole, or round from it if that puts
		# the forearm or upper arm through the ball.
		var d := cx.affine_inverse() * wr - arm.position
		var dist := maxf(d.length(), 0.001)
		var dir := d / dist
		var span := clampf(dist, absf(l1 - l2) + 0.01, l1 + l2 - 0.001)
		var a1 := (l1 * l1 - l2 * l2 + span * span) / (2.0 * span)
		var r1 := sqrt(maxf(l1 * l1 - a1 * a1, 0.0))
		var pp := pole - dir * pole.dot(dir)
		if pp.length_squared() < 1e-6:
			pp = dir.cross(Vector3.RIGHT)
		pp = pp.normalized()
		best = {}
		for tryi in 7:
			var ang := 0.35 * ceilf(tryi * 0.5) * (1.0 if tryi % 2 == 1 else -1.0)
			var el := dir * a1 + pp.rotated(dir, ang) * r1
			var ew := cx * (arm.position + el)
			var gap := minf(Geometry3D.get_closest_point_to_segment(ball, ew, wr).distance_to(ball),
					Geometry3D.get_closest_point_to_segment(ball, shoulder, ew).distance_to(ball))
			if best.is_empty() or gap > best.gap + 0.005 or gap >= clear:
				best = {"e": el, "ew": ew, "gap": gap, "bw": bw, "wr": wr}
			if gap >= clear:
				break
		best["dir"] = dir
		best["span"] = span
		# The fingers follow the forearm's way in (the wrist stays straight-ish), then solve again.
		fingers = hint.normalized().lerp((wr - (best.ew as Vector3)).normalized(), hold.get("follow", FINGERS_FOLLOW))
	var e: Vector3 = best.e
	var wt: Vector3 = best.dir * best.span
	var ua := e / l1
	var fa := (wt - e) / l2
	var zb := fa - ua * fa.dot(ua)
	zb = zb.normalized() if zb.length_squared() > 1e-8 else (pole - ua * pole.dot(ua)).normalized() * -1.0
	var qa := Basis(-ua.cross(zb), -ua, zb).get_rotation_quaternion()
	var bend := -acos(clampf(ua.dot(fa), -1.0, 1.0))
	# What's left to turn the hand onto the ball after the arm: the forearm's twist about itself, then the wrist.
	var dq := (qa * Quaternion(Vector3.RIGHT, bend)).inverse() \
			* (cq.inverse() * (best.bw as Basis).get_rotation_quaternion())
	var tw := wrapf(2.0 * atan2(dq.y, dq.w), -PI, PI)
	tw = clampf(tw, -TWIST_MAX, TWIST_MAX)
	var sq := Quaternion(Vector3.UP, tw).inverse() * dq
	if sq.w < 0.0:
		sq = -sq   # the short way round (the same turn), so its angle and the WRIST_MAX clamp are the real ones
	if sq.get_angle() > WRIST_MAX:
		sq = Quaternion(sq.get_axis(), WRIST_MAX)
	arm.quaternion = arm.quaternion.slerp(qa, w)
	elbow.quaternion = Quaternion(Vector3.RIGHT, lerpf(elbow.rotation.x, bend, w)) * Quaternion(Vector3.UP, tw * w)
	wrist.quaternion = Quaternion.IDENTITY.slerp(sq.normalized(), w)


## A model's hand is solid: its middle sits a hand's radius off the ball, so the palm is on the surface. Where the arm
## can't reach that far round, or its forearm (thick on the big robots) would go through the ball on the way, the hand
## comes round toward the shoulder's side of the ball (the forearm then comes straight in at it) until it can.
func _model_spot(arm: Node3D, ball: Vector3, spot: Vector3, up: Vector3) -> Vector3:
	var off := spot - ball
	if off.length_squared() < 0.000001:
		return spot
	var d := _hand_off()
	var shoulder := arm.global_position
	var reach := (_arm_len[0] + _arm_len[1]) * _size * 0.96
	var from := off.normalized()
	var home := shoulder - ball
	home = home.normalized() if home.length_squared() > 0.0001 else up
	var clear := Ball.RADIUS + _fore_r * _size
	for k in 11:
		var dir := from.slerp(home, k / 10.0).normalized()
		var at := ball + dir * d
		if at.distance_to(shoulder) > reach:
			continue
		var el := _elbow_for(arm, at)
		if Geometry3D.get_closest_point_to_segment(ball, el, at).distance_to(ball) >= clear or k == 10:
			return at
	return ball + home * d


## Where the elbow ends up when _reach puts the arm's hand on spot (world).
func _elbow_for(arm: Node3D, spot: Vector3) -> Vector3:
	var chest := arm.get_parent() as Node3D
	var d := chest.global_transform.affine_inverse() * spot - arm.position
	var dist := d.length()
	if dist < 0.01 or _arm_len[1] <= 0.0:
		return arm.global_position
	var l1 := _arm_len[0]
	var l2 := _arm_len[1]
	var reach := clampf(dist, absf(l1 - l2) + 0.02, l1 + l2 - 0.002)
	var inner := acos(clampf((l1 * l1 + l2 * l2 - reach * reach) / (2.0 * l1 * l2), -1.0, 1.0))
	var bend := -(PI - inner)
	var e := (Vector3(0, -l1, 0) + Vector3(0, -cos(bend), -sin(bend)) * l2).normalized()
	var q := Quaternion(e, d / dist)
	return chest.global_transform * (arm.position + q * Vector3(0, -l1, 0))


func _hand_off() -> float:
	return Ball.RADIUS + _hand_r * _size * 0.8


## Turns an arm (and bends its elbow, if it has one) so its hand lands on `spot` (world), blended in by w.
func _reach(arm: Node3D, elbow: Node3D, spot: Vector3, w: float) -> void:
	var chest := arm.get_parent() as Node3D
	var d := chest.global_transform.affine_inverse() * spot - arm.position   # chest space: size-1 units
	var dist := d.length()
	if dist < 0.01:
		return
	var e := Vector3(0, -1, 0)
	var bend := 0.0
	if elbow != null and _arm_len[1] > 0.0:
		var l1 := _arm_len[0]
		var l2 := _arm_len[1]
		var reach := clampf(dist, absf(l1 - l2) + 0.02, l1 + l2 - 0.002)
		var inner := acos(clampf((l1 * l1 + l2 * l2 - reach * reach) / (2.0 * l1 * l2), -1.0, 1.0))
		bend = -(PI - inner)
		e = (Vector3(0, -l1, 0) + Vector3(0, -cos(bend), -sin(bend)) * l2).normalized()
	var q := Quaternion(e, d / dist)
	arm.quaternion = arm.quaternion.slerp(q, w)
	if elbow != null:
		elbow.rotation = Vector3(lerpf(elbow.rotation.x, bend, w), 0, 0)


# --- blowing apart and putting back together ---

func _explode(a: Athlete, p: Vector3) -> void:
	var up := a.up.normalized() if a.up.length_squared() > 0.0001 else Vector3.UP
	var c := p + up * (0.95 * _size)
	var base_v := a.vel * 0.6
	var kd := Vector3(a.vel.x, 0.0, a.vel.z)
	if kd.length_squared() < 0.01:
		kd = -_last_fwd
		kd.y = 0.0
	if kd.length_squared() < 0.0001:
		kd = Vector3.FORWARD
	kd = kd.normalized()
	_core_axis = Vector3.UP.cross(kd).normalized()
	for pc in _pieces:
		if not pc.node.top_level:
			var g := pc.node.global_transform
			pc.pos = g.origin
			pc.rot = g.basis.get_rotation_quaternion()
			pc.node.top_level = true
		if pc.core:
			pc.vel = Vector3.ZERO
			pc.spin = Vector3.ZERO
			_core_q_start = pc.rot
			_core_h0 = (pc.pos - p).dot(up)
		else:
			var out := pc.pos - c
			out.y *= 0.4
			if out.length_squared() < 0.0004:
				out = Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0))
			out = out.normalized() + Vector3(_rng.randf_range(-0.35, 0.35), 0.0, _rng.randf_range(-0.35, 0.35))
			if out.length_squared() < 0.0001:
				out = kd
			out = out.normalized()
			pc.vel = base_v + out * _rng.randf_range(4.0, 9.0) + Vector3.UP * _rng.randf_range(3.0, 7.0)
			pc.spin = _rand_unit() * _rng.randf_range(6.0, 16.0)
		pc.node.global_transform = Transform3D(Basis(pc.rot).scaled(_scale3), pc.pos)
	_exploded = true
	_reassembling = false
	_down_t = 0.0
	_show_skin(false)
	_boot_t = -1.0
	_slam_t = -1.0
	_pose.fill(0.0)
	_spin = 0.0
	for f in _flames:
		f.visible = false
	_set_meter(false)
	_m_glow.emission_energy_multiplier = 0.15
	_sparks.global_transform = Transform3D(Basis.IDENTITY, c)
	_sparks.restart()
	_sparks.emitting = true
	_flash.global_position = c
	_flash_t = 0.0
	_flash.visible = true


func _begin_reassembly() -> void:
	_reassembling = true
	_re_t = 0.0
	for pc in _pieces:
		pc.from_pos = pc.pos
		pc.from_rot = pc.rot
		var slot := (pc.node.get_parent() as Node3D).global_transform * pc.rest
		pc.arc = clampf(0.3 + 0.3 * pc.pos.distance_to(slot.origin), 0.3, 1.8)
		pc.spin *= 0.5


func _snap_home() -> void:
	for pc in _pieces:
		pc.node.top_level = false
		pc.node.transform = pc.rest
		pc.vel = Vector3.ZERO
		pc.spin = Vector3.ZERO
	_exploded = false
	_reassembling = false
	_boot_t = 0.0
	_show_skin(true)


## The skin up and the cut parts hidden, or the parts out (blowing apart, coming back) and the skin hidden.
func _show_skin(on: bool) -> void:
	if _skin == null:
		return
	_skin.visible = on
	for pc in _pieces:
		pc.node.visible = not on


func _update_pieces(a: Athlete, p: Vector3, dt: float) -> void:
	_down_t += dt
	if _reassembling:
		_re_t += dt
		var k := clampf(_re_t / maxf(Athlete.GETUP_TIME, 0.01), 0.0, 1.0)
		if k >= 1.0:
			_snap_home()
			return
		var e := k * k * (3.0 - 2.0 * k)
		for pc in _pieces:
			var slot := (pc.node.get_parent() as Node3D).global_transform * pc.rest
			var q := pc.from_rot
			var sa := pc.spin.length()
			if sa > 0.001:
				# The spin it had dies away over the flight home.
				q = (Quaternion(pc.spin / sa, sa * Athlete.GETUP_TIME * (k - 0.5 * k * k)) * q).normalized()
			pc.rot = q.slerp(slot.basis.get_rotation_quaternion(), e)
			pc.pos = pc.from_pos.lerp(slot.origin, e) + Vector3.UP * (pc.arc * sin(PI * k))
			# A straight line home from a piece lying on a mound's slope can dip under the slope: keep it on top.
			var ph := Basis(pc.rot)
			var hs := pc.half * _size
			var sy := absf(ph.x.y) * hs.x + absf(ph.y.y) * hs.y + absf(ph.z.y) * hs.z
			pc.pos.y = maxf(pc.pos.y, Arena.ground_y(pc.pos.x, pc.pos.z) + sy)
			pc.node.global_transform = Transform3D(Basis(pc.rot).scaled(_scale3), pc.pos)
		return
	var steps := maxi(1, ceili(dt / SUBSTEP))
	var h := dt / steps
	for i in steps:
		for pc in _pieces:
			if pc.core:
				continue
			pc.vel.y -= GRAVITY * h
			pc.pos += pc.vel * h
			var sa := pc.spin.length()
			if sa > 0.0001:
				pc.rot = (Quaternion(pc.spin / sa, sa * h) * pc.rot).normalized()
			_collide(pc, h)
	if _core != null:
		_update_core(_core, a, p)
	for pc in _pieces:
		pc.node.global_transform = Transform3D(Basis(pc.rot).scaled(_scale3), pc.pos)


## The torso rides with the athlete (the sim throws the body itself): it flips over and comes to lie flat.
func _update_core(pc: Piece, a: Athlete, p: Vector3) -> void:
	var k := clampf(_down_t / CORE_FALL, 0.0, 1.0)
	var e := 1.0 - (1.0 - k) * (1.0 - k)
	pc.rot = (Quaternion(_core_axis, (PI * 0.5 + TAU) * e) * _core_q_start).normalized()
	var up := a.up.normalized() if a.up.length_squared() > 0.0001 else Vector3.UP
	var b := Basis(pc.rot)
	var hs := pc.half * _size
	var reach := absf(b.x.dot(up)) * hs.x + absf(b.y.dot(up)) * hs.y + absf(b.z.dot(up)) * hs.z
	pc.pos = p + up * lerpf(_core_h0, reach, e)
	pc.vel = Vector3.ZERO
	_collide(pc, 0.0)


## Keeps a piece inside the side and end glass and on top of the surface, bouncing off with some friction.
func _collide(pc: Piece, h: float) -> void:
	var b := Basis(pc.rot)
	var hs := pc.half * _size
	var sx := absf(b.x.x) * hs.x + absf(b.y.x) * hs.y + absf(b.z.x) * hs.z
	var lim := Arena.HALF_WID - sx
	if absf(pc.pos.x) > lim:
		pc.pos.x = signf(pc.pos.x) * lim
		if pc.pos.x * pc.vel.x > 0.0:
			pc.vel.x = -pc.vel.x * BOUNCE
			pc.spin *= 0.8
	var sz := absf(b.x.z) * hs.x + absf(b.y.z) * hs.y + absf(b.z.z) * hs.z
	lim = Arena.end_z() - sz
	if absf(pc.pos.z) > lim:
		pc.pos.z = signf(pc.pos.z) * lim
		if pc.pos.z * pc.vel.z > 0.0:
			pc.vel.z = -pc.vel.z * BOUNCE
			pc.spin *= 0.8
	var n := Arena.ground_normal(pc.pos.x, pc.pos.z)
	var reach := absf(b.x.dot(n)) * hs.x + absf(b.y.dot(n)) * hs.y + absf(b.z.dot(n)) * hs.z
	var gap := (pc.pos.y - Arena.ground_y(pc.pos.x, pc.pos.z)) * n.y - reach
	if gap < 0.0:
		pc.pos -= n * gap
		var vn := pc.vel.dot(n)
		var vt := pc.vel - n * vn
		if vn < 0.0:
			vn = -vn * BOUNCE
			if vn < 1.0:
				vn = 0.0
			vt *= 1.0 - FRICTION
			pc.spin *= 0.7
		vt *= exp(-4.0 * h)
		pc.spin *= exp(-3.0 * h)
		pc.vel = vt + n * vn
	# The slope estimate can leave a sliver under a steep ramp: never below the surface height.
	var gy := Arena.ground_y(pc.pos.x, pc.pos.z)
	if pc.pos.y < gy:
		pc.pos.y = gy


static func _ground_basis(x: float, z: float) -> Basis:
	var n := Arena.ground_normal(x, z)
	var bx := (Vector3.RIGHT - n * n.x).normalized()
	return Basis(bx, n, bx.cross(n))


func _rand_unit() -> Vector3:
	var v := Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
	return v.normalized() if v.length_squared() > 0.001 else Vector3.UP


# --- abilities and effects ---

func _ability_fired(a: Athlete, p: Vector3) -> void:
	match a.ability:
		"slam":
			_slam_t = 0.0
			_shock_t = 0.0
			_shock.visible = true
			_shock.global_transform = Transform3D(_ground_basis(p.x, p.z), Arena.ground_point(p.x, p.z) + Vector3(0, 0.06, 0))
		"jet":
			_puff_t = 0.0
			_puff.visible = true
			var at := _flames[0].global_position if not _flames.is_empty() else p
			_puff.global_transform = Transform3D(Basis.IDENTITY, at)


## The tackle shockwave's nodes: a thin ring like the SLAM's (same glow) and a circle of dust puffs. World space.
func _build_wave() -> void:
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wave = Node3D.new()
	_wave.name = "Shockwave"
	_wave.top_level = true
	_wave.visible = false
	add_child(_wave)
	_wave_ring_mat = _fx_mat(_glow_c)
	_wave_ring = MeshInstance3D.new()
	_wave_ring.mesh = _fx_mesh(_tor(0.86, 1.0), _wave_ring_mat)
	_wave_ring.cast_shadow = off
	_wave.add_child(_wave_ring)
	# Dust: lit like the floor (not glowing), see-through, one shared material so it fades as one.
	_wave_dust_mat = StandardMaterial3D.new()
	_wave_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_wave_dust_mat.albedo_color = WAVE_DUST
	_wave_dust_mat.roughness = 1.0
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 1.0
	puff.radial_segments = 10
	puff.rings = 5
	puff.material = _wave_dust_mat
	_wave_dirs.resize(WAVE_PUFFS)
	_wave_sizes.resize(WAVE_PUFFS)
	for i in WAVE_PUFFS:
		var mi := MeshInstance3D.new()
		mi.mesh = puff
		mi.cast_shadow = off
		_wave.add_child(mi)
		_wave_puffs.append(mi)


func _update_wave(dt: float) -> void:
	if _wave_t < 0.0:
		return
	_wave_t += dt
	if _wave_t >= maxf(WAVE_TIME, WAVE_DUST_TIME):
		_wave_t = -1.0
		_wave.visible = false
		return
	_pose_wave()


## Poses the shockwave _wave_t seconds in. The ring is out at the full radius by 70% of its time and holds there
## while it fades, so the reach reads. The dust trails it and stops with its edge at the radius.
func _pose_wave() -> void:
	var k := _wave_t / WAVE_TIME
	_wave_ring.visible = k < 1.0
	if k < 1.0:
		var e := 1.0 - pow(1.0 - minf(k / 0.7, 1.0), 2.0)
		var r := lerpf(0.6, _wave_r, e)
		_wave_ring.scale = Vector3(r, 1.0 + k, r)
		_wave_ring_mat.albedo_color = Color(_glow_c.r, _glow_c.g, _glow_c.b, clampf((1.0 - k) / 0.5, 0.0, 1.0))
	var kd := clampf(_wave_t / WAVE_DUST_TIME, 0.0, 1.0)
	var ed := 1.0 - pow(1.0 - kd, 3.0)
	for i in _wave_puffs.size():
		var sz := _wave_sizes[i] * lerpf(0.35, 1.0, ed)
		var d := lerpf(0.45, _wave_r - _wave_sizes[i] * 0.5, ed)
		var dir := _wave_dirs[i]
		var p := _wave_puffs[i]
		p.scale = Vector3(sz, sz * 0.55, sz)
		p.position = Vector3(dir.x * d, sz * 0.55 * 0.4 + 0.15 * sin(PI * kd), dir.y * d)
	_wave_dust_mat.albedo_color = Color(WAVE_DUST.r, WAVE_DUST.g, WAVE_DUST.b, 0.45 * pow(1.0 - kd, 1.3))


func _update_fx(a: Athlete, p: Vector3, dt: float) -> void:
	# Rocket flames while the ability is on.
	var flames_on := a.ability_t > 0.0 and not _exploded and (role == "dasher" or role == "hopper")
	for f in _flames:
		f.visible = flames_on
		if flames_on:
			var flick := 0.8 + 0.4 * _rng.randf()
			f.scale = Vector3(0.9 + 0.2 * _rng.randf(), flick, 0.9 + 0.2 * _rng.randf())
	# Charge meter. The green band is the bots' timing meter's sweet spot: a person's throw has none.
	var charging := a.charge >= 0.0 and not _exploded
	var person := a.intent.aim.length_squared() > 0.5
	if charging != _meter_fill.visible or (charging and _meter_zone.visible == person):
		_set_meter(charging, not person)
	if charging and person:
		# A person's throw: how much power the hold has now, up to full then back down (another colour on the way down).
		var kp := Match.throw_power(a)
		_meter_fill.region_rect = Rect2(0, 0, maxf(METER_PX * kp, 0.01), 2.0)
		_meter_fill.modulate = POWER_DOWN if Match.power_falling(a) else POWER_UP
	elif charging:
		var k := clampf(a.charge / Athlete.CHARGE_MAX, 0.0, 1.0)
		_meter_fill.region_rect = Rect2(0, 0, maxf(METER_PX * k, 0.01), 2.0)
		if a.charge < 0.72:
			_meter_fill.modulate = Color(1.0, 0.85, 0.15)
		elif a.charge <= 0.92:
			_meter_fill.modulate = Color(0.25, 1.0, 0.3)
		else:
			_meter_fill.modulate = Color(1.0, 0.22, 0.15)
	_overlay.position = Vector3(0, 1.9 * _size + 0.35, 0)
	# Ring under the feet of a person's robot: on the surface, also while in the air.
	if _ring != null:
		if a.grounded and not _exploded:
			var up := Basis(_q).y
			_ring.global_transform = Transform3D(Basis(_q).scaled(_scale3), p + up * 0.04)
		else:
			_ring.global_transform = Transform3D(_ground_basis(p.x, p.z).scaled(_scale3),
					Arena.ground_point(p.x, p.z) + Vector3(0, 0.04, 0))
	# Crusher slam shockwave.
	if _shock_t >= 0.0:
		_shock_t += dt
		var k := _shock_t / SHOCK_TIME
		if k >= 1.0:
			_shock_t = -1.0
			_shock.visible = false
		else:
			var r := lerpf(0.4, SHOCK_RADIUS, 1.0 - (1.0 - k) * (1.0 - k))
			var g := _shock.global_transform
			_shock.global_transform = Transform3D(g.basis.orthonormalized() * Basis.from_scale(Vector3(r, 1.0 + k, r)), g.origin)
			_shock_mat.albedo_color = Color(_glow_c.r, _glow_c.g, _glow_c.b, 1.0 - k)
	# Heavy tackle shockwave.
	_update_wave(dt)
	_update_trail(a, p, dt)
	_update_shield(a, p, dt)
	# The jet's puff (the medium's).
	if _puff_t >= 0.0:
		_puff_t += dt
		var k := _puff_t / PUFF_TIME
		if k >= 1.0:
			_puff_t = -1.0
			_puff.visible = false
		else:
			var r := lerpf(0.15, 1.1, 1.0 - (1.0 - k) * (1.0 - k)) * _size
			var g := _puff.global_transform
			_puff.global_transform = Transform3D(Basis.from_scale(Vector3(r, 1.0, r)), g.origin - Vector3(0, 2.0 * dt, 0))
			_puff_mat.albedo_color = Color(1.0, 0.85, 0.6, 0.8 * (1.0 - k))
	# Blow-apart flash.
	if _flash_t >= 0.0:
		_flash_t += dt
		var k := _flash_t / FLASH_TIME
		if k >= 1.0:
			_flash_t = -1.0
			_flash.visible = false
			_flash.light_energy = 0.0
		else:
			_flash.light_energy = 9.0 * (1.0 - k) * (1.0 - k)
	# Visor: dark while in bits, a boot-up flicker and flash once back together.
	if _exploded:
		_m_glow.emission_energy_multiplier = 0.15
	elif _boot_t >= 0.0:
		_boot_t += dt
		var k := _boot_t / BOOT_TIME
		var energy := GLOW_ENERGY
		var pop := 1.0
		if k >= 1.0:
			_boot_t = -1.0
		elif k < 0.1:
			energy = 0.15
		elif k < 0.18:
			energy = GLOW_ENERGY * 2.5
		elif k < 0.26:
			energy = 0.3
		else:
			var r := 1.0 - (k - 0.26) / 0.74
			energy = GLOW_ENERGY * (1.0 + 3.0 * r * r)
			pop = 1.0 + 0.3 * r * r
		_m_glow.emission_energy_multiplier = energy
		for v in _visors:
			v.scale = Vector3.ONE * pop


## Tied up in a lead block (Athlete.lock_t): a lineman's stance, low, arms out to the other robot's chest (Match keeps
## the pair at arms' length, BLOCK_SPACE), the legs churning (the blocker drives, the defender fights back).
func _locked_pose(a: Athlete) -> void:
	var churn := sin(_clock * 15.0)
	_want[LEAN] = 0.22 if a.lock_lead else 0.16
	_want[CROUCH] = 0.3
	_want[TWIST] = 0.0
	_want[ROLL] = 0.0
	_want[ARM_L_P] = -1.4
	_want[ARM_R_P] = -1.4
	_want[ARM_L_Y] = 0.2
	_want[ARM_R_Y] = -0.2
	_want[ARM_L_R] = 0.0
	_want[ARM_R_R] = 0.0
	_want[ELB_L] = -0.3
	_want[ELB_R] = -0.3
	_want[LEG_L] = -0.45 + 0.35 * churn
	_want[LEG_R] = 0.25 - 0.35 * churn
	_want[KNEE_L] = 0.6 + 0.25 * churn
	_want[KNEE_R] = 0.6 - 0.25 * churn
	_want[BOB] = -0.07


## A pick-six burst (Athlete.burst_t): glowing after-images strung out behind the robot in its team's glow, newest
## brightest; they run out from the back once the burst ends.
func _update_trail(a: Athlete, p: Vector3, dt: float) -> void:
	var on := a.burst_t > 0.0 and not _exploded
	if not on and _trail_pts.is_empty():
		return
	if _trail.is_empty():
		_build_trail()
	_trail_t += dt
	if _trail_t >= TRAIL_EVERY:
		_trail_t = 0.0
		if on:
			var v := Vector3(a.vel.x, 0, a.vel.z)
			_trail_pts.push_front(p)
			_trail_dirs.push_front(v.normalized() if v.length() > 0.5 else Vector3(a.facing.x, 0, a.facing.z).normalized())
			if _trail_pts.size() > TRAIL_N:
				_trail_pts.pop_back()
				_trail_dirs.pop_back()
		else:
			_trail_pts.pop_back()
			_trail_dirs.pop_back()
	for i in TRAIL_N:
		var g := _trail[i]
		g.visible = i < _trail_pts.size() and i > 0
		if g.visible:
			var k := 1.0 - float(i) / float(TRAIL_N)
			var d := _trail_dirs[i]
			var basis := Basis.looking_at(d if d.length() > 0.5 else Vector3(0, 0, 1), Vector3.UP) \
					* Basis.from_scale(Vector3(_size * (0.6 + 0.4 * k), _size * (0.7 + 0.3 * k), 0.3))
			g.global_transform = Transform3D(basis, _trail_pts[i] + Vector3.UP * 0.95 * _size)
			g.transparency = 1.0 - 0.75 * k


func _build_trail() -> void:
	var mat := _fx_mat(Color(_glow_c.r, _glow_c.g, _glow_c.b, 0.55))
	for i in TRAIL_N:
		var g := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.42
		cap.height = 1.8
		g.mesh = _fx_mesh(cap, mat)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.top_level = true
		g.visible = false
		g.name = "Trail%d" % i
		add_child(g)
		_trail.append(g)


## The inbound's shield (see the top): full on the pick-up, fading with the time left; faint in the chute's ring.
func _update_shield(a: Athlete, p: Vector3, dt: float) -> void:
	var want := 0.0
	if not _exploded:
		if a.inv_t > 0.0:
			want = 0.35 + 0.65 * clampf(a.inv_t / maxf(a.inv_max, 0.01), 0.0, 1.0)
			if a.inv_t < 0.25:
				want *= 0.55 + 0.45 * absf(sin(_clock * 40.0))   # about to go: it flickers
		elif a.in_ring:
			want = 0.22
	_shield_k = want if want > _shield_k else move_toward(_shield_k, want, dt * 4.0)
	if _shield_k <= 0.001:
		if _shield != null:
			_shield.visible = false
		return
	if _shield == null:
		_build_shield()
	_shield.visible = true
	_shield.global_transform = Transform3D(Basis.from_scale(Vector3.ONE * _size), p)
	var k := _shield_k
	_shield_shell.albedo_color = Color(_glow_c.r, _glow_c.g, _glow_c.b, 0.22 * k)
	_shield_band.albedo_color = Color(_glow_c.r, _glow_c.g, _glow_c.b, 0.85 * k)
	for i in _shield_bands.size():
		var ph := _clock * 2.6 + i * TAU / 3.0
		var y := 1.05 + 0.75 * sin(ph)
		var r := sqrt(maxf(1.0 - pow((y - 1.05) / 1.25, 2.0), 0.15))   # follows the shell's curve
		var b := _shield_bands[i]
		b.position = Vector3(0, y, 0)
		b.scale = Vector3(r, 1.0, r)
		b.rotation = Vector3(0.12 * sin(ph * 0.7), _clock * (1.5 + i), 0.0)


func _build_shield() -> void:
	_shield = Node3D.new()
	_shield.name = "Shield"
	_shield.top_level = true
	add_child(_shield)
	_shield_shell = _fx_mat(Color(_glow_c.r, _glow_c.g, _glow_c.b, 0.2))
	_shield_band = _fx_mat(Color(_glow_c.r, _glow_c.g, _glow_c.b, 0.8))
	var shell := MeshInstance3D.new()
	shell.name = "ShieldShell"
	var cap := CapsuleMesh.new()
	cap.radius = 0.8
	cap.height = 2.5
	cap.radial_segments = 24
	cap.rings = 8
	shell.mesh = _fx_mesh(cap, _shield_shell)
	shell.position = Vector3(0, 1.05, 0)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield.add_child(shell)
	for i in 3:
		var band := MeshInstance3D.new()
		band.name = "ShieldBand%d" % i
		var tm := TorusMesh.new()
		tm.inner_radius = 0.78
		tm.outer_radius = 0.84
		tm.rings = 32
		tm.ring_segments = 4
		band.mesh = _fx_mesh(tm, _shield_band)
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shield.add_child(band)
		_shield_bands.append(band)
