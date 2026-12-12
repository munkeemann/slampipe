class_name SplitScreen
extends CanvasLayer
## Who sees what during a match. Nobody playing (bots only): the broadcast camera (CameraRig) full screen, as on the
## join screen. One person: their PlayerCam full screen. More: the screen is cut into cells, one SubViewport each,
## all rendering the main scene's World3D (nothing is duplicated): 2 = top / bottom, 3-4 = 2x2, 5-6 = 3x2. A cell
## nobody has shows the broadcast camera. Each person's view gets a plain CrossHair over it (with their throw's power
## and their stamina, sized by their role's tank, under it). Hud (a higher CanvasLayer)
## draws score, clock, banners and cards once over the whole screen.
##
## Contract with Game: setup(m, players, broadcast) when a match starts (players: [{id, tag}] in cell order),
## update(m, alpha, dt) every rendered frame after turning the cameras, clear() when the match is left.

var cams := {}                  # athlete id -> PlayerCam
var hairs := {}                 # athlete id -> CrossHair
var broadcast: CameraRig
var _cells: Array[Dictionary] = []   # {id (-1: broadcast), cam, box (SubViewportContainer or null), vp, hair}
var _split := false

const SCORE_HALF_W := 262.0     # Hud's score panel: half its width and its height, with some room
const SCORE_H := 84.0
const DROP_PITCH := 0.4         # rad (about 23 degrees up): each camera's look at the opening tip-off (look_at_drop)


func _ready() -> void:
	layer = 0
	get_viewport().size_changed.connect(_arrange)


func _exit_tree() -> void:
	if _split:
		get_viewport().disable_3d = false


## Cells for n people on a screen of this size, in reading order (top-left first). n = 3 and 5 leave the last
## cell for the broadcast camera.
static func layout(n: int, screen: Vector2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if n <= 0:
		return out
	var cols := 1
	var rows := 1
	if n == 2:
		rows = 2
	elif n <= 4 and n > 2:
		cols = 2
		rows = 2
	elif n > 4:
		cols = 3
		rows = 2
	for r in rows:
		var y0 := floorf(screen.y * r / rows)
		var y1 := screen.y if r == rows - 1 else floorf(screen.y * (r + 1) / rows)
		for c in cols:
			var x0 := floorf(screen.x * c / cols)
			var x1 := screen.x if c == cols - 1 else floorf(screen.x * (c + 1) / cols)
			out.append(Rect2(x0, y0, x1 - x0, y1 - y0))
	return out


func setup(m: Match, players: Array, p_broadcast: CameraRig) -> void:
	clear()
	broadcast = p_broadcast
	var n := players.size()
	if n == 0:
		broadcast.make_current()
		return
	_split = n > 1
	var count := layout(n, get_viewport().get_visible_rect().size).size()
	if _split:
		get_viewport().disable_3d = true   # the cells cover the screen: don't render the scene a second time under them
	for i in count:
		var id: int = players[i].id if i < n else -1
		var cell := {"id": id, "box": null, "vp": null, "hair": null}
		var cam: Camera3D
		if id >= 0:
			var pc := PlayerCam.new()
			pc.athlete_id = id
			cams[id] = pc
			cam = pc
		else:
			cam = Camera3D.new()
			cam.near = broadcast.near
			cam.far = broadcast.far
		cell.cam = cam
		if _split:
			var box := SubViewportContainer.new()
			box.stretch = true
			box.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(box)
			var vp := SubViewport.new()
			_match_root(vp)
			box.add_child(vp)
			vp.add_child(cam)
			cell.box = box
			cell.vp = vp
		else:
			add_child(cam)
		cam.make_current()
		_cells.append(cell)
	# Overlays after every view so they draw on top.
	for cell in _cells:
		if cell.id < 0:
			continue
		var hair := CrossHair.new()
		add_child(hair)
		var a := m.athletes[cell.id]
		var tag := ""
		for p in players:
			if p.id == cell.id:
				tag = p.tag
		hair.setup(cell.cam, a, tag, _split)
		cell.hair = hair
		hairs[cell.id] = hair
		(cell.cam as PlayerCam).reset_behind(a)
	_arrange()


## A SubViewport renders like the main window does (anti-aliasing, shadow atlas for the floodlights, scaling).
func _match_root(vp: SubViewport) -> void:
	var root := get_viewport()
	vp.msaa_3d = root.msaa_3d
	vp.screen_space_aa = root.screen_space_aa
	vp.use_taa = root.use_taa
	vp.use_debanding = root.use_debanding
	vp.scaling_3d_mode = root.scaling_3d_mode
	vp.scaling_3d_scale = root.scaling_3d_scale
	vp.mesh_lod_threshold = root.mesh_lod_threshold
	vp.anisotropic_filtering_level = root.anisotropic_filtering_level
	vp.positional_shadow_atlas_size = root.positional_shadow_atlas_size
	vp.positional_shadow_atlas_16_bits = root.positional_shadow_atlas_16_bits
	for q in 4:
		vp.set_positional_shadow_atlas_quadrant_subdiv(q, root.get_positional_shadow_atlas_quadrant_subdiv(q))
	vp.gui_disable_input = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


## Window pixels per canvas unit (the project stretches canvas items): cells render at the real pixel count.
func _pixel_scale() -> float:
	return clampf(get_viewport().get_final_transform().get_scale().x, 0.25, 4.0)


func _arrange() -> void:
	if _cells.is_empty():
		return
	var n := hairs.size()
	var rects := layout(n, get_viewport().get_visible_rect().size)
	var k := _pixel_scale()
	for i in _cells.size():
		var cell: Dictionary = _cells[i]
		var r: Rect2 = rects[i]
		if cell.box != null:
			var box := cell.box as SubViewportContainer
			box.position = r.position
			box.scale = Vector2.ONE / k
			box.size = (r.size * k).round()
		if cell.hair != null:
			var hair := cell.hair as CrossHair
			hair.position = r.position
			hair.size = r.size
			# The score panel sits over the top middle of the screen: a tag that would be under it goes below it.
			var mid := get_viewport().get_visible_rect().size.x * 0.5
			hair.set_top_inset(SCORE_H if (r.position.y < 1.0 and r.position.x + 14.0 < mid + SCORE_HALF_W
					and r.position.x + 320.0 > mid - SCORE_HALF_W) else 0.0)
		if cell.cam is PlayerCam:
			(cell.cam as PlayerCam).fit_aspect(r.size.x / maxf(r.size.y, 1.0))


## The cameras' field of view again (the setting changed).
func refit() -> void:
	_arrange()


## Cell rectangles on screen (canvas units), in cell order.
func cell_rects() -> Array[Rect2]:
	return layout(hairs.size(), get_viewport().get_visible_rect().size)


## For tools: per cell {id, cam, viewport (the cam's), box}.
## One person full screen: their crosshair's marks (CrossHair.marks_rect); else Rect2() (split cells keep their own).
func single_marks() -> Rect2:
	if _cells.size() == 1 and _cells[0].id >= 0 and _cells[0].hair != null:
		return (_cells[0].hair as CrossHair).marks_rect()
	return Rect2()


func cells() -> Array[Dictionary]:
	return _cells


func is_split() -> bool:
	return _split


func update(m: Match, alpha: float, dt: float) -> void:
	for cell in _cells:
		if cell.id >= 0:
			var a: Athlete = m.athletes[cell.id]
			(cell.cam as PlayerCam).follow(a, alpha, dt)
			if cell.hair != null:
				var hair := cell.hair as CrossHair
				var winding := a.charge >= 0.0 and a.has_ball
				hair.set_reticle((cell.cam as PlayerCam).reticle_frac())
				hair.set_power(Match.throw_power(a) if winding else -1.0, winding and Match.power_falling(a))
				hair.set_stamina(a.stamina, CrossHair.tank_of(a.role), a.winded)
				hair.set_ability(a.role, a.ability, a.ability_cd, float(Athlete.ROLES[a.role].cooldown))
				hair.set_loft(_loft_mark(m, a, cell.cam as Camera3D, hair))
				hair.set_pass_arrow(_pass_arrow(m, a, cell.cam as Camera3D, hair))
				hair.tick_call(dt)
		elif broadcast != null:
			var cam := cell.cam as Camera3D
			cam.global_transform = broadcast.global_transform
			cam.fov = broadcast.fov


## Where a held throw into open air would leave, on this person's overlay (Match.LOFT above the crosshair): only
## while they hold the ball with the crosshair on open air. Off: Vector2(-1, -1).
func _loft_mark(m: Match, a: Athlete, cam: Camera3D, hair: CrossHair) -> Vector2:
	if not a.has_ball or a.is_down():
		return Vector2(-1, -1)
	var aim := (cam as PlayerCam).aim_dir() if cam is PlayerCam else -cam.global_transform.basis.z
	var ra := m.real_aim(a, cam.global_position, aim)
	if not ra.real:
		return Vector2(-1, -1)
	var p := a.throw_point() + (ra.dir as Vector3) * 40.0
	if cam.is_position_behind(p):
		return Vector2(-1, -1)
	var vp := cam.get_viewport().get_visible_rect().size
	return cam.unproject_position(p) / vp * hair.size


## While a directional pass winds up (Match.dir_pass_way: directional passing on, the crosshair off the hoop when the
## throw was pressed, the stick pushed): a short arrow along the floor from the robot's feet the way the ball will go,
## at the teammate it will reach or else along the stick, on this person's overlay. Off: empty.
func _pass_arrow(m: Match, a: Athlete, cam: Camera3D, hair: CrossHair) -> PackedVector2Array:
	var way := m.dir_pass_way(a)
	if way == Vector3.ZERO or a.is_down():
		return PackedVector2Array()
	var out := PackedVector2Array()
	var vp := cam.get_viewport().get_visible_rect().size
	for d in [CrossHair.ARROW_FROM, CrossHair.ARROW_TO]:
		var p: Vector3 = a.pos + way * d
		p.y = maxf(Arena.ground_y(p.x, p.z), a.pos.y - 0.5) + 0.12
		if cam.is_position_behind(p):
			return PackedVector2Array()
		out.append(cam.unproject_position(p) / vp * hair.size)
	return out


## Kickoff: every camera behind its robot facing the way its team attacks.
func reset_behind(m: Match) -> void:
	for id in cams:
		(cams[id] as PlayerCam).reset_behind(m.athletes[id])


## The opening tip-off: every camera turned from its robot toward the ball hanging over centre court, tilted up so
## the ring on the floor where it lands sits low in the view and the ball high up in it.
func look_at_drop(m: Match) -> void:
	for id in cams:
		var a := m.athletes[id]
		var to := m.ball.pos - a.pos
		(cams[id] as PlayerCam).set_look(atan2(to.x, to.z), DROP_PITCH)


## Shake the cameras near a big moment (full amount within a few metres, none past 20 m).
func kick_near(at: Vector3, amount: float) -> void:
	for id in cams:
		var pc := cams[id] as PlayerCam
		var k := clampf(1.3 - pc.pivot.distance_to(at) / 15.0, 0.0, 1.0)
		if k > 0.0:
			pc.kick(amount * k)


func clear() -> void:
	for cell in _cells:
		for key in ["hair", "box", "cam"]:
			var n: Node = cell[key]
			if n != null and is_instance_valid(n) and not n.is_queued_for_deletion():
				if n.get_parent() != null:
					n.get_parent().remove_child(n)
				n.queue_free()
	_cells.clear()
	cams.clear()
	hairs.clear()
	if _split:
		get_viewport().disable_3d = false
	_split = false
	if broadcast != null and broadcast.is_inside_tree():
		broadcast.make_current()
