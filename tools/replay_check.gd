extends SceneTree
## Headless check of the replay after a score (scripts/view/replay.gd and game.gd's wiring). Steps the real Game by
## hand (one step_tick and one step_frame per 1/60 s) and checks:
##   - the tape: what it records of each athlete, intent and the ball; it holds the last 6 s;
##   - the timing: 1x, easing (no jumps) down to the slow motion (0.25-0.3x) for the last 1-1.2 s before the ball goes
##     in, back up after; what that comes to in real seconds;
##   - a bots match (and one with 4 people's split views): a replay starts DELAY after a goal, plays PRE before it to
##     POST after, full screen on its own camera (split views hidden and not rendering, REPLAY on the HUD), every
##     robot and the ball drawn where and as they were recorded (positions, states, the ball hand), the camera inside
##     the glass and near the hole for the slow motion; the match doesn't move while it plays (time, clock, phase,
##     every athlete and the ball), and afterwards the sim and every live view are exactly as before it;
##   - skipping: Space, Enter and a click each end it at once, and the press isn't played; Esc pauses it and it goes on;
##   - none in practice (the sandbox scores over and over), none with the setting off;
##   - the match-ending goal (overtime): the replay, then the final score;
##   - the same seed with and without replays ends in exactly the same state (bots only, and 2 people's cameras).
## Prints PASS/FAIL lines and ALL PASS.
##   Godot_console.exe --headless --path . --script res://tools/replay_check.gd -- --x

const DT := 1.0 / 60.0
const GAME := preload("res://scripts/game.gd")


class ErrorLog extends Logger:
	var count := 0
	var first := ""

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_WARNING:
			return
		count += 1
		if first == "":
			first = "%s:%d %s: %s %s" % [file, line, function, code, rationale]

	func _log_message(_message: String, _error: bool) -> void:
		pass


var _log := ErrorLog.new()
var _fails := 0


func _initialize() -> void:
	OS.add_logger(_log)
	_main.call_deferred()


func _main() -> void:
	_check_timing()
	await _check_match(0)
	await _check_match(4)
	await _check_skip()
	await _check_sandbox()
	await _check_setting_off()
	await _check_final_goal()
	await _check_same_end(0)
	await _check_same_end(2)
	_report("no engine or script errors", _log.count == 0, "%d errors, first: %s" % [_log.count, _log.first])
	print("ALL PASS" if _fails == 0 else "FAILED: %d check(s)" % _fails)
	quit(1 if _fails > 0 else 0)


func _report(what: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("PASS  ", what)
	else:
		_fails += 1
		print("FAIL  ", what, "  --  ", detail)


func _new_game(n: int, win: Vector2i = Vector2i(1600, 900)):
	root.size = win
	await process_frame
	Settings.begin()
	var game = GAME.new()
	game.fake_humans = n
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.fixed_alpha = 1.0   # one frame per tick: the engine's interpolation fraction would make the cameras differ
	await process_frame
	if n == 0:
		game.watch_bots()
	else:
		for k in n:
			game._join("fake%d" % k)
		game._start_match()
	return game


func _free_game(game) -> void:
	game.queue_free()
	await process_frame
	await process_frame
	Settings.begin()


func _step(game) -> void:
	game.step_tick(DT)
	game.step_frame(DT)


func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


## Everything the match is: every athlete's, intent's and the ball's script variables (the same generic read as the
## tape, so it's all of them), and the match's own clock, score, phase, RNG and counts.
func _sim_state(m: Match) -> Array:
	var out := [m.time, m.clock, m.score.duplicate(), m.phase, m.phase_t, m.overtime, m.rng.state, m.stats.duplicate(),
			m.possession.duplicate(), m.ball.holder.id if m.ball.holder != null else -1]
	for a in m.athletes:
		out.append(Replay._grab(a, Replay._props_of(a)))
		out.append(Replay._grab(a.intent, Replay._props_of(a.intent)))
	out.append(Replay._grab(m.ball, Replay._props_of(m.ball)))
	return out


## Everything the live screen shows: each robot (where, shown, its pieces, its look), the ball, every camera, the
## split views and whether they render, the window's 3D and current camera, the HUD.
func _view_state(game) -> Array:
	var out := []
	for rv: RobotView in game.robot_views:
		var pieces := []
		for i in rv.piece_count():
			pieces.append(rv.piece_node(i).global_transform)
		out.append([rv.visible, rv.global_transform, pieces, rv.debug_info(), rv.holding_side()])
	out.append([game.ball_view.visible, game.ball_view.global_transform, game.ball_view.spin_quat()])
	out.append([game.cam.global_transform, game.cam.fov])
	for c in game.split.cells():
		var cam: Camera3D = c.cam
		out.append([cam.global_transform, cam.fov, (c.vp as SubViewport).render_target_update_mode if c.vp != null else -1])
	for id in game.split.cams:
		var pc: PlayerCam = game.split.cams[id]
		out.append([pc.yaw, pc.pitch, pc.pivot])
	out.append([game.split.visible, root.disable_3d, root.get_camera_3d(), game.hud.match_state(),
			game.hud.replay_state().on])
	return out


## Runs until a replay starts (or `secs` of play). Returns {ok, goal_tick, start_tick, goal (the event)} and fills
## `track` with each live tick's athlete and ball positions and states (by Match.time).
## A throw by robot 0 dropping into the hole it attacks.
func _drop_in(m: Match) -> void:
	var me: Athlete = m.athletes[0]
	var h: Athlete = m.ball.holder
	if h != null:
		h.has_ball = false
		m.ball.holder = null
	var hole := Arena.hole_center(Match.attack_side(me.team))
	m.ball.pos = hole + Vector3(0.2, 2.5, 0.0)
	m.ball.prev_pos = m.ball.pos
	m.ball.vel = Vector3(0, -6.0, 0)
	m.ball.kind = "shot"
	m.ball.thrower = me


func _run_to_replay(game, secs: float, track: Dictionary) -> Dictionary:
	var ticks := 0
	var goal_tick := -1
	var score0: Array = game.m.score.duplicate()
	while ticks < int(secs / DT):
		if game.m.phase == Match.Phase.OVER:   # the clock ran out first: on into a rematch (same people, fresh match)
			game.rematch()
			score0 = game.m.score.duplicate()
		# Nobody's scored for a minute (person-view robots throw along their auto cameras, not where their bot means):
		# drop the ball into a hole, as a throw by robot 0, so a goal and its replay come.
		if ticks > 0 and ticks % int(60.0 / DT) == 0 and game.m.phase == Match.Phase.PLAY and game.m.score == score0:
			_drop_in(game.m)
		game.step_tick(DT)
		ticks += 1
		if game.in_replay():
			return {"ok": true, "goal_tick": goal_tick, "start_tick": ticks, "goal": game._replay_goal}
		var m: Match = game.m
		if m.score != score0 and goal_tick < 0:
			goal_tick = ticks
		score0 = m.score.duplicate()
		var row := []
		for a in m.athletes:
			row.append([a.pos, a.state, a.has_ball, a.ball_side, a.swap_t, a.charge, a.grounded])
		track[m.time] = {"a": row, "b": m.ball.pos, "bp": m.ball.prev_pos, "h": m.ball.holder.id if m.ball.holder else -1}
		game.step_frame(DT)
	return {"ok": false}


# --- the timing curve ---

func _check_timing() -> void:
	var s_far := Replay.speed_at(-3.0)
	var s_slow := Replay.speed_at(-0.6)
	var s_in := Replay.speed_at(0.0)
	var s_end := Replay.speed_at(Replay.POST)
	var max_jump := 0.0
	var t := -Replay.PRE
	var prev := Replay.speed_at(t)
	var slow_len := 0.0
	var slow_from := INF
	while t < Replay.POST:
		t += 0.001
		var s := Replay.speed_at(t)
		max_jump = maxf(max_jump, absf(s - prev))
		prev = s
		if s <= Replay.SLOW + 0.001 and t <= 0.0:
			slow_len += 0.001
		if s < 0.6:
			slow_from = minf(slow_from, t)
	var wall := Replay.wall_time(-Replay.PRE, Replay.POST)
	var w_slow := Replay.wall_time(-1.2, 0.0)
	print("INFO  timing: 1x until %.2f s before the ball goes in, under 0.6x from %.2f s, %.2fx (full slow) for the last %.2f s and %.2f s after; %.1f s of play take %.2f real seconds (the last 1.2 s before it goes in: %.2f s)" % [
			-(Replay.SLOW_FROM - Replay.EASE_IN), -slow_from, Replay.SLOW, slow_len, Replay.SLOW_TO, Replay.PRE + Replay.POST, wall, w_slow])
	_report("timing: 1x early on, %.2fx through the ball going in (0.25-0.3x), back to 1x at the end" % s_slow,
			is_equal_approx(s_far, 1.0) and s_slow >= 0.25 and s_slow <= 0.3 and is_equal_approx(s_in, Replay.SLOW)
			and is_equal_approx(s_end, 1.0), "far %.2f slow %.2f at goal %.2f end %.2f" % [s_far, s_slow, s_in, s_end])
	_report("timing: full slow motion for the last 1-1.2 s before it goes in (%.2f s), eased in and out (biggest step per ms %.4f)" % [
			slow_len, max_jump], slow_len >= 0.99 and slow_len <= 1.21 and max_jump < 0.005,
			"slow for %.2f s, step %.4f" % [slow_len, max_jump])


# --- a replay in a match ---

func _check_match(n: int) -> void:
	var game = await _new_game(n, Vector2i(1920, 1080) if n > 1 else Vector2i(1600, 900))
	var tag := "match (%s)" % ("bots" if n == 0 else "%d people, split" % n)
	var track := {}
	var r := _run_to_replay(game, 240.0, track)   # (scoring can take a while: up to 4 min of play)
	if not r.ok:
		_report("%s: a goal and its replay within 120 s" % tag, false, "no replay; score %s" % str(game.m.score))
		await _free_game(game)
		return
	var m: Match = game.m
	var rp: Replay = game.replay
	var wait := ceili(Replay.DELAY / DT - 0.001)
	if n == 0:
		var pr: Dictionary = rp.recorded_props()
		var want := ["pos", "prev_pos", "vel", "facing", "up", "state", "timer", "has_ball", "ball_side", "swap_t",
				"charge", "dunk_t", "ability_t", "stagger", "grounded", "size", "role", "team"]
		var missing := []
		for w in want:
			if not StringName(w) in pr.athlete:
				missing.append(w)
		for w in ["pos", "prev_pos", "vel", "kind", "tipoff"]:
			if not StringName(w) in pr.ball:
				missing.append("ball." + w)
		_report("tape: each tick records %d athlete, %d intent and %d ball values (everything the views read), %d frames kept (%.1f s)" % [
				pr.athlete.size(), pr.intent.size(), pr.ball.size(), rp.frames_recorded(), rp.frames_recorded() * DT],
				missing.is_empty() and rp.frames_recorded() == Replay.CAP, "missing %s, %d frames" % [str(missing), rp.frames_recorded()])
	_report("%s: the replay starts %d ticks (%.2f s) after the goal, the tick after the wait (goal at tick %d, replay at %d)" % [
			tag, r.start_tick - r.goal_tick, (r.start_tick - r.goal_tick) * DT, r.goal_tick, r.start_tick],
			r.start_tick - r.goal_tick == wait + 1, "want %d" % (wait + 1))
	# The tick that started it didn't step the match: the state before it is the last live one.
	var sim0 := _sim_state(m)
	var tm: Dictionary = rp.times()
	var start_ok: bool = absf(tm.goal - tm.start - Replay.PRE) < 0.02 or tm.start > tm.goal - Replay.PRE
	_report("%s: it plays from %.2f s before the ball went in to %.2f s after" % [tag, tm.goal - tm.start, tm.end - tm.goal],
			start_ok and absf(tm.end - tm.goal - Replay.POST) < 0.02, str(tm))
	# Full screen on its own camera; the split views hidden and not rendering; REPLAY on the HUD.
	var vps_off := true
	for c in game.split.cells():
		if c.vp != null and (c.vp as SubViewport).render_target_update_mode != SubViewport.UPDATE_DISABLED:
			vps_off = false
	var hidden: bool = not game.ball_view.visible
	for rv in game.robot_views:
		hidden = hidden and not rv.visible
	var rs: Dictionary = game.hud.replay_state()
	_report("%s: full screen on the replay camera (window 3D on, split views hidden and not rendering, live robots and ball hidden), REPLAY tag \"%s\"" % [
			tag, rs.caption], root.get_camera_3d() == rp.cam and not root.disable_3d and not game.split.visible and vps_off
			and hidden and rs.on and rs.tag and rs.skip and rp.visible,
			"camera %s, 3d off %s, split %s, vps off %s, live hidden %s, hud %s" % [root.get_camera_3d(), root.disable_3d,
			game.split.visible, vps_off, hidden, str(rs)])
	# Play it through, checking every frame.
	var frames := 0
	var pos_bad := 0
	var state_bad := 0
	var first_bad := ""
	var cam_out := 0
	var near_hole := 0
	var slow_frames := 0
	var in_frame := 0
	var in_frame_n := 0
	var sim_moved := 0
	var speeds := []
	var seen := {}
	var hole := Arena.hole_center(Match.attack_side(r.goal.team))
	var times := track.keys()
	times.sort()
	while game.in_replay() and not rp.over() and frames < 60 * 30:
		game.step_tick(DT)
		game.step_frame(DT)
		frames += 1
		if _sim_state(m) != sim0:
			sim_moved += 1
		var now: float = rp.times().now
		speeds.append(rp.speed())
		if rp.speed() <= Replay.SLOW + 0.001:
			slow_frames += 1
		# Where it should be: between the two recorded ticks either side of now (the test's own record).
		var k := times.bsearch(now, false) - 1
		k = clampi(k, 0, times.size() - 2)
		var t0: float = times[k]
		var t1: float = times[k + 1]
		var f := clampf((now - t0) / (t1 - t0), 0.0, 1.0)
		var r0: Dictionary = track[t0]
		var r1: Dictionary = track[t1]
		var views: Array[RobotView] = rp.views()
		var ghosts: Array[Athlete] = rp.ghosts()
		for i in views.size():
			var want: Vector3 = (r0.a[i][0] as Vector3).lerp(r1.a[i][0], f)
			var got := views[i].global_position
			if got.distance_to(want) > 0.002:
				pos_bad += 1
				if first_bad == "":
					first_bad = "t %.3f robot %d at %s, recorded %s" % [now, i, got, want]
			var g := ghosts[i]
			var rec: Array = r1.a[i]
			if g.state != rec[1] or g.has_ball != rec[2] or g.ball_side != rec[3] or g.swap_t != rec[4] or g.charge != rec[5]:
				state_bad += 1
				if first_bad == "":
					first_bad = "t %.3f robot %d state %s/%s ball %s/%s" % [now, i, g.state, rec[1], g.has_ball, rec[2]]
			seen[Athlete.State.keys()[g.state]] = true
			if g.has_ball:
				seen["ball in the %s hand" % ("right" if g.ball_side > 0 else "left")] = true
			if views[i].is_exploded():
				seen["blown apart (view)"] = true
		# (From where the ball started the later tick, as every ball view draws it: that's the tick before's position,
		# unless it was moved between ticks, like _drop_in's ball into the hole.)
		var bwant: Vector3 = (r1.bp as Vector3).lerp(r1.b, f)
		var gb := rp.ghost_ball()
		if gb.holder != null:
			# drawn in the holder's carry (Athlete.CARRY), where its arm holds it (CarryDraw)
			bwant += gb.holder.carry_point() - gb.holder.ball_point() + CarryDraw.offset(gb.holder)
		if rp.ball_view().global_position.distance_to(bwant) > 0.002:
			pos_bad += 1
			if first_bad == "":
				first_bad = "t %.3f ball at %s, recorded %s" % [now, rp.ball_view().global_position, bwant]
		var p := rp.cam.global_position
		if absf(p.x) > Arena.HALF_WID - 0.3 or absf(p.z) > Arena.BACK_Z - 0.3 or p.y < Arena.ground_y(p.x, p.z) + 0.5 \
				or p.y > Arena.CEILING:
			cam_out += 1
		var tau := now - float(tm.goal)
		if tau > -0.6 and tau < 0.2 and p.distance_to(hole) < 9.0:
			near_hole += 1
		if tau < Replay.SLOW_FROM - Replay.EASE_IN:
			# The follow part: the ball in the picture.
			in_frame_n += 1
			var bp := rp.ball_view().global_position
			var rect := Rect2(Vector2.ZERO, root.get_visible_rect().size)
			if not rp.cam.is_position_behind(bp) and rect.has_point(rp.cam.unproject_position(bp)):
				in_frame += 1
	var max_step := 0.0
	for i in range(1, speeds.size()):
		max_step = maxf(max_step, absf(speeds[i] - speeds[i - 1]))
	var wall := frames * DT
	var want_wall := Replay.wall_time(float(tm.start) - float(tm.goal), float(tm.end) - float(tm.goal))
	_report("%s: it plays for %.2f s real time (%d frames; the curve says %.2f s), %d frames at full slow motion, speed never jumps (biggest step %.3f a frame)" % [
			tag, wall, frames, want_wall, slow_frames, max_step], rp.over() and absf(wall - want_wall) < 0.1
			and slow_frames * DT > 3.5 and max_step < 0.08, "over %s, wall %.2f want %.2f" % [rp.over(), wall, want_wall])
	_report("%s: every frame every robot and the ball are drawn where they were recorded, in the states recorded (%s)" % [
			tag, ", ".join(seen.keys())], pos_bad == 0 and state_bad == 0 and frames > 0,
			"%d position, %d state mismatches; first: %s" % [pos_bad, state_bad, first_bad])
	_report("%s: the match doesn't move while it plays (time %.2f, clock %.1f, phase %s)" % [tag, m.time, m.clock,
			Match.Phase.keys()[m.phase]], sim_moved == 0, "%d frames the match changed" % sim_moved)
	_report("%s: the replay camera stays inside the glass, the ball is in the picture %.0f%% of the follow part, the camera is within 9 m of the hole as it goes in (%d frames)" % [
			tag, 100.0 * in_frame / maxf(in_frame_n, 1), near_hole], cam_out == 0 and in_frame >= in_frame_n * 0.9
			and near_hole > 30, "%d frames out, %d/%d in frame, %d near the hole" % [cam_out, in_frame, in_frame_n, near_hole])
	# Its end: back to the match, everything as it was before it, then play goes on (the rest of the GOAL wait).
	var phase_t := m.phase_t
	game.step_tick(DT)   # ends it, and this tick plays on
	var ended: bool = not game.in_replay()
	_report("%s: when it's over the next tick puts the match back and plays on (phase %s, %.2f s of the GOAL wait left, then %.2f after)" % [
			tag, Match.Phase.keys()[m.phase], phase_t, m.phase_t], ended and m.phase == Match.Phase.GOAL
			and is_equal_approx(m.phase_t, phase_t - DT) and root.get_camera_3d() != rp.cam and game.split.visible
			and not game.hud.replay_state().on and (n > 1) == root.disable_3d,
			"ended %s phase %s %.3f -> %.3f, camera %s" % [ended, m.phase, phase_t, m.phase_t, root.get_camera_3d()])
	# Play on to the restart.
	var kicked := false
	for i in int(3.0 / DT):
		_step(game)
		if m.phase == Match.Phase.KICKOFF or m.ball.chute != "":   # (the inbound chute: play goes on, nobody moved)
			kicked = true
			break
	_report("%s: then the restart (%s)" % [tag, m.restart], kicked, "phase %s" % Match.Phase.keys()[m.phase])
	await _check_restore(game, tag)
	await _free_game(game)


## Exactly as it was: plays to the next replay, takes the whole sim and every live view just before it, lets it
## play to the end and puts it back the way the next tick would, and compares.
func _check_restore(game, tag: String) -> void:
	var track := {}
	var r := _run_to_replay(game, 240.0, track)   # (scoring can take a while: up to 4 min of play)
	if not r.ok:
		_report("%s: a second replay to check the restore" % tag, false, "no replay (score %s, phase %s, clock %.0f)" % [
				str(game.m.score), Match.Phase.keys()[game.m.phase], game.m.clock])
		return
	# _run_to_replay stopped on the tick that started it (before any replay frame): undo nothing, just read both.
	var sim0 := _sim_state(game.m)
	game._end_replay(false)
	var view0 := _view_state(game)   # (the live screen, as it was)
	game._start_replay()
	var mid := _view_state(game)
	var frames := 0
	while not game.replay.over() and frames < 60 * 30:
		game.step_tick(DT)
		game.step_frame(DT)
		frames += 1
	game._end_replay(false)
	var sim1 := _sim_state(game.m)
	var view1 := _view_state(game)
	var diff := ""
	for i in view0.size():
		if view0[i] != view1[i]:
			diff = "view item %d: %s -> %s" % [i, str(view0[i]).left(160), str(view1[i]).left(160)]
			break
	_report("%s: after a replay (%d frames) the sim and every live view are exactly as before it (robots, pieces, ball, cameras, split, window, HUD)" % [
			tag, frames], sim0 == sim1 and view0 == view1 and mid != view0 and frames > 100,
			"sim same %s; %s" % [sim0 == sim1, diff if diff != "" else "replay changed nothing on screen?"])


# --- skipping and pausing ---

func _check_skip() -> void:
	var game = await _new_game(0)
	var r := _run_to_replay(game, 120.0, {})
	if not r.ok:
		_report("skip: a replay to skip", false, "no replay")
		await _free_game(game)
		return
	var m: Match = game.m
	var kb: Controls = game.controls["kb1"]
	var results := []
	var ok := true
	for how in ["Space", "Enter", "click"]:
		if not game.in_replay():
			game._start_replay()
		for i in 30:
			_step(game)
		var sim0 := _sim_state(m)
		if how == "click":
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = true
			game._input(e)
			game.step_tick(DT)
		else:
			var k := KEY_SPACE if how == "Space" else KEY_ENTER
			_key(k, true)
			game.step_tick(DT)
			_key(k, false)
		var gone: bool = not game.in_replay() and root.get_camera_3d() != game.replay.cam and not game.hud.replay_state().on
		var still: bool = _sim_state(m) == sim0 and game.mode == GAME.Mode.MATCH
		game.step_tick(DT)
		game.step_frame(DT)
		var on := m.time > float(sim0[0])
		results.append("%s %s" % [how, "ends it" if gone else "DOESN'T END IT"])
		ok = ok and gone and still and on
	kb.presses()
	_report("skip: %s, without playing the press or a tick; play goes on after" % ", ".join(results), ok, str(results))
	# Esc pauses it: the replay holds; resume and it goes on.
	game._start_replay()
	for i in 20:
		_step(game)
	var t0: float = game.replay.times().now
	_key(KEY_ESCAPE, true)
	game.step_tick(DT)
	_key(KEY_ESCAPE, false)
	var paused: bool = game.mode == GAME.Mode.PAUSE and game.in_replay()
	for i in 20:
		_step(game)
	var held: bool = is_equal_approx(game.replay.times().now, t0)
	game.resume()
	for i in 20:
		_step(game)
	var goes: bool = game.in_replay() and game.replay.times().now > t0
	_report("skip: Esc pauses the replay (it holds), resume and it goes on", paused and held and goes,
			"paused %s held %s goes %s" % [paused, held, goes])
	await _free_game(game)


# --- where there are none ---

## Every goal so far, of any kind (the practice bot may be up the mound dunking when the ball is dropped in: at the
## faster pace it gets there in the second it's given).
func _goals(m: Match) -> float:
	var n := 0.0
	for k in m.stats:
		if String(k).begins_with("goals_"):
			n += float(m.stats[k])
	return n


## Practice: the ball dropped into the hole over and over, no replay and nothing on the tape.
func _check_sandbox() -> void:
	var game = await _new_game(0)
	game._start_sandbox("fake0")
	var m: Match = game.m
	var me: Athlete = m.athletes[game.players[0].id]
	var goals := 0
	var replays := 0
	var hole := Arena.hole_center(Match.attack_side(me.team))
	var side := float(Match.attack_side(me.team))
	for rep in 3:
		for i in int(1.0 / DT):
			_step(game)
			# The practice robot held out of the way (its bot heads for the rim with the ball it's given back, and at
			# the game's pace it would be up there dunking, or catch the drop).
			me.spawn(hole.x, hole.z - side * 16.0, Vector3(0, 0, side))
		var h: Athlete = m.ball.holder
		if h != null:
			h.has_ball = false
			m.ball.holder = null
		m.ball.pos = hole + Vector3(0.2, 2.5, 0.0)
		m.ball.prev_pos = m.ball.pos
		m.ball.vel = Vector3(0, -6.0, 0)
		m.ball.kind = "shot"
		m.ball.thrower = me
		var before := _goals(m)
		for i in int(2.0 / DT):
			_step(game)
			me.spawn(hole.x, hole.z - side * 16.0, Vector3(0, 0, side))
			if game.in_replay():
				replays += 1
		goals += int(_goals(m) - before)
	_report("practice: %d goals, no replay, nothing recorded" % goals, goals >= 3 and replays == 0
			and game.replay.frames_recorded() == 0, "goals %d replay frames %d tape %d" % [goals, replays,
			game.replay.frames_recorded()])
	await _free_game(game)


func _check_setting_off() -> void:
	var game = await _new_game(0)
	_report("settings: Replays is a row in the settings (default On)", ["replays", "Replays"] in Menus.SETTING_ROWS
			and Settings.val("replays") == true and Settings.text_of("replays") == "On", str(Settings.val("replays")))
	Settings.put("replays", false)
	var m: Match = game.m
	var score0: Array = m.score.duplicate()
	var replays := 0
	var after := -1
	for i in int(120.0 / DT):
		_step(game)
		if game.in_replay():
			replays += 1
		if m.score != score0 and after < 0:
			after = i
		if after >= 0 and i > after + int(3.5 / DT):
			break
	_report("settings: Replays Off, a goal and no replay", after >= 0 and replays == 0,
			"goal at %d, %d replay frames" % [after, replays])
	await _free_game(game)


## The goal that ends the match (overtime: next score wins): its replay, then the final score.
func _check_final_goal() -> void:
	var game = await _new_game(0)
	var m: Match = game.m
	m.score = [0, 0]
	m.clock = 0.5
	var order := []
	for i in int(240.0 / DT):
		_step(game)
		if game.in_replay() and (order.is_empty() or order[-1] != "replay"):
			order.append("replay")
		if game.mode == GAME.Mode.OVER:
			order.append("over")
			break
	_report("final goal: overtime's goal plays its replay, then the final score (%s, %s)" % [" -> ".join(order),
			str(m.score)], m.overtime and order.size() >= 2 and order[-1] == "over" and order[-2] == "replay"
			and game.menus.screen == "over", str(order))
	await _free_game(game)


# --- the same match with and without ---

func _play_whole(n: int, replays: bool) -> Dictionary:
	var game = await _new_game(n)
	Settings.put("replays", replays)
	var m: Match = game.m
	m.clock = 75.0
	var ticks := 0
	var live := 0
	var shown := 0
	while game.mode != GAME.Mode.OVER and ticks < int(600.0 / DT):
		var was: bool = game.in_replay()
		var t := m.time
		_step(game)
		ticks += 1
		if m.time > t:
			live += 1
		if game.in_replay() and not was:
			shown += 1
	var out := {"state": _sim_state(m), "score": m.score.duplicate(), "time": m.time, "ticks": ticks, "live": live,
			"replays": shown, "over": game.mode == GAME.Mode.OVER}
	await _free_game(game)
	return out


func _check_same_end(n: int) -> void:
	var tag := "same seed (%s)" % ("bots" if n == 0 else "%d people's cameras" % n)
	var a := await _play_whole(n, true)
	var b := await _play_whole(n, false)
	_report("%s: with %d replays (%d ticks, %d of them played) and without (%d ticks) the match ends exactly the same: %s at %.2f s" % [
			tag, a.replays, a.ticks, a.live, b.ticks, str(a.score), a.time], a.over and b.over and a.replays > 0
			and b.replays == 0 and a.state == b.state and a.live == b.live,
			"replays %d/%d, score %s/%s, time %.3f/%.3f, same state %s" % [a.replays, b.replays, str(a.score), str(b.score),
			a.time, b.time, a.state == b.state])
