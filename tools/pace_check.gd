extends SceneTree
## How fast each robot gets about, and what the mounds do with that speed: a headless probe to rerun whenever the
## pace changes (Match.speed_scale / accel_ramp / accel_curve / mound_fix, the Developer settings).
##
##   Godot_console --headless --path . --script res://tools/pace_check.gd -- --x [--scale=1.45] [--ramp=1.75]
##       [--curve=0|1] [--mound=0..1]
##
## Per robot (heavy crusher, medium dasher, light hopper), all from a standstill on the flat unless it says otherwise:
##   top speeds (run, sprint, sprint carrying), the time to 90% of the sprint's and the run's top speed, the time to
##   cross the floor between the mounds' feet (66.4 m) sprinting (fresh legs: stamina kept full; and as the tank
##   really runs) and running; the distance and time to stop from a full sprint, letting go of the stick; a 90-degree
##   cut at full sprint (seconds until it runs within 10 degrees of the new way, and until it's back to 90% of its
##   top speed that way);
##   the mound: walking up slowly (the stick at 0.4, as tests/run_tests.gd's ramp ride) how far below the lip it stalls;
##   running up (the stick full, no sprint, from a standstill at the foot) how high it gets; sprinting at the hole from
##   22 m out and from the far end (full tilt), with and without the ball, how high above the lip it flies (or how far
##   below the lip it stalls);
##   jumps: a standing jump's height, a sprinting jump's length over the flat;
##   moves: the dash, truck, spin, tackle / shoulder / swipe lunges and boost, as distance and time;
##   the tip-off: how long each robot takes to sprint in from its ring spot to under the ball, against the ball's drop.
## Dunk reach is tools/dunk_reach.gd.

const DT := 1.0 / 60.0
const ROLES := ["crusher", "dasher", "hopper"]
const NAMES := {"crusher": "heavy", "dasher": "medium", "hopper": "light"}

var opts := {}


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var kv := a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1]
	var m0 := _match("dasher")
	var cfg := []
	for k in ["speed_scale", "accel_ramp", "accel_curve", "mound_fix"]:
		if k in m0:
			cfg.append("%s %s" % [k, str(m0.get(k))])
	print("pace check: %s" % (", ".join(cfg) if not cfg.is_empty() else "the pace before 12 Dec (no pace settings)"))
	var rows := {}
	for role in ROLES:
		rows[role] = _measure(role)
	var keys: Array = []
	for role in ROLES:
		for k in rows[role]:
			if not keys.has(k):
				keys.append(k)
	print("%-34s %14s %14s %14s" % ["", "heavy", "medium", "light"])
	for k in keys:
		var line := "%-34s" % k
		for role in ROLES:
			var v = rows[role].get(k, null)
			line += " %14s" % (("%.2f" % v) if v is float else ("-" if v == null else str(v)))
		print(line)
	quit()


## A match in play, everyone on `role`, all parked along the -x glass (out of the way), the ball in a corner.
func _match(role: String) -> Match:
	var m := Match.new(7, [role, role, role])
	var set_as := {"scale": "speed_scale", "ramp": "accel_ramp", "curve": "accel_curve", "mound": "mound_fix"}
	for o in set_as:
		if opts.has(o) and set_as[o] in m:
			var cur = m.get(set_as[o])
			m.set(set_as[o], (opts[o] != "0") if cur is bool else float(opts[o]))
	m.phase = Match.Phase.PLAY
	for i in m.athletes.size():
		m.athletes[i].spawn(-21.0, -15.0 + i * 2.0, Vector3(1, 0, 0))
	m.ball.holder = null
	m.ball.pos = Vector3(18.0, Ball.RADIUS, -19.0)
	m.ball.vel = Vector3.ZERO
	m.take_events()
	return m


func _give(m: Match, a: Athlete) -> void:
	m.ball.holder = a
	a.has_ball = true
	m.ball.pos = a.hand()


func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


func _measure(role: String) -> Dictionary:
	var r := {}
	# Top speeds and the ramp up to them.
	var sp := _straight(role, true, true, false)
	var spc := _straight(role, true, true, true)
	var ru := _straight(role, false, true, false)
	r["run top m/s"] = ru.top
	r["sprint top m/s"] = sp.top
	r["sprint top carrying m/s"] = spc.top
	r["sprint: s to 90% of top"] = sp.t90
	r["run: s to 90% of top"] = ru.t90
	r["sprint: m covered in 1 s"] = sp.d1
	r["cross 66.4 m sprinting (fresh)"] = sp.cross
	r["cross 66.4 m sprinting (tank)"] = _straight(role, true, false, false).cross
	r["cross 66.4 m running"] = ru.cross
	var st := _stop(role)
	r["stop from sprint: m"] = st.d
	r["stop from sprint: s"] = st.t
	var cut := _cut(role)
	r["cut 90: s to within 10 deg"] = cut.t_dir
	r["cut 90: s back to 90% top"] = cut.t_back
	# The mound.
	# Heights against the lip: + over it (launched), - stalled that far below it.
	r["mound walk 0.4: m vs lip"] = _walk_up(role, 0.4, false) - Arena.RAMP_H
	r["mound run from foot: m vs lip"] = _walk_up(role, 1.0, true) - Arena.RAMP_H
	for spec in [["22 m", false, false], ["22 m carrying", false, true], ["full tilt", true, false],
			["full tilt carrying", true, true]]:
		r["sprint up %s: m vs lip" % spec[0]] = _launch(role, spec[1], spec[2])
	# Jumps.
	var j := _jump(role)
	r["standing jump: m up"] = j.h
	r["sprint jump: m along (s up)"] = "%.1f (%.2f)" % [j.d, j.t]
	# Moves.
	var mv := _moves(role)
	for k in mv:
		r[k] = mv[k]
	r["tip-off: ring, s in (ball drop s)"] = _tipoff(role)
	return r


## Straight down the floor along x = 0 from the -z mound's foot: {top, t90, d1, cross}.
func _straight(role: String, sprint: bool, fresh: bool, carry: bool) -> Dictionary:
	var m := _match(role)
	var a := m.athletes[0]
	a.spawn(0.0, -Arena.HALF_LEN, Vector3(0, 0, 1))
	if carry:
		_give(m, a)
	var top := 0.0
	var t90 := -1.0
	var d1 := 0.0
	var cross := -1.0
	var t := 0.0
	var want := 0.0
	while t < 12.0:
		a.intent.move = Vector3(0, 0, 1)
		a.intent.sprint = sprint
		if fresh:
			a.stamina = 1.0
		want = a.top_speed() if want == 0.0 else want
		m.step(DT)
		m.take_events()
		t += DT
		var v := _flat(a.vel)
		top = maxf(top, v)
		if t90 < 0.0 and v >= 0.9 * want:
			t90 = t
		if absf(t - 1.0) < DT * 0.5:
			d1 = a.pos.z + Arena.HALF_LEN
		if cross < 0.0 and a.pos.z >= Arena.HALF_LEN:
			cross = t
			if not carry:
				break
		if a.pos.z > Arena.HALF_LEN + 5.0:
			break
	return {"top": top, "t90": t90, "d1": d1, "cross": cross}


## A full sprint (fresh legs, 3 s), then the stick let go: {d, t} to a standstill.
func _stop(role: String) -> Dictionary:
	var m := _match(role)
	var a := m.athletes[0]
	a.spawn(0.0, -Arena.HALF_LEN, Vector3(0, 0, 1))
	for i in int(3.0 / DT):
		a.intent.move = Vector3(0, 0, 1)
		a.intent.sprint = true
		a.stamina = 1.0
		m.step(DT)
	var from := a.pos
	var t := 0.0
	while _flat(a.vel) > 0.05 and t < 6.0:
		a.intent.move = Vector3.ZERO
		a.intent.sprint = false
		m.step(DT)
		t += DT
	return {"d": _flat(a.pos - from), "t": t}


## A full sprint up the floor near the -x glass, then the stick swung 90 degrees to +x: {t_dir, t_back}.
func _cut(role: String) -> Dictionary:
	var m := _match(role)
	var a := m.athletes[0]
	a.spawn(-19.0, -Arena.HALF_LEN + 1.0, Vector3(0, 0, 1))
	for i in int(3.0 / DT):
		a.intent.move = Vector3(0, 0, 1)
		a.intent.sprint = true
		a.stamina = 1.0
		m.step(DT)
	var top := a.top_speed()
	var t := 0.0
	var t_dir := -1.0
	var t_back := -1.0
	while t < 5.0 and (t_dir < 0.0 or t_back < 0.0) and a.pos.x < Arena.HALF_WID - 1.0:
		a.intent.move = Vector3(1, 0, 0)
		a.intent.sprint = true
		a.stamina = 1.0
		m.step(DT)
		t += DT
		var h := Vector3(a.vel.x, 0, a.vel.z)
		if t_dir < 0.0 and h.length() > 0.5 and h.normalized().dot(Vector3(1, 0, 0)) > cos(deg_to_rad(10.0)):
			t_dir = t
		if t_back < 0.0 and a.vel.x >= 0.9 * top:
			t_back = t
	return {"t_dir": t_dir, "t_back": t_back}


## Up the +z mound with the stick at `stick` toward the hole: from just outside the foot (as the ramp ride test), or
## (from_foot) standing on the foot. The highest the feet get in 6 s.
func _walk_up(role: String, stick: float, from_foot: bool) -> float:
	var m := _match(role)
	var a := m.athletes[0]
	var c := Arena.hole_center(1)
	if from_foot:
		a.spawn(0.0, c.z - Arena.FOOT_R, Vector3(0, 0, 1))
	else:
		a.spawn(4.0, c.z - Arena.FOOT_R - 0.5, Vector3(0, 0, 1))
	var top := 0.0
	for i in int(6.0 / DT):
		a.intent.move = (c - a.pos).normalized() * stick
		a.intent.sprint = false
		a.stamina = 1.0
		m.step(DT)
		top = maxf(top, a.pos.y)
	return top


## Sprinting straight at the +z hole (fresh legs) from 22 m out from the mound's foot (as the ramp ride test), or
## from the far mound's foot (full tilt); the stick let go once off the lip. The highest the feet get over the lip
## (negative: stalled that far below it).
func _launch(role: String, full_tilt: bool, carry: bool) -> float:
	var m := _match(role)
	var a := m.athletes[0]
	a.spawn(0.0, -Arena.HALF_LEN if full_tilt else Arena.HALF_LEN - 22.0, Vector3(0, 0, 1))
	if carry:
		_give(m, a)
	var apex := 0.0
	var launched := false
	for i in int(12.0 / DT):
		a.intent.move = Vector3.ZERO if launched else Vector3(0, 0, 1)
		a.intent.sprint = true
		a.intent.shoot = false
		a.stamina = 1.0
		m.step(DT)
		m.take_events()
		if not a.grounded and a.pos.y > Arena.RAMP_H - 0.01:
			launched = true
		apex = maxf(apex, a.pos.y)
		if launched and a.grounded:
			break
		if not launched and a.grounded and a.vel.z < -0.5 and a.pos.y > 0.5:
			break   # stalled and sliding back
	return apex - Arena.RAMP_H


## {h: a standing jump's height, d / t: a full sprint's jump, how far along the flat and how long up}.
func _jump(role: String) -> Dictionary:
	var m := _match(role)
	var a := m.athletes[0]
	a.spawn(0.0, 0.0, Vector3(0, 0, 1))
	var h := 0.0
	for i in int(2.0 / DT):
		a.intent.jump = i == 0
		m.step(DT)
		h = maxf(h, a.pos.y)
	m = _match(role)
	a = m.athletes[0]
	a.spawn(0.0, -Arena.HALF_LEN, Vector3(0, 0, 1))
	var from := Vector3.ZERO
	var t := 0.0
	var off := false
	for i in int(8.0 / DT):
		a.intent.move = Vector3(0, 0, 1)
		a.intent.sprint = true
		a.stamina = 1.0
		a.intent.jump = i == int(3.0 / DT)
		var was := a.grounded
		m.step(DT)
		if was and not a.grounded:
			from = a.pos
			off = true
		if off:
			t += DT
			if a.grounded:
				break
	return {"h": h, "d": _flat(a.pos - from), "t": t}


## The melee moves and the light's boost, measured as the distance covered while the move lasts.
func _moves(role: String) -> Dictionary:
	var r := {}
	var d: Dictionary = Athlete.ROLES[role]
	# Offence (with the ball), from a standstill and from a full sprint.
	for from_sprint in [false, true]:
		var mv := _move_run(role, true, from_sprint)
		r["offence %s: m (s)" % ("from sprint" if from_sprint else "standing")] = "%s %.1f (%.2f)" % [d.offence, mv.d, mv.t]
	# Defence (without it): the lunge with nobody in reach.
	for from_sprint in [false, true]:
		var mv := _move_run(role, false, from_sprint)
		r["defence %s: m (s)" % ("from sprint" if from_sprint else "standing")] = "%s %.1f (%.2f)" % [d.defence, mv.d, mv.t]
	if d.ability == "boost":
		var m := _match(role)
		var a := m.athletes[0]
		a.spawn(0.0, -Arena.HALF_LEN, Vector3(0, 0, 1))
		var top := 0.0
		var from := a.pos
		for i in int(Athlete.BOOST_TIME / DT):
			a.intent.move = Vector3(0, 0, 1)
			a.intent.sprint = true
			a.intent.ability = i == 0
			a.stamina = 1.0
			m.step(DT)
			top = maxf(top, _flat(a.vel))
		r["boost from standing: m (top m/s)"] = "%.1f (%.1f)" % [_flat(a.pos - from), top]
	return r


## One melee move along +z (from a standstill, or after a 3 s sprint): {d, t} while its state lasts.
func _move_run(role: String, with_ball: bool, from_sprint: bool) -> Dictionary:
	var m := _match(role)
	var a := m.athletes[0]
	a.spawn(0.0, -Arena.HALF_LEN, Vector3(0, 0, 1))
	if with_ball:
		_give(m, a)
	if from_sprint:
		for i in int(3.0 / DT):
			a.intent.move = Vector3(0, 0, 1)
			a.intent.sprint = true
			a.stamina = 1.0
			m.step(DT)
	var from := a.pos
	var t := 0.0
	var started := false
	for i in int(3.0 / DT):
		a.intent.move = Vector3(0, 0, 1) if from_sprint else Vector3.ZERO
		a.intent.tackle = i == 0
		a.intent.sprint = from_sprint
		a.stamina = 1.0
		if i == 0:
			a.facing = Vector3(0, 0, 1)
		m.step(DT)
		m.take_events()
		if a.state != Athlete.State.RUN:
			started = true
			t += DT
		elif started:
			break
	return {"d": a.pos.z - from.z, "t": t}


## From its tip-off ring spot (slot 0, straight behind the centre), sprinting straight in to the spot under the
## ball: "<s to get there> (<s the ball takes to fall to 3 m>)".
func _tipoff(role: String) -> String:
	var m := Match.new(11, [role, role, role])
	var set_as := {"scale": "speed_scale", "ramp": "accel_ramp", "curve": "accel_curve", "mound": "mound_fix"}
	for o in set_as:
		if opts.has(o) and set_as[o] in m:
			var cur = m.get(set_as[o])
			m.set(set_as[o], (opts[o] != "0") if cur is bool else float(opts[o]))
	var sp := Match.tipoff_spot(0, 0, role)
	var a := m.athletes[0]
	var hang := m.ball.pos
	var fall := sqrt(2.0 * (hang.y - 3.0) / Ball.GRAVITY)
	# Alone: the others well away.
	for i in range(1, m.athletes.size()):
		m.athletes[i].spawn(-21.0, -15.0 + i * 2.0, Vector3(1, 0, 0))
	a.spawn(sp.x + hang.x, sp.z + hang.z, Vector3(-sp.x, 0, -sp.z).normalized())
	var r := _flat(sp)
	m.phase = Match.Phase.PLAY
	m.ball.tipoff = false
	m.ball.pos = Vector3(18.0, Ball.RADIUS, -19.0)   # out of the way: this is only the run in
	m.ball.vel = Vector3.ZERO
	var t := 0.0
	while t < 5.0:
		var to := Vector3(hang.x - a.pos.x, 0, hang.z - a.pos.z)
		if to.length() < 0.5:
			break
		a.intent.move = to.normalized()
		a.intent.sprint = true
		m.step(DT)
		t += DT
	return "%.1fm %.2f (%.2f)" % [r, t, fall]
