extends SceneTree
## Headless check for RobotView (scripts/view/robot_view.gd): builds a robot for every athlete of a Match, knocks two
## of them down twice (by the side glass and on a ramp) and checks that the pieces scatter, stay inside the arena and
## above the ground, and all come back to their slots; then poses every state once, and plays the heavy's tackle
## shockwave on the flat and on a ramp. Then the ball hand: carriers of every class in a real match run to the left and
## the right of the court, and the ball the BallView draws must be in the hand the sim says, posed onto it (a model's
## palm on its surface, facing its centre), the other arm free. Last, where the heavy's tuck is drawn (CarryDraw): its
## shift fades in, swings through a cross-over and is gone when a wound-up throw leaves the hand. Prints PASS/FAIL lines.
##   Godot_console.exe --headless --path . --script res://tools/robot_check.gd -- --check
##   ... -- --glb=C:/somewhere/robots.glb   also writes a lineup (3 orange, 3 teal, one mid-explosion) to render

const DT := 1.0 / 60.0
const PALM_OFF := 0.015    # m: a carrier's palm middle this near the drawn ball's surface ...
const PALM_FACE := 8.0     # ... facing its centre within this many degrees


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


func _initialize() -> void:
	OS.add_logger(_log)
	_main.call_deferred()   # the root joins the tree after _initialize


func _main() -> void:
	var glb := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--glb="):
			glb = arg.substr(6)
	_check_knockdowns()
	_check_states()
	_check_shockwave()
	_check_ball_hand()
	_check_carry_draw()
	_check_inbound_draw()
	if glb != "":
		_export(glb)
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


# --- knockdowns inside a real match ---

func _check_knockdowns() -> void:
	var m := Match.new(1)
	var views: Array[RobotView] = []
	for a in m.athletes:
		var v := RobotView.new()
		root.add_child(v)
		v.setup(a.role, a.team, "P%d" % (a.id + 1) if a.team == 0 else "")
		views.append(v)
	_run(m, views, 1.4)
	var counts := []
	var sizes_ok := true
	for v in views:
		counts.append(v.piece_count())
		sizes_ok = sizes_ok and v.piece_count() >= 10 and v.piece_count() <= 18
	_report("six robots built, pieces per robot %s" % str(counts), sizes_ok)
	var tags_ok := true
	for i in views.size():
		var d := views[i].debug_info()
		var person := m.athletes[i].team == 0
		tags_ok = tags_ok and d.label == person and d.ring == person
	_report("tag label + ring only on people's robots", tags_ok)

	var a := m.athletes[0]   # orange crusher
	var b := m.athletes[5]   # teal hopper
	var setups := [
		[Vector3(Arena.HALF_WID - 1.6, 0, -2.0), Vector3(1, 0, 0.25), Vector3(-2.0, 0, Arena.HALF_LEN + 2.5), Vector3(0.15, 0, 1)],
		[Vector3(-Arena.HALF_WID + 1.6, 0, 3.0), Vector3(-1, 0, -0.2), Vector3(2.0, 0, -Arena.HALF_LEN - 3.0), Vector3(0, 0, -1)],
	]
	for round_i in setups.size():
		var su: Array = setups[round_i]
		_place(a, su[0].x, su[0].z)
		_place(b, su[2].x, su[2].z)
		_run(m, views, 0.05)
		a.knock_down((su[1] as Vector3).normalized(), 12.0)
		b.knock_down((su[3] as Vector3).normalized(), 12.0)
		var watch: Array[Athlete] = [a, b]
		var info := [_new_track(), _new_track()]
		var t := 0.0
		while t < 4.0:
			_tick(m, views)
			for j in watch.size():
				_observe(watch[j], views[watch[j].id], info[j])
			t += DT
			if info[0].done and info[1].done:
				break
		for j in watch.size():
			var d: Dictionary = info[j]
			var who := "%s %s (knockdown %d)" % [Match.team_name(watch[j].team), watch[j].role, round_i + 1]
			_report("%s: exploded on DOWN" % who, d.exploded, "never saw is_exploded() during DOWN")
			_report("%s: pieces scattered, max mean distance %.2f m" % [who, d.scatter], d.scatter > 1.0,
					"mean distance from the body stayed under 1 m")
			_report("%s: pieces inside the glass and above the ground (%d frames)" % [who, d.frames], d.bad == 0,
					"%d bad samples, e.g. %s" % [d.bad, d.bad_desc])
			_report("%s: GETUP flies pieces home (%.2f m from slots at start, %.2f m half way), back to RUN"
					% [who, d.home_start, d.home_mid], d.getup and d.done and d.flying_mid and d.home_start > 0.5
					and d.home_mid > 0.02 and d.home_mid < d.home_start * 0.8,
					"getup=%s done=%s flying_mid=%s" % [d.getup, d.done, d.flying_mid])
			_report("%s: every piece back at its rest transform (err %.6f)" % [who, d.rest_err], d.rest_err < 0.0005,
					"worst rest error %.4f" % d.rest_err)

	# Knocked down again while getting up: blows apart again and still comes home.
	var c := m.athletes[3]   # teal crusher
	_place(c, 0.0, 6.0)
	_run(m, views, 0.05)
	c.knock_down(Vector3(0, 0, 1), 12.0)
	var guard := 0
	while c.state != Athlete.State.GETUP and guard < 200:
		_tick(m, views)
		guard += 1
	_tick(m, views)
	c.knock_down(Vector3(1, 0, 0), 12.0)
	_tick(m, views)
	var again: bool = views[c.id].is_exploded() and not views[c.id].debug_info().reassembling
	var tr := _new_track()
	guard = 0
	while not tr.done and guard < 300:
		_tick(m, views)
		_observe(c, views[c.id], tr)
		guard += 1
	_report("knocked down during GETUP: blows apart again and reassembles (err %.6f)" % tr.rest_err,
			again and tr.done and tr.rest_err < 0.0005 and tr.bad == 0, "again=%s done=%s err=%.4f bad=%d" % [again, tr.done, tr.rest_err, tr.bad])

	# Back to RUN early (a kickoff respawns everyone mid-DOWN): everything snaps home.
	var e := m.athletes[2]   # orange hopper
	e.knock_down(Vector3(-1, 0, 0), 12.0)
	_run(m, views, 0.3)
	var was := views[e.id].is_exploded()
	m.kickoff()
	for i in views.size():
		views[i].sync(m.athletes[i], 1.0, DT)
	var err := _rest_error(views[e.id])
	_report("back to RUN early snaps every piece home (err %.6f)" % err, was and err < 0.0005 and not views[e.id].is_exploded(),
			"was exploded=%s err=%.4f" % [was, err])
	# Cost of a frame: six robots running about, one of them in bits.
	m.athletes[1].knock_down(Vector3(0, 0, 1), 12.0)
	var t0 := Time.get_ticks_usec()
	for k in 240:
		for i in views.size():
			views[i].sync(m.athletes[i], 1.0, DT)
		m.step(DT)
	print("INFO  sync cost: %.1f us per robot per frame" % ((Time.get_ticks_usec() - t0) / (240.0 * views.size())))
	for v in views:
		v.queue_free()


func _new_track() -> Dictionary:
	return {"exploded": false, "getup": false, "done": false, "scatter": 0.0, "bad": 0, "bad_desc": "", "frames": 0,
			"rest_err": INF, "seen_down": false, "home_start": -1.0, "home_mid": -1.0, "flying_mid": false}


func _observe(a: Athlete, v: RobotView, d: Dictionary) -> void:
	if d.done:
		return
	if a.state == Athlete.State.DOWN or a.state == Athlete.State.GETUP:
		d.seen_down = true
		d.frames += 1
		if a.state == Athlete.State.GETUP:
			d.getup = true
			# How far the pieces still are from their slots: should shrink through GETUP, with pieces in flight.
			var off := 0.0
			var flying := 0
			for i in v.piece_count():
				var n := v.piece_node(i)
				var slot := (n.get_parent() as Node3D).global_transform * v.piece_rest(i)
				off += n.global_position.distance_to(slot.origin) / v.piece_count()
				if n.top_level:
					flying += 1
			if d.home_start < 0.0:
				d.home_start = off
			elif d.home_mid < 0.0 and a.timer <= Athlete.GETUP_TIME * 0.5:
				d.home_mid = off
				d.flying_mid = flying == v.piece_count()
		else:
			d.exploded = d.exploded or v.is_exploded()
		var c := a.center()
		var sum := 0.0
		for i in v.piece_count():
			var g := v.piece_node(i).global_position
			sum += g.distance_to(c)
			var gy := Arena.ground_y(g.x, g.z)
			if not g.is_finite() or absf(g.x) > Arena.HALF_WID + 0.001 or absf(g.z) > Arena.end_z() + 0.001 or g.y < gy - 0.001:
				d.bad += 1
				if d.bad_desc == "":
					d.bad_desc = "piece %d (%s) at %s, ground %.2f" % [i, v.piece_node(i).mesh.get_class(), g, gy]
		if a.state == Athlete.State.DOWN:
			d.scatter = maxf(d.scatter, sum / v.piece_count())
	elif d.seen_down:
		d.done = true
		d.rest_err = _rest_error(v)


func _rest_error(v: RobotView) -> float:
	var worst := 0.0
	for i in v.piece_count():
		var n := v.piece_node(i)
		if n.top_level:
			return INF
		var r := v.piece_rest(i)
		var t := n.transform
		var e := t.origin.distance_to(r.origin) + (t.basis.x - r.basis.x).length() + (t.basis.y - r.basis.y).length() \
				+ (t.basis.z - r.basis.z).length()
		worst = maxf(worst, e)
	return worst


func _place(a: Athlete, x: float, z: float) -> void:
	a.grounded = true
	a.state = Athlete.State.RUN
	a.timer = 0.0
	a.place(x, z)
	a.prev_pos = a.pos


## One physics tick and two rendered frames (alpha 0.5 and 1), like a 120 Hz display.
func _tick(m: Match, views: Array[RobotView]) -> void:
	m.step(DT)
	for alpha: float in [0.5, 1.0]:
		for i in views.size():
			views[i].sync(m.athletes[i], alpha, DT * 0.5)


func _run(m: Match, views: Array[RobotView], seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		_tick(m, views)
		t += DT


# --- every state and ability, on standalone athletes ---

func _check_states() -> void:
	for role: String in ["crusher", "dasher", "hopper"]:
		var a := Athlete.new()
		a.set_role(role)
		a.team = 1
		a.pos = Vector3(0, 0, -5)
		a.prev_pos = a.pos
		var v := RobotView.new()
		root.add_child(v)
		v.setup(role, 1, "P4")
		# Run, then carry and charge a throw.
		a.vel = Vector3(0, 0, Athlete.RUN_SPEED)
		_frames(a, v, 30, true)
		a.has_ball = true
		var colours := {}
		for k in 90:
			a.charge = k * (Athlete.CHARGE_MAX / 89.0)
			_frames(a, v, 1, true)
			var d := v.debug_info()
			if not d.meter_visible:
				colours["hidden"] = a.charge
			for probe: float in [0.5, 0.8, 1.2]:
				if absf(a.charge - probe) < 0.009:
					colours[probe] = d.meter_color
		var y: Color = colours.get(0.5, Color.BLACK)
		var g: Color = colours.get(0.8, Color.BLACK)
		var r: Color = colours.get(1.2, Color.BLACK)
		var meter_ok := not colours.has("hidden") and y.r > 0.8 and y.g > 0.6 and y.b < 0.4 and g.g > 0.8 and g.r < 0.5 \
				and r.r > 0.8 and r.g < 0.4
		a.charge = -1.0
		_frames(a, v, 1, true)
		meter_ok = meter_ok and not v.debug_info().meter_visible
		_report("%s: charge meter yellow 0.5 s, green 0.8 s, red 1.2 s, hidden when not charging" % role, meter_ok,
				str(colours))
		# A person's throw (aiming): no green band, the fill rises to full then falls back, another colour falling.
		a.intent.aim = Vector3(0, 0.4, 1).normalized()
		var fills: Array[float] = []
		var zone := false
		var up_c := Color.BLACK
		var down_c := Color.BLACK
		var steps := 60
		for k in steps + 1:
			a.charge = k * (a.fake_time() * 0.98 / steps)
			_frames(a, v, 1, true)
			var d := v.debug_info()
			fills.append(d.meter_fill)
			zone = zone or d.meter_zone or not d.meter_visible
			if k == steps / 4:
				up_c = d.meter_color
			if k == steps * 3 / 4:
				down_c = d.meter_color
		var top: float = fills.max()
		var peak := fills.find(top)
		var rise_fall: bool = top > 0.97 and fills[0] < 0.05 and fills[steps] < 0.08 and absf(peak - steps / 2.0) <= 1.5
		for k in range(1, steps + 1):
			if k <= peak - 1 and fills[k] < fills[k - 1]:
				rise_fall = false
			if k > peak + 1 and fills[k] > fills[k - 1]:
				rise_fall = false
		a.charge = -1.0
		a.intent.aim = Vector3.ZERO
		_frames(a, v, 1, true)
		_report("%s: a person's power meter has no green band, rises then falls (peak %.2f at %d/%d), %s up, %s down" % [
				role, top, peak, steps, up_c.to_html(false), down_c.to_html(false)],
				not zone and rise_fall and not up_c.is_equal_approx(down_c) and not v.debug_info().meter_visible)
		a.has_ball = false
		# Tackle, swipe, the moves with the ball (spin, dash, truck), dunk, stagger, air.
		a.state = Athlete.State.TACKLE
		a.vel = Vector3(0, 0, Athlete.TACKLE_SPEED)
		_frames(a, v, 16, true)
		a.state = Athlete.State.SWIPE
		a.vel = Vector3(0, 0, 8.0)
		_frames(a, v, 12, true)
		a.has_ball = true
		for st: int in [Athlete.State.SPIN, Athlete.State.DASH, Athlete.State.TRUCK]:
			a.state = st
			a.move_dir = Vector3(0, 0, 1)
			a.vel = Vector3(0, 0, 9.0)
			for k in 16:
				a.timer = Athlete.SPIN_TIME * (1.0 - k / 16.0)
				_frames(a, v, 1, true)
		a.has_ball = false
		a.state = Athlete.State.DUNK
		a.grounded = false
		a.has_ball = true
		a.vel = Vector3(0, 3, 2)
		_frames(a, v, 26, true)
		a.state = Athlete.State.RUN
		a.has_ball = false
		a.grounded = true
		a.pos.y = 0.0
		a.stagger = 0.45
		_frames(a, v, 26, true)
		a.stagger = 0.0
		a.grounded = false
		a.vel = Vector3(0, 6, 4)
		a.pos.y = 1.0
		_frames(a, v, 10, true)
		a.grounded = true
		a.pos.y = 0.0
		a.vel = Vector3.ZERO
		# The ability.
		a.ability_t = 0.6
		var flames := false
		var shock_seen := false
		var shock_max := 0.0
		var puff_seen := false
		for k in 40:
			a.ability_t = maxf(a.ability_t - DT, 0.0)
			_frames(a, v, 1, false)
			var d := v.debug_info()
			if a.ability_t > 0.0:
				flames = flames or d.flames
			shock_seen = shock_seen or d.shock_visible
			if d.shock_visible:
				shock_max = maxf(shock_max, d.shock_radius)
			puff_seen = puff_seen or d.puff_visible
		var after := v.debug_info()
		match a.ability:
			"slam":
				_report("%s: slam shockwave ring grows to %.1f m and fades" % [role, shock_max],
						shock_seen and shock_max > 3.3 and not after.shock_visible)
			"boost":
				_report("%s: boost flames on while ability_t > 0, off after" % role, flames and not after.flames
						and not puff_seen)
			"jet":
				_report("%s: jet flame and burst ring show, then go" % role, flames and puff_seen and not after.flames
						and not after.puff_visible)
		v.queue_free()


func _frames(a: Athlete, v: RobotView, n: int, move: bool) -> void:
	for i in n:
		a.prev_pos = a.pos
		if move:
			a.pos += Vector3(a.vel.x, 0, a.vel.z) * DT
		v.sync(a, 1.0, DT)


# --- the heavy's tackle shockwave ---

## RobotView.shockwave() on a crusher in its tackle, on the flat and on a ramp: the ring races out to the radius it is
## given and fades there, the dust rolls out behind it to about the radius, both lie on the surface, and it all goes.
func _check_shockwave() -> void:
	var a := Athlete.new()
	a.set_role("crusher")
	a.team = 0
	var v := RobotView.new()
	root.add_child(v)
	v.setup("crusher", 0, "P1")
	_report("crusher: no shockwave showing before one is set off", not v.shockwave_info().visible)
	for spot: Array in [[3.0, -4.0, RobotView.WAVE_RADIUS, "on the flat"], [-2.0, Arena.HALF_LEN + 3.0, 3.2, "on a ramp"]]:
		_place(a, spot[0], spot[1])
		a.state = Athlete.State.TACKLE
		for i in 6:
			v.sync(a, 1.0, DT)
		var radius: float = spot[2]
		var at := Arena.ground_point(a.pos.x, a.pos.z)
		v.shockwave(at, radius)
		var shown: bool = v.shockwave_info().visible
		var ring_max := 0.0
		var ring_out := -1.0      # when the ring first reaches 95% of the radius
		var ring_last_alpha := 1.0
		var dust_max := 0.0
		var flat := true
		var gone := -1.0
		var t := 0.0
		while t < 1.5:
			v.sync(a, 1.0, DT)
			t += DT
			var d := v.shockwave_info()
			if not d.visible:
				gone = t
				break
			if d.ring > 0.0:
				ring_max = maxf(ring_max, d.ring)
				ring_last_alpha = d.ring_alpha
				if ring_out < 0.0 and d.ring >= 0.95 * radius:
					ring_out = t
			dust_max = maxf(dust_max, d.dust)
			var c: Vector3 = d.center
			var n := Arena.ground_normal(c.x, c.z)
			if absf(c.y - Arena.ground_y(c.x, c.z)) > 0.1 or (d.up as Vector3).dot(n) < 0.995 or Vector2(c.x - at.x, c.z - at.z).length() > 0.05:
				flat = false
		_report("crusher shockwave %s: ring out to %.2f m of %.1f (95%% by %.2f s), fades (alpha %.2f at the end)" % [spot[3],
				ring_max, radius, ring_out, ring_last_alpha], shown and ring_max >= 0.97 * radius and ring_max <= 1.02 * radius
				and ring_out > 0.0 and ring_out <= 0.3 and ring_last_alpha < 0.35,
				"shown %s ring %.2f out at %.2f alpha %.2f" % [shown, ring_max, ring_out, ring_last_alpha])
		_report("crusher shockwave %s: dust rolls out to %.2f m (radius %.1f), lies on the surface, all gone after %.2f s" % [
				spot[3], dust_max, radius, gone], dust_max >= 0.85 * radius and dust_max <= 1.05 * radius and flat
				and gone > 0.3 and gone <= 1.0, "dust %.2f flat %s gone %.2f" % [dust_max, flat, gone])
	# Set off again half way through: starts over from the middle.
	v.shockwave(Arena.ground_point(a.pos.x, a.pos.z), 2.6)
	for i in 8:
		v.sync(a, 1.0, DT)
	var mid: float = v.shockwave_info().ring
	v.shockwave(Arena.ground_point(a.pos.x, a.pos.z), 2.6)
	v.sync(a, 1.0, DT)
	var again: float = v.shockwave_info().ring
	_report("crusher shockwave: set off again mid-way it starts over (ring %.2f m -> %.2f m)" % [mid, again],
			again < mid * 0.6 and again > 0.0)
	v.queue_free()


# --- the ball hand ---

## In a real match, one carrier of each class runs to the left of the court for 1.6 s, then to the right: the ball
## crosses over (the sim's ball_side) and the drawn ball (BallView) must sit on that side of the robot, with that arm's
## hand on it and the other arm well away.
func _check_ball_hand() -> void:
	for who in [0, 1, 2]:
		var m := Match.new(3)
		m.phase = Match.Phase.PLAY
		for o in m.athletes:
			o.spawn(-15.0 + o.id * 1.5, -Arena.HALF_LEN, Vector3(0, 0, 1))
		var views: Array[RobotView] = []
		for o in m.athletes:
			var rv := RobotView.new()
			root.add_child(rv)
			rv.setup(o.role, o.team, "")
			views.append(rv)
		var bv := BallView.new()
		root.add_child(bv)
		var a := m.athletes[who]
		var v := views[who]
		a.spawn(0.0, -16.0, Vector3(0, 0, 1))
		a.prev_pos = a.pos
		m.give_ball(a)
		var ok_frames := 0
		var frames := 0
		var worst := ""
		var seen := {}
		var max_hold := 0.0
		var min_free := INF
		var max_palm := 0.0     # the holding palm's middle off the ball's surface (+ out, - in), worst
		var max_face := 0.0     # and how far off square to the ball's centre it faces, degrees
		# Orange attacks +z: its left is +x, its right -x.
		for leg: Array in [[Vector3(0.8, 0, 0.6), -1.0], [Vector3(-0.8, 0, 0.6), 1.0]]:
			for i in int(1.8 / DT):
				a.intent.move = (leg[0] as Vector3).normalized()
				m.step(DT)
				m.take_events()
				for alpha: float in [0.5, 1.0]:
					for j in views.size():
						views[j].sync(m.athletes[j], alpha, DT * 0.5)
					bv.sync(m.ball, alpha, DT * 0.5)
				if a.swap_t > 0.0 or i < 12:
					continue   # mid cross-over, or just turned (0.2 s: at the 12 Dec pace a cut takes a little longer)
				frames += 1
				var drawn := bv.global_position
				var local := v.global_transform.affine_inverse() * drawn       # the robot's right is -x
				var side := a.ball_side
				var hold := v.hand_tip(side).distance_to(drawn)
				var free := v.hand_tip(-side).distance_to(drawn)
				max_hold = maxf(max_hold, hold)
				min_free = minf(min_free, free)
				seen[side] = true
				var good := v.holding_side() == side and signf(-local.x) == side and absf(local.x) > 0.25 * a.size \
						and hold < Ball.RADIUS + 0.3 * a.size and free > hold + 0.35
				var pm := v.palm(side)
				if not pm.is_empty() and v._grip[1 if side > 0.0 else 0] > 0.99:
					# A model's palm lies on the ball: its middle on the surface, facing the centre (once the hand
					# has all of it: not while a cross-over's grip still blends across).
					var off: float = (pm.at as Vector3).distance_to(drawn) - Ball.RADIUS
					var face := rad_to_deg((pm.n as Vector3).angle_to(drawn - pm.at))
					max_palm = off if absf(off) > absf(max_palm) else max_palm
					max_face = maxf(max_face, face)
					good = good and absf(off) < PALM_OFF and face < PALM_FACE
				if good:
					ok_frames += 1
				elif worst == "":
					worst = "t %.2f: sim side %d, view holds %d, ball local x %.2f, hold tip %.2f m, free tip %.2f m" % [
							m.time, side, v.holding_side(), local.x, hold, free]
					if not pm.is_empty():
						worst += ", palm %+.3f m off the surface, %.0f deg off square" % [
								(pm.at as Vector3).distance_to(drawn) - Ball.RADIUS,
								rad_to_deg((pm.n as Vector3).angle_to(drawn - pm.at))]
		_report("%s carrier: the drawn ball sits in the hand the sim says, that hand on it (worst %.2f m), the other free "
				% [a.role, max_hold] + "(nearest %.2f m), both hands seen (%d/%d frames)" % [min_free, ok_frames, frames]
				+ ("" if v.palm(1.0).is_empty() else ", the palm on its surface (worst %+.3f m, %.0f deg off square)"
				% [max_palm, max_face]), ok_frames == frames and frames > 100 and seen.size() == 2, worst)
		# Winding up a throw: the ball goes to the throwing position, both arms come round it (no one-hand grip).
		for i in 20:
			a.intent.move = Vector3.ZERO
			a.intent.shoot = true      # a bot holding its throw (it goes at CHARGE_MAX)
			m.step(DT)
			v.sync(a, 1.0, DT)
			bv.sync(m.ball, 1.0, DT)
		_report("%s: winding up, the ball moves to the throwing position and no hand grips it alone" % a.role,
				v.holding_side() == 0.0 and bv.global_position.distance_to(a.throw_point()) < 0.05,
				"holding %d, ball %.2f m from the throw point" % [v.holding_side(), bv.global_position.distance_to(a.throw_point())])
		for rv in views:
			rv.queue_free()
		bv.queue_free()


# --- where the carried ball is drawn (CarryDraw) ---

## A carry drawn off the sim's spot (CarryDraw.SHIFT: the heavy's tuck, in against its side so its arm wraps it), in a
## real match: the shift fades in after the robot gets the ball, swings through nothing in a cross-over (no jump), and
## is gone by the time a wound-up throw leaves the hand: there the drawn ball and the sim's are together (RELEASE_GAP).
## Also prints how far the drawn ball jumps when a throw goes with no wind-up, with the shift and without.
const RELEASE_GAP := 0.01


func _check_carry_draw() -> void:
	var m := Match.new(3)
	m.phase = Match.Phase.PLAY
	for o in m.athletes:
		o.spawn(-15.0 + o.id * 1.5, -Arena.HALF_LEN, Vector3(0, 0, 1))
	var a: Athlete = null
	for o in m.athletes:
		if a == null and CarryDraw.SHIFT.has(o.carry):
			a = o
	if a == null:
		return
	var views: Array[RobotView] = []
	for o in m.athletes:
		var rv := RobotView.new()
		root.add_child(rv)
		rv.setup(o.role, o.team, "")
		views.append(rv)
	var bv := BallView.new()
	root.add_child(bv)
	var step := func(move: Vector3, shoot: bool) -> void:
		a.intent.move = move
		a.intent.shoot = shoot
		m.step(DT)
		m.take_events()
		for j in views.size():
			views[j].sync(m.athletes[j], 1.0, DT)
		bv.sync(m.ball, 1.0, DT)
	a.spawn(0.0, -16.0, Vector3(0, 0, 1))
	a.prev_pos = a.pos
	for i in 10:
		step.call(Vector3.ZERO, false)
	m.give_ball(a)
	var full := (CarryDraw.SHIFT[a.carry] as Vector3).length() * a.size
	var first := -1.0
	var reached := -1.0
	var steady := true
	var last := 0.0
	for i in int(0.6 / DT):
		step.call(Vector3(0, 0, 1), false)
		var o := CarryDraw.offset(a).length()
		if i == 0:
			first = o
		steady = steady and o >= last - 1e-4
		last = o
		if reached < 0.0 and o > full - 1e-3:
			reached = (i + 1) * DT
	_report("%s: the drawn %s's shift (%.2f m) fades in after it gets the ball (%.3f m the first frame, " % [a.role,
			a.carry, full, first] + "all of it after %.2f s)" % reached, first < full * 0.25 and steady and reached > 0.0
			and reached <= CarryDraw.FADE_IN + 3.0 * DT, "first %.3f, steady %s, full at %.2f s" % [first, steady, reached])
	# A cross-over: across to the other hand and back, the shift swinging with the ball.
	var least := INF
	var jump := 0.0
	var prev := CarryDraw.offset(a)
	var swaps := 0
	for leg: Vector3 in [Vector3(0.8, 0, 0.6), Vector3(-0.8, 0, 0.6)]:
		for i in int(1.4 / DT):
			var was := a.swap_t
			step.call(leg.normalized(), false)
			var off := CarryDraw.offset(a)
			if a.swap_t > 0.0:
				least = minf(least, off.length())
				if was <= 0.0:
					swaps += 1
			jump = maxf(jump, off.distance_to(prev))
			prev = off
	_report("%s: through a cross-over the shift swings across with the ball (down to %.3f m in the middle, at most "
			% [a.role, least] + "%.3f m a frame, under a third of it; %d cross-overs)" % [jump, swaps],
			swaps >= 2 and least < 0.03 and jump < full / 3.0, "least %.3f, jump %.3f, swaps %d" % [least, jump, swaps])
	# A wound-up throw: by the release the drawn ball is where the sim's is.
	for i in int(0.5 / DT):
		step.call(Vector3(0, 0, 1), false)
	var gap := INF
	for i in 20:
		step.call(Vector3.ZERO, true)
		gap = bv.global_position.distance_to(m.ball.pos)
	step.call(Vector3.ZERO, false)
	var after := bv.global_position.distance_to(m.ball.pos)
	_report("%s: a wound-up throw leaves the hand where the sim throws it from (drawn ball %.4f m from the sim's the "
			% [a.role, gap] + "frame before, %.4f m the frame after)" % after,
			m.ball.holder == null and gap < RELEASE_GAP and after < RELEASE_GAP,
			"holder %s, gap %.4f, after %.4f" % [m.ball.holder, gap, after])
	# No wind-up (a bot's tap): the sim's ball jumps to the throwing position itself; how far the drawn one jumps.
	m.give_ball(a)
	for i in int(0.6 / DT):
		step.call(Vector3(0, 0, 1), false)
	step.call(Vector3.ZERO, true)
	var held := bv.global_position
	var shift := CarryDraw.offset(a)
	step.call(Vector3.ZERO, false)
	print("INFO  %s: a throw with no wind-up: the drawn ball jumps %.2f m to where the sim throws from " % [a.role,
			held.distance_to(bv.global_position)] + "(%.2f m without the shift)" % (held - shift).distance_to(bv.global_position))
	for rv in views:
		rv.queue_free()
	bv.queue_free()


## The same shift taking the ball out of the inbound chute (picked up at chest height, Match.CHUTE_Y): it fades in from
## nothing there too. Also prints how far the drawn ball moves on the pick-up frame, with the shift and without.
func _check_inbound_draw() -> void:
	var m := Match.new(3)
	var pk: Athlete = null
	for o in m.athletes:
		o.spawn(-15.0 + o.id * 1.5, -Arena.HALF_LEN, Vector3(0, 0, 1))
		if pk == null and o.team == 1 and CarryDraw.SHIFT.has(o.carry):
			pk = o
	if pk == null:
		return
	var at := m.chute_spot(1)   # teal defends +z: its inbound comes up at that end
	pk.spawn(at.x + 0.3, at.z + 1.4, Vector3(0, 0, -1))
	m.restart_team = 1
	m._chute_open()
	m.take_events()
	var views: Array[RobotView] = []
	for o in m.athletes:
		var rv := RobotView.new()
		root.add_child(rv)
		rv.setup(o.role, o.team, "")
		views.append(rv)
	var bv := BallView.new()
	root.add_child(bv)
	var full := (CarryDraw.SHIFT[pk.carry] as Vector3).length() * pk.size
	var first := -1.0
	var reached := -1.0
	var steady := true
	var last := 0.0
	var before := Vector3.ZERO
	var jump := -1.0
	var jump0 := -1.0
	var held_t := 0.0
	for i in int((m.chute_rise + m.chute_wait + 1.0) / DT):
		for o in m.athletes:
			o.intent.clear()
		if not pk.has_ball:
			pk.intent.move = Vector3(at.x - pk.pos.x, 0, at.z - pk.pos.z).normalized()
		else:
			pk.intent.move = Vector3(0, 0, -1)
		var had := pk.has_ball
		before = bv.global_position
		m.step(DT)
		m.take_events()
		for j in views.size():
			views[j].sync(m.athletes[j], 1.0, DT)
		bv.sync(m.ball, 1.0, DT)
		if not pk.has_ball:
			continue
		var o := CarryDraw.offset(pk).length()
		if not had:
			first = o
			jump = before.distance_to(bv.global_position)
			jump0 = before.distance_to(bv.global_position - CarryDraw.offset(pk))
		steady = steady and o >= last - 1e-4
		last = o
		held_t += DT
		if reached < 0.0 and o > full - 1e-3:
			reached = held_t
		if held_t > 0.6:
			break
	_report("%s: out of the inbound chute the drawn %s's shift fades in too (%.3f m the first frame, all of it after "
			% [pk.role, pk.carry, first] + "%.2f s)" % reached, first >= 0.0 and first < full * 0.25 and steady
			and reached > 0.0 and reached <= CarryDraw.FADE_IN + 3.0 * DT,
			"picked up %s, first %.3f, steady %s, full at %.2f s" % [first >= 0.0, first, steady, reached])
	if jump >= 0.0:
		print("INFO  %s: on the chute pick-up frame the drawn ball moves %.2f m to the hand (%.2f m without the shift)"
				% [pk.role, jump, jump0])
	for rv in views:
		rv.queue_free()
	bv.queue_free()


# --- lineup for a render ---

func _export(path: String) -> void:
	var group := Node3D.new()
	root.add_child(group)
	var specs := [
		["crusher", 0, -7.2, "idle"], ["dasher", 0, -4.3, "jet"], ["hopper", 0, -2.0, "boost"],
		["crusher", 1, 2.0, "carry"], ["dasher", 1, 4.5, "charge"], ["hopper", 1, 7.0, "run"],
	]
	var balls: Array[Vector3] = []
	var views: Array[RobotView] = []
	for sp: Array in specs:
		var a := Athlete.new()
		a.set_role(sp[0])
		a.team = sp[1]
		var v := RobotView.new()
		group.add_child(v)
		v.setup(a.role, a.team, "P%d" % (views.size() + 1))
		views.append(v)
		var speed := 0.0
		match sp[3]:
			"boost":
				speed = Athlete.SPRINT_SPEED
				a.ability_t = 2.0
			"carry", "charge":
				speed = Athlete.RUN_SPEED * 0.7
				a.has_ball = true
			"run":
				speed = Athlete.RUN_SPEED
			"jet":
				speed = 3.0
		var frames := 36
		a.pos = Vector3(sp[2], 0, -speed * frames * DT)
		a.prev_pos = a.pos
		a.vel = Vector3(0, 0, speed)
		for f in frames:
			a.prev_pos = a.pos
			a.pos += a.vel * DT
			if sp[3] == "charge":
				a.charge = 0.8 * f / (frames - 1.0)
			if sp[3] == "jet" and f == frames - 8:
				a.grounded = false
				a.ability_t = 0.3
			if not a.grounded:
				a.pos.y = 0.9
			v.sync(a, 1.0, DT)
		if a.has_ball:
			balls.append(a.ball_point())
	# One robot mid-explosion, in front of the line.
	var x := Athlete.new()
	x.set_role("dasher")
	x.team = 0
	x.pos = Vector3(0, 0, 3.0)
	x.prev_pos = x.pos
	x.facing = Vector3(0, 0, 1)
	var xv := RobotView.new()
	group.add_child(xv)
	xv.setup("dasher", 0, "")
	xv.sync(x, 1.0, DT)
	x.knock_down(Vector3(0.5, 0, 0.3).normalized(), 12.0)
	for f in 14:
		x.prev_pos = x.pos
		x.tick(DT)
		xv.sync(x, 1.0, DT)
	# Flatten every visible mesh into world space (top-level pieces would come out wrong in a hierarchy).
	var out := Node3D.new()
	out.name = "Robots"
	root.add_child(out)
	_flatten(group, out)
	for at in balls:
		var bm := SphereMesh.new()
		bm.radius = 0.24
		bm.height = 0.48
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.95, 0.9, 0.78)
		_add_flat(out, bm, mat, Transform3D(Basis.IDENTITY, at))
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(out, state)
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	_report("lineup written to %s (%d meshes)" % [path, out.get_child_count()], err == OK, "error %d" % err)


func _flatten(n: Node, out: Node3D) -> void:
	for ch in n.get_children():
		if ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			if mi.is_visible_in_tree() and mi.mesh is PrimitiveMesh:
				var pm := mi.mesh as PrimitiveMesh
				_add_flat(out, pm, pm.material, mi.global_transform)
		_flatten(ch, out)


func _add_flat(out: Node3D, pm: PrimitiveMesh, mat: Material, xf: Transform3D) -> void:
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pm.get_mesh_arrays())
	if mat != null:
		am.surface_set_material(0, mat)
	var copy := MeshInstance3D.new()
	copy.mesh = am
	copy.transform = xf
	out.add_child(copy)
