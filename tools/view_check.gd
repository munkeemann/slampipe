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
## pitch range, so the boom meets the glass and the ramps from every side. The practice drills (scripts/drill.gd)
## through real input: picked on practice setup and in the pause menu with a gamepad, played with its buttons and
## the keyboard's (LOB, side, rim defender, the next drill), the key strip and panel following. Then the stamina bar under each crosshair
## (length by the role's tank, grey while winded) and the heavy's "shockwave" event (the effect on his robot, kicks
## for the cameras near it). Then the menus (scripts/view/menus.gd): front menu -> practice setup -> practice with the
## robot picked, the controls card at the first kickoff and on F1, the pause menu, the join screen's cards, and the
## settings: they reach the cameras and devices, are never saved under the headless display, and F11 / Alt+Enter ask
## for the right window mode (a hook stands in for the DisplayServer). The join screen's robot picks (Q / E, LB / RB),
## the bots filling round them (a heavy unless a team is three people, and the note then) and the match playing the
## cards' line-ups. Online's menus with a gamepad: Host and Join on
## the front menu, the join screen's keypad and Back, hosting (its join screen's line) and stopping (a real port,
## nobody joins: tools/net_check.py plays online for real). The updater's corner and update screen with a gamepad (below,
## _check_update_menu). The rules from the front menu: opened, paged and left with
## a gamepad, with the keyboard and with clicks, and from How to play. Settings > DEVELOPER with a gamepad (the rows,
## A and left / right, RESET TO DEFAULTS, back), and its two try-outs through real key presses: directional passing (W +
## A and Q pass 45 degrees left of the crosshair) and directional tackles (D and E swipe to the right and take the
## ball). Directional passing in practice as the user played it (a gamepad: turned on from the pause menu, the ball
## back with Back, the stick pushed right while LT winds up and let go with it: 90 degrees right, the guides arc and the
## HUD arrow showing it first; the stick left, a picked-up ball, the hoop wedge, the keyboard, the play log's fields).
## Prints PASS/FAIL lines and ALL PASS.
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
	await _check_stamina_bar()
	await _check_shockwave_event()
	await _check_sandbox()
	await _check_menus()
	await _check_rules()
	await _check_join_screen()
	await _check_join_picks()
	await _check_online_menus()
	await _check_settings()
	await _check_developer()
	await _check_directional()
	await _check_def_call()
	await _check_dir_practice()
	await _check_drills()
	await _check_update_menu()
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
	var replay_ticks := 0
	for tick in ticks:
		var ray0 := {}   # each camera's aim ray as the tick begins (Game copies it then; a kickoff may turn it after)
		for id in cams:
			ray0[id] = [(cams[id] as PlayerCam).aim_dir(), (cams[id] as PlayerCam).global_position]
		game.step_tick(DT)
		m = game.m
		t += DT
		if game.in_replay():
			# A goal's replay: the match and these cameras hold still under it (tools/replay_check.gd checks it).
			replay_ticks += 1
			game.step_frame(DT)
			continue
		for a in m.athletes:
			if cams.has(a.id):
				var pc: PlayerCam = cams[a.id]
				if not (a.intent.aim.is_equal_approx(ray0[a.id][0]) and a.intent.aim_from.is_equal_approx(ray0[a.id][1])):
					aim_bad += 1
					if first_aim == "":
						first_aim = "t %.2f athlete %d aim %s from %s, camera %s from %s" % [t, a.id, a.intent.aim,
								a.intent.aim_from, ray0[a.id][0], ray0[a.id][1]]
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
			var gap_floor := minf(p.y - Arena.ground_y(p.x, p.z), Arena.clearance(p, 0.0).gap)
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
			var rect := pc.get_viewport().get_visible_rect()
			if pc.pitch > 0.3:
				# Looking up the camera stays chest high (it doesn't sink to the floor), so the robot sinks to the
				# bottom edge and, further up, under it (sooner in a wide, short split-screen cell, whose view is only
				# about 42 degrees tall): fine, as long as it's straight below the view.
				rect = rect.grow_individual(0, 0, 0, rect.size.y * 0.8)
			var in_view := not pc.is_position_behind(head) and rect.has_point(pc.unproject_position(head))
			if p.distance_to(head) > pc.boom_full() + 1.5 or not (in_view or close):
				follow_bad += 1
				if first_follow == "":
					first_follow = "t %.2f athlete %d: camera %.2f m from its head, in view %s, boom %.1f/%.1f; robot %s, vel %s, head %s at %s, lag %.2f m, pitch %.0f, auto %s" % [t, a.id,
							p.distance_to(head), in_view, pc.boom_out(), pc.boom_full(), Athlete.State.keys()[a.state], a.vel.snapped(Vector3.ONE * 0.1),
							head.snapped(Vector3.ONE * 0.01), pc.unproject_position(head), pc.pivot.distance_to(head), rad_to_deg(pc.pitch), pc.auto]
			if a.is_down():
				down += 1
			if Arena.on_mound(a.pos.x, a.pos.z) and a.pos.y > Arena.RAMP_H - 0.5:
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
	print("INFO  %s: %.0f s, score %s (%.1f s of it replays); camera frames %d: robot down %d, on a deck %d, high in the air %d; pitch %.0f..%.0f deg" % [
			tag, t, str(m.score), replay_ticks * DT, samples, down, deck, high, rad_to_deg(pitch_lo), rad_to_deg(pitch_hi)])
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
	for i in int(Match.TIPOFF_HOLD / DT) + 30:   # through the tip-off's countdown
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
	var tackle_on := a.intent.tackle
	var pass_on := a.intent.pass_ball
	_key(KEY_E, false)
	game.step_tick(DT)
	var aim_ok := a.intent.aim.is_equal_approx(pc.aim_dir()) and a.intent.aim_from.is_equal_approx(pc.aim_from())
	_report("keyboard + mouse: Q holds the throw, E tackles, no pass key, the aim is the camera's ray", shoot and tackle_on \
			and not pass_on and aim_ok and not a.intent.shoot, "shoot %s tackle %s pass %s aim %s" % [shoot, tackle_on, pass_on, aim_ok])
	game.queue_free()
	await process_frame


# --- the stamina bar under the crosshair ---

func _new_game(n: int, win: Vector2i):
	root.size = win
	await process_frame
	var game = GAME.new()
	game.fake_humans = n
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	return game


## Each person's stamina bar: fed from their robot every frame (split_screen.update), as long as the role's tank
## (Athlete.ROLES[role].stamina; a 1.7 tank is 1.7x a 1.0), shown only while not full, grey and dimmer while winded.
func _check_stamina_bar() -> void:
	var game = await _new_game(6, Vector2i(1920, 1080))
	var m: Match = game.m
	var hairs: Dictionary = game.split.hairs
	var tag := "stamina bar (6 people)"
	for a in m.athletes:
		a.stamina = 1.0
		a.winded = false
	game.step_frame(DT)
	var hidden_full := 0
	for id in hairs:
		if (hairs[id] as CrossHair).stamina_state().visible:
			hidden_full += 1
	_report("%s: not drawn while full" % tag, hidden_full == 0, "%d bars showing at full stamina" % hidden_full)
	# Half full: shown, half lit, its length the role's tank, under the power bar and inside the cell.
	for a in m.athletes:
		a.stamina = 0.5
	game.step_frame(DT)
	var ok := true
	var why := ""
	var per_tank := -1.0
	var lens := {}
	for id in hairs:
		var hair: CrossHair = hairs[id]
		var a: Athlete = m.athletes[id]
		var st := hair.stamina_state()
		var r: Rect2 = st.rect
		var tank := CrossHair.tank_of(a.role)
		lens[a.role] = st.length
		if per_tank < 0.0:
			per_tank = st.length / tank
		if not st.visible or absf(st.fill - 0.5) > 0.001 or absf(st.length / tank - per_tank) > 0.01 or absf(st.tank - tank) > 0.001:
			ok = false
			why = "%s: visible %s fill %.2f length %.1f for a %.2f tank (%.1f per tank elsewhere)" % [a.role, st.visible,
					st.fill, st.length, tank, per_tank]
		if not Rect2(Vector2.ZERO, hair.size).encloses(r) or r.position.y < hair.size.y * 0.5 + 40.0 * (r.size.y / CrossHair.STAMINA_H) \
				or absf(r.get_center().x - hair.size.x * 0.5) > 0.5:
			ok = false
			why = "%s: bar %s not centred under the power bar in its %s cell" % [a.role, str(r), str(hair.size)]
	_report("%s: half full shows half, length = the role's tank (%s px)" % [tag, ", ".join(lens.keys().map(
			func(k): return "%s %.0f" % [k, lens[k]]))], ok, why)
	# The tank sets the length: the light's 1.7 is clearly longer than a 1.0.
	var h0: CrossHair = hairs[game.players[0].id]
	h0.set_stamina(0.5, 1.0, false)
	var l10: float = h0.stamina_state().length
	h0.set_stamina(0.5, 1.7, false)
	var l17: float = h0.stamina_state().length
	_report("%s: a 1.7 tank's bar is %.2fx a 1.0 tank's (%.0f vs %.0f px)" % [tag, l17 / l10, l17, l10],
			absf(l17 / l10 - 1.7) < 0.01)
	# Winded: still shown (even empty), grey and dimmer than the normal fill.
	for a in m.athletes:
		a.stamina = 0.0
		a.winded = true
	game.step_frame(DT)
	var grey_bad := 0
	var winded_c := Color.BLACK
	for id in hairs:
		var st := (hairs[id] as CrossHair).stamina_state()
		var c: Color = st.color
		winded_c = c
		if not st.visible or not st.winded or c.s > 0.15 or c.v > 0.7 or c.a >= CrossHair.STAMINA_FILL.a \
				or c.v >= CrossHair.STAMINA_FILL.v - 0.2:
			grey_bad += 1
	_report("%s: winded goes grey and dim (%s vs %s), shown even when empty" % [tag, winded_c, CrossHair.STAMINA_FILL],
			grey_bad == 0, "%d bars not grey" % grey_bad)
	for a in m.athletes:
		a.stamina = 1.0
		a.winded = false
	# In play: the bar follows each robot's stamina every frame (the bots sprint, so it shows).
	var off := 0
	var shown := 0
	var winded_seen := 0
	for tick in int(12.0 / DT):
		game.step_tick(DT)
		game.step_frame(DT)
		for id in hairs:
			var st := (hairs[id] as CrossHair).stamina_state()
			var a: Athlete = m.athletes[id]
			if absf(st.fill - a.stamina) > 0.002 or st.winded != a.winded or absf(st.tank - CrossHair.tank_of(a.role)) > 0.001:
				off += 1
			if st.visible:
				shown += 1
			if st.winded:
				winded_seen += 1
	_report("%s: in play it follows the robots' stamina every frame (shown %d, winded %d of %d bar-frames)" % [tag, shown,
			winded_seen, int(12.0 / DT) * hairs.size()], off == 0 and shown > 0, "%d frames off" % off)
	game.queue_free()
	await process_frame
	await process_frame


# --- the heavy's tackle shockwave, through Game ---

## Game's "shockwave" branch with the event as the Match sends it ({who, pos: the ground under him, radius}): the effect
## plays on his robot out to the radius, the cameras near it get a kick (his own fully) and far ones none; the "hit"
## events it causes ("aoe": true) go through like any hit. Without a radius it uses RobotView.WAVE_RADIUS.
func _check_shockwave_event() -> void:
	var game = await _new_game(6, Vector2i(1600, 900))
	var m: Match = game.m
	for i in 90:
		game.step_tick(DT)
		game.step_frame(DT)
	m = game.m
	var heavy: Athlete = null
	for a in m.athletes:
		if a.role == "crusher":
			heavy = a
			break
	var cams: Dictionary = game.split.cams
	for id in cams:
		(cams[id] as PlayerCam)._shake = 0.0
	var at := Arena.ground_point(heavy.pos.x, heavy.pos.z)
	var radius := 2.6
	game._on_event({"type": "shockwave", "who": heavy.id, "pos": at, "radius": radius})
	for o in m.athletes:
		if o.team != heavy.team and Vector2(o.pos.x - at.x, o.pos.z - at.z).length() < 8.0:
			game._on_event({"type": "hit", "by": heavy.id, "on": o.id, "hard": true, "impact": 12.0, "fumble": false,
					"stuffed": false, "aoe": true})
	var own: float = (cams[heavy.id] as PlayerCam)._shake
	var far_kicked := 0
	var near := 0
	for id in cams:
		var pc := cams[id] as PlayerCam
		if pc.pivot.distance_to(at) > 20.0 and pc._shake > 0.0:
			far_kicked += 1
		elif pc._shake > 0.0:
			near += 1
	_report("shockwave event: his own camera kicks (%.2f), %d camera(s) near it, none past 20 m" % [own, near],
			own > 0.3 and far_kicked == 0, "own %.2f, %d far cameras kicked" % [own, far_kicked])
	var rv: RobotView = game.robot_views[heavy.id]
	var ring_max := 0.0
	var dust_max := 0.0
	var seen := false
	var gone := false
	var centre_off := 0.0
	for f in 60:
		game.step_frame(DT)
		var d := rv.shockwave_info()
		if d.visible:
			seen = true
			ring_max = maxf(ring_max, d.ring)
			dust_max = maxf(dust_max, d.dust)
			centre_off = maxf(centre_off, Vector2((d.center as Vector3).x - at.x, (d.center as Vector3).z - at.z).length())
		elif seen:
			gone = true
			break
	var others := 0
	for v in game.robot_views:
		if v != rv and (v as RobotView).shockwave_info().visible:
			others += 1
	_report("shockwave event: plays on the heavy's robot at the spot, ring out to %.2f m and dust to %.2f m of %.1f, then goes" % [
			ring_max, dust_max, radius], seen and gone and absf(ring_max - radius) < 0.08 and dust_max > 0.85 * radius
			and centre_off < 0.05 and others == 0, "seen %s gone %s ring %.2f dust %.2f off %.2f others %d" % [seen, gone,
			ring_max, dust_max, centre_off, others])
	game._on_event({"type": "shockwave", "who": heavy.id, "pos": at})
	var dflt := 0.0
	for f in 30:
		game.step_frame(DT)
		dflt = maxf(dflt, rv.shockwave_info().ring)
	_report("shockwave event without a radius: %.2f m (RobotView.WAVE_RADIUS %.1f)" % [dflt, RobotView.WAVE_RADIUS],
			absf(dflt - RobotView.WAVE_RADIUS) < 0.08)
	game.queue_free()
	await process_frame
	await process_frame


# --- the sandbox (scripts/sandbox.gd) ---

func _sb_run(game, seconds: float) -> void:
	for i in int(seconds / DT):
		game.step_tick(DT)
		game.step_frame(DT)


## Up in the air off the front lip with the ball, rising, 4.2 m out from the hole: past dunk reach, so Q throws.
func _sb_in_the_air(m: Match, me: Athlete, hole: Vector3) -> void:
	me.spawn(0.0, 31.0, Vector3(0, 0, 1))
	m.give_ball(me)
	me.grounded = false
	me.pos = hole + Vector3(0.0, 2.0, -4.2)
	me.vel = Vector3(0.0, 4.0, 0.0)


## One tick with a key pressed then let go (a tap).
func _sb_tap(game, k: Key) -> void:
	_key(k, true)
	game.step_tick(DT)
	game.step_frame(DT)
	_key(k, false)
	game.step_tick(DT)
	game.step_frame(DT)


## Point the person's camera (and so their aim) at a point, then tap Q: an aimed throw exactly there.
func _sb_throw_at(game, me: Athlete, cam_at: Vector3, target: Vector3) -> void:
	var pc: PlayerCam = game.split.cams[me.id]
	var aim_d := (target - cam_at).normalized()
	pc.aim_along(cam_at, aim_d)
	_key(KEY_Q, true)
	game.step_tick(DT)
	_key(KEY_Q, false)
	pc.aim_along(cam_at, aim_d)
	game.step_tick(DT)


## Practice alone through the real Game and keyboard: starts with the ball at a spot and no clock, the ball comes
## back (R, a goal, a dead ball), 1 / 2 / 3 switch class, B toggles none / dummies / bots, T teleports to the spots,
## the tally and the words count throws and dunks, the trail draws only after a release, and the play log names it.
func _check_sandbox() -> void:
	root.size = Vector2i(1600, 900)
	await process_frame
	var game = GAME.new()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	var log_dir := ProjectSettings.globalize_path("user://view_check_sandbox")
	game.play_log.log_dir = log_dir
	game._start_sandbox("kb1")
	await process_frame
	var sb: Sandbox = game.sandbox
	var m: Match = game.m
	var me: Athlete = sb.me
	var hud: Hud = game.hud
	var spots := Sandbox.spots()
	var at0 := Vector2(me.pos.x, me.pos.z).distance_to(Vector2(spots[0].x, spots[0].z))
	var benched := 0
	for a in m.athletes:
		if a != me and a.pos.z < -Arena.LIP_Z:
			benched += 1
	_report("sandbox: starts in play with the ball at the first spot (%.2f m off), the others on the far deck (%d/5)" % [at0,
			benched], game.mode == GAME.Mode.MATCH and m.phase == Match.Phase.PLAY and me.has_ball and at0 < 0.1
			and benched == 5 and controls_sandbox(game))
	_sb_run(game, 4.0)
	var hs := hud.sandbox_state()
	_report("sandbox: no clock (%.1f s left after 4 s, HUD says %s), panel shows, the key strip lists practice's keys (%s)" % [
			m.clock, hs.clock, ", ".join(hs.strip)], absf(m.clock - Match.LENGTH) < 0.1 and m.phase == Match.Phase.PLAY
			and hs.clock == "PRACTICE" and hs.panel_visible and "Throws in  0 / 0" in hs.panel and hs.strip_visible
			and not hs.strip_pad and hs.role == "dasher" and _has_all(hs.strip, ["Ball back", "R", "Robot", "1", "2", "3",
			"Spot", "T", "Opponents", "B", "Guides", "G", "Menu", "Esc"]))
	# Throw it away (open air, a quick tap), then R: back in your hands. The trail only draws after the release.
	var before: Dictionary = sb.trail_state()
	var pc: PlayerCam = game.split.cams[me.id]
	pc.set_look(pc.yaw, PlayerCam.PITCH_MAX)
	game.step_frame(DT)
	_sb_tap(game, KEY_Q)
	_sb_run(game, 0.3)
	var after: Dictionary = sb.trail_state()
	var thrown := not me.has_ball and m.ball.holder == null
	_sb_tap(game, KEY_R)
	_report("sandbox: R hands the ball back (thrown %s, back %s); trail none before the throw (%d dots), drawn after (%d)" % [
			thrown, me.has_ball, before.drawn, after.drawn], thrown and me.has_ball and not before.visible and before.drawn == 0
			and after.visible and after.drawn > 5)
	# A dead ball comes back by itself.
	_sb_tap(game, KEY_Q)
	_sb_run(game, 0.5)
	var gone := not me.has_ball
	_sb_run(game, Sandbox.DEAD_TIME + 5.0)   # it can roll a while first (off the mound and across the floor)
	_report("sandbox: a ball lying dead comes back by itself (%s)" % hs.panel.get_slice("\n", 0), gone and me.has_ball)
	# Class: 1 / 2 / 3, and the pad's d-pad (sb_prev / sb_next).
	var roles := []
	for k in [KEY_1, KEY_3, KEY_2]:
		_sb_tap(game, k)
		roles.append("%s/%s/%s" % [me.role, (game.robot_views[me.id] as RobotView).role, me.has_ball])
	sb.before_step(DT, {"kb1": ["sb_prev"]})
	roles.append(me.role)
	sb.before_step(DT, {"kb1": ["sb_next"]})
	roles.append(me.role)
	_report("sandbox: 1 / 3 / 2 and the d-pad switch class, robot and arm (%s)" % ", ".join(roles),
			roles == ["crusher/crusher/true", "hopper/hopper/true", "dasher/dasher/true", "crusher", "dasher"]
			and me.arm == Athlete.ROLES.dasher.arm)
	# Spots: T goes through every spot with the ball, then free (no teleport).
	var spot_ok := true
	var why := ""
	for i in spots.size():
		if i > 0 or sb.spot != 0:
			_sb_tap(game, KEY_T)
		var s: Dictionary = spots[sb.spot]
		var off := Vector2(me.pos.x, me.pos.z).distance_to(Vector2(s.x, s.z))
		if off > 0.3 or not me.has_ball:
			spot_ok = false
			why = "%s: %.2f m off, ball %s" % [s.name, off, me.has_ball]
	var here := me.pos
	_sb_tap(game, KEY_T)
	_report("sandbox: T teleports with the ball to %s, then free" % ", ".join(spots.map(func(s): return s.name)),
			spot_ok and sb.spot_name() == "free" and me.pos.distance_to(here) < 0.5, why)
	# Opponents: none -> dummies -> bots -> none.
	_sb_tap(game, KEY_B)
	var dummies_ok: bool = sb.foes == Sandbox.Foes.DUMMIES
	var starts := {}
	for a in m.athletes:
		if a.team != me.team:
			dummies_ok = dummies_ok and Vector2(a.pos.x, a.pos.z).distance_to(sb.home_of(a)) < 0.3 and not sb.is_benched(a)
			starts[a.id] = a.pos
	_sb_run(game, 2.0)
	var still := 0.0
	for id in starts:
		still = maxf(still, m.athletes[id].pos.distance_to(starts[id]))
	_sb_tap(game, KEY_B)
	var bots_on: bool = sb.foes == Sandbox.Foes.BOTS
	var bot_starts := {}
	for a in m.athletes:
		bot_starts[a.id] = a.pos
	_sb_run(game, 3.0)
	var moved := 0
	for a in m.athletes:
		if a != me and a.pos.distance_to(bot_starts[a.id]) > 2.0:
			moved += 1
	_sb_tap(game, KEY_B)
	var none_ok: bool = sb.foes == Sandbox.Foes.NONE
	for a in m.athletes:
		if a != me:
			none_ok = none_ok and sb.is_benched(a) and a.pos.z < -Arena.LIP_Z
	_report("sandbox: B goes none -> dummies (standing, moved %.2f m in 2 s) -> bots (%d of 5 moving) -> none (benched)" % [
			still, moved], dummies_ok and still < 0.3 and bots_on and moved >= 3 and none_ok and me.has_ball)
	# A goal hands the ball back; the tally and the words count. Free spot: up in the air off the lip, out of dunk reach
	# (you can only see into the hole from up there), crosshair on the hole.
	_sb_tap(game, KEY_R)
	var t0: Dictionary = sb.tally.duplicate(true)
	var hole := Arena.hole_center(1)
	var cam_at := hole + Vector3(0.0, 5.0, -9.0)
	_sb_in_the_air(m, me, hole)
	_sb_throw_at(game, me, cam_at, hole)
	var goal := false
	var back_t := -1.0
	for i in int(3.0 / DT):
		game.step_tick(DT)
		game.step_frame(DT)
		goal = goal or m.score[0] >= 2
		if goal and me.has_ball:
			back_t = i * DT
			break
	var w_in: String = sb.word
	_report("sandbox: an aimed throw into the hole goes IN (%s) and the ball is back %.2f s later, no kickoff" % [w_in, back_t],
			goal and w_in == "IN" and me.has_ball and back_t >= 0.0 and back_t < Sandbox.GOAL_WAIT + 0.5
			and m.phase == Match.Phase.PLAY)
	_sb_in_the_air(m, me, hole)
	_sb_throw_at(game, me, cam_at, Arena.ground_point(hole.x + 2.0, hole.z))   # just down the mound beside the hole
	_sb_run(game, 1.5)
	var w_wide: String = sb.word
	_sb_tap(game, KEY_R)
	# A dunk: in the air beside the beam with the ball, Q.
	me.spawn(0.0, 31.0, Vector3(0, 0, 1))
	m.give_ball(me)
	me.grounded = false
	me.pos = hole + Vector3(0, 0.8, -1.6)
	me.vel = Vector3(0, 3.0, 0)
	_sb_tap(game, KEY_Q)
	_sb_run(game, 1.8)
	var w_dunk: String = sb.word
	var t1: Dictionary = sb.tally
	var panel: String = hud.sandbox_state().panel
	_report("sandbox: tally counts (throws in %d -> %d of %d -> %d, dunks %d/%d; words %s, %s, %s; panel '%s')" % [t0.throws_in,
			t1.throws_in, t0.throws, t1.throws, t1.dunks_in, t1.dunks, w_in, w_wide, w_dunk, panel.get_slice("\n", 1)],
			t1.throws_in == t0.throws_in + 1 and t1.throws == t0.throws + 2 and t1.dunks == 1 and t1.dunks_in == 1
			and w_wide == "WIDE" and w_dunk == "IN" and t1.words.get("WIDE", 0) >= 1 and me.has_ball
			and ("Dunks  1 / 1" in panel))
	await _check_sandbox_guides(game, sb, me, hud)
	# G hides the guides: trail, arc and the reach line.
	var shown: bool = sb.trail_on
	_sb_tap(game, KEY_G)
	game.step_frame(DT)
	_report("sandbox: G turns the guides off (trail, reach line)", shown and not sb.trail_on and not sb.trail_state().visible
			and not sb.range_state().visible)
	# The play log names the mode and records the sandbox lines.
	var path: String = game.play_log.dir.path_join("log.jsonl")
	game._enter_lobby()
	game.step_tick(DT)
	game.play_log.flush()
	var text := FileAccess.get_file_as_string(path)
	var mode_ok := false
	var lines := 0
	var results := 0
	var end_ok := false
	for line in text.split("\n", false):
		var d = JSON.parse_string(line)
		if d is Dictionary:
			if d.get("log") == "match" and d.get("mode") == "sandbox":
				mode_ok = true
			elif d.get("log") == "sandbox":
				lines += 1
				results += int(d.get("do") == "result")
			elif d.get("log") == "end" and d.has("sandbox"):
				end_ok = true
	_report("sandbox: the play log says mode sandbox, %d sandbox lines (%d results), the tally in the end line" % [lines,
			results], mode_ok and results >= 4 and end_ok, path)
	_report("sandbox: the join screen ends it (controls back to normal, panel gone)", game.sandbox == null
			and not controls_sandbox(game) and not hud.sandbox_state().panel_visible)
	game.queue_free()
	await process_frame
	await process_frame
	for f in DirAccess.get_directories_at(log_dir):
		DirAccess.remove_absolute(log_dir.path_join(f).path_join("log.jsonl"))
		DirAccess.remove_absolute(log_dir.path_join(f))
	DirAccess.remove_absolute(log_dir)


## Hold Q aimed from cam_at toward target for `ticks`: returns the arc the sandbox shows on the last held tick.
func _sb_hold(game, me: Athlete, cam_at: Vector3, target: Vector3, ticks: int) -> Dictionary:
	var pc: PlayerCam = game.split.cams[me.id]
	var aim_d := (target - cam_at).normalized()
	_key(KEY_Q, true)
	for i in ticks:
		pc.aim_along(cam_at, aim_d)
		game.step_tick(DT)
		pc.aim_along(cam_at, aim_d)
		game.step_frame(DT)
		pc.aim_along(cam_at, aim_d)
	return game.sandbox.arc_now()


## Let go of Q and follow the ball to where it first lands, drops in or touches a rim.
func _sb_release_follow(game, me: Athlete, cam_at: Vector3, target: Vector3) -> Dictionary:
	var pc: PlayerCam = game.split.cams[me.id]
	var aim_d := (target - cam_at).normalized()
	_key(KEY_Q, false)
	pc.aim_along(cam_at, aim_d)
	var m: Match = game.m
	var scored := false
	for i in 300:
		var s0: int = m.score[0]
		game.step_tick(DT)
		scored = m.score[0] > s0
		if scored or (m.ball.holder == null and (m.ball.kind == "" or m.ball.rimmed)):
			break
	return {"pos": m.ball.pos, "in": scored}


## A held throw into open air from a sprint toward the hole (W + Shift; the spot moved to midfield so there's room),
## let go mid-run or, with `jump`, 4 ticks into a jump. Returns the arc on the last held frame, the same throw's arc
## standing still, the robot's velocity then, and where the ball really came down.
func _sb_moving_throw(game, me: Athlete, jump: bool) -> Dictionary:
	var m: Match = game.m
	me.spawn(0.0, 0.0, Vector3(0, 0, 1))
	m.give_ball(me)
	var pc: PlayerCam = game.split.cams[me.id]
	var cam_at := me.pos + Vector3(0, 3.2, -5.5)
	var target := me.pos + Vector3(0.0, 11.0, 18.0)
	var aim_d := (target - cam_at).normalized()
	var run_up := 40
	var hold := 30   # ticks of Q: 0.5 s, the power still on its way up
	_key(KEY_W, true)
	_key(KEY_SHIFT, true)
	for i in run_up + hold:
		if i == run_up:
			_key(KEY_Q, true)
		if jump and i == run_up + hold - 4:
			_key(KEY_SPACE, true)
		if jump and i == run_up + hold - 3:
			_key(KEY_SPACE, false)
		pc.aim_along(cam_at, aim_d)
		game.step_tick(DT)
		pc.aim_along(cam_at, aim_d)
		game.step_frame(DT)
		pc.aim_along(cam_at, aim_d)
	var arc: Dictionary = game.sandbox.arc_now()
	var shown: Dictionary = game.sandbox.arc_state()
	var vel := me.vel
	me.vel = Vector3.ZERO
	var still := Sandbox.arc_for(m, me)
	me.vel = vel
	var flew := _sb_release_follow(game, me, cam_at, target)
	_key(KEY_W, false)
	_key(KEY_SHIFT, false)
	return {"arc": arc, "shown": shown, "still": still, "vel": vel, "flew": flew}


## Holds Q standing (open air) through the whole meter, through the real keyboard: the crosshair's power bar and the
## meter over the head rise to full then fall (another colour falling), the green band never shows, and at the
## bottom the throw is called off (bar gone, ball kept, a "fake" event); held on, nothing starts again; a fresh press
## winds up again.
func _sb_power_and_fake(game, me: Athlete) -> void:
	var m: Match = game.m
	me.spawn(0.0, 0.0, Vector3(0, 0, 1))
	m.give_ball(me)
	var pc: PlayerCam = game.split.cams[me.id]
	var cam_at := me.pos + Vector3(0, 3.2, -5.5)
	var aim_d := Vector3(0, 0.5, 1).normalized()
	var hair: CrossHair = game.split.hairs[me.id]
	var view: RobotView = game.robot_views[me.id]
	var bars: Array[float] = []
	var heads: Array[float] = []
	var falls := 0
	var zone := false
	var colors := {}
	var faked := false
	var after := -1.0
	var ticks := int(Athlete.FAKE_TIME / DT) + 20
	var fakes0: float = m.stats.get("fakes", 0.0)
	_key(KEY_Q, true)
	for i in ticks:
		pc.aim_along(cam_at, aim_d)
		game.step_tick(DT)
		faked = m.stats.get("fakes", 0.0) > fakes0   # (Game drains the events inside step_tick)
		pc.aim_along(cam_at, aim_d)
		game.step_frame(DT)
		pc.aim_along(cam_at, aim_d)
		var ps := hair.power_state()
		var d := view.debug_info()
		if faked:
			after = maxf(after, maxf(me.charge, ps.power))
		elif ps.power >= 0.0:
			bars.append(ps.power)
			heads.append(d.meter_fill)
			zone = zone or d.meter_zone
			colors[ps.falling] = ps.color
			falls += int(ps.falling)
	_key(KEY_Q, false)
	pc.aim_along(cam_at, aim_d)
	game.step_tick(DT)
	_key(KEY_Q, true)
	pc.aim_along(cam_at, aim_d)
	game.step_tick(DT)
	game.step_frame(DT)
	var again: bool = me.charge >= 0.0 and hair.power_state().power >= 0.0
	_key(KEY_Q, false)
	me.charge = -1.0   # (not thrown: the ball stays for the next check)
	var top: float = bars.max() if bars.size() > 0 else 0.0
	var peak := bars.find(top)
	var shape: bool = bars.size() > 60 and top > 0.99 and bars[0] < 0.05 and bars[bars.size() - 1] < 0.05
	for k in range(1, bars.size()):
		if (k <= peak and bars[k] < bars[k - 1]) or (k > peak and bars[k] > bars[k - 1] + 0.0001):
			shape = false
		if absf(heads[k] - bars[k]) > 0.02:
			shape = false
	_report("sandbox: the power bar and the meter over the head fill in %.2f s, then empty (%d of %d frames falling, another colour: %s), no green band (%s)" % [
			peak * DT, falls, bars.size(), str(colors.size() == 2 and not (colors[true] as Color).is_equal_approx(colors[false])), str(not zone)],
			shape and falls > 30 and colors.size() == 2 and not (colors[true] as Color).is_equal_approx(colors[false]) and not zone)
	_report("sandbox: held to the bottom it's a fake (event %s, ball kept %s, bar gone, nothing restarts while held: %s); a fresh press winds up again (%s)" % [
			faked, me.has_ball, after < 0.0, again], faked and me.has_ball and after < 0.0 and again)


## The sandbox guides: holding Q shows the arc the ball will really fly (it lands where the arc ends, and says when it
## would go in), and the reach line on the floor shows the farthest you can stand and still reach the hole, per robot.
func _check_sandbox_guides(game, sb: Sandbox, me: Athlete, hud: Hud) -> void:
	var m: Match = game.m
	_sb_tap(game, KEY_R)
	var rs: Dictionary = sb.range_state()
	var none_yet: int = sb.arc_state().points
	# An open-air throw from the 12 m spot, held for power: the arc first, then the real flight.
	var cam_at := me.pos + Vector3(0, 3.2, -5.5)
	var up_at := me.pos + Vector3(0.0, 9.0, 12.0)
	var arc := _sb_hold(game, me, cam_at, up_at, 30)
	var shown: Dictionary = sb.arc_state()
	var flew := _sb_release_follow(game, me, cam_at, up_at)
	var off := (arc.end as Vector3).distance_to(flew.pos)
	_report("sandbox: holding Q shows the arc (%d dots, none before %d); the ball lands where it ends (%.2f m off)" % [
			shown.points, none_yet, off], none_yet == 0 and shown.visible and shown.points >= 12 and off < 0.6)
	_sb_tap(game, KEY_R)
	# The loft ring: ball in hand, crosshair on open air -> a ring straight above the crosshair (a held throw leaves
	# Match.LOFT higher); crosshair on the floor -> no ring (that throw goes exactly to the floor point).
	var hair: CrossHair = null
	for cell in game.split.cells():
		if cell.id == me.id:
			hair = cell.hair
	var pcl: PlayerCam = game.split.cams[me.id]
	pcl.set_look(pcl.yaw, 0.35)
	game.step_frame(DT)
	var ring_up: Vector2 = hair.loft_at
	var mid := hair.center()
	var o := pcl.reticle_offset()
	var want_px := hair.size.y * 0.5 * (tan(o + Match.LOFT) - tan(o)) / tan(deg_to_rad(pcl.fov) * 0.5)
	pcl.set_look(pcl.yaw, -0.6)
	game.step_frame(DT)
	var ring_floor: Vector2 = hair.loft_at
	# (The throw leaves from the hand, below and left of the camera, so the ring sits a little off the loft's angle.)
	_report("sandbox: aimed at open air a ring marks the throw's way out %.0f px above the crosshair (about %.0f expected), %.0f px aside; aimed at the floor, none (%s)" % [
			mid.y - ring_up.y, want_px, ring_up.x - mid.x, ring_floor], ring_up.x >= 0.0 and absf((mid.y - ring_up.y) - want_px) < want_px * 0.5
			and absf(ring_up.x - mid.x) < hair.size.x * 0.06 and ring_floor.x < 0.0)
	# On a sprint (W + Shift), and a few ticks into a jump on that sprint: the throw carries the run-up (and the lift),
	# the arc shows it (it reaches past the same throw's arc standing), and the ball lands where the arc ends.
	for jump in [false, true]:
		var mv := _sb_moving_throw(game, me, jump)
		var off_m := (mv.arc.end as Vector3).distance_to(mv.flew.pos)
		var gain: float = (mv.arc.end as Vector3).z - (mv.still.end as Vector3).z
		var vel: Vector3 = mv.vel
		_report("sandbox: %s the arc carries it (%.1f m further than standing; robot %.1f m/s fwd, %.1f up) and the ball lands where it ends (%.2f m off)" % [
				"in a jump on a sprint," if jump else "on a sprint,", gain, vel.z, vel.y, off_m],
				mv.shown.visible and off_m < 0.3 and gain > 2.0 and vel.z > 6.0 and (vel.y > 3.0 if jump else absf(vel.y) < 0.01))
		_sb_tap(game, KEY_R)
	# The power bar under the crosshair (and the meter over the head) fill to full, then empty again in another colour;
	# held to the bottom it's a fake: the bar goes, the ball stays, and it takes a fresh press to wind up again.
	_sb_power_and_fake(game, me)
	_sb_tap(game, KEY_R)
	# Up in the air off the lip, aimed at the hole: the arc says IN, and it goes in.
	var hole := Arena.hole_center(1)
	var deck_cam := hole + Vector3(0.0, 5.0, -9.0)
	_sb_in_the_air(m, me, hole)
	var arc_in := _sb_hold(game, me, deck_cam, hole, 12)
	var in_shown: Dictionary = sb.arc_state()
	var went := _sb_release_follow(game, me, deck_cam, hole)
	_sb_run(game, Sandbox.GOAL_WAIT + 0.3)
	_report("sandbox: aimed at the hole the arc turns green (says in: %s) and it goes in (%s)" % [arc_in.in, went.in],
			arc_in.in and in_shown.in and went.in)
	# The reach line: at the default shot power the medium's is ~40 m out, the heavy's ~24 m; the label says which.
	var medium: Dictionary = rs
	_sb_tap(game, KEY_1)
	game.step_frame(DT)
	var heavy: Dictionary = sb.range_state()
	_sb_tap(game, KEY_2)
	game.step_frame(DT)
	_report("sandbox: the reach line on the floor (medium %.1f m '%s', %d verts; heavy %.1f m '%s', %d verts)" % [
			medium.reach, medium.label, medium.verts, heavy.reach, heavy.label, heavy.verts], medium.role == "dasher"
			and medium.visible and medium.verts > 300 and absf(medium.reach - 39.9) < 1.0 and heavy.role == "crusher"
			and absf(heavy.reach - 23.7) < 1.0 and heavy.verts > 300 and "MEDIUM" in medium.label and "HEAVY" in heavy.label)
	# Shot power changed from the pause menu reaches practice at once: the line moves out (about as the power squared,
	# its label too) and the arc carries further; back to the default, back again.
	var c0 := Arena.hole_center(1)
	var pc0: PlayerCam = game.split.cams[me.id]
	var arc_ends := []
	var lines := []
	for p in [Match.SHOT_POWER, 1.5, Match.SHOT_POWER]:
		Settings.put("shot_power", p)
		game.setting_changed("shot_power")
		game.step_frame(DT)
		lines.append(sb.range_state())
		me.spawn(0.0, c0.z - 60.0, Vector3(0, 0, 1))
		m.give_ball(me)
		pc0.reset_behind(me)
		me.charge = me.power_time
		Sandbox.look_at_hole(pc0, me, deg_to_rad(15.0))
		arc_ends.append((Sandbox.arc_for(m, me).end as Vector3).z)
	_sb_tap(game, KEY_R)
	_report("sandbox: Shot power from the pause menu moves the guides at once (reach line %.1f -> %.1f -> %.1f m, '%s'; a full-power arc from 60 m out ends at z %.1f -> %.1f -> %.1f)" % [
			lines[0].reach, lines[1].reach, lines[2].reach, lines[1].label, arc_ends[0], arc_ends[1], arc_ends[2]],
			absf(lines[1].reach - Sandbox.reach_of(Athlete.ROLES.dasher.arm * 1.5, 1.0)) < 0.01 and lines[1].reach > 60.0
			and "%d m" % roundi(lines[1].reach) in String(lines[1].label) and absf(lines[2].reach - lines[0].reach) < 0.01
			and lines[1].verts > 100 and arc_ends[1] > arc_ends[0] + 5.0 and absf(arc_ends[2] - arc_ends[0]) < 0.01)
	# The line is honest for a person's real throw (their camera and all): for each robot, from just inside the line
	# some look-up angle at full power drops it in clean; from a metre outside none does.
	var c := Arena.hole_center(1)
	var pc: PlayerCam = game.split.cams[me.id]
	var rows := []
	var honest := true
	for key in [KEY_2, KEY_1, KEY_3]:
		_sb_tap(game, key)
		var reach: float = Sandbox.reach_of(m.arm_of(me), me.size)
		var res := []
		for back in [reach - 0.5, reach + 1.0]:
			me.spawn(0.0, c.z - back, Vector3(0, 0, 1))
			m.give_ball(me)
			pc.reset_behind(me)
			me.charge = me.power_time
			var made := false
			for i in 100:
				Sandbox.look_at_hole(pc, me, lerpf(0.0, PlayerCam.PITCH_MAX, i / 99.0))
				if Sandbox.arc_for(m, me).in:
					made = true
					break
			res.append(made)
		rows.append("%s %.1f m: %s/%s" % [me.role, reach, res[0], res[1]])
		honest = honest and res[0] and not res[1]
	_report("sandbox: the line is honest: just inside it a full-power throw can drop in, a metre outside it can't (%s)" % [
			", ".join(rows)], honest)
	_sb_tap(game, KEY_2)
	_sb_tap(game, KEY_R)


func _has_all(list: Array, want: Array) -> bool:
	for w in want:
		if not w in list:
			return false
	return true


func _free_game(game) -> void:
	game.queue_free()
	await process_frame
	await process_frame


## A key event straight to the game's own handlers (F1, F11, Backspace, ...), as the window would deliver it.
func _send_key(game, k: Key, alt: bool = false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.alt_pressed = alt
	e.pressed = true
	game._input(e)
	if not root.is_input_handled():
		game._unhandled_input(e)


## A menu action (ui_down, ui_accept, ...) through the real viewport, the way a key, d-pad or stick sends it.
func _ui(action: String) -> void:
	for down in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		root.push_input(e)
	await process_frame


## A gamepad button pressed and let go, as a real pad sends it (device 0), through the real viewport.
func _pad(button: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.device = 0
		e.pressed = down
		root.push_input(e)
	await process_frame


## Online's menus with a gamepad's d-pad and A / B: Host and Join side by side on the front menu, the join screen (the
## address box in focus, the keypad typing into it, Esc back), then Host (the join screen opens on this PC's line, Stop
## hosting closes it again).
func _check_online_menus() -> void:
	var game = await _new_game(0, Vector2i(1600, 900))
	var menus: Menus = game.menus
	for i in 3:
		await _pad(JOY_BUTTON_DPAD_DOWN)
	var f_host: String = menus.state().focus
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	var f_join: String = menus.state().focus
	await _pad(JOY_BUTTON_A)
	var st: Dictionary = menus.state()
	_report("online: d-pad down x3 is Host ('%s'), right is Join ('%s'), A opens the join screen ('%s', focus '%s')" % [
			f_host, f_join, st.screen, st.focus], f_host == "host" and f_join == "join" and st.screen == "join"
			and st.focus == "join_addr")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	var f_key: String = menus.state().focus
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_A)
	var typed: String = menus._addr.text
	game.step_tick(DT)   # (a menu press swallows the next tick's presses)
	_sb_tap(game, KEY_ESCAPE)   # (B on a pad is the same "back", read from a real pad's state: none here)
	st = menus.state()
	_report("online: down reaches the keypad ('%s'), A types into the address ('%s'), Esc goes back to '%s'" % [f_key,
			typed, st.screen], f_key.begins_with("key_") and typed.length() == 2 and typed.is_valid_int()
			and st.screen == "front" and not game.net.online())
	Settings.put("net_port", 7797)   # (headless: not saved) clear of a game someone may be hosting on 7777
	menus.press("host")
	game.step_tick(DT)
	st = menus.state()
	var line := String(st.online.get("line", ""))
	_report("online: Host opens the join screen hosting ('%s', '%s')" % [st.screen, line], game.mode == GAME.Mode.LOBBY
			and game.net.is_host() and line.begins_with("HOSTING") and line.contains("Port %d" % game.net.port))
	menus.press("lobby_back")
	game.step_tick(DT)
	st = menus.state()
	_report("online: Stop hosting goes back to the front menu ('%s'), not hosting" % st.screen,
			st.screen == "front" and not game.net.online() and game.mode == GAME.Mode.MENU)
	Settings.put("net_port", Settings.SPEC.net_port.def)
	await _free_game(game)


## The front menu, practice setup into practice with the robot picked, the pause menu and the controls card.
func _check_menus() -> void:
	var game = await _new_game(0, Vector2i(1600, 900))
	var menus: Menus = game.menus
	var hud: Hud = game.hud
	var log_dir := ProjectSettings.globalize_path("user://view_check_menus")
	game.play_log.log_dir = log_dir
	var st: Dictionary = menus.state()
	_report("menu: a plain start opens the front menu (mode %s, screen '%s', focus '%s'), no match HUD" % [
			GAME.Mode.keys()[game.mode], st.screen, st.focus], game.mode == GAME.Mode.MENU and st.screen == "front"
			and st.focus == "play" and not hud.match_state().visible and game.m == null)
	# Down moves the focus, accept picks: front menu -> practice setup, here with a real gamepad's d-pad and A.
	await _pad(JOY_BUTTON_DPAD_DOWN)
	var f1: String = menus.state().focus
	await _pad(JOY_BUTTON_A)
	game.step_tick(DT)
	st = menus.state()
	_report("menu: a gamepad's d-pad down then A goes to practice setup (focus went to '%s'; now screen '%s', focus '%s')" % [f1,
			st.screen, st.focus], f1 == "practice" and st.screen == "practice" and st.focus == "practice_start"
			and game.mode == GAME.Mode.MENU)
	# Back to the keyboard (any key): practice is played by the device that pressed last, and the rest of this is keys.
	var kb := InputEventKey.new()
	kb.physical_keycode = KEY_CTRL
	kb.pressed = true
	root.push_input(kb)
	kb = kb.duplicate()
	kb.pressed = false
	root.push_input(kb)
	await process_frame
	# Pick the heavy, dummies and the wide spot, start: practice with exactly that.
	menus.press("robot_crusher")
	menus._practice_step(1, "foes")
	menus._practice_step(1, "spot")
	menus._practice_step(1, "spot")
	menus.press("practice_start")
	await process_frame
	var sb: Sandbox = game.sandbox
	var ok_start: bool = sb != null and game.mode == GAME.Mode.MATCH and menus.state().screen == ""
	var role := sb.me.role if sb != null else "-"
	game.step_tick(DT)
	game.step_frame(DT)
	var hs := hud.sandbox_state()
	_report("menu: practice starts with the robot picked (%s, opponents %s, spot %s; panel lights '%s'), ball in hand" % [role,
			Sandbox.FOE_NAMES[sb.foes] if sb != null else "-", sb.spot_name() if sb != null else "-", hs.role],
			ok_start and role == "crusher" and sb.foes == Sandbox.Foes.DUMMIES and sb.spot_name() == "wide 14 m"
			and sb.me.has_ball and sb.me.team == 0 and hs.role == "crusher" and hs.panel_visible and "SENTINEL" in hs.panel
			and hud.match_state().visible, "started %s ball %s team %d panel %s '%s' hud %s" % [ok_start,
			sb.me.has_ball if sb != null else false, sb.me.team if sb != null else -1, hs.panel_visible,
			str(hs.panel).left(60).replace("\n", " / "), hud.match_state().visible])
	# The controls card shows at this first kickoff, goes by itself, and F1 brings it back and closes it.
	var card0: bool = hud.card_visible()
	hud._process(Hud.CARD_SECS + 1.0)
	var card1: bool = hud.card_visible()
	_send_key(game, KEY_F1)
	var card2: bool = hud.card_visible()
	hud._process(60.0)
	var card3: bool = hud.card_visible()
	_send_key(game, KEY_F1)
	_report("menu: the controls card shows at the first kickoff (%s), goes by itself (%s), F1 shows it to stay (%s, %s) and closes it (%s)" % [
			card0, not card1, card2, card3, not hud.card_visible()], card0 and not card1 and card2 and card3
			and not hud.card_visible())
	# Changing robot in practice still works and the panel follows.
	_sb_tap(game, KEY_3)
	game.step_frame(DT)
	var r3: String = hud.sandbox_state().role
	_sb_tap(game, KEY_2)
	game.step_frame(DT)
	_report("menu: 3 and 2 in practice switch robot and the panel's lit chip follows (%s, then %s)" % [r3,
			hud.sandbox_state().role], r3 == "hopper" and hud.sandbox_state().role == "dasher" and sb.me.role == "dasher")
	# Pause: Esc opens the menu on Resume; Settings and Controls open from it and come back to it; Esc resumes.
	_sb_tap(game, KEY_ESCAPE)
	st = menus.state()
	var paused: bool = game.mode == GAME.Mode.PAUSE and st.screen == "pause" and st.focus == "resume"
	menus.press("settings")
	game.step_tick(DT)
	var in_settings: bool = menus.state().screen == "settings" and game.mode == GAME.Mode.PAUSE
	_sb_tap(game, KEY_ESCAPE)
	var back1: bool = menus.state().screen == "pause" and game.mode == GAME.Mode.PAUSE
	_send_key(game, KEY_F1)
	var in_controls: bool = menus.state().screen == "controls" and game.mode == GAME.Mode.PAUSE
	menus.press("back")
	game.step_tick(DT)
	var back2: bool = menus.state().screen == "pause"
	_sb_tap(game, KEY_ESCAPE)
	_report("pause: Esc opens it on Resume (%s); Settings (%s) and the controls card (%s) open from it and come back (%s, %s); Esc resumes (%s)" % [
			paused, in_settings, in_controls, back1, back2, game.mode == GAME.Mode.MATCH], paused and in_settings
			and back1 and in_controls and back2 and game.mode == GAME.Mode.MATCH and menus.state().screen == "")
	# A button pressed with Enter must not also count as Start (which would pause again at once).
	_sb_tap(game, KEY_ESCAPE)
	_key(KEY_ENTER, true)
	menus.press("resume")
	game.step_tick(DT)
	game.step_frame(DT)
	var still: bool = game.mode == GAME.Mode.MATCH
	_key(KEY_ENTER, false)
	game.step_tick(DT)
	_sb_tap(game, KEY_ENTER)
	var enter_pauses: bool = game.mode == GAME.Mode.PAUSE
	_report("pause: Resume picked with Enter resumes once (%s); a fresh Enter pauses (%s)" % [still, enter_pauses],
			still and enter_pauses)
	# Leave to menu: the match and practice are gone, the front menu is back. Backspace does the same.
	menus.press("leave")
	await process_frame
	st = menus.state()
	var left: bool = game.mode == GAME.Mode.MENU and st.screen == "front" and game.sandbox == null and game.m == null \
			and game.split.cells().is_empty() and not hud.match_state().visible and not controls_sandbox_any(game)
	game._join("kb1")
	game._start_match()
	_sb_run(game, 0.5)
	_sb_tap(game, KEY_ESCAPE)
	_send_key(game, KEY_BACKSPACE)
	await process_frame
	_report("pause: Leave to menu ends the match (%s); Backspace from pause does too (mode %s, screen '%s')" % [left,
			GAME.Mode.keys()[game.mode], menus.state().screen], left and game.mode == GAME.Mode.MENU
			and menus.state().screen == "front" and game.m == null)
	# The play log has the menu picks (the ones from before it opened too).
	game.play_log.flush()
	var picks := []
	var early := 0
	for line in FileAccess.get_file_as_string(String(game.play_log.dir).path_join("log.jsonl")).split("\n", false):
		var d = JSON.parse_string(line)
		if d is Dictionary and d.get("log") == "ui" and d.get("do") == "menu":
			picks.append(d.get("pick"))
			early += int(d.get("early", false))
	_report("menu: the play log has the menu picks (%d, %d from before it opened: %s ...)" % [picks.size(), early,
			", ".join(picks.slice(0, 4))], _has_all(picks, ["practice", "robot_crusher", "practice_start", "resume", "leave"])
			and early >= 3)
	# Help hints off: no card at a kickoff, no key strip in practice (F1 still shows the card).
	Settings.put("hints", false)
	game.apply_settings()
	game._card_shown = false
	game.start_practice("kb1")
	_sb_run(game, 0.2)
	hs = hud.sandbox_state()
	var quiet: bool = not hud.card_visible() and not hs.strip_visible and hs.panel_visible
	_send_key(game, KEY_F1)
	_report("hints off: no controls card at the kickoff and no key strip (%s); F1 still shows the card (%s)" % [quiet,
			hud.card_visible()], quiet and hud.card_visible())
	await _free_game(game)
	Settings.begin()
	for f in DirAccess.get_directories_at(log_dir):
		DirAccess.remove_absolute(log_dir.path_join(f).path_join("log.jsonl"))
		DirAccess.remove_absolute(log_dir.path_join(f))
	DirAccess.remove_absolute(log_dir)


## The rules (RULES beside How to play on the front menu). A gamepad: d-pad down to How to play, right to Rules, A
## opens them on the first page; RB steps through every page (one shown at a time, its tab lit) and round to the
## first, A on NEXT reads on, the d-pad and LB step back (round to the last), B goes back to the front menu. The
## keyboard: arrows there and Enter, right / D / left / A page, Enter on NEXT, the last page's DONE goes back, Esc
## too. The mouse: a click on a tab, on PREV and on BACK. How to play's RULES button opens them too.
func _check_rules() -> void:
	var game = await _new_game(0, Vector2i(1600, 900))
	var menus: Menus = game.menus
	var n: int = RulesText.PAGES.size()
	# A gamepad.
	for i in 4:
		await _pad(JOY_BUTTON_DPAD_DOWN)
	var f_howto: String = menus.state().focus
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	var f_rules: String = menus.state().focus
	await _pad(JOY_BUTTON_A)
	game.step_tick(DT)
	var st: Dictionary = menus.state()
	_report("rules: d-pad down x4 is How to play ('%s'), right is Rules ('%s'), A opens them on page 1 (screen '%s', page %d, focus '%s')" % [
			f_howto, f_rules, st.screen, st.rules_page + 1, st.focus], f_howto == "howto" and f_rules == "rules"
			and st.screen == "rules" and st.rules_page == 0 and st.focus == "rules_next" and _rules_shown(menus) == 0)
	var seen := [_rules_shown(menus)]
	for i in n:
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
		seen.append(_rules_shown(menus))
	var want := range(n)
	want.append(0)
	_report("rules: RB steps through all %d pages, one at a time with its tab lit, and round to the first (%s)" % [n,
			seen], seen == want)
	var steps := []
	for b in [JOY_BUTTON_A, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER]:
		await _pad(b)
		steps.append(_rules_shown(menus))
	st = menus.state()
	var done := String((menus._buttons["rules_next"] as Button).text)
	_report("rules: A on NEXT, d-pad right / left, LB, LB go %s (focus stays '%s'; the last page's button says '%s')" % [
			steps, st.focus, done], steps == [1, 2, 1, 0, n - 1] and st.screen == "rules" and st.focus == "rules_next"
			and done == "DONE")
	await _pad_b(game)
	st = menus.state()
	_report("rules: a gamepad's B goes back to the front menu (screen '%s', focus '%s')" % [st.screen, st.focus],
			st.screen == "front" and st.focus == "play" and game.mode == GAME.Mode.MENU)
	# The keyboard.
	for i in 4:
		await _tap(KEY_DOWN)
	f_howto = menus.state().focus
	await _tap(KEY_RIGHT)
	f_rules = menus.state().focus
	await _tap(KEY_ENTER)
	game.step_tick(DT)
	st = menus.state()
	var opened: bool = st.screen == "rules" and _rules_shown(menus) == 0
	steps = []
	for k in [KEY_RIGHT, KEY_D, KEY_A, KEY_LEFT, KEY_ENTER]:
		await _tap(k)
		steps.append(_rules_shown(menus))
	_report("rules: keyboard: down x4 ('%s'), right ('%s'), Enter opens them (%s); right, D, A, left, Enter go %s" % [
			f_howto, f_rules, opened, steps], f_howto == "howto" and f_rules == "rules" and opened
			and steps == [1, 2, 1, 0, 1])
	for i in n - 2:
		await _tap(KEY_RIGHT)
	var last: int = _rules_shown(menus)
	await _tap(KEY_ENTER)
	game.step_tick(DT)
	var after_done: String = menus.state().screen
	menus.press("rules")
	game.step_tick(DT)
	var reopened: int = _rules_shown(menus)
	_sb_tap(game, KEY_ESCAPE)
	_report("rules: Enter on the last page (%d) is DONE: back to '%s'; they open again on page %d; Esc goes back to '%s'" % [
			last + 1, after_done, reopened + 1, menus.state().screen], last == n - 1 and after_done == "front"
			and reopened == 0 and menus.state().screen == "front")
	# The mouse.
	menus.press("rules")
	game.step_tick(DT)
	await _click(menus._rules_tabs[4])
	var on_tab: int = _rules_shown(menus)
	await _click(menus._buttons["rules_prev"])
	var on_prev: int = _rules_shown(menus)
	await _click(menus._buttons["rules_back"])
	game.step_tick(DT)
	_report("rules: clicks: tab 5 (page %d), PREV (page %d), BACK ('%s')" % [on_tab + 1, on_prev + 1,
			menus.state().screen], on_tab == 4 and on_prev == 3 and menus.state().screen == "front")
	# From How to play.
	menus.press("howto")
	(menus._buttons["howto_rules"] as Button).pressed.emit()
	game.step_tick(DT)
	st = menus.state()
	var from_howto: bool = st.screen == "rules" and _rules_shown(menus) == 0
	menus.press("back")
	game.step_tick(DT)
	_report("rules: How to play's RULES button opens them (%s); Back goes to '%s'" % [from_howto, menus.state().screen],
			from_howto and menus.state().screen == "front")
	await _free_game(game)


## The rules' page on screen: its number (from 0) when that page alone shows and only its tab is lit, else -1.
func _rules_shown(menus: Menus) -> int:
	var shown := -1
	for i in menus._rules_pages.size():
		var vis: bool = menus._rules_pages[i].visible
		if vis != menus._rules_tabs[i].has_theme_stylebox_override("normal"):
			return -1
		if vis:
			if shown >= 0:
				return -1
			shown = i
	return shown if shown == menus.rules_page else -1


## A key pressed and let go through the real viewport (the menus' focus and buttons see it, as from a keyboard).
func _tap(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		root.push_input(e)
	await process_frame


## A gamepad's B, as Game reads it (the pad's held state, a tick each way): menus' Back.
func _pad_b(game) -> void:
	if not game.controls.has("pad0"):
		game.controls["pad0"] = Controls.new("pad0")
	game.step_tick(DT)   # (the tick after a menu press is swallowed)
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = JOY_BUTTON_B
		e.device = 0
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		game.step_tick(DT)
	await process_frame


## A left click on the middle of a control, through the real viewport.
func _click(c: Control) -> void:
	var at: Vector2 = root.get_final_transform() * c.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	root.push_input(move)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		root.push_input(e)
	await process_frame


func controls_sandbox_any(game) -> bool:
	for k in game.controls:
		if (game.controls[k] as Controls).sandbox:
			return true
	return false


## The join screen: cards per robot, joining with the keyboard, team and robot, bot skill, and back out.
func _check_join_screen() -> void:
	var game = await _new_game(0, Vector2i(1600, 900))
	var menus: Menus = game.menus
	menus.press("play")
	game.step_tick(DT)
	var st: Dictionary = menus.state()
	var empty := true
	for s in st.slots:
		empty = empty and s.who == "BOT"
	_report("join: Play opens the join screen (mode %s), six robot cards all bots, nothing in focus ('%s')" % [
			GAME.Mode.keys()[game.mode], st.focus], game.mode == GAME.Mode.LOBBY and st.screen == "lobby"
			and st.slots.size() == 6 and empty and st.focus == "")
	_sb_tap(game, KEY_SPACE)
	var s1: Dictionary = menus.state().slots[1]
	_sb_tap(game, KEY_D)
	_sb_tap(game, KEY_S)
	var slots: Array = menus.state().slots
	_report("join: Space joins on orange's dasher (%s, %s); D then S moves the card to teal's hopper (%s)" % [s1.who, s1.dev,
			slots[5].who], s1.who == "P1" and s1.dev == "Keyboard + mouse" and slots[5].who == "P1" and slots[1].who == "BOT"
			and game.joined.size() == 1 and game.joined[0].team == 1 and game.joined[0].slot == 2)
	var skill0: int = game.skill_i
	_send_key(game, KEY_F3)
	var skill1: int = game.skill_i
	menus.press("skill_0")
	game.step_tick(DT)
	_report("join: bot skill is a setting: F3 steps it (%d -> %d), its buttons set it (%d = '%s'), not saved headless" % [skill0,
			skill1, game.skill_i, Settings.text_of("bot_skill")], skill1 == (skill0 + 1) % 3 and game.skill_i == 0
			and Settings.val("bot_skill") == 0 and Settings.saves == 0)
	_sb_tap(game, KEY_ESCAPE)
	var unjoined: bool = game.joined.is_empty() and game.mode == GAME.Mode.LOBBY
	_sb_tap(game, KEY_ESCAPE)
	_report("join: Esc leaves your spot (%s), Esc again goes back to the front menu (screen '%s')" % [unjoined,
			menus.state().screen], unjoined and game.mode == GAME.Mode.MENU and menus.state().screen == "front")
	# P on the join screen goes to practice setup; Start with nobody joined plays with the keyboard.
	menus.press("play")
	game.step_tick(DT)
	_sb_tap(game, KEY_P)
	var p_ok: bool = menus.state().screen == "practice" and game.mode == GAME.Mode.MENU
	menus.press("back")
	menus.press("play")
	game.step_tick(DT)
	_sb_tap(game, KEY_ENTER)
	_report("join: P opens practice setup (%s); Enter with nobody joined starts a match with the keyboard playing (%d person)" % [
			p_ok, game.humans.size()], p_ok and game.mode == GAME.Mode.MATCH and game.humans.size() == 1
			and game.humans.values()[0] == "kb1")
	await _free_game(game)
	Settings.begin()


## The robots on the join screen's cards: what each card plays, [orange's, teal's] by slot.
func _card_roles(menus: Menus) -> Array:
	var out := [[], []]
	var slots: Array = menus.state().slots
	for i in slots.size():
		out[i / 3].append(slots[i].role)
	return out


## A gamepad button pressed for a tick and let go, through Input as a real pad's state (Controls reads it), device 0.
func _pad_tap(game, button: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.device = 0
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		game.step_tick(DT)
		game.step_frame(DT)


## The join screen's robot picks: Q / E (keyboard) and LB / RB (a gamepad) step a person's robot round, the card shows
## it, the pick goes with them to another spot, the bots fill round the people (a heavy unless the team is three
## people: then a note, no heavy allowed), X still steps bot skill (RB doesn't), and the match plays the cards.
func _check_join_picks() -> void:
	var game = await _new_game(0, Vector2i(1600, 900))
	var menus: Menus = game.menus
	var CDH := ["crusher", "dasher", "hopper"]
	menus.press("play")
	game.step_tick(DT)
	_sb_tap(game, KEY_SPACE)   # orange's medium card
	var r0 := _card_roles(menus)
	var hint: String = menus.state().hint
	_sb_tap(game, KEY_E)
	var r1 := _card_roles(menus)
	var name1: String = menus.state().slots[1].name
	_sb_tap(game, KEY_E)
	var r2 := _card_roles(menus)
	_report("picks: joining keeps the card's robot (%s); E steps it on: light (%s, card '%s'; the bots heavy and medium), heavy (%s; the bots medium and light); the hint says how ('%s')" % [
			str(r0[0]), str(r1[0]), name1, str(r2[0]), hint.left(60)], r0 == [CDH, CDH]
			and r1 == [["crusher", "hopper", "dasher"], CDH] and name1 == UiText.robot("hopper").name
			and r2 == [["dasher", "crusher", "hopper"], CDH] and hint.contains("Q / E or LB / RB"))
	_sb_tap(game, KEY_W)   # up to orange's first card: the pick goes along
	var r3 := _card_roles(menus)
	var j: Dictionary = game.joined[0]
	var role3 := String(j.role)
	_sb_tap(game, KEY_Q)
	_sb_tap(game, KEY_Q)
	var r4 := _card_roles(menus)
	_report("picks: W takes the heavy to the first card (%s, slot %d), Q Q steps back round to the medium (%s)" % [
			str(r3[0]), int(j.slot), str(r4[0])], r3 == [CDH, CDH] and int(j.slot) == 0 and role3 == "crusher"
			and r4 == [["dasher", "crusher", "hopper"], CDH])
	# A gamepad (its state through Input, as a real pad's): A joins, RB / LB step its robot, X is still bot skill.
	game.controls["pad0"] = Controls.new("pad0")
	_pad_tap(game, JOY_BUTTON_A)   # teal has fewer: teal's medium card
	var skill0: int = game.skill_i
	_pad_tap(game, JOY_BUTTON_RIGHT_SHOULDER)
	var p1 := _card_roles(menus)
	var skill1: int = game.skill_i
	_pad_tap(game, JOY_BUTTON_LEFT_SHOULDER)
	_pad_tap(game, JOY_BUTTON_LEFT_SHOULDER)
	var p2 := _card_roles(menus)
	_pad_tap(game, JOY_BUTTON_X)
	var skill2: int = game.skill_i
	_report("picks: a gamepad's RB steps its robot on (teal %s), LB back twice (teal %s), RB leaves bot skill alone (%d -> %d), X steps it (%d)" % [
			str(p1[1]), str(p2[1]), skill0, skill1, skill2], game.joined.size() == 2 and p1[1] == ["crusher", "hopper", "dasher"]
			and p2[1] == ["dasher", "crusher", "hopper"] and skill1 == skill0 and skill2 == (skill0 + 1) % 3)
	game.controls.erase("pad0")
	# Teal's person on the heavy, the bots round it; the match plays exactly the cards, and its play log says who
	# plays what and which robots people picked.
	var log_dir := ProjectSettings.globalize_path("user://view_check_picks")
	game.play_log.log_dir = log_dir
	var cards := _card_roles(menus)
	_sb_tap(game, KEY_ENTER)
	var played: Array = game.m.lineups() if game.m != null else []
	var bots_ok: bool = game.bots.size() == 4
	_report("picks: Start plays the cards' line-ups (%s; %d bots)" % [str(played), game.bots.size()],
			game.mode == GAME.Mode.MATCH and played == cards and bots_ok and game.m.athletes[0].role == "dasher"
			and game.m.athletes[4].role == "crusher")
	game.play_log.flush()
	var logged := [[], []]
	var picked := []
	for line in FileAccess.get_file_as_string(String(game.play_log.dir).path_join("log.jsonl")).split("\n", false):
		var d = JSON.parse_string(line)
		if d is Dictionary and d.get("log") == "match":
			for r in d.get("robots", []):
				logged[int(r.team)].append(r.role)
				if r.get("picked", false):
					picked.append(int(r.id))
	_report("picks: the play log's match line has every robot's type (%s) and who picked theirs (athletes %s)" % [
			str(logged), str(picked)], logged == cards and picked == [0, 4])
	# Three people on orange, all lights: no heavy, allowed, and a note says so; two lights and a bot get one.
	game._enter_lobby()
	game.joined = [{"device": "fake0", "team": 0, "slot": 0, "tag": "P1", "role": "hopper"},
			{"device": "fake1", "team": 0, "slot": 1, "tag": "P2", "role": "hopper"},
			{"device": "fake2", "team": 0, "slot": 2, "tag": "P3", "role": "hopper"},
			{"device": "fake3", "team": 1, "slot": 0, "tag": "P4", "role": "hopper"},
			{"device": "fake4", "team": 1, "slot": 2, "tag": "P5", "role": "hopper"}]
	game._refresh_lobby()
	var notes: Array = menus.state().team_notes
	var three := _card_roles(menus)
	var note_shown: bool = menus._team_notes[0].visible and not menus._team_notes[1].visible
	_report("picks: three people as lights play no heavy (%s) with a note ('%s'); two lights and a bot get a heavy (%s, no note)" % [
			str(three[0]), notes[0], str(three[1])], three[0] == ["hopper", "hopper", "hopper"]
			and three[1] == ["hopper", "crusher", "hopper"] and String(notes[0]).contains("nobody owns the paint")
			and notes[1] == "" and note_shown)
	game._start_match()
	played = game.m.lineups()
	_report("picks: and the match plays them (%s)" % str(played), played == three)
	await _free_game(game)
	Settings.begin()
	for f in DirAccess.get_directories_at(log_dir):
		DirAccess.remove_absolute(log_dir.path_join(f).path_join("log.jsonl"))
		DirAccess.remove_absolute(log_dir.path_join(f))
	DirAccess.remove_absolute(log_dir)


## Settings reach what they steer, never save under the headless display, and the full-screen toggle asks the
## DisplayServer for the right window mode (a hook stands in for the real window here).
func _check_settings() -> void:
	var game = await _new_game(0, Vector2i(1600, 900))
	var menus: Menus = game.menus
	var path := ProjectSettings.globalize_path(Settings.PATH)
	var had := FileAccess.file_exists(path)
	var stamp := FileAccess.get_modified_time(path) if had else 0
	var before := FileAccess.get_file_as_string(path) if had else ""
	var defaults := true
	for k in Settings.SPEC:
		defaults = defaults and Settings.val(k) == Settings.SPEC[k].def
	_report("settings: a headless run starts from the defaults, whatever the file says", defaults and Settings.headless())
	menus.press("settings")
	var focus0: String = menus.state().focus
	# Two columns: down walks every row in reading order (the left column, then the right), then the buttons.
	var walk := []
	for i in Menus.SETTING_ROWS.size():
		await _ui("ui_down")
		walk.append(menus.state().focus)
	await _ui("ui_up")
	var back_up: String = menus.state().focus
	var want_walk := []
	for i in range(1, Menus.SETTING_ROWS.size()):
		want_walk.append("set_" + Menus.SETTING_ROWS[i][0])
	want_walk.append("settings_reset")
	_report("settings: two columns, down walks the rows in order and on to the buttons (%s), up comes back ('%s')" % [
			", ".join(walk), back_up], walk == want_walk and back_up == "set_net_port")
	menus._setting_step(1, "fov")
	menus._setting_step(1, "mouse_sens")
	menus._setting_step(-1, "pad_sens")
	menus._setting_step(1, "invert_y")
	menus._setting_step(1, "shot_power")
	menus._setting_step(-1, "pass_speed")
	var kb: Controls = game.controls["kb1"]
	game._join("kb1")
	game._start_match()
	_sb_run(game, 0.2)
	_report("settings: Shot power %s and Pass speed %s reach the match (shot power x%.2f, pass speed x%.2f; defaults %s, %s)" % [
			Settings.text_of("shot_power"), Settings.text_of("pass_speed"), game.m.shot_power, game.m.pass_speed,
			"%d%%" % roundi(Match.SHOT_POWER * 100.0), "%d%%" % roundi(Match.PASS_SPEED_X * 100.0)],
			is_equal_approx(game.m.shot_power, Match.SHOT_POWER + 0.05)
			and is_equal_approx(game.m.pass_speed, Match.PASS_SPEED_X - 0.05))
	var pc: PlayerCam = game.split.cams[game.players[0].id]
	var fov_wide: float = pc.fov
	_report("settings: changes reach the game (fov %s -> camera x%.3f, %.1f deg; mouse %s -> %.5f rad/px; pad %s; invert %s)" % [
			Settings.text_of("fov"), PlayerCam.fov_scale, fov_wide, Settings.text_of("mouse_sens"), kb.mouse_sens,
			Settings.text_of("pad_sens"), kb.invert_y], focus0 == "set_display" and Settings.val("fov") == 100.0
			and is_equal_approx(PlayerCam.fov_scale, 100.0 / PlayerCam.HFOV) and is_equal_approx(kb.mouse_sens, Controls.MOUSE_SENS * 1.1)
			and is_equal_approx(kb.pad_sens, 0.9) and kb.invert_y)
	game.pause()
	menus.press("settings")
	menus.press("settings_reset")
	game.resume()
	_sb_run(game, 0.1)
	_report("settings: Defaults (from pause) puts them back (fov %.1f -> %.1f deg, mouse %.5f; the match on: shot power x%.2f, pass speed x%.2f)" % [
			fov_wide, pc.fov, kb.mouse_sens, game.m.shot_power, game.m.pass_speed], pc.fov < fov_wide - 1.0
			and is_equal_approx(PlayerCam.fov_scale, 1.0) and is_equal_approx(kb.mouse_sens, Controls.MOUSE_SENS)
			and not kb.invert_y and is_equal_approx(game.m.shot_power, Match.SHOT_POWER)
			and is_equal_approx(game.m.pass_speed, Match.PASS_SPEED_X))
	var same := FileAccess.file_exists(path) == had and (not had or (FileAccess.get_modified_time(path) == stamp
			and FileAccess.get_file_as_string(path) == before))
	_report("settings: nothing is saved under the headless display (save() says %s, %d writes, the file is untouched: %s)" % [
			Settings.save(), Settings.saves, same], not Settings.save() and Settings.saves == 0 and same)
	# Full screen: F11 and Alt+Enter toggle, the Display setting picks the kind.
	var calls := []
	Settings.display_hook = func(mode: int) -> void: calls.append(mode)
	_send_key(game, KEY_F11)
	var d1: String = Settings.val("display")
	_send_key(game, KEY_F11)
	var d2: String = Settings.val("display")
	var mode_before: int = game.mode
	_key(KEY_ENTER, true)
	_send_key(game, KEY_ENTER, true)
	game.step_tick(DT)
	_key(KEY_ENTER, false)
	game.step_tick(DT)
	var d3: String = Settings.val("display")
	Settings.put("display", "windowed")
	menus._setting_step(-1, "display")
	var d4: String = Settings.val("display")
	menus._setting_step(1, "display")
	var want := [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_FULLSCREEN,
			DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN, DisplayServer.WINDOW_MODE_WINDOWED]
	_report("full screen: F11 goes borderless and back (%s, %s), Alt+Enter too (%s) without counting as Start, the setting picks exclusive (%s); window modes asked for: %s" % [
			d1, d2, d3, d4, str(calls)], d1 == "borderless" and d2 == "windowed" and d3 == "borderless" and d4 == "fullscreen"
			and calls == want and game.mode == mode_before and Settings.val("display") == "windowed" and Settings.saves == 0)
	Settings.display_hook = Callable()
	Settings.apply_display()   # headless, no hook: must do nothing (and not fail)
	same = FileAccess.file_exists(path) == had and (not had or FileAccess.get_modified_time(path) == stamp)
	_report("full screen: under the headless display the real window is left alone and the file still untouched", same)
	await _free_game(game)
	Settings.begin()


## Settings > DEVELOPER with a gamepad's d-pad and A: DEVELOPER beside DEFAULTS opens it on its first row; down walks
## the rows in Menus.DEV_ROWS' order and on to RESET TO DEFAULTS; A flips a switch, right steps a number, and the line
## under the rows follows the focus; the values reach the devices (Game.apply_settings: Controls.dir_pass ...); RESET
## TO DEFAULTS puts just these back (Field of view, changed meanwhile, stays); back goes to Settings, then to the menu.
func _check_developer() -> void:
	var game = await _new_game(0, Vector2i(1600, 900))
	var menus: Menus = game.menus
	menus.press("settings")
	for i in Menus.SETTING_ROWS.size():
		await _pad(JOY_BUTTON_DPAD_DOWN)
	var f_reset: String = menus.state().focus
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	var f_dev: String = menus.state().focus
	await _pad(JOY_BUTTON_A)
	var opened: Dictionary = menus.state()
	_report("developer: Settings' DEVELOPER (beside DEFAULTS: %s -> %s) opens the page on its first row (%s, %s)" % [
			f_reset, f_dev, opened.screen, opened.focus], f_reset == "settings_reset" and f_dev == "settings_dev"
			and opened.screen == "developer" and opened.focus == "set_" + Menus.DEV_ROWS[0][1])
	# Each tab: the d-pad walks its rows and on to the buttons, back up to its top; RB goes on to the next tab (its
	# first row in focus) and round to the first.
	var walk := []
	var abouts := {}
	var walk_ok := true
	var tabs_seen := []
	for t in menus._dev_rows.size():
		var rows: Array = menus._dev_rows[t]
		tabs_seen.append("%d:%s" % [menus.state().dev_tab, menus.state().focus])
		walk_ok = walk_ok and menus.state().dev_tab == t and menus.state().focus == rows[0].get_meta("id")
		var want := []
		var got := []
		for i in rows.size():
			await _pad(JOY_BUTTON_DPAD_DOWN)
			got.append(menus.state().focus)
			abouts[menus.state().focus] = menus._dev_about.text
			want.append(rows[i + 1].get_meta("id") if i + 1 < rows.size() else "dev_reset")
		for i in rows.size():
			await _pad(JOY_BUTTON_DPAD_UP)
		walk_ok = walk_ok and got == want and menus.state().focus == rows[0].get_meta("id")
		walk.append(", ".join(got))
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	var home: String = menus.state().focus
	var about_ok := String(abouts.get("set_hoop_wedge", "")).contains(Settings.SPEC.hoop_wedge.help) \
			and String(abouts.get("set_hoop_wedge", "")).contains("±20° to start")
	_report("developer: a tab per group (%s); the d-pad walks each tab's rows and on to the buttons (%s), RB goes round the tabs (back to %s); the line under them follows (%s)" % [
			", ".join(tabs_seen), " / ".join(walk), home, abouts.get("set_hoop_wedge", "")],
			walk_ok and menus._dev_rows.size() >= 3 and home == "set_" + Menus.DEV_ROWS[0][1] and about_ok)
	menus._setting_step(1, "fov")
	await _pad(JOY_BUTTON_DPAD_RIGHT)        # robot speed: 145% -> 150%
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)                 # acceleration ramp: off
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)    # PASSING
	await _pad(JOY_BUTTON_A)                 # directional passing: on
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_RIGHT)        # hoop wedge: 20 -> 21
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_LEFT)         # teammate cone: 30 -> 25
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)    # TACKLES
	await _pad(JOY_BUTTON_A)                 # directional tackles: on
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_LEFT)         # contact arc: 90 -> 85
	var kb: Controls = game.controls["kb1"]
	var rows := []
	for r in Menus.DEV_ROWS:
		rows.append("%s %s" % [r[1], (menus._setting_rows[r[1]] as UiOption).value_text()])
	_report("developer: A flips a switch, left / right step a number, and they reach the devices (%s; kb1: pass %s tackle %s wedge %.0f cone %.0f arc %.0f)" % [
			", ".join(rows), kb.dir_pass, kb.dir_tackle, kb.wedge, kb.pass_cone, kb.contact_arc],
			is_equal_approx(float(Settings.val("speed_scale")), 1.5) and Settings.val("accel_curve") == false
			and Settings.val("dir_pass") == true and Settings.val("dir_tackle") == true and Settings.val("hoop_wedge") == 21.0
			and Settings.val("pass_cone") == 25.0 and Settings.val("contact_arc") == 85.0 and kb.dir_pass and kb.dir_tackle
			and kb.wedge == 21.0 and kb.pass_cone == 25.0 and kb.contact_arc == 85.0
			and (menus._setting_rows["dir_pass"] as UiOption).value_text() == "On")
	# The CONTACT tab (two on from TACKLES, past KICKOFF): A flips sacks off, right steps the sack stagger up one; the
	# match on takes them at once (Game.contact_rules: the match's rules, the host's online).
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)    # KICKOFF
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)    # CONTACT
	var c_tab: int = menus.state().dev_tab
	var c_first: String = menus.state().focus
	await _pad(JOY_BUTTON_A)                 # sacks: off
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_RIGHT)        # sack stagger: 1.5x -> 1.6x
	var c_rows: Array = menus._dev_rows[c_tab]
	var c_ok: bool = c_first == "set_sacks" and Settings.val("sacks") == false \
			and is_equal_approx(float(Settings.val("sack_stagger")), Match.SACK_STAGGER + 0.1)
	if game.m != null:
		c_ok = c_ok and not game.m.sacks and is_equal_approx(game.m.sack_stagger, Match.SACK_STAGGER + 0.1)
	_report("developer: the CONTACT tab (tab %d, %d rows, from %s): A flips, right steps, and the match on takes them (match: %s)" % [
			c_tab, c_rows.size(), c_first, Net.rules_text(game.m.rules()) if game.m != null else "none"], c_ok
			and c_rows.size() == Match.RULES.size())
	# The DEFENCE tab (the last, one on from CONTACT): A flips Defensive calls off (this PC's own: its devices) and Jump
	# balls off, right steps the tip margin up one, left the timing down a step; the jump-ball rule is the match's
	# (Game.contact_rules, with the contact rules: the host's online).
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)    # DEFENCE
	var d_tab: int = menus.state().dev_tab
	var d_first: String = menus.state().focus
	await _pad(JOY_BUTTON_A)                 # defensive calls: off
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)                 # jump balls: off
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_RIGHT)        # jump ball tip margin: 8 -> 9
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_LEFT)         # jump ball timing: 0.25 -> 0.20 s
	var jr: Dictionary = game.jump_rules()
	var d_ok: bool = d_tab == menus._dev_rows.size() - 1 and d_first == "set_def_calls" \
			and Settings.val("def_calls") == false and not kb.def_calls and jr.jump_balls == false \
			and is_equal_approx(float(jr.jb_margin), 9.0) and is_equal_approx(float(jr.jb_window), 0.2) \
			and (menus._setting_rows["jump_balls"] as UiOption).value_text() == "Off"
	if game.m != null:
		d_ok = d_ok and not game.m.jump_balls and is_equal_approx(game.m.jb_margin, 9.0)
	_report("developer: the DEFENCE tab (tab %d, the last, from %s): A flips, left / right step; kb1's defence %s, the match rule %s" % [
			d_tab, d_first, kb.def_calls, jr], d_ok)
	await _pad(JOY_BUTTON_DPAD_DOWN)         # on down to the buttons
	var f_btn: String = menus.state().focus
	await _pad(JOY_BUTTON_A)                 # RESET TO DEFAULTS
	var reset_ok := true
	for k in Settings.keys_in("developer"):
		reset_ok = reset_ok and Settings.val(k) == Settings.SPEC[k].def
	if game.m != null:
		reset_ok = reset_ok and game.m.sacks and game.m.sack_stagger == Match.SACK_STAGGER and game.m.jump_balls
	_report("developer: RESET TO DEFAULTS (%s) puts just these back (field of view still %s; kb1 pass %s, wedge %.0f; speed %s; the match's contact rules too)" % [
			f_btn, Settings.text_of("fov"), kb.dir_pass, kb.wedge, Settings.text_of("speed_scale")], f_btn == "dev_reset"
			and reset_ok and Settings.val("fov") != Settings.SPEC.fov.def and not kb.dir_pass and kb.wedge == Match.HOOP_WEDGE
			and kb.def_calls and Settings.saves == 0)
	var b1: bool = menus.back()
	var s1: String = menus.state().screen
	var b2: bool = menus.back()
	var s2: String = menus.state().screen
	_report("developer: back goes to Settings (%s), then to the menu it came from (%s)" % [s1, s2], b1 and b2
			and s1 == "settings" and s2 == "front")
	await _free_game(game)
	Settings.begin()


## Directional passing and tackles through the real input layer: the Developer switches on, the keyboard player's
## keys read by Controls into its intent with its camera's axes, Game's aim ray from its camera. The camera along +x
## (90 degrees off the hole), W + A held (45 degrees left) and Q tapped: the pass goes to the teammate 45 degrees to the
## left. Then the light, the camera along +z and a carrier beside it on its right, D held and E: the swipe goes right
## and takes the ball. Bots stopped, everyone else parked out of the way.
func _check_directional() -> void:
	root.size = Vector2i(1600, 900)
	await process_frame
	var game = GAME.new()
	game._join("kb1")
	game.joined[0]["role"] = "hopper"
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._start_match()
	await process_frame
	Settings.put("dir_pass", true)
	Settings.put("dir_tackle", true)
	game.apply_settings()
	var m: Match = game.m
	var id: int = game.players[0].id
	var a := m.athletes[id]
	var pc: PlayerCam = game.split.cams[id]
	for i in int(Match.TIPOFF_HOLD / DT) + 10:
		game.step_tick(DT)
		game.step_frame(DT)
	game.bots.clear()
	var mate: Athlete = null
	var foe: Athlete = null
	var k := 0
	for o in m.athletes:
		o.intent.clear()
		if o == a:
			continue
		if o.team == a.team and mate == null:
			mate = o
		elif o.team != a.team and foe == null and o.role == "hopper":
			foe = o
		else:
			o.spawn(-20.0, -30.0 + 3.0 * k, Vector3(1, 0, 0))
			k += 1
	var tm: int = Match.attack_side(a.team)
	a.spawn(0.0, -10.0 * tm, Vector3(1, 0, 0))
	var p := a.pos + Vector3(1, 0, 0).rotated(Vector3.UP, deg_to_rad(45.0)) * 10.0
	mate.spawn(p.x, p.z, Vector3(-1, 0, 0))
	foe.spawn(-20.0, 30.0, Vector3(1, 0, 0))
	m.give_ball(a)
	pc.set_look(PI / 2.0, -0.14)             # the camera (and crosshair) along +x
	for i in 3:
		game.step_tick(DT)
		game.step_frame(DT)
	_key(KEY_W, true)
	_key(KEY_A, true)
	_key(KEY_Q, true)
	for i in 12:
		game.step_tick(DT)
		game.step_frame(DT)
	var winding := a.charge >= 0.0 and a.throw_pass
	var arrow: PackedVector2Array = (game.split.hairs[id] as CrossHair).pass_arrow
	_key(KEY_Q, false)
	game.step_tick(DT)
	_key(KEY_W, false)
	_key(KEY_A, false)
	var evs: Array = []
	for i in 90:
		game.step_tick(DT)
		game.step_frame(DT)
	_report("directional passing, real keys: camera along +x, W + A held and Q tapped: the pass goes to the teammate 45 degrees left (%s has it: %s; a directional wind-up %s, the arrow drawn %s)" % [
			mate.label, mate.has_ball, winding, arrow.size() == 2], mate.has_ball and winding and arrow.size() == 2
			and m.stats.get("dir_passes", 0.0) == 1.0)
	# The tackle: the light with the crosshair ahead (+z), a carrier on its right with the ball toward it.
	a.spawn(0.0, 0.0, Vector3(0, 0, 1))
	foe.spawn(-1.9, 0.0, Vector3(0, 0, 1))
	m.give_ball(foe)
	foe.ball_side = -1.0
	mate.spawn(20.0, 0.0, Vector3(1, 0, 0))
	pc.set_look(0.0, -0.14)
	for i in 2:
		game.step_tick(DT)
		game.step_frame(DT)
	a.tackle_cd = 0.0
	_key(KEY_D, true)
	game.step_tick(DT)
	_key(KEY_E, true)
	game.step_tick(DT)
	_key(KEY_E, false)
	var dir := a.tackle_dir
	for i in 20:
		game.step_tick(DT)
		game.step_frame(DT)
	_key(KEY_D, false)
	_report("directional tackles, real keys: crosshair ahead, D held and E: the swipe goes right (%s) and takes the ball off the carrier beside it (has it: %s)" % [
			dir, a.has_ball], a.has_ball and dir.dot(Vector3(-1, 0, 0)) > 0.95)
	game.queue_free()
	await process_frame
	Settings.begin()


## A defensive call through the real input layer: the keyboard player's team without the ball, 1 pressed: BLITZ for
## its bot teammates (Match.defence, the bots rushing the carrier), "DEF BLITZ" under the caller's crosshair; then with
## the ball the same key is the LOB play as ever. And with the Developer page's Defensive calls off, 1 on defence does
## nothing.
func _check_def_call() -> void:
	for on in [true, false]:
		root.size = Vector2i(1600, 900)
		await process_frame
		var game = GAME.new()
		game._join("kb1")
		root.add_child(game)
		game.set_process(false)
		game.set_physics_process(false)
		game._start_match()
		await process_frame
		Settings.put("def_calls", on)
		game.apply_settings()
		var m: Match = game.m
		var id: int = game.players[0].id
		var a := m.athletes[id]
		for i in int(Match.TIPOFF_HOLD / DT) + 10:
			game.step_tick(DT)
			game.step_frame(DT)
		var foe: Athlete = null
		for o in m.athletes:
			if o.team != a.team and foe == null:
				foe = o
		# Theirs stand still with the ball (no bot passing it on), ours play.
		var keep := []
		for b in game.bots:
			if (b as Bot).me.team == a.team:
				keep.append(b)
			else:
				(b as Bot).me.intent.clear()
		game.bots.clear()
		game.bots.append_array(keep)
		var tm: int = Match.attack_side(a.team)
		foe.spawn(0.0, 6.0 * tm, Vector3(0, 0, -tm))
		a.spawn(4.0, -4.0 * tm, Vector3(0, 0, tm))
		if m.ball.holder != null:
			m.ball.holder.has_ball = false
			m.ball.holder = null
		m.give_ball(foe)
		for i in 2:
			game.step_tick(DT)
			game.step_frame(DT)
		_key(KEY_1, true)
		game.step_tick(DT)
		_key(KEY_1, false)
		game.step_frame(DT)
		var word: String = (game.split.hairs[id] as CrossHair)._call.text
		var mates := []
		for i in 5:
			game.step_tick(DT)
			game.step_frame(DT)
		for b in game.bots:
			if (b as Bot).me.team == a.team:
				mates.append((b as Bot).doing)
		var defence: String = m.defence[a.team]
		if on:
			_report("defensive call, real keys: without the ball 1 calls BLITZ (the team's defence %s, \"%s\" under the crosshair, its bots %s)" % [
					defence, word, mates], defence == "blitz" and word == "DEF BLITZ" and mates.size() == 2
					and mates.count("blitz") == 2 and m.stats.get("def_calls", 0.0) == 1.0)
			# With the ball, the same key is the play.
			if m.ball.holder != null:
				m.ball.holder.has_ball = false
				m.ball.holder = null
			m.give_ball(a)
			for i in 2:
				game.step_tick(DT)
				game.step_frame(DT)
			_key(KEY_1, true)
			game.step_tick(DT)
			_key(KEY_1, false)
			game.step_frame(DT)
			var w2: String = (game.split.hairs[id] as CrossHair)._call.text
			_report("defensive call, real keys: with the ball the same 1 is the LOB play, as ever (\"%s\", plays called %d)" % [
					w2, a.play_calls], w2 == "LOB" and a.play_calls == 1 and m.defence[a.team] == "")
		else:
			_report("defensive call, real keys: Defensive calls off, 1 without the ball does nothing (defence \"%s\", word \"%s\")" % [
					defence, word], defence == "" and word != "DEF BLITZ" and m.stats.get("def_calls", 0.0) == 0.0)
		game.queue_free()
		await process_frame
	Settings.begin()


# --- directional passing in practice with a gamepad (the user's play log of 12 Dec) ---

## A gamepad's stick or trigger moved, as a real pad sends it (device 0), through Input (Controls reads it).
func _axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	e.device = 0
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _stick_to(st: Vector2) -> void:
	_axis(JOY_AXIS_LEFT_X, st.x)
	_axis(JOY_AXIS_LEFT_Y, st.y)


func _ticks(game, n: int = 1) -> void:
	for i in n:
		game.step_tick(DT)
		game.step_frame(DT)


## Degrees a flat direction is round from the camera's heading (yaw): + to the left, - to the right (the stick right
## is -90). NAN for no direction.
static func _off_cam(v: Vector3, yaw: float) -> float:
	if Vector2(v.x, v.z).length() < 0.01:
		return NAN
	return wrapf(rad_to_deg(atan2(v.x, v.z) - yaw), -180.0, 180.0)


## One throw in practice the way the user threw it (their 12 Dec log), from where the robot and its camera are now:
## the throw pressed with the stick in the middle, the stick pushed `st` while it winds up (the robot runs that way, the
## guides arc and the HUD arrow showing the throw), then let go as `release` says: "together" (the stick back in the
## middle on the tick the throw is let go), "bounce" (the stick springing back past the middle on that tick: -0.45 of
## the push), "early" (the stick let go 0.05 s before) or "held" (let go the tick after). `kb`: the keyboard (WASD,
## Q) instead of the pad. Returns {went (the ball's heading off the camera's: + left, - right; NAN: no throw), dir (it
## was a directional pass), shot, arc (the guides arc's launch heading the tick before the release, the same
## reckoning), arc_shown, arrow (the HUD arrow drawn then), way (Match.dir_pass_way then)}.
func _practice_throw(game, st: Vector2, release: String, kb := false) -> Dictionary:
	var m: Match = game.m
	var sb: Sandbox = game.sandbox
	var me: Athlete = sb.me
	var pc: PlayerCam = game.split.cams[me.id]
	var hair: CrossHair = game.split.hairs[me.id]
	var dirs0: float = m.stats.get("dir_passes", 0.0)
	var shots0: float = m.stats.get("shots", 0.0)
	var keys: Array[Key] = []
	if kb:
		if st.x > 0.5: keys.append(KEY_D)
		if st.x < -0.5: keys.append(KEY_A)
		if st.y < -0.5: keys.append(KEY_W)
		if st.y > 0.5: keys.append(KEY_S)
	var let_go := func(bounce: bool) -> void:
		if kb:
			for k in keys:
				_key(k, false)
		else:
			_stick_to(-0.45 * st if bounce else Vector2.ZERO)
	if kb:
		_key(KEY_Q, true)
	else:
		_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	_ticks(game, 6)
	if kb:
		for k in keys:
			_key(k, true)
	else:
		_stick_to(st)
	_ticks(game, 18)
	if release == "early":
		let_go.call(false)
		_ticks(game, 3)
	var arc: Dictionary = sb.arc_now()
	var arc_pts: Array = arc.points
	var arc_v := (arc_pts[1] as Vector3) - (arc_pts[0] as Vector3) if arc_pts.size() > 1 else Vector3.ZERO
	var out := {"arc": _off_cam(arc_v, pc.yaw), "arrow": hair.pass_arrow.size() == 2,
			"way": _off_cam(m.dir_pass_way(me), pc.yaw), "arc_shown": sb.arc_state().get("visible", false)}
	if release == "together" or release == "bounce":
		let_go.call(release == "bounce")
	if kb:
		_key(KEY_Q, false)
	else:
		_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	var yaw := pc.yaw
	_ticks(game)
	var flying: bool = m.ball.holder == null and m.ball.thrower == me
	out["went"] = _off_cam(m.ball.vel, yaw) if flying else NAN
	if release != "early":
		let_go.call(false)
	_ticks(game, 3)
	out["dir"] = float(m.stats.get("dir_passes", 0.0)) > dirs0
	out["shot"] = float(m.stats.get("shots", 0.0)) > shots0
	_ticks(game, 60)
	return out


## Pause with the pad's Start, Settings > DEVELOPER, on to the tab with `key`'s switch, A, back out and Start again:
## the way the user turned directional passing on mid-practice.
func _dev_switch_by_pad(game, key: String) -> void:
	var menus: Menus = game.menus
	_pad_tap(game, JOY_BUTTON_START)
	menus.press("settings")
	for i in Menus.SETTING_ROWS.size():
		await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_A)
	for i in menus._dev_rows.size():
		if menus.state().focus == "set_" + key:
			break
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _pad(JOY_BUTTON_A)
	menus.back()
	menus.back()
	game.step_tick(DT)   # (the tick after a menu press is swallowed)
	_pad_tap(game, JOY_BUTTON_START)


## Directional passing as the user played it (12 Dec): practice with a gamepad, the light (Relay), dummies, no spot;
## directional passing turned on from the pause menu; standing near their own end with the camera facing the side
## glass (the crosshair on it), the ball handed back with the pad's Back; LT pressed, the stick pushed right while it
## winds up, and both let go together. The pass goes 90 degrees right of the crosshair's heading, however the stick
## comes back as it's let go (in the middle, springing back past it, a moment before), not to the crosshair (the stick
## read on the one tick it's let go: back in the middle) nor to the left (springing back past the middle), nor to the
## teammates practice keeps on the far deck (they never catch). The guides arc and the HUD arrow show that pass while
## it winds up. Also: the stick to the left, a ball picked up off the floor, the crosshair on the hoop (a shot), the
## keyboard, and the play log's stick, modes and headings.
func _check_dir_practice() -> void:
	root.size = Vector2i(1600, 900)
	await process_frame
	var game = GAME.new()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	var log_dir := ProjectSettings.globalize_path("user://view_check_dir_practice")
	game.play_log.log_dir = log_dir
	game.controls["pad0"] = Controls.new("pad0")
	game.apply_settings()
	game._start_sandbox("pad0", "hopper", Sandbox.Foes.DUMMIES, Sandbox.spots().size())
	await process_frame
	var m: Match = game.m
	var sb: Sandbox = game.sandbox
	var me: Athlete = sb.me
	_ticks(game, 30)
	await _dev_switch_by_pad(game, "dir_pass")
	var pad: Controls = game.controls["pad0"]
	_report("directional passing in practice: turned on with the pad from the pause menu (setting %s, pad0 %s, playing again %s)" % [
			Settings.val("dir_pass"), pad.dir_pass, game.mode == GAME.Mode.MATCH], Settings.val("dir_pass") == true
			and pad.dir_pass and game.mode == GAME.Mode.MATCH)
	var pc: PlayerCam = game.split.cams[me.id]
	# Near their own end, the camera facing the -x glass, and the ball back with the pad's Back where they stand.
	var glass := func() -> void:
		me.spawn(-15.5, -33.0, Vector3(-1, 0, 0))
		_pad_tap(game, JOY_BUTTON_BACK)
		pc.set_look(-PI / 2.0, -0.15)
		_ticks(game, 2)
	var right := Vector2(1, 0)
	var rows := []
	var ok := true
	var near := func(deg: float, want: float, tol: float = 3.0) -> bool:
		return not is_nan(deg) and absf(wrapf(deg - want, -180.0, 180.0)) <= tol
	for release in ["together", "bounce", "early", "held"]:
		glass.call()
		var r := _practice_throw(game, right, release)
		var good: bool = r.dir and near.call(r.went, -90.0) and near.call(r.arc, r.went) and r.arrow \
				and near.call(r.way, -90.0) and r.arc_shown
		ok = ok and good
		rows.append("%s: pass %.1f, arc %.1f, arrow %s %.1f%s" % [release, r.went, r.arc, r.arrow, r.way,
				"" if good else " (WRONG)"])
	_report("directional passing in practice, pad: the stick right and LT let go with it goes 90 degrees right of the crosshair, and the guides arc and HUD arrow show it first (%s)" % [
			"; ".join(rows)], ok)
	# The stick left: the other way.
	glass.call()
	var lf := _practice_throw(game, Vector2(-1, 0), "together")
	_report("directional passing in practice, pad: the stick left goes 90 degrees left (pass %.1f, arc %.1f)" % [lf.went,
			lf.arc], lf.dir and near.call(lf.went, 90.0) and near.call(lf.arc, lf.went))
	# A ball picked up off the floor (not handed back): walk onto it, then the same throw.
	glass.call()
	m.ball.holder = null
	me.has_ball = false
	m.ball.pos = me.pos + Vector3(0, Ball.RADIUS, -2.0)
	m.ball.vel = Vector3.ZERO
	m.ball.kind = ""
	_stick_to(right)
	for i in 60:
		_ticks(game)
		if me.has_ball:
			break
	_stick_to(Vector2.ZERO)
	var picked := me.has_ball
	_ticks(game, 20)
	var pk := _practice_throw(game, right, "together")
	_report("directional passing in practice, pad: a ball picked up off the floor (%s) goes right too (pass %.1f)" % [picked,
			pk.went], picked and pk.dir and near.call(pk.went, -90.0))
	# The crosshair on the hoop: still a shot, whatever the stick says.
	var spot: Dictionary = Sandbox.spots()[0]
	me.spawn(spot.x, spot.z, Vector3(0, 0, 1))
	_pad_tap(game, JOY_BUTTON_BACK)
	Sandbox.look_at_hole(pc, me, 0.35)
	_ticks(game, 2)
	var sh := _practice_throw(game, right, "together")
	_report("directional passing in practice, pad: the crosshair on the hoop as LT is pressed is still a shot (shot %s, directional %s)" % [
			sh.shot, sh.dir], sh.shot and not sh.dir)
	# The keyboard takes the robot over (Space): D held while Q winds up, both let go together.
	_sb_tap(game, KEY_SPACE)
	var kb_on: bool = sb.device == "kb1"
	me.spawn(-15.5, -33.0, Vector3(-1, 0, 0))
	_sb_tap(game, KEY_R)
	pc.set_look(-PI / 2.0, -0.15)
	_ticks(game, 2)
	var kr := _practice_throw(game, right, "together", true)
	_report("directional passing in practice, keyboard (took over: %s): D and Q let go together goes 90 degrees right (pass %.1f, arc %.1f)" % [
			kb_on, kr.went, kr.arc], kb_on and kr.dir and near.call(kr.went, -90.0) and near.call(kr.arc, kr.went))
	# The play log: every throw's input line carries the stick (flat, world) and the person's try-out modes; a
	# directional pass's event its stick heading and pass heading.
	var path: String = String(game.play_log.dir).path_join("log.jsonl")
	game._enter_lobby()
	game.step_tick(DT)
	game.play_log.flush()
	var ins := 0
	var ins_ok := 0
	var evs := 0
	var evs_ok := 0
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var d = JSON.parse_string(line)
		if not (d is Dictionary):
			continue
		if d.get("log") == "in" and d.get("k") == "throw":
			ins += 1
			var modes = d.get("modes", null)
			if d.get("stick") is Array and modes is Dictionary and modes.has("dir_pass") and modes.has("dir_tackle"):
				ins_ok += 1
		elif d.get("log") == "ev" and d.get("type") == "pass" and d.get("dir", false):
			evs += 1
			if d.has("stick_hd") and d.has("hd") and d.has("aim_hd"):
				evs_ok += 1
	_report("directional passing in practice: the play log's throws carry the stick and the modes (%d of %d), directional passes their headings (%d of %d)" % [
			ins_ok, ins, evs_ok, evs], ins > 10 and ins_ok == ins and evs >= 6 and evs_ok == evs, path)
	_stick_to(Vector2.ZERO)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	game.queue_free()
	await process_frame
	await process_frame
	for f in DirAccess.get_directories_at(log_dir):
		DirAccess.remove_absolute(log_dir.path_join(f).path_join("log.jsonl"))
		DirAccess.remove_absolute(log_dir.path_join(f))
	DirAccess.remove_absolute(log_dir)
	Settings.begin()


func controls_sandbox(game) -> bool:
	for k in game.controls:
		if not (game.controls[k] as Controls).sandbox:
			return false
	return true


# --- practice drills (scripts/drill.gd) ---

## The drills through real input: a gamepad picks the alley-oop on practice setup (d-pad up to the Drill row, right,
## down, A) and plays it with its buttons (d-pad up calls LOB, R3 switches side, d-pad down the rim defender); the
## pause menu's Drill row switches to the block drill; then the keyboard takes over (Space) and V, 1, T, B and C do
## the same. The strip and the panel follow, and the play log has the drill lines.
func _check_drills() -> void:
	var game = await _new_game(0, Vector2i(1600, 900))
	var menus: Menus = game.menus
	var hud: Hud = game.hud
	var log_dir := ProjectSettings.globalize_path("user://view_check_drills")
	game.play_log.log_dir = log_dir
	game.controls["pad0"] = Controls.new("pad0")   # (headless: no pad is connected; this one reads the faked buttons)
	game.apply_settings()
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	game.step_tick(DT)
	await _pad(JOY_BUTTON_DPAD_UP)
	var f_drill: String = menus.state().focus
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	var picked: int = menus.state().practice.drill
	var row: String = (menus._practice_rows.drill as UiOption).value_text()
	await _pad(JOY_BUTTON_DPAD_DOWN)
	var f_start: String = menus.state().focus
	await _pad(JOY_BUTTON_A)
	game.step_tick(DT)
	var sb: Sandbox = game.sandbox
	var ok: bool = sb != null and sb.drill != null and sb.drill.kind == "oop" and sb.drill.side == "throw" \
			and sb.device == "pad0"
	_report("drills: on practice setup a gamepad's d-pad up reaches the Drill row ('%s'), right picks '%s' (%d), down and A start it ('%s'): %s" % [
			f_drill, row, picked, f_start, sb.drill_state() if sb != null else {}], f_drill == "drill" and picked == 1
			and row == "Alley-oop: you throw" and f_start == "practice_start" and ok)
	if not ok:
		await _free_game(game)
		return
	var me: Athlete = sb.me
	var m: Match = game.m
	_sb_run(game, 0.5)
	var hs: Dictionary = hud.sandbox_state()
	_report("drills: the alley-oop's panel and the pad's key strip (%s; %s)" % [hs.panel.get_slice("\n", 1),
			", ".join(hs.strip)], hs.panel.contains("Oops  0 / 0") and hs.strip_pad and hs.strip_visible
			and _has_all(hs.strip, ["Call LOB", "D-pad up", "Switch side", "R3", "Rim defender", "D-pad down", "Back"])
			and not "V" in hs.strip and me.has_ball and sb.drill.partner.role == "dasher")
	# d-pad up: LOB (in practice too, here): the Vector cuts; the guides show his path, then the lob to his catch.
	var path0: int = sb.drill_state().path
	_pad_tap(game, JOY_BUTTON_DPAD_UP)
	var lob := 0
	var at := false
	var on := false
	for i in int(2.0 / DT):
		game.step_tick(DT)
		game.step_frame(DT)
		var ds: Dictionary = sb.drill_state()
		on = on or ds.state == "on"
		if ds.lob > lob:
			lob = ds.lob
			at = ds.at
	_report("drills: the pad's d-pad up calls LOB (play on %s, not by itself %s, robot still %s); the guides: the cut (%d dots), the lob (%d) and its catch ring (%s)" % [
			on, not sb.drill.rep.get("auto", true), me.role, path0, lob, at], on and not sb.drill.rep.get("auto", true)
			and me.role == "dasher" and path0 > 20 and lob > 5 and at)
	_pad_tap(game, JOY_BUTTON_RIGHT_STICK)
	var side1: String = sb.drill.side
	var passer: String = sb.drill.partner.role
	var ball_to: bool = m.ball.holder == sb.drill.partner
	_pad_tap(game, JOY_BUTTON_DPAD_DOWN)
	_sb_run(game, 0.3)
	var g: Athlete = sb.drill.guard
	_report("drills: R3 switches to you finish (%s, the %s has the ball: %s), d-pad down puts a Sentinel at the rim (%s, %.1f m out); the reach ring shows (%s)" % [
			side1, passer, ball_to, sb.drill.rim, Bot._hole_d(g.pos, 1) if g != null else -1.0, sb.drill_state().ring],
			side1 == "finish" and passer != "crusher" and ball_to and sb.drill.rim and g != null and Bot._hole_d(g.pos, 1) < 5.0
			and sb.drill_state().ring and not me.has_ball)
	# The pause menu (Start): its Drill and Rim defender rows; d-pad down to Drill, right: the block drill.
	_pad_tap(game, JOY_BUTTON_START)
	var paused: bool = game.mode == GAME.Mode.PAUSE and menus.state().screen == "pause"
	var rows := [menus._pause_drill.visible, menus._pause_drill.value_text(), menus._pause_rim.visible,
			menus._pause_rim.value_text()]
	var f_0: String = menus.state().focus
	var downs := 0
	while menus.state().focus != "pause_drill" and downs < 8:
		await _pad(JOY_BUTTON_DPAD_DOWN)
		downs += 1
	var f_p: String = menus.state().focus
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	var kind1: String = sb.drill.kind if sb.drill != null else "free"
	var rim_row: bool = menus._pause_rim.visible
	game.step_tick(DT)
	_pad_tap(game, JOY_BUTTON_START)
	_report("drills: Start pauses (%s) with the Drill row (%s) and the rim defender's; from '%s' down x%d is Drill ('%s'), right: %s (rim row gone %s); Start plays on (%s)" % [
			paused, rows, f_0, downs, f_p, kind1, not rim_row, GAME.Mode.keys()[game.mode]], paused and rows == [true,
			"Oop: you finish", true, "On"] and f_p == "pause_drill" and kind1 == "block" and not rim_row
			and game.mode == GAME.Mode.MATCH)
	_sb_run(game, 13.0)
	hs = hud.sandbox_state()
	var t: Dictionary = sb.drill.tally
	_report("drills: the block drill runs (attempts %d, stops %d, the %s carries), its panel and strip (%s; %s)" % [
			t.tries, t.stops, m.ball.holder.role if m.ball.holder != null else "-", hs.panel.get_slice("\n", 1),
			", ".join(hs.strip)], int(t.tries) >= 1 and hs.panel.contains("Stops") and _has_all(hs.strip, ["Tackle", "New round",
			"R3"]) and sb.drill.attackers.size() >= 1)
	# The keyboard takes over (Space): V goes on round to free practice and back to the alley-oop; 1 is LOB there
	# (not the heavy), T switches side, B the rim defender, C the next robot.
	_sb_tap(game, KEY_SPACE)
	_sb_tap(game, KEY_V)
	var free_ok: bool = sb.drill == null and sb.device == "kb1"
	game.step_frame(DT)
	hs = hud.sandbox_state()
	free_ok = free_ok and hs.panel.contains("Throws in") and _has_all(hs.strip, ["Spot", "T", "Drill", "V"]) \
			and not hs.strip_pad
	_sb_tap(game, KEY_V)
	var oop_ok: bool = sb.drill != null and sb.drill.kind == "oop" and sb.drill.side == "throw" and me.has_ball
	_sb_tap(game, KEY_1)
	_sb_run(game, 0.2)
	if sb.drill == null:
		_report("drills: the keyboard's V reaches the alley-oop", false, "no drill")
		await _free_game(game)
		return
	var called: bool = sb.drill.rep.state == "on" and me.role == "dasher"
	_sb_tap(game, KEY_T)
	var side2: String = sb.drill.side
	var rim0: bool = sb.drill.rim
	_sb_tap(game, KEY_B)
	var rim1: bool = sb.drill.rim
	_sb_tap(game, KEY_C)
	var role2: String = me.role
	_report("drills: the keyboard: V to free practice (%s) and back to the alley-oop (%s); 1 calls LOB, not the heavy (%s); T switches side (%s), B the rim defender (%s -> %s), C the robot (%s)" % [
			free_ok, oop_ok, called, side2, rim0, rim1, role2], free_ok and oop_ok and called and side2 == "finish"
			and rim1 != rim0 and role2 == "hopper" and sb.drill != null and sb.drill.kind == "oop")
	# The play log: the drill lines.
	var path: String = game.play_log.dir.path_join("log.jsonl")
	game._enter_lobby()
	game.step_tick(DT)
	game.play_log.flush()
	var drills := 0
	var results := 0
	var calls := 0
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var d = JSON.parse_string(line)
		if d is Dictionary and d.get("log") == "sandbox":
			drills += int(d.get("do") == "drill")
			results += int(d.get("do") == "result" and d.get("what") in ["oop", "block"])
			calls += int(d.get("do") == "call")
	_report("drills: the play log has them (%d drill lines, %d results, %d calls)" % [drills, results, calls],
			drills >= 5 and results >= 1 and calls >= 2, path)
	await _free_game(game)
	for f in DirAccess.get_directories_at(log_dir):
		DirAccess.remove_absolute(log_dir.path_join(f).path_join("log.jsonl"))
		DirAccess.remove_absolute(log_dir.path_join(f))
	DirAccess.remove_absolute(log_dir)


# --- the updater's corner and update screen (scripts/updater.gd) ---

## Through a real gamepad. A dev run shows no update corner. Acting as a release build that's behind (the fake release
## tests/update_release.json, through the real judging): the front menu's corner says "UPDATE AVAILABLE" with the
## release's title and UPDATE with the size; d-pad up from PLAY reaches it and A opens the update screen on DOWNLOAD
## AND INSTALL with the notes' first lines and the size; right and A on NOT NOW go back, and B. A on DOWNLOAD AND
## INSTALL against a server that answers 404: it fails in plain words, TRY AGAIN in focus, the fake game folder
## untouched. Online's "Update your game" puts UPDATE on the join screen, in focus: A opens the same screen, B goes back
## to the join screen. Up to date: the corner says so, with CHECK FOR UPDATES.
func _check_update_menu() -> void:
	var game = await _new_game(0, Vector2i(1600, 900))
	var menus: Menus = game.menus
	var u: Updater = game.updater
	var st: Dictionary = menus.state()
	_report("update: a dev run (no build stamp) has no update corner (updater '%s')" % u.state,
			u.state == "off" and not st.update.corner and st.focus == "play")
	var tmp := OS.get_temp_dir().replace("\\", "/").path_join("slampipe-view-check-update")
	UpdateInstall.remove_tree(tmp)
	DirAccess.make_dir_recursive_absolute(tmp)
	var exe := tmp.path_join("Slampipe.exe")
	var fa := FileAccess.open(exe, FileAccess.WRITE)
	fa.store_string("MZ old")
	fa.close()
	# A server that answers every request with a 404 (polled below).
	var srv := TCPServer.new()
	srv.listen(0, "127.0.0.1")
	var conns := []
	var rel_text := FileAccess.get_file_as_string("res://tests/update_release.json").replace("http://127.0.0.1:9",
			"http://127.0.0.1:%d" % srv.get_local_port())
	u.setup({"commit": "1111111111111111111111111111111111111111", "build": "2026-12-12"}, exe, "windows")
	u.release = Updater.parse_release(rel_text)
	Updater.apply_info(u.release, {"ok": true, "commit": "2222222222222222222222222222222222222222", "date": "2026-12-13",
			"files": {}})
	u._judge()
	st = menus.state()
	var title := "Slampipe build, 13 Dec 2026 (the test build)"
	_report("update: behind a release, the corner says '%s' / '%s' with '%s'" % [st.update.corner_head,
			st.update.corner_line, st.update.corner_button], st.update.corner and st.update.corner_head == "UPDATE AVAILABLE"
			and st.update.corner_line == title and st.update.corner_button == "UPDATE  (53 MB)")
	await _pad(JOY_BUTTON_DPAD_UP)
	var f_up: String = menus.state().focus
	var help: String = menus._front_text.text
	await _pad(JOY_BUTTON_A)
	game.step_tick(DT)
	st = menus.state()
	_report("update: d-pad up from PLAY reaches UPDATE ('%s': '%s'), A opens the update screen ('%s', focus '%s') with "
			% [f_up, help, st.screen, st.focus] + "the title, the notes' lines and the size ('%s')" % st.update.text,
			f_up == "update" and help.begins_with("Download the new build") and st.screen == "update"
			and st.focus == "update_go" and st.update.name == title and st.update.notes.begins_with("New since")
			and st.update.notes.split("\n").size() == 5 and "53 MB" in st.update.text
			and st.update.buttons == ["update_go", "update_back"])
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	var f_r: String = menus.state().focus
	await _pad(JOY_BUTTON_A)
	game.step_tick(DT)
	st = menus.state()
	var back1: bool = st.screen == "front" and st.focus == "play" and u.state == "available"
	await _pad(JOY_BUTTON_DPAD_UP)
	await _pad(JOY_BUTTON_A)
	game.step_tick(DT)
	var again: bool = menus.state().screen == "update"
	await _pad_b(game)
	st = menus.state()
	_report("update: right is NOT NOW ('%s') and A goes back to the front menu (%s); opened again (%s), B goes back too ('%s')"
			% [f_r, back1, again, st.screen], f_r == "update_back" and back1 and again and st.screen == "front")
	# DOWNLOAD AND INSTALL: the server says 404.
	await _pad(JOY_BUTTON_DPAD_UP)
	await _pad(JOY_BUTTON_A)
	game.step_tick(DT)
	await _pad(JOY_BUTTON_A)
	var went: String = u.state
	var t0 := Time.get_ticks_msec()
	while u.state in ["downloading", "installing"] and Time.get_ticks_msec() - t0 < 20000:
		if srv.is_connection_available():
			var c := srv.take_connection()
			c.put_data("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".to_ascii_buffer())
			conns.append(c)
		await process_frame
	st = menus.state()
	_report("update: A on DOWNLOAD AND INSTALL downloads ('%s'); a 404 fails in plain words ('%s'), TRY AGAIN in focus "
			% [went, st.update.text.get_slice("\n", 0)] + "('%s'), the game folder as it was (%s)" % [st.focus,
			Array(DirAccess.get_files_at(tmp))], went == "downloading" and st.update.state == "failed"
			and st.focus == "update_retry" and st.update.text.contains("didn't work") and st.update.text.contains("404")
			and FileAccess.get_file_as_string(exe) == "MZ old" and Array(DirAccess.get_files_at(tmp)) == ["Slampipe.exe"]
			and DirAccess.get_directories_at(tmp).is_empty())
	await _pad_b(game)
	srv.stop()
	# Online: the host turned this build away.
	u._judge()   # (the update waiting again)
	menus.press("join")
	game.step_tick(DT)
	game.net_failed("Update your game: the host has 2222222 (2026-12-13), you have 1111111 (2026-12-12). Both need the "
			+ "same release.")
	st = menus.state()
	var on_join: bool = st.screen == "join" and st.update.join_update and st.focus == "join_update"
	var f_join: String = st.focus
	await _pad(JOY_BUTTON_A)
	game.step_tick(DT)
	st = menus.state()
	var opened: bool = st.screen == "update" and st.focus == "update_go"
	await _pad_b(game)
	st = menus.state()
	_report("update: online's 'Update your game' puts UPDATE on the join screen in focus ('%s'), A opens the update "
			% f_join + "screen (%s), B goes back to the join screen ('%s')" % [opened, st.screen], on_join and opened
			and st.screen == "join")
	menus.press("join_back")
	game.step_tick(DT)
	Updater.apply_info(u.release, {"ok": true, "commit": "1111111111111111111111111111111111111111", "date": "2026-12-12",
			"files": {}})
	u._judge()
	st = menus.state()
	_report("update: up to date, the corner says so ('%s', '%s') with '%s'" % [st.update.corner_head,
			st.update.corner_line, st.update.corner_button], st.screen == "front" and st.update.corner_head == "UP TO DATE"
			and st.update.corner_line == "Build 1111111, 12 Dec 2026" and st.update.corner_button == "CHECK FOR UPDATES")
	UpdateInstall.remove_tree(tmp)
	await _free_game(game)
