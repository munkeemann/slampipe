extends SceneTree
## Headless check of the people's views (scripts/view/split_screen.gd, player_cam.gd, cross_hair.gd and game.gd's
## wiring). For 1, 2, 3, 4 and 6 people it starts the real Game with that many --humans players (bots play their
## robots, each still gets a third-person camera), steps it by hand for 30 s of play and checks:
##   - the cells tile the screen as specified (1 full, 2 top/bottom, 3-4 2x2, 6 3x2) and each view node sits on its
##     cell (SubViewports at the window's real pixel count),
##   - each cell has its own current Camera3D, following the right robot (an empty cell mirrors the broadcast camera),
##   - every tick each person's Intent.aim / aim_from is that camera's ray through the crosshair (bots' stay zero),
##   - every frame every camera is inside the glass and above the floor, ramps and decks.
## Then a keyboard + mouse player (faked key events and mouse motion): the mouse turns the camera, W runs the way
## the camera faces, Q / E / R reach the intent.
## Half the cameras look about by themselves (auto_look), the other half are swept through every yaw and the whole
## pitch range, so the boom meets the glass and the ramps from every side. Prints PASS/FAIL lines and ALL PASS.
##   Godot_console.exe --headless --path . --script res://tools/view_check.gd -- --check [--seconds=30]

const DT := 1.0 / 60.0
const GAME := preload("res://scripts/game.gd")


class ErrorLog extends Logger:
	var count := 0
	var warnings := 0
	var first := ""

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_WARNING:
			warnings += 1
			return
		count += 1
		if first == "":
			first = "%s:%d %s: %s %s" % [file, line, function, code, rationale]

	func _log_message(_message: String, _error: bool) -> void:
		pass


var _log := ErrorLog.new()
var _fails := 0
var _seconds := 30.0


func _initialize() -> void:
	OS.add_logger(_log)
	_main.call_deferred()


func _main() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seconds="):
			_seconds = float(arg.substr(10))
	for run in [[1, Vector2i(1600, 900)], [2, Vector2i(1600, 900)], [3, Vector2i(1600, 900)],
			[4, Vector2i(1920, 1080)], [6, Vector2i(1280, 800)]]:
		await _check(run[0], run[1])
	await _check_keyboard()
	_report("no engine or script errors (%d warnings)" % _log.warnings, _log.count == 0,
			"%d errors, first: %s" % [_log.count, _log.first])
	print("ALL PASS" if _fails == 0 else "FAILED: %d check(s)" % _fails)
	quit(1 if _fails > 0 else 0)


func _report(what: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("PASS  ", what)
	else:
		_fails += 1
		print("FAIL  ", what, "  --  ", detail)


func _near(a: Rect2, b: Rect2, tol: float = 1.01) -> bool:
	return a.position.distance_to(b.position) <= tol and a.size.distance_to(b.size) <= tol


func _check(n: int, win: Vector2i) -> void:
	root.size = win
	await process_frame
	var game = GAME.new()
	game.fake_humans = n
	root.add_child(game)
	game.set_process(false)          # stepped by hand below, as fast as it goes
	game.set_physics_process(false)
	await process_frame
	var screen := root.get_visible_rect().size
	var k: float = clampf(root.get_final_transform().get_scale().x, 0.25, 4.0)
	var tag := "N=%d (%dx%d window, %dx%d canvas)" % [n, win.x, win.y, screen.x, screen.y]
	var split: SplitScreen = game.split
	var m: Match = game.m
	var players: Array = game.players

	# --- layout ---
	var rects := split.cell_rects()
	var want_cells: int = {1: 1, 2: 2, 3: 4, 4: 4, 6: 6}[n]
	var grid: Vector2i = {1: Vector2i(1, 1), 2: Vector2i(1, 2), 3: Vector2i(2, 2), 4: Vector2i(2, 2), 6: Vector2i(3, 2)}[n]
	var ok := rects.size() == want_cells and players.size() == n
	var area := 0.0
	var why := ""
	for i in rects.size():
		var r := rects[i]
		area += r.get_area()
		var col := i % grid.x
		var row := i / grid.x
		var cell := Vector2(screen.x / grid.x, screen.y / grid.y)
		if r.position.distance_to(Vector2(col, row) * cell) > 1.01 or r.size.distance_to(cell) > 1.01:
			ok = false
			why = "cell %d is %s, want about %s at %s" % [i, str(r), str(cell), str(Vector2(col, row) * cell)]
		if not Rect2(Vector2.ZERO, screen).encloses(r):
			ok = false
			why = "cell %d %s leaves the screen" % [i, str(r)]
		for j in i:
			if rects[j].intersection(r).get_area() > 0.01:
				ok = false
				why = "cells %d and %d overlap" % [j, i]
	ok = ok and absf(area - screen.x * screen.y) < 1.0
	_report("%s: %d cells, %dx%d grid, tiling the screen" % [tag, rects.size(), grid.x, grid.y], ok,
			why if why != "" else "cells %d players %d area %.0f" % [rects.size(), players.size(), area])

	# --- the view nodes on their cells, one current camera each ---
	var cells: Array[Dictionary] = split.cells()
	ok = cells.size() == want_cells
	why = ""
	var seen_vp := {}
	for i in cells.size():
		var c: Dictionary = cells[i]
		var cam: Camera3D = c.cam
		var vp := cam.get_viewport()
		if vp.get_camera_3d() != cam:
			ok = false
			why = "cell %d: its camera is not the current one of its viewport" % i
		if seen_vp.has(vp):
			ok = false
			why = "cell %d shares a viewport" % i
		seen_vp[vp] = true
		if i < n:
			var want_id: int = players[i].id
			if c.id != want_id or not (cam is PlayerCam) or (cam as PlayerCam).athlete_id != want_id:
				ok = false
				why = "cell %d: camera for athlete %d, want %d (%s)" % [i, c.id, want_id, players[i].tag]
			var own := 1 << (10 + want_id)
			for lbl in game.robot_views[want_id].find_children("*", "Label3D", true, false):
				if (lbl as Label3D).layers & cam.cull_mask:
					ok = false
					why = "cell %d: the camera shows its own robot's tag" % i
			for other in players:
				if other.id != want_id and (cam.cull_mask & (1 << (10 + int(other.id)))) == 0:
					ok = false
					why = "cell %d: the camera hides %s's tag" % [i, other.tag]
			var hair: CrossHair = c.hair
			if hair == null or not _near(hair.get_global_rect(), rects[i]):
				ok = false
				why = "cell %d: crosshair overlay %s not on its cell %s" % [i, str(hair.get_global_rect() if hair else null), str(rects[i])]
		elif c.id != -1 or cam is PlayerCam:
			ok = false
			why = "cell %d should be the broadcast camera" % i
		if n == 1:
			if vp != root:
				ok = false
				why = "one person: the camera should be the main window's"
		else:
			var box: SubViewportContainer = c.box
			var sv: SubViewport = c.vp
			if box == null or sv == null or vp != sv:
				ok = false
				why = "cell %d: no SubViewport of its own" % i
			else:
				if not _near(box.get_global_rect(), rects[i], 1.5):
					ok = false
					why = "cell %d: view %s not on its cell %s" % [i, str(box.get_global_rect()), str(rects[i])]
				var px := (rects[i].size * k).round()
				if Vector2(sv.size).distance_to(px) > 1.01:
					ok = false
					why = "cell %d: renders %s pixels, the window has %s there" % [i, str(sv.size), str(px)]
				if sv.find_world_3d() != root.find_world_3d():
					ok = false
					why = "cell %d renders another World3D" % i
	if (n > 1) != root.disable_3d:
		ok = false
		why = "main window 3D should be %s" % ("off under the cells" if n > 1 else "on")
	_report("%s: every cell has its own current camera on the right robot (its own tag hidden), overlays and views on their cells" % tag, ok, why)

	# --- 30 s of play ---
	var ticks := int(_seconds / DT)
	var aim_bad := 0
	var bot_aim_bad := 0
	var out_bad := 0
	var follow_bad := 0
	var mirror_bad := 0
	var first_out := ""
	var first_follow := ""
	var first_aim := ""
	var pulled := 0
	var samples := 0
	var down := 0
	var deck := 0
	var high := 0
	var min_clear := INF
	var min_glass := INF
	var not_plain := 0
	var pitch_lo := INF
	var pitch_hi := -INF
	var cams: Dictionary = split.cams
	var manual := {}
	for i in players.size():
		var pc: PlayerCam = cams[players[i].id]
		pc.auto = i % 2 == 0
		if not pc.auto:
			manual[players[i].id] = i
	var t := 0.0
	for tick in ticks:
		game.step_tick(DT)
		m = game.m
		t += DT
		for a in m.athletes:
			if cams.has(a.id):
				var pc: PlayerCam = cams[a.id]
				if not (a.intent.aim.is_equal_approx(-pc.global_basis.z) and a.intent.aim_from.is_equal_approx(pc.global_position)):
					aim_bad += 1
					if first_aim == "":
						first_aim = "t %.2f athlete %d aim %s from %s, camera %s from %s" % [t, a.id, a.intent.aim,
								a.intent.aim_from, -pc.global_basis.z, pc.global_position]
			elif a.intent.aim != Vector3.ZERO or a.intent.aim_from != Vector3.ZERO:
				bot_aim_bad += 1
		# Sweep the hand-driven cameras: every yaw round the robot, the whole pitch range.
		for id in manual:
			var pc: PlayerCam = cams[id]
			var j: int = manual[id]
			var a: Athlete = m.athletes[id]
			var base := atan2(a.facing.x, a.facing.z)
			pc.set_look(base + PI * sin(t * 0.37 + j * 1.7) + 0.6 * sin(t * 2.3 + j),
					lerpf(PlayerCam.PITCH_MIN, PlayerCam.PITCH_MAX, 0.5 + 0.5 * sin(t * 1.1 + j * 0.9)))
		game.step_frame(DT)
		for c in cells:
			var cam: Camera3D = c.cam
			if c.id < 0:
				if not cam.global_transform.is_equal_approx(game.cam.global_transform):
					mirror_bad += 1
				continue
			var pc := cam as PlayerCam
			var a: Athlete = m.athletes[c.id]
			var p := pc.global_position
			samples += 1
			pitch_lo = minf(pitch_lo, pc.pitch)
			pitch_hi = maxf(pitch_hi, pc.pitch)
			var gap_glass := minf(Arena.HALF_WID - absf(p.x), Arena.BACK_Z - absf(p.z))
			var gap_floor := minf(p.y - Arena.ground_y(p.z), Arena.clearance(p, 0.0).gap)
			min_glass = minf(min_glass, gap_glass)
			min_clear = minf(min_clear, gap_floor)
			if absf(p.x) >= Arena.HALF_WID - 0.3 or absf(p.z) >= Arena.BACK_Z - 0.3 or gap_floor < 0.2 \
					or p.y > Arena.CEILING:
				out_bad += 1
				if first_out == "":
					first_out = "t %.2f athlete %d camera at %s (glass gap %.2f, surface gap %.2f)" % [t, a.id, p, gap_glass, gap_floor]
			var head := pc.head_point(a, 1.0)
			var close := pc.boom_out() < pc.boom_full() - 2.0
			if close:
				pulled += 1
			var in_view := not pc.is_position_behind(head) and pc.get_viewport().get_visible_rect().has_point(pc.unproject_position(head))
			if p.distance_to(head) > pc.boom_full() + 1.5 or not (in_view or close):
				follow_bad += 1
				if first_follow == "":
					first_follow = "t %.2f athlete %d: camera %.2f m from its head, in view %s, boom %.1f/%.1f; robot %s, vel %s, head %s at %s, lag %.2f m, pitch %.0f, auto %s" % [t, a.id,
							p.distance_to(head), in_view, pc.boom_out(), pc.boom_full(), Athlete.State.keys()[a.state], a.vel.snapped(Vector3.ONE * 0.1),
							head.snapped(Vector3.ONE * 0.01), pc.unproject_position(head), pc.pivot.distance_to(head), rad_to_deg(pc.pitch), pc.auto]
			if a.is_down():
				down += 1
			if absf(a.pos.z) > Arena.LIP_Z:
				deck += 1
			if a.pos.y > Arena.RAMP_H + 1.5:
				high += 1
			var hs: Dictionary = (c.hair as CrossHair).debug_state()
			if hs.color != CrossHair.WHITE or hs.tag_visible != (n > 1):
				not_plain += 1
		if game.mode != GAME.Mode.MATCH:
			break
	_report("%s: every tick each person's aim is their camera's ray (%d ticks), bots' aim stays zero" % [tag, ticks],
			aim_bad == 0 and bot_aim_bad == 0, "%d bad, %d bot ticks with an aim; first: %s" % [aim_bad, bot_aim_bad, first_aim])
	_report("%s: cameras stay inside the glass and above the surfaces (closest: glass %.2f m, surface %.2f m)" % [tag,
			min_glass, min_clear], out_bad == 0, "%d bad frames; first: %s" % [out_bad, first_out])
	_report("%s: cameras follow their robots (boom pulled in %.1f%% of frames)" % [tag, 100.0 * pulled / maxf(samples, 1)],
			follow_bad == 0, "%d bad frames; first: %s" % [follow_bad, first_follow])
	if want_cells > n:
		_report("%s: the empty cell shows the broadcast camera" % tag, mirror_bad == 0, "%d frames off" % mirror_bad)
	_report("%s: the crosshair stays plain (no lined-up colours; tag only when split)" % tag, not_plain == 0,
			"%d frames not plain" % not_plain)
	print("INFO  %s: %.0f s, score %s; camera frames %d: robot down %d, on a deck %d, high in the air %d; pitch %.0f..%.0f deg" % [
			tag, t, str(m.score), samples, down, deck, high, rad_to_deg(pitch_lo), rad_to_deg(pitch_hi)])
	# Back to the join screen and into a rematch: the views go and come back, nothing left behind.
	game._enter_lobby()
	await process_frame
	var lobby_ok: bool = split.cells().is_empty() and split.cams.is_empty() and not root.disable_3d \
			and root.get_camera_3d() == game.cam and split.get_child_count() == 0
	game._start_match()
	await process_frame
	var subs := split.find_children("*", "SubViewport", true, false).size()
	var pcs := split.find_children("*", "PlayerCam", true, false).size()
	var again_ok: bool = split.cells().size() == want_cells and (n > 1) == root.disable_3d \
			and subs == (want_cells if n > 1 else 0) and pcs == n \
			and root.get_camera_3d() == (split.cams[players[0].id] if n == 1 else game.cam)
	_report("%s: join screen puts the broadcast camera back; a rematch rebuilds the views" % tag, lobby_ok and again_ok,
			"lobby %s (children %d, 3d off %s), rematch %s (%d viewports, %d player cameras)" % [lobby_ok, split.get_child_count(),
			root.disable_3d, again_ok, subs, pcs])
	game.queue_free()
	await process_frame
	await process_frame
	_report("%s: leaving the game turns the main window's 3D back on" % tag, not root.disable_3d)


func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _check_keyboard() -> void:
	root.size = Vector2i(1600, 900)
	await process_frame
	var game = GAME.new()
	game._join("kb1")
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._start_match()
	await process_frame
	var m: Match = game.m
	var id: int = game.players[0].id
	var a := m.athletes[id]
	var pc: PlayerCam = game.split.cams[id]
	var kb: Controls = game.controls["kb1"]
	for i in 90:   # through the kickoff pause
		game.step_tick(DT)
		game.step_frame(DT)
	# Mouse: 400 px right and 100 px up turns right 1 rad and up 0.25 rad.
	var yaw0 := pc.yaw
	var pitch0 := pc.pitch
	kb.add_mouse(Vector2(400, -100))
	game.step_frame(DT)
	var dyaw := wrapf(pc.yaw - yaw0, -PI, PI)
	var dpitch := pc.pitch - pitch0
	_report("keyboard + mouse: the mouse turns the camera (yaw %.2f, pitch %+.2f rad for 400 px right, 100 px up)" % [dyaw, dpitch],
			absf(dyaw + 400 * Controls.MOUSE_SENS) < 0.001 and absf(dpitch - 100 * Controls.MOUSE_SENS) < 0.001)
	# W runs the way the camera looks (turned well away from the robot's own heading first).
	pc.set_look(pc.yaw + 1.2, -0.1)
	game.step_frame(DT)
	_key(KEY_W, true)
	for i in 40:
		game.step_tick(DT)
		game.step_frame(DT)
	_key(KEY_W, false)
	var fwd: Vector3 = pc.ground_axes()[1]
	var v := Vector3(a.vel.x, 0, a.vel.z)
	var along := v.normalized().dot(fwd) if v.length() > 0.5 else 0.0
	_report("keyboard + mouse: W runs the way the camera faces (speed %.1f m/s, %.0f deg off)" % [v.length(),
			rad_to_deg(acos(clampf(along, -1.0, 1.0)))], along > 0.97, "velocity %s, camera forward %s" % [v, fwd])
	# Buttons reach the intent, and the aim is the camera's ray.
	_key(KEY_Q, true)
	game.step_tick(DT)
	var shoot := a.intent.shoot
	_key(KEY_Q, false)
	game.step_tick(DT)
	_key(KEY_E, true)
	game.step_tick(DT)
	var pass_on := a.intent.pass_ball
	_key(KEY_E, false)
	_key(KEY_R, true)
	game.step_tick(DT)
	var tackle_on := a.intent.tackle
	_key(KEY_R, false)
	game.step_tick(DT)
	var aim_ok := a.intent.aim.is_equal_approx(pc.aim_dir()) and a.intent.aim_from.is_equal_approx(pc.aim_from())
	_report("keyboard + mouse: Q holds shoot, E passes, R tackles, the aim is the camera's ray", shoot and pass_on and tackle_on \
			and aim_ok and not a.intent.shoot, "shoot %s pass %s tackle %s aim %s" % [shoot, pass_on, tackle_on, aim_ok])
	game.queue_free()
	await process_frame
