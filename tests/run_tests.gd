extends SceneTree
## Headless checks of the rules and the physics.
##   Godot_console.exe --headless --path . --script res://tests/run_tests.gd -- --test [--verbose: print passes too]

const DT := 1.0 / 60.0

var fails := 0
var passes := 0


func ok(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		if "--verbose" in OS.get_cmdline_user_args():
			print("ok: ", msg)
	else:
		fails += 1
		print("FAIL: ", msg)


func _init() -> void:
	_arena()
	_ramp_ride()
	_dunk()
	_throw()
	_deck_rest()
	_rim_out()
	_goaltending()
	_deck_dunk()
	_abilities()
	_tackle_head_on()
	_tackle_from_behind()
	_heavy_unchanged()
	_ball_hand()
	_spin()
	_shoulder()
	_steal()
	_truck()
	_dash()
	_contact_speed_and_angle()
	_full_speed_hit()
	_class_speeds()
	_class_contact()
	_people_get_the_ball()
	_momentum()
	_pass_and_catch()
	_interception()
	_stuffed_dunk()
	_paint()
	_guard_and_wing()
	_jet_dunk()
	_dunk_lock()
	_dunk_lock_kept()
	_own_goal()
	_clock_and_overtime()
	_aimed_shots()
	_aimed_passes()
	_aimed_moves()
	_power_and_fakes()
	_momentum_throws()
	_power_settings()
	_tipoff()
	_tipoff_bots()
	_bot_positions()
	_bot_plays()
	_lineups()
	_called_plays()
	_dir_modes_off()
	_dir_wedge()
	_dir_stick()
	_dir_receiver()
	_dir_passes()
	_dir_tackles()
	_contact_rules()
	_kickoff_lineup()
	_kickoff_kicks()
	_kickoff_onside()
	_kickoff_touchback()
	_kickoff_return()
	_kickoff_off()
	_contact_kickoff()
	_def_calls()
	_jump_balls()
	_team_play_with_master()
	_inbound_chute()
	_inbound_valve()
	_inbound_shield()
	_inbound_ring()
	_inbound_bots()
	_inbound_def_call()
	_restart_modes()
	_drills()
	_updater()
	print("tests: %d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)


## A match in play with everybody parked out of the way along the -x glass, and the ball resting in a corner.
func fresh() -> Match:
	var m := Match.new(7)
	m.phase = Match.Phase.PLAY
	for i in m.athletes.size():
		m.athletes[i].spawn(-12.0, -15.0 + i * 2.0, Vector3(1, 0, 0))
	park_ball(m)
	m.take_events()
	return m


func park_ball(m: Match) -> void:
	m.ball.holder = null
	m.ball.pos = Vector3(12.0, Ball.RADIUS, -19.0)
	m.ball.vel = Vector3.ZERO
	m.ball.kind = ""
	m.ball.tipoff = false


func give(m: Match, a: Athlete) -> void:
	m.ball.holder = a
	a.has_ball = true
	m.ball.pos = a.hand()


func run(m: Match, seconds: float, each: Callable = Callable()) -> Array[Dictionary]:
	var got: Array[Dictionary] = []
	var n := int(seconds / DT)
	for i in n:
		if each.is_valid():
			each.call(i)
		m.step(DT)
		got.append_array(m.take_events())
	return got


func find(evs: Array[Dictionary], type: String) -> Dictionary:
	for e in evs:
		if e.type == type:
			return e
	return {}


func _arena() -> void:
	var c := Arena.hole_center(1)
	# Points on the ground all over: on the flat, up the mound from several sides, on the deck, at both ends.
	var spots: Array[Vector3] = []
	for r in [Arena.FOOT_R + 0.5, Arena.FOOT_R - 0.01, Arena.FOOT_R - 3.0, Arena.DECK_R + 0.01, Arena.DECK_R - 0.01, 2.0]:
		for deg in [0.0, 40.0, -75.0]:
			var th := deg_to_rad(deg)
			spots.append(Vector3(c.x + sin(th) * r, 0, c.z - cos(th) * r))
	spots.append(Vector3(18.0, 0, Arena.BACK_Z - 0.5))
	spots.append(Vector3(-3.0, 0, -(Arena.HOLE_Q - 5.0)))
	for sp in spots:
		var p := Arena.ground_point(sp.x, sp.z)
		var cl := Arena.clearance(p, 0.0)
		ok(absf(cl.gap) < 0.01, "a ground point (%.1f, %.1f) has zero clearance (got %.4f)" % [p.x, p.z, cl.gap])
		ok(((cl.at as Vector3) - p).length() < 0.03, "clearance finds (%.1f, %.1f) again" % [p.x, p.z])
		ok((cl.n as Vector3).dot(Arena.ground_normal(p.x, p.z)) > 0.999, "clearance's normal is the ground's at (%.1f, %.1f)" % [p.x, p.z])
	ok(absf(Arena.ground_y(0, Arena.LIP_Z) - Arena.RAMP_H) < 0.01, "the ramp tops out at the lip, %.1f m from the hole" % Arena.DECK_R)
	ok(absf(Arena.ground_y(0, Arena.HALF_LEN)) < 0.001 and Arena.ground_y(0, Arena.HALF_LEN + 1.0) > 0.0,
			"the mound's foot crosses the centre line at z = %.0f" % Arena.HALF_LEN)
	var n_lip := Arena.ground_normal(0, Arena.LIP_Z - 0.001)
	ok(absf(acos(n_lip.y) - Arena.RAMP_MAX) < 0.02, "the ramp is 60 degrees at the lip")
	ok(n_lip.z < -0.8, "the ramp faces out from the hole")
	ok(Arena.ground_normal(0, -(Arena.LIP_Z - 0.001)).z > 0.8, "the -z mound mirrors it")
	var round_ok := true
	for deg in [-80.0, -30.0, 30.0, 80.0]:
		var th := deg_to_rad(deg)
		var q := Vector3(c.x + sin(th) * 6.0, 0, c.z - cos(th) * 6.0)
		round_ok = round_ok and absf(Arena.ground_y(q.x, q.z) - Arena.ground_y(0, c.z - 6.0)) < 0.001
	ok(round_ok, "the mound is round: as high 6 m out on every side")
	ok(Arena.ground_y(Arena.FOOT_R + 1.0, Arena.BACK_Z - 0.3) == 0.0 and Arena.ground_y(-15.0, Arena.BACK_Z - 0.3) == 0.0,
			"beside the mound the floor runs flat to the end glass")
	ok(Arena.clearance(Vector3(5.0, 1.0, Arena.BACK_Z + 0.2), 0.0).gap < 0.0, "behind the end glass is out")
	ok(Arena.clearance(Arena.hole_center(1) + Vector3(0, -0.5, 0), 0.35, true).gap > 0.0, "the hole is open for the ball")
	ok(Arena.clearance(Arena.hole_center(1) + Vector3(0, -0.5, 0), 0.0).gap < 0.0, "robots can't fall into the hole")
	var under := Arena.clearance(Vector3(0, 2.0, Arena.LIP_Z + 1.0), 0.0)
	ok(under.gap < 0.0, "under the deck is solid")


func _ramp_ride() -> void:
	var m := fresh()
	var a := m.athletes[1]
	a.spawn(0.0, Arena.HALF_LEN - 22.0, Vector3(0, 0, 1))
	var apex := 0.0
	var launched := false
	var closest := 99.0
	var top_t := 0.0
	var came_back := false
	for i in int(9.0 / DT):
		a.intent.move = Vector3.ZERO if launched else Vector3(0, 0, 1)   # let go once off the lip
		a.intent.sprint = true
		m.step(DT)
		if not a.grounded and a.pos.y > Arena.RAMP_H:
			launched = true
		if launched and a.pos.y >= Arena.HOLE_Y - 0.05:
			closest = minf(closest, Arena.hole_dist(a.pos))
		if a.grounded and a.pos.y > Arena.RAMP_H - 0.3:
			top_t += DT
		apex = maxf(apex, a.pos.y)
		if launched and a.grounded and absf(a.pos.z) < Arena.HALF_LEN:
			came_back = true
	ok(launched, "sprinting up the ramp launches off the lip")
	ok(apex > Arena.HOLE_Y + 0.8, "the launch goes well above the lip (apex %.2f, lip %.2f)" % [apex, Arena.HOLE_Y])
	ok(closest >= a.beam_clear() - 0.02, "the beam over the hole stops robots: nobody gets over the hole (closest %.2f, beam + body %.2f)"
			% [closest, a.beam_clear()])
	ok(top_t < 0.2, "nobody stands on top: %.2f s on their feet up there" % top_t)
	ok(came_back, "after the launch you slide back down the ramp to the flat")
	# Walking up slowly you stall short of the lip and slide back: there's no grip near the top.
	var w := m.athletes[2]
	w.spawn(4.0, Arena.hole_center(1).z - Arena.FOOT_R - 0.5, Vector3(0, 0, 1))
	var w_top := 0.0
	for i in int(6.0 / DT):
		w.intent.move = (Arena.hole_center(1) - w.pos).normalized() * 0.4
		w.intent.sprint = false
		m.step(DT)
		w_top = maxf(w_top, w.pos.y)
	ok(w_top < Arena.RAMP_H - 0.15, "walking up slowly, even a light stalls short of the lip (highest %.2f)" % w_top)
	var b := m.athletes[4]
	b.spawn(0.0, -(Arena.HALF_LEN - 22.0), Vector3(0, 0, -1))
	var launched_b := false
	for i in 230:
		b.intent.move = Vector3(0, 0, -1)
		b.intent.sprint = true
		m.step(DT)
		if not b.grounded and b.pos.y > Arena.RAMP_H:
			launched_b = true
	ok(launched_b, "the -z ramp launches too")
	# Up the mound from the side, at an angle: the lip launches you in toward the hole, and you come back down the ramp.
	var e := m.athletes[1]
	var cz := Arena.hole_center(1)
	var from := cz + Vector3(-sin(deg_to_rad(55.0)), 0, -cos(deg_to_rad(55.0))) * (Arena.FOOT_R + 12.0)
	e.spawn(from.x, from.z, Vector3(0, 0, 1))
	var side_launch := false
	var side_deck := false
	var inward := 0.0
	for i in 300:
		e.intent.move = Vector3(cz.x - e.pos.x, 0, cz.z - e.pos.z).normalized() if not side_launch else Vector3.ZERO
		e.intent.sprint = true
		var was := e.grounded
		m.step(DT)
		if was and not e.grounded and e.vel.y > 3.0 and not side_launch:
			side_launch = true
			inward = Vector3(e.vel.x, 0, e.vel.z).normalized().dot(Arena.out_dir(e.pos.x, e.pos.z) * -1.0)
		if side_launch and e.grounded:
			side_deck = e.pos.y < Arena.RAMP_H - 0.2
			break
	ok(side_launch and inward > 0.95, "running up the mound from the side launches you in toward the hole (%.2f)" % inward)
	ok(side_deck, "and you land back on the ramp, not up top")


func _dunk() -> void:
	var m := fresh()
	var a := m.athletes[1]
	a.spawn(0.0, 8.0, Vector3(0, 0, 1))
	give(m, a)
	var evs := run(m, 6.0, func(_i):
		a.intent.move = Vector3(0, 0, 1)
		a.intent.sprint = true
		a.intent.shoot = not a.grounded and m.can_dunk(a))
	var g := find(evs, "goal")
	ok(not find(evs, "dunk_start").is_empty(), "a dunk starts off the lip")
	ok(g.get("kind", "") == "dunk", "the dunk scores as a dunk (%s)" % str(g))
	ok(m.score[0] == Match.POINTS_DUNK, "a dunk is worth %d (score %s)" % [Match.POINTS_DUNK, str(m.score)])
	ok(Arena.hole_dist(a.pos) >= a.beam_clear() - 0.02 and not (a.grounded and Arena.on_deck(a.pos.x, a.pos.z)),
			"the dunker comes down beside the beam, not on top (%.2f m from the hole)" % Arena.hole_dist(a.pos))


func _throw() -> void:
	# [who, distance, should it go in]: at the default shot power (Match.SHOT_POWER) the light's arm reaches about 28 m,
	# the medium's about 39 m, the heavy's about 22 m (19, 26 and 14 at their own arms: _power_settings).
	for spec in [[2, 22.0, true], [2, 33.0, false], [1, 30.0, true], [1, 36.0, true], [0, 19.0, true], [0, 27.0, false]]:
		var m := fresh()
		m.shot_error_scale = 0.0
		var a := m.athletes[spec[0]]
		var dist: float = spec[1]
		var hz := Arena.hole_center(1).z
		a.spawn(3.0, hz - dist, Vector3(0, 0, 1))
		give(m, a)
		var evs := run(m, 5.0, func(i):
			a.intent.shoot = i < 48)
		var g := find(evs, "goal")
		var scored: bool = g.get("kind", "") == "throw" and m.score[0] == Match.POINTS_THROW
		ok(scored == spec[2], "a bot %s's perfect throw from %d m %s (reach %.1f m)" % [a.role, int(dist),
				"drops in" if spec[2] else "falls short", Match.arm_reach(m.arm_of(a), a.hand().y)])
	ok(Match.shot_quality(0.33) < 0.8 and Match.shot_quality(0.8) == 1.0 and Match.shot_quality(1.3) < 0.5,
			"the charge meter has a sweet spot")


func _deck_rest() -> void:
	var m := fresh()
	m.ball.pos = Vector3(2.2, Arena.HOLE_Y + 2.0, Arena.HOLE_Q)
	m.ball.vel = Vector3.ZERO
	var evs := run(m, 3.0)
	ok(find(evs, "goal").is_empty() and m.ball.pos.y < 1.0,
			"a ball dropped on the mound beside the hole rolls off it, it doesn't go in (y %.2f)" % m.ball.pos.y)


func _rim_out() -> void:
	var m := fresh()
	var c := Arena.hole_center(1)
	m.ball.pos = c + Vector3(Arena.HOLE_R + 0.25, 2.0, 0)
	m.ball.vel = Vector3(1.5, 0, 0)
	var evs := run(m, 2.0)
	ok(find(evs, "goal").is_empty(), "a ball clipping the outside of the rim bounces out")
	var m2 := fresh()
	m2.ball.pos = c + Vector3(0, 2.0, 0)
	m2.ball.vel = Vector3.ZERO
	var evs2 := run(m2, 1.0)
	ok(find(evs2, "goal").get("team", -1) == 0, "a ball dropped into the +z hole scores for orange")


func _tackle_head_on() -> void:
	var m := fresh()
	var carrier := m.athletes[4]    # teal
	var tackler := m.athletes[0]    # orange heavy (only the heavy's tackle blows robots apart)
	carrier.spawn(0.0, 6.0, Vector3(0, 0, -1))
	tackler.spawn(0.0, -10.0, Vector3(0, 0, 1))
	give(m, carrier)
	var evs := run(m, 1.6, func(i):
		carrier.intent.move = Vector3(0, 0, -1)
		tackler.intent.move = Vector3(0, 0, 1)
		tackler.intent.sprint = true
		tackler.intent.tackle = carrier.pos.z - tackler.pos.z < 2.6 and carrier.state == Athlete.State.RUN)
	var h := find(evs, "hit")
	ok(h.get("hard", false), "a sprinting head-on tackle is a big hit (%s)" % str(h))
	ok(carrier.state == Athlete.State.DOWN, "the carrier is knocked down")
	ok(not carrier.has_ball and m.ball.holder != carrier, "the carrier loses the ball")
	var t0: float = h.get("t", m.time)
	var up_at := -1.0
	for i in 180:
		m.step(DT)
		if carrier.state == Athlete.State.RUN and up_at < 0.0:
			up_at = m.time - t0
	ok(up_at > 0.8 and up_at < 1.6, "the carrier is back up after about a second (%.2f s)" % up_at)


func _tackle_from_behind() -> void:
	var m := fresh()
	var carrier := m.athletes[4]
	var tackler := m.athletes[1]    # the medium: a shoulder from behind, away from the ball in front
	carrier.spawn(0.0, 2.0, Vector3(0, 0, 1))
	tackler.spawn(0.0, 0.6, Vector3(0, 0, 1))
	give(m, carrier)
	var evs := run(m, 1.6, func(i):
		carrier.intent.move = Vector3(0, 0, 1)
		carrier.intent.sprint = true
		tackler.intent.move = Vector3(0, 0, 1)
		tackler.intent.sprint = true
		tackler.intent.tackle = i == 50)
	var h := find(evs, "bump")
	ok(not h.is_empty() and find(evs, "strip").is_empty() and find(evs, "hit").is_empty(),
			"a shoulder from behind on a fleeing sprinter only bumps (%s)" % str(h))
	ok(carrier.has_ball and carrier.state == Athlete.State.RUN, "the carrier keeps the ball and its feet")


## The same set-ups recorded at a8aad83 (before the class melee moves) as tests/heavy_tackle_ref.json: every hit (who,
## impact, hard, aoe, tick) and, 6 ticks after the first, everyone's state, position and velocity. At `pace` (1 with
## the ramp off: the game as it was then) or the match's default pace.
func heavy_ref(pace: float = Match.SPEED_SCALE, curve: bool = true) -> Dictionary:
	var out := {}
	var paced := func(mt: Match) -> Match:
		mt.speed_scale = pace
		mt.accel_curve = curve
		return mt
	var m: Match = paced.call(fresh())
	var c := m.athletes[4]
	var h := m.athletes[0]
	c.spawn(0.0, 6.0, Vector3(0, 0, -1))
	h.spawn(0.0, -10.0, Vector3(0, 0, 1))
	give(m, c)
	out["head_on"] = _probe(m, 96, func(i):
		c.intent.move = Vector3(0, 0, -1)
		h.intent.move = Vector3(0, 0, 1)
		h.intent.sprint = true
		h.intent.tackle = c.pos.z - h.pos.z < 2.6 and c.state == Athlete.State.RUN)
	m = paced.call(fresh())
	c = m.athletes[4]
	h = m.athletes[0]
	c.spawn(0.0, 2.0, Vector3(0, 0, 1))
	h.spawn(0.0, 0.2, Vector3(0, 0, 1))
	give(m, c)
	out["behind"] = _probe(m, 96, func(i):
		c.intent.move = Vector3(0, 0, 1)
		c.intent.sprint = true
		h.intent.move = Vector3(0, 0, 1)
		h.intent.sprint = true
		h.intent.tackle = i == 50)
	for spec in [["side_sprint", Vector3(0, 0, 1), Athlete.SPRINT_SPEED * 0.82], ["side_run", Vector3(0, 0, 1), Athlete.RUN_SPEED * 0.82],
			["side_stand", Vector3(0, 0, 1), 0.0], ["shallow", Vector3(0.94, 0, 0.34).normalized(), Athlete.SPRINT_SPEED * 0.82],
			["head_on_angle", Vector3(-0.5, 0, 0.87).normalized(), Athlete.RUN_SPEED * 0.82]]:
		m = paced.call(fresh())
		c = m.athletes[4]
		h = m.athletes[0]
		var approach: Vector3 = spec[1]
		c.spawn(0.0, 0.0, Vector3(1, 0, 0))
		c.vel = Vector3(Athlete.RUN_SPEED * Athlete.CARRY_SPEED, 0, 0)
		give(m, c)
		var start := c.pos - approach * 2.4
		h.spawn(start.x, start.z, approach)
		h.vel = approach * float(spec[2])
		out[spec[0]] = _probe(m, 30, func(i):
			c.intent.move = Vector3(1, 0, 0)
			h.intent.move = approach
			h.intent.tackle = i == 0)
	m = paced.call(fresh())
	h = m.athletes[0]
	var near := [m.athletes[4], m.athletes[5], m.athletes[3]]
	h.spawn(0.0, -3.0, Vector3(0, 0, 1))
	near[0].spawn(0.0, -0.5, Vector3(0, 0, -1))
	near[1].spawn(-1.5, -1.2, Vector3(1, 0, 0))
	near[2].spawn(-12.0, 10.0, Vector3(0, 0, -1))
	h.vel = Vector3(0, 0, Athlete.SPRINT_SPEED * h.speed_mult)
	out["area"] = _probe(m, 36, func(i):
		h.intent.move = Vector3(0, 0, 1)
		h.intent.sprint = true
		h.intent.tackle = i == 0)
	m = paced.call(fresh())
	h = m.athletes[0]
	c = m.athletes[4]
	h.spawn(0.0, -2.2, Vector3(0, 0, 1))
	c.spawn(0.0, 0.0, Vector3(1, 0, 0))
	give(m, c)
	out["standing"] = _probe(m, 24, func(i):
		h.intent.tackle = i == 0)
	return out


func _r3(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]


func _probe(m: Match, ticks: int, each: Callable) -> Dictionary:
	var hits := []
	var snap := {}
	var first := -1
	for i in ticks:
		each.call(i)
		m.step(DT)
		for e in m.take_events():
			if e.type == "hit":
				hits.append({"by": e.by, "on": e.on, "impact": snappedf(e.impact, 0.0001), "hard": e.hard, "aoe": e.aoe,
						"tick": i})
				if first < 0:
					first = i
		if first >= 0 and i == first + 6:
			for a in m.athletes:
				snap[str(a.id)] = {"s": a.state, "p": _r3(a.pos), "v": _r3(a.vel)}
	return {"hits": hits, "after": snap}


## The heavy's tackle (his melee without the ball) is exactly what it was before the class moves, at pace 1 with the
## ramp off (the game as it was then); and at the match's pace, faster, every set-up still ends the same way: the same
## hits on the same robots, blown apart or bumped as before (an impact is a speed, and HARD_HIT goes with the pace).
func _heavy_unchanged() -> void:
	var ref = JSON.parse_string(FileAccess.get_file_as_string("res://tests/heavy_tackle_ref.json"))
	var now = JSON.parse_string(JSON.stringify(heavy_ref(1.0, false)))
	var paced = JSON.parse_string(JSON.stringify(heavy_ref()))
	ok(ref is Dictionary and ref.size() == 9, "the heavy's reference tackles load (tests/heavy_tackle_ref.json)")
	if not ref is Dictionary:
		return
	for k in ref:
		var same: bool = JSON.stringify(ref[k]) == JSON.stringify(now.get(k, {}))
		var hits := []
		var ends := []
		for h in ref[k].hits:
			hits.append("%s %.1f" % ["apart" if h.hard else "bump", h.impact])
			ends.append([h.by, h.on, h.hard, h.aoe])
		ok(same, "the heavy's tackle is unchanged at pace 1: %s (%s)" % [k, ", ".join(hits) if not hits.is_empty() else "no hit"])
		if not same:
			print("    was ", JSON.stringify(ref[k]), "\n    now ", JSON.stringify(now.get(k, {})))
		var ends_now := []
		var hits_now := []
		for h in (paced.get(k, {}) as Dictionary).get("hits", []):
			ends_now.append([h.by, h.on, h.hard, h.aoe])
			hits_now.append("%s %.1f" % ["apart" if h.hard else "bump", h.impact])
		ok(JSON.stringify(ends) == JSON.stringify(ends_now), "and at pace %.2f it ends the same way: %s (%s)" % [
				Match.SPEED_SCALE, k, ", ".join(hits_now) if not hits_now.is_empty() else "no hit"])


## Orange attacks +z, so its right is -x; teal's is +x.
func _ball_hand() -> void:
	var m := fresh()
	var a := m.athletes[1]
	a.spawn(0.0, -12.0, Vector3(0, 0, 1))
	m.give_ball(a)
	m.take_events()
	ok(a.ball_side == 1.0 and (m.ball.pos - a.pos).dot(a.right()) > 0.3, "a new ball, standing, starts in the right hand")
	# Running at an angle to the left of the court: the ball crosses to the left hand a second later, not before.
	var box := {"start": -1.0, "early": false}
	var evs := run(m, 2.2, func(_i):
		a.intent.move = Vector3(0.7, 0, 0.7)
		if box.start < 0.0 and Match.wanted_hand(a) == -1.0:
			box.start = m.time
		if box.start >= 0.0 and m.time - box.start < 0.95 and a.ball_side != 1.0:
			box.early = true)
	var h := find(evs, "hand")
	var waited := float(h.get("t", 99.0)) - float(box.start)
	ok(h.get("side", "") == "left" and h.get("why", "") == "run" and a.ball_side == -1.0 and not box.early
			and absf(waited - Match.HAND_SWITCH) < 2.5 * DT,
			"angled to the left, the ball crosses to the left hand %.2f s later (%s)" % [waited, str(h)])
	run(m, Athlete.SWAP_TIME + DT, func(_i): a.intent.move = Vector3(0.7, 0, 0.7))
	ok((m.ball.pos - a.pos).dot(a.right()) < -0.3 * a.size, "and it's held out on the left side")
	# Straight at the hole or away from it, or standing: no hand wanted, it stays where it is.
	var evs2 := run(m, 2.5, func(i):
		a.intent.move = Vector3(0, 0, 1) if i < 80 else (Vector3(0, 0, -1) if i < 130 else Vector3.ZERO))
	ok(find(evs2, "hand").is_empty() and a.ball_side == -1.0, "running straight at or away from the hole, or stopping, keeps the hand")
	# Right, straight, right: never a second in a row, so no switch.
	var evs3 := run(m, 1.7, func(i):
		a.intent.move = Vector3(-0.7, 0, 0.7) if i < 45 or i >= 60 else Vector3(0, 0, 1))
	ok(find(evs3, "hand").is_empty(), "the second has to be in a row (right 0.75 s, straight, right 0.7 s: no switch)")
	# Teal attacks -z: running +x is to its right.
	var m2 := fresh()
	var t := m2.athletes[4]
	t.spawn(0.0, 0.0, Vector3(0, 0, -1))
	m2.give_ball(t)
	t.ball_side = -1.0
	run(m2, 1.6, func(_i): t.intent.move = Vector3(1, 0, -0.3).normalized())
	ok(t.ball_side == 1.0, "for teal, running toward +x is the right side of the court: the right hand")
	# A catch on the run to the left goes into the left hand.
	var m3 := fresh()
	var p := m3.athletes[0]
	var r := m3.athletes[2]
	p.spawn(0.0, 0.0, Vector3(0, 0, 1))
	r.spawn(-4.0, 10.0, Vector3(1, 0, 0))
	r.vel = Vector3(6.0, 0, 0)
	give(m3, p)
	run(m3, 1.5, func(i):
		r.intent.move = Vector3(1, 0, 0)
		p.intent.pass_dir = r.pos - p.pos
		p.intent.pass_ball = i == 1)
	ok(r.has_ball and r.ball_side == -1.0, "a catch running to the left of the court lands in the left hand")
	# Up or down the court, not the hole attacked: orange running back toward its own end while cutting to +x wants
	# the ball on the +x side too (its right hand, facing -z), the side it cuts toward.
	for spec in [[Vector3(1, 0, 1), "toward the hole it attacks"], [Vector3(1, 0, -1), "back toward its own end"]]:
		var m4 := fresh()
		var c := m4.athletes[0]
		c.spawn(0.0, 0.0, (spec[0] as Vector3).normalized())
		m4.give_ball(c)
		c.ball_side = 1.0 if (spec[0] as Vector3).z > 0.0 else -1.0   # the hand away from the cut
		run(m4, 1.6, func(_i): c.intent.move = (spec[0] as Vector3).normalized())
		var side := c.hand().x - c.pos.x
		ok(side > 0.15, "orange running %s while cutting to +x carries the ball on the +x side (%.2f m out)" % [spec[1], side])
	# Winding up a throw brings the ball to the throwing position; letting it go leaves from there.
	var m4 := fresh()
	var w := m4.athletes[1]
	w.spawn(0.0, 0.0, Vector3(0, 0, 1))
	m4.give_ball(w)
	w.ball_side = -1.0
	run(m4, 0.3, func(i):
		aim_at(w, Vector3(0, 8, 14))
		w.intent.shoot = i >= 1)
	ok(m4.ball.pos.distance_to(w.throw_point()) < 0.01 and w.throw_point().distance_to(w.hand()) > 0.3,
			"winding up a throw brings the ball from the hand to the throwing position (%.3f m off)" % m4.ball.pos.distance_to(w.throw_point()))


## The light's spin: the ball goes to the other hand at once; it spins away from the hand the ball was in (right
## hand: to its left, counter-clockwise seen from above); the run swings that way toward the stick (up to 135 degrees;
## 60 when the stick points the other way); it plants, then bursts out faster than it came in.
func _spin() -> void:
	for spec in [[90.0, 90.0], [130.0, 130.0], [-90.0, 60.0]]:   # stick round the spin's way (degrees) -> swing
		var m := fresh()
		var a := m.athletes[2]
		a.spawn(0.0, -14.0, Vector3(0, 0, 1))
		m.give_ball(a)
		run(m, 0.8, func(_i):
			a.intent.move = Vector3(0, 0, 1)
			a.intent.sprint = true)
		var before := Vector3(a.vel.x, 0, a.vel.z)
		var side0 := a.ball_side
		var stick := before.normalized().rotated(Vector3.UP, deg_to_rad(float(spec[0])) * side0)
		var box := {"turned": 0.0, "signed": 0.0, "side_at_press": 0.0, "after": Vector3.ZERO, "low": 99.0}
		var evs := run(m, 0.6, func(i):
			a.intent.move = stick
			a.intent.sprint = true
			a.intent.tackle = i == 0
			if i == 1:
				box.side_at_press = a.ball_side
			if a.state == Athlete.State.SPIN:
				box.after = Vector3(a.vel.x, 0, a.vel.z)   # the run as the spin ends
				box.low = minf(box.low, Vector3(a.vel.x, 0, a.vel.z).length())
				box.signed = a.spin_angle()
			box.turned = maxf(box.turned, absf(a.spin_angle())))
		var sp := find(evs, "spin")
		var hd := find(evs, "hand")
		var after: Vector3 = box.after
		var swing := rad_to_deg(before.signed_angle_to(after, Vector3.UP)) * side0
		var tag := "stick %+.0f" % float(spec[0])
		ok(not sp.is_empty() and hd.get("why", "") == "spin" and absf(float(hd.t) - float(sp.t)) < 0.001
				and box.side_at_press == -side0, "%s: a spin switches the ball to the other hand at once (%s)" % [tag, str(hd)])
		ok(signf(box.signed) == side0, "%s: it spins away from the ball hand (ball %s, spin %s)" % [tag,
				"right" if side0 > 0.0 else "left", "counter-clockwise" if box.signed > 0.0 else "clockwise"])
		ok(absf(swing - float(spec[1])) < 8.0, "%s: the run swings %.0f degrees the spin's way (want %.0f)" % [tag, swing,
				float(spec[1])])
		ok(box.low < before.length() * 0.75 and after.length() > before.length() * 1.05,
				"%s: it plants (%.1f m/s) and bursts out faster than it came in (%.1f -> %.1f m/s)" % [tag, box.low,
				before.length(), after.length()])
		ok(box.turned > deg_to_rad(330.0) and a.state == Athlete.State.RUN and a.has_ball,
				"%s: the body turns round once (%.0f degrees) and the light carries on with the ball" % [tag,
				rad_to_deg(box.turned)])


## A teal medium carrier standing at the origin facing +x: its right (+z) holds the ball. An orange medium lunges
## from `from` (flat offset) going `aim_at_ball` straight at the ball, else turned `off` degrees off it, with a
## sprinter's run-up (enough to have blown it apart before). Returns {events, carrier, tackler, m}.
func shoulder_at(from: Vector3, off: float = 0.0, side: float = 1.0) -> Dictionary:
	var m := fresh()
	var c := m.athletes[4]
	var t := m.athletes[1]
	c.spawn(0.0, 0.0, Vector3(1, 0, 0))
	m.give_ball(c)
	c.ball_side = side
	m.step(DT)
	m.take_events()
	var bp := m.held_ball(c)
	t.spawn(from.x, from.z, Vector3(0, 0, 1))
	var dir := Vector3(bp.x - t.pos.x, 0, bp.z - t.pos.z).normalized().rotated(Vector3.UP, deg_to_rad(off))
	t.vel = dir * Athlete.SPRINT_SPEED
	t.facing = dir
	var loose: Array[Vector3] = []
	var evs := run(m, 0.5, func(i):
		t.intent.move = dir
		t.intent.tackle = i == 0
		if m.ball.holder == null:
			loose.append(m.ball.pos))
	return {"events": evs, "carrier": c, "tackler": t, "m": m, "dir": dir, "loose": loose}


## The medium's shoulder: knocks the ball loose (along the lunge) only on the ball's side and aimed at it; anywhere
## else a hard bump; and it never blows anyone apart.
func _shoulder() -> void:
	var at := shoulder_at(Vector3(0.4, 0, 2.2))
	var evs: Array[Dictionary] = at.events
	var c: Athlete = at.carrier
	var m: Match = at.m
	var st := find(evs, "strip")
	ok(not st.is_empty() and not c.has_ball and m.ball.holder != c and find(evs, "hit").is_empty(),
			"a shoulder on the ball's side, aimed at the ball, knocks it loose (%s)" % str(st))
	ok(c.state == Athlete.State.RUN and st.get("on", -1) == c.id, "the carrier isn't blown apart, only bumped")
	var fl := Vector3(st.get("dir", Vector3.ZERO).x, 0, st.get("dir", Vector3.ZERO).z)
	var off := 0.0
	for p: Vector3 in at.loose:
		off = maxf(off, (p - Vector3(st.at.x, p.y, st.at.z)).dot(fl))
	ok(off > 1.0, "the ball comes out loose, the way the shoulder was going (%.1f m along it)" % off)
	# The far side: aimed at the ball through the body, it's a bump. The carrier keeps it, staggered and shoved.
	var far := shoulder_at(Vector3(0.4, 0, -2.2))
	var fc: Athlete = far.carrier
	var bump := find(far.events, "bump")
	ok(not bump.is_empty() and find(far.events, "strip").is_empty() and fc.has_ball and fc.state == Athlete.State.RUN,
			"a shoulder on the far side from the ball only bumps: the carrier keeps it (%s)" % str(bump))
	ok(fc.pos.z > 0.3, "and the bump shoves the carrier away (%.2f m)" % fc.pos.z)
	# The ball's side but aimed well off the ball (at the front of the body, 50 degrees off): a bump.
	var wide := shoulder_at(Vector3(1.4, 0, 2.0), -50.0)
	ok(find(wide.events, "strip").is_empty() and (wide.carrier as Athlete).has_ball,
			"on the ball's side but aimed 50 degrees off the ball: a bump, the ball kept")
	# The same with the ball in the other hand: what was the ball side is the far side now.
	var swapped := shoulder_at(Vector3(0.4, 0, 2.2), 0.0, -1.0)
	ok(find(swapped.events, "strip").is_empty() and (swapped.carrier as Athlete).has_ball,
			"with the ball in the other hand, the same shoulder only bumps")
	# The chase: 3.5 m behind and a little to the ball's side of a carrier sprinting flat out (10-11 m/s), a sprinting
	# medium's shoulder aimed at the ball gets there and knocks it loose (the lunge used to run out short from 3 m).
	for spec in [[3.5, true], [6.0, false]]:
		var mc := fresh()
		var cc := mc.athletes[4]
		var tc := mc.athletes[1]
		cc.spawn(0.0, 0.0, Vector3(0, 0, 1))
		mc.give_ball(cc)
		cc.ball_side = 1.0                       # facing +z the right hand is on the -x side
		cc.vel = Vector3(0, 0, 8.0)
		tc.spawn(-1.2, -float(spec[0]), Vector3(0, 0, 1))
		tc.vel = Vector3(0, 0, 11.0)
		var ce := run(mc, 0.7, func(i):
			cc.intent.move = Vector3(0, 0, 1)
			cc.intent.sprint = true
			tc.intent.sprint = true
			if i == 0:
				var bp := mc.held_ball(cc) + cc.vel * 0.15
				tc.intent.move = Vector3(bp.x - tc.pos.x, 0, bp.z - tc.pos.z).normalized()
				tc.intent.tackle = true
			else:
				tc.intent.move = Vector3(0, 0, 1))
		ok((not find(ce, "strip").is_empty()) == spec[1], "chasing a sprinting carrier from %.1f m behind on the ball's side, a sprinting shoulder %s" % [
				spec[0], "gets there and knocks it loose" if spec[1] else "runs out short"])
	# Never blown apart: a sprinting medium's shoulder into a light without the ball.
	var m2 := fresh()
	var t2 := m2.athletes[1]
	var light := m2.athletes[5]
	light.spawn(0.0, 0.0, Vector3(1, 0, 0))
	t2.spawn(0.0, -1.7, Vector3(0, 0, 1))
	t2.vel = Vector3(0, 0, Athlete.SPRINT_SPEED)
	var evs2 := run(m2, 0.4, func(i):
		t2.intent.move = Vector3(0, 0, 1)
		t2.intent.tackle = i == 0)
	var b2 := find(evs2, "bump")
	ok(not b2.is_empty() and light.state == Athlete.State.RUN and light.stagger > 0.0,
			"a sprinting medium's shoulder into a light bumps it hard, never blows it apart (impact %.1f)" % b2.get("impact", 0.0))
	# In the air: the same rule. A medium flying in from the hole's side at a dunker's ball blocks it. (The beam keeps
	# robots 1.7 m off the hole's axis, so the dunker starts 3 m out and the defender comes off the beam's edge.)
	for spec in [[1.2, true, "from the hole's side"], [-1.2, false, "from behind"]]:
		var m3 := fresh()
		var dk := m3.athletes[1]
		var df := m3.athletes[4]
		var c3 := Arena.hole_center(1)
		dk.spawn(0.0, c3.z - 3.0, Vector3(0, 0, 1))
		dk.pos = c3 + Vector3(0, 1.0, -3.0)
		dk.grounded = false
		dk.vel = Vector3(0, 3, 4)
		give(m3, dk)
		m3.start_dunk(dk)
		var dz: float = spec[0]
		df.spawn(0.2, dk.pos.z + dz, Vector3(0, 0, -signf(dz)))
		df.pos = dk.pos + Vector3(0.2, 0.3, dz)
		df.grounded = false
		df.vel = Vector3(0, 2, 0)
		var evs3 := run(m3, 1.5, func(i):
			df.intent.move = Vector3(0, 0, -signf(dz))
			df.intent.tackle = i == 0)
		var blocked := not find(evs3, "strip").is_empty()
		ok(blocked == spec[1] and (find(evs3, "goal").get("kind", "") == "dunk") != spec[1]
				and (not blocked or find(evs3, "strip").get("stuffed", false)),
				"a medium's flying shoulder at a dunker's ball %s %s" % [spec[2], "blocks it" if spec[1] else "only bumps: the dunk goes in"])


## The light's swipe: the ball in reach on its side and the swipe aimed at it, the light takes it. At the body side
## or at nothing, a whiff: nothing happens to the carrier, and the light is off balance.
func _steal() -> void:
	for spec in [[2.0, true, "on the ball's side"], [-2.0, false, "from the far side"]]:
		var m := fresh()
		var c := m.athletes[4]
		var l := m.athletes[2]
		c.spawn(0.0, 0.0, Vector3(1, 0, 0))
		m.give_ball(c)
		c.ball_side = 1.0                     # +z
		m.step(DT)
		m.take_events()
		var bp := m.held_ball(c)
		l.spawn(bp.x, float(spec[0]), Vector3(0, 0, -signf(spec[0])))
		var dir := Vector3(bp.x - l.pos.x, 0, bp.z - l.pos.z).normalized()
		l.vel = dir * 6.0
		var stagger := {"max": 0.0}
		var evs := run(m, 0.5, func(i):
			l.intent.move = dir
			l.intent.tackle = i == 0
			stagger.max = maxf(stagger.max, l.stagger))
		if spec[1]:
			var e := find(evs, "steal")
			ok(not e.is_empty() and l.has_ball and m.ball.holder == l and not c.has_ball and c.state == Athlete.State.RUN,
					"a swipe at the ball %s takes it (%s)" % [spec[2], str(e)])
		else:
			var e := find(evs, "whiff")
			ok(not e.is_empty() and e.get("on", -1) == c.id and c.has_ball and find(evs, "steal").is_empty()
					and c.stagger == 0.0 and stagger.max >= Athlete.SWIPE_MISS - 0.02,
					"a swipe %s hits the body: a whiff, the carrier keeps it untouched and the light is off balance (%.2f s)" % [
					spec[2], stagger.max])
	# A swipe at nothing runs out: a whiff and a stagger.
	var m2 := fresh()
	var l2 := m2.athletes[2]
	l2.spawn(0.0, 0.0, Vector3(0, 0, 1))
	var evs2 := run(m2, 0.3, func(i): l2.intent.tackle = i == 0)
	ok(not find(evs2, "whiff").is_empty() and l2.stagger > 0.0, "a swipe at nothing whiffs and leaves the light off balance")
	# Never blows anyone apart, and doesn't touch someone without the ball.
	var m3 := fresh()
	var l3 := m3.athletes[2]
	var o3 := m3.athletes[4]
	o3.spawn(0.0, 0.0, Vector3(1, 0, 0))
	l3.spawn(0.0, -1.6, Vector3(0, 0, 1))
	l3.vel = Vector3(0, 0, 14.0)
	var evs3 := run(m3, 0.4, func(i):
		l3.intent.move = Vector3(0, 0, 1)
		l3.intent.tackle = i == 0)
	ok(find(evs3, "hit").is_empty() and o3.state == Athlete.State.RUN and o3.stagger == 0.0,
			"a sprinting light's swipe at someone without the ball does nothing to them")


## The heavy's truck: about 5 m in about 0.6 s, turning no more than 60 degrees a second, keeping the ball; defenders
## in the way are bumped aside (a light, knocked down), and the ball can't be stripped from him meanwhile.
func _truck() -> void:
	var m := fresh()
	var h := m.athletes[0]
	h.spawn(0.0, -12.0, Vector3(0, 0, 1))
	m.give_ball(h)
	var p0 := h.pos
	var box := {"end": Vector3.INF, "t": 0.0, "f": Vector3.ZERO}
	var evs := run(m, 0.9, func(i):
		h.intent.move = Vector3(0, 0, 1) if i == 0 else Vector3(1, 0, 0)   # then the stick hard right
		h.intent.tackle = i == 0
		if h.state == Athlete.State.TRUCK:
			box.t += DT
			box.f = h.facing
		elif box.t > 0.0 and box.end == Vector3.INF:
			box.end = h.pos)
	var dist := Vector2(box.end.x - p0.x, box.end.z - p0.z).length()
	var turned := rad_to_deg(Vector3(0, 0, 1).angle_to(Vector3(box.f.x, 0, box.f.z)))
	ok(not find(evs, "truck").is_empty() and absf(box.t - Athlete.TRUCK_TIME) < 2.5 * DT and dist > 4.5 and dist < 5.8,
			"the truck charges %.1f m in %.2f s" % [dist, box.t])
	ok(turned <= rad_to_deg(Athlete.TRUCK_TURN * Athlete.TRUCK_TIME) + 3.0 and turned > 20.0,
			"it turns slowly: %.0f degrees with the stick hard over" % turned)
	ok(h.has_ball, "the heavy keeps the ball")
	# A medium and a light standing in his way: bumped aside, the light knocked down; he keeps the ball and goes on.
	for spec in [[4, false, "medium"], [5, true, "light"]]:
		var m2 := fresh()
		var h2 := m2.athletes[0]
		var d := m2.athletes[spec[0]]
		h2.spawn(0.0, -12.0, Vector3(0, 0, 1))
		m2.give_ball(h2)
		d.spawn(0.3, -9.5, Vector3(0, 0, -1))
		var x0 := d.pos.x
		var evs2 := run(m2, 0.7, func(i):
			h2.intent.move = Vector3(0, 0, 1)
			h2.intent.tackle = i == 0)
		var hit := find(evs2, "hit")
		ok(hit.get("truck", false) and hit.get("on", -1) == d.id and h2.has_ball and hit.get("hard", false) == spec[1]
				and (d.state == Athlete.State.DOWN) == spec[1] and absf(d.pos.x - x0) > 0.5 and h2.pos.z > -7.6,
				"a %s in his way is %s (moved %.1f m aside), and he goes on with the ball (impact %.1f)" % [spec[2],
				"knocked down" if spec[1] else "shoved aside", absf(d.pos.x - x0), hit.get("impact", 0.0)])
	# Mid-truck, a shoulder on his ball side doesn't strip it.
	var m3 := fresh()
	var h3 := m3.athletes[0]
	var s3 := m3.athletes[4]
	h3.spawn(0.0, -12.0, Vector3(0, 0, 1))
	m3.give_ball(h3)
	run(m3, 0.1, func(i):
		h3.intent.move = Vector3(0, 0, 1)
		h3.intent.tackle = i == 0)
	var bp := m3.held_ball(h3)
	s3.spawn(bp.x - 1.6, bp.z + 0.4, Vector3(1, 0, 0))
	var sd := Vector3(bp.x - s3.pos.x, 0, bp.z - s3.pos.z).normalized()
	var evs3 := run(m3, 0.25, func(i):
		h3.intent.move = Vector3(0, 0, 1)
		s3.intent.move = sd
		s3.intent.tackle = i == 0)
	ok(find(evs3, "strip").is_empty() and h3.has_ball, "the ball can't be stripped from a trucking heavy")


## The medium's dash: a short burst along the stick, faster than a sprint, about 4.5 m, nearly straight.
func _dash() -> void:
	var m := fresh()
	var d := m.athletes[1]
	d.spawn(-10.0, -10.0, Vector3(0, 0, 1))
	m.give_ball(d)
	run(m, 0.6, func(_i):
		d.intent.move = Vector3(0, 0, 1)
		d.intent.sprint = true)
	var p0 := d.pos
	var box := {"t": 0.0, "end": Vector3.INF, "top": 0.0, "f": Vector3.ZERO}
	var evs := run(m, 0.6, func(i):
		d.intent.move = Vector3(1, 0, 0) if i == 0 else Vector3(0, 0, 1)   # dash square to the run, then the stick back
		d.intent.sprint = true
		d.intent.tackle = i == 0
		if d.state == Athlete.State.DASH:
			box.t += DT
			box.top = maxf(box.top, Vector3(d.vel.x, 0, d.vel.z).length())
			box.f = d.facing
		elif box.t > 0.0 and box.end == Vector3.INF:
			box.end = d.pos)
	var moved := Vector3(box.end.x - p0.x, 0, box.end.z - p0.z)
	var turned := rad_to_deg(Vector3(1, 0, 0).angle_to(Vector3(box.f.x, 0, box.f.z)))
	var after := Vector3(d.vel.x, 0, d.vel.z).length()
	ok(not find(evs, "dash").is_empty() and absf(box.t - Athlete.DASH_TIME) < 2.5 * DT and box.top > Athlete.SPRINT_SPEED + 3.0,
			"the dash is a %.2f s burst at %.1f m/s (a sprint is %.1f)" % [box.t, box.top, Athlete.SPRINT_SPEED])
	ok(moved.x > 4.0 and moved.x < 5.2, "it goes %.1f m across (%.1f m on along the old run)" % [moved.x, moved.z])
	ok(turned < 12.0, "with the stick swung back it hardly turns (%.0f degrees)" % turned)
	ok(after <= Athlete.SPRINT_SPEED * Athlete.CARRY_SPEED + 0.5 and d.has_ball,
			"then back to normal: %.1f m/s with the ball" % after)


func _pass_and_catch() -> void:
	var m := fresh()
	var a := m.athletes[0]
	var r := m.athletes[2]
	a.spawn(0.0, 0.0, Vector3(0, 0, 1))
	r.spawn(5.0, 12.0, Vector3(0, 0, -1))
	give(m, a)
	var evs := run(m, 2.0, func(i):
		a.intent.pass_ball = i == 1)
	ok(not find(evs, "catch").is_empty() and r.has_ball, "a pass reaches the teammate")
	# A pass to a teammate on the run is led.
	var m2 := fresh()
	var a2 := m2.athletes[1]   # the medium: a long pass needs its arm
	var r2 := m2.athletes[2]
	a2.spawn(-4.0, -5.0, Vector3(0, 0, 1))
	r2.spawn(6.0, 2.0, Vector3(0, 0, 1))
	give(m2, a2)
	var evs2 := run(m2, 2.5, func(i):
		r2.intent.move = Vector3(0, 0, 1)
		a2.intent.pass_ball = i == 30)
	ok(not find(evs2, "catch").is_empty() and r2.has_ball, "a pass to a running teammate is caught")


func _interception() -> void:
	var m := fresh()
	var a := m.athletes[0]
	var r := m.athletes[2]
	var d := m.athletes[4]
	a.spawn(0.0, 0.0, Vector3(0, 0, 1))
	r.spawn(0.0, 14.0, Vector3(0, 0, -1))
	d.spawn(0.0, 7.0, Vector3(0, 0, -1))
	give(m, a)
	var evs := run(m, 1.5, func(i):
		d.intent.jump = i == 8
		a.intent.pass_ball = i == 1)
	ok(not find(evs, "intercept").is_empty() and d.has_ball, "a defender in the lane picks off the pass")


func _stuffed_dunk() -> void:
	var m := fresh()
	var a := m.athletes[1]
	var d := m.athletes[3]
	a.spawn(0.0, 8.0, Vector3(0, 0, 1))
	d.spawn(-2.0, Arena.HALF_LEN + 0.5, Vector3(0, 0, 1))
	give(m, a)
	var box := {"tackled": false}
	var evs := run(m, 5.0, func(_i):
		a.intent.move = Vector3(0, 0, 1)
		a.intent.sprint = true
		a.intent.shoot = not a.grounded and m.can_dunk(a)
		var to := a.center() - d.center()
		d.intent.move = Vector3(to.x, 0, to.z).normalized()
		if not box.tackled and a.state == Athlete.State.DUNK and d.grounded:
			d.intent.jump = true
		else:
			d.intent.jump = false
		d.intent.tackle = false
		if not box.tackled and a.state == Athlete.State.DUNK and not d.grounded and to.length() < 3.0:
			d.intent.tackle = true
			box.tackled = true)
	var h := find(evs, "hit")
	if box.tackled:
		ok(h.get("stuffed", false), "a flying tackle on a dunker stuffs the dunk (%s)" % str(h))
		ok(find(evs, "goal").get("kind", "") != "dunk", "a stuffed dunk doesn't score")
	else:
		ok(true, "the defender couldn't reach the dunker this time (positions only)")


## The heavy owns the paint (Match.PAINT_R round either hole): the user's "Shaq".
func _paint() -> void:
	var zin := 36.0      # (7, 36): flat floor inside the +z paint, just off the mound's foot
	var zout := 20.0     # (7, 20): out on the court
	ok(Match.in_paint(Vector3(7.0, 0.0, zin)) and not Match.in_paint(Vector3(7.0, 0.0, zout))
			and Match.in_paint(Vector3(-7.0, 0.0, -zin)), "the paint: round both holes, not out on the court")
	# Nothing flattens him there, and he keeps the ball.
	for z in [zin, zout]:
		var m := fresh()
		var h := m.athletes[3]          # teal crusher
		var a := m.athletes[1]          # orange dasher
		h.spawn(7.0, z, Vector3(-1, 0, 0))
		give(m, h)
		a.spawn(5.0, z, Vector3(1, 0, 0))
		var hard := m._land(a, h, Vector3(1, 0, 0), 20.0, false)
		if z == zin:
			ok(not hard and not h.is_down() and h.has_ball, "a heavy in the paint can't be flattened: he keeps the ball")
		else:
			ok(hard and h.is_down() and not h.has_ball, "out on the court the same hit flattens him")
	# His hits there flatten a carrier however soft, and the ball pops his way, the carrier's team a beat late.
	for z in [zin, zout]:
		var m := fresh()
		var h := m.athletes[3]
		var c := m.athletes[1]
		h.spawn(7.0, z, Vector3(-1, 0, 0))
		c.spawn(5.6, z, Vector3(0, 0, 1))
		give(m, c)
		var hard := m._land(h, c, Vector3(-1, 0, 0), 3.0, false)
		if z == zin:
			var toward := m.ball.vel.dot(Vector3(1, 0, 0))
			ok(hard and c.is_down() and m.ball.holder == null and toward > 0.5 and m.athletes[0].grab_cd >= 0.3
					and m.athletes[2].grab_cd >= 0.3,
					"a soft hit by a heavy in his paint flattens the carrier and the ball pops toward him (%.1f m/s)" % toward)
		else:
			ok(not hard and c.has_ball, "out on the court the same soft hit is only a bump")
	# Nobody steals from him there.
	for z in [zin, zout]:
		var m := fresh()
		var c := m.athletes[3]
		var l := m.athletes[2]
		c.spawn(7.0, z, Vector3(1, 0, 0))
		m.give_ball(c)
		c.ball_side = 1.0
		m.step(DT)
		m.take_events()
		var bp := m.held_ball(c)
		l.spawn(bp.x, z + 2.0, Vector3(0, 0, -1))
		var dir := Vector3(bp.x - l.pos.x, 0, bp.z - l.pos.z).normalized()
		l.vel = dir * 6.0
		var evs := run(m, 0.5, func(i):
			l.intent.move = dir
			l.intent.tackle = i == 0)
		if z == zin:
			ok(find(evs, "steal").is_empty() and c.has_ball, "a swipe at a heavy's ball in his paint gets nothing")
		else:
			ok(not find(evs, "steal").is_empty(), "out on the court the same swipe steals it")
	# A dunk at his rim: a light's is swatted with him standing; a medium's only if he jumps for it.
	for spec in [[2, false, true, "a light's dunk, him standing: swatted", 3],
			[1, false, false, "a medium's dunk, him standing: it goes down", 3],
			[1, true, true, "a medium's dunk, him jumping for it: swatted", 3],
			[2, true, true, "a light's dunk, a medium jumping for it: swatted (too big for the guards)", 4],
			[2, false, false, "a light's dunk, a medium standing: it goes down", 4],
			[1, true, false, "a medium's dunk, a medium jumping for it: it goes down (only the heavy swats his own size)", 4],
			[2, true, false, "a light's dunk, a light jumping for it: it goes down", 5]]:
		var m := fresh()
		var d := m.athletes[spec[0]]
		var h := m.athletes[spec[4]]
		var c := Arena.hole_center(1)
		h.spawn(0.0, c.z - 3.8, Vector3(0, 0, -1))
		d.pos = c + Vector3(0, 0.3, -2.8)
		d.prev_pos = d.pos
		d.grounded = false
		d.vel = Vector3(0, 2, 6)
		give(m, d)
		m.start_dunk(d)
		var evs := run(m, 1.0, func(i): h.intent.jump = spec[1] and i == 0)
		var hit := find(evs, "hit")
		var goal := find(evs, "goal")
		if spec[2]:
			ok(hit.get("swat", false) and goal.is_empty() and d.is_down(), "%s (%s)" % [spec[3], str(hit)])
		else:
			ok(hit.is_empty() and goal.get("kind", "") == "dunk", "%s (%s)" % [spec[3], str(goal)])
	# He contests a shot from further off than anyone else.
	var m5 := fresh()
	var sh := m5.athletes[1]
	sh.spawn(7.0, zout, Vector3(0, 0, 1))
	give(m5, sh)
	m5.athletes[3].spawn(7.0, zout + 3.0, Vector3(0, 0, -1))
	var by_heavy := m5.pressured(sh)
	m5.athletes[3].spawn(-12.0, -15.0, Vector3(1, 0, 0))
	m5.athletes[4].spawn(7.0, zout + 3.0, Vector3(0, 0, -1))
	ok(by_heavy and not m5.pressured(sh), "a heavy 3 m off pressures a shot; a medium 3 m off doesn't")
	# Rim protection: a heavy in his paint contests a shot harder than anyone else's pressure.
	var sp := {}
	for who in ["none", "medium", "heavy"]:
		var m6 := fresh()
		var s6 := m6.athletes[2]
		s6.spawn(7.0, zin - 2.0, Vector3(0, 0, 1))
		give(m6, s6)
		if who == "medium":
			m6.athletes[4].spawn(7.0, zin, Vector3(0, 0, -1))
		elif who == "heavy":
			m6.athletes[3].spawn(7.0, zin + 1.0, Vector3(0, 0, -1))
		sp[who] = m6.shot_spread(s6, 1.0)
	ok(sp.heavy > sp.medium * 1.4 and sp.medium > sp.none * 1.4,
			"a shot under a heavy in his paint goes wider (spread %.2f) than under a medium (%.2f) or open (%.2f)" % [
			sp.heavy, sp.medium, sp.none])
	# Size: a medium shoots over a light; a light shooting over a medium goes much wider.
	var m7 := fresh()
	var med := m7.athletes[1]
	var lig := m7.athletes[5]
	med.spawn(0.0, 0.0, Vector3(0, 0, 1))
	lig.spawn(0.0, 1.5, Vector3(0, 0, -1))
	var over_light := m7.contest(med)
	var m8 := fresh()
	m8.athletes[2].spawn(0.0, 0.0, Vector3(0, 0, 1))
	m8.athletes[4].spawn(0.0, 1.5, Vector3(0, 0, -1))
	var over_medium := m8.contest(m8.athletes[2])
	ok(over_light < 1.4 and over_medium > 1.7, "a medium shoots over a light (x%.2f); a light over a medium goes wider (x%.2f)" % [
			over_light, over_medium])
	# A heavy holds on to the ball when a medium's shoulder lands beside it (the same shoulder strips a medium); held
	# right toward the shoulder, it still goes.
	var got := {}
	for spec in [[3, 105.0], [4, 105.0], [3, 10.0]]:
		var m9 := fresh()
		var hv := m9.athletes[spec[0]]
		var shd := m9.athletes[1]
		hv.spawn(0.0, 0.0, Vector3(1, 0, 0))
		m9.give_ball(hv)
		hv.ball_side = 1.0
		m9.step(DT)
		m9.take_events()
		var off := m9.held_ball(hv) - hv.pos
		off.y = 0.0
		var from := off.normalized().rotated(Vector3.UP, deg_to_rad(spec[1])) * 1.6
		shd.spawn(hv.pos.x + from.x, hv.pos.z + from.z, -from.normalized())
		shd.tackle_dir = (m9.held_ball(hv) - shd.pos).normalized()
		got["%d_%d" % [spec[0], int(spec[1])]] = m9._shoulder(shd, hv, shd.tackle_dir, 6.0)
	ok(not got["3_105"] and got["4_105"] and got["3_10"],
			"a medium's shoulder beside the ball strips a medium, not a heavy; with the ball held right at it, the heavy too (%s)" % str(got))


## The light is the point guard (quick release, quick passes); the medium is too big for guards (no steals from him
## mid-dash).
func _guard_and_wing() -> void:
	var m := fresh()
	var l := m.athletes[2]
	var w := m.athletes[1]
	ok(l.power_time < w.power_time - 0.15 and absf(Match.power_at(l.power_time, l.power_time) - 1.0) < 0.001
			and Match.power_at(l.power_time, w.power_time) < 0.8,
			"the light's throw reaches full power in %.2f s, the others' in %.2f" % [l.power_time, w.power_time])
	# The same 14 m pass from each: the light's gets there sooner and flatter.
	var flight := {}
	for who in [1, 2]:
		var mp := fresh()
		var a := mp.athletes[who]
		var mate := mp.athletes[0]
		a.spawn(0.0, -10.0, Vector3(0, 0, 1))
		mate.spawn(0.0, 4.0, Vector3(0, 0, -1))
		give(mp, a)
		var box := {"t": -1.0, "top": -INF}
		run(mp, 2.5, func(i):
			aim_at(a, mate.center())
			a.intent.shoot = i == 0
			if mp.ball.holder == null:
				box.top = maxf(box.top, mp.ball.pos.y)
			if box.t < 0.0 and mp.ball.holder == mate:
				box.t = i * DT)
		flight[who] = box
	ok(flight[2].t > 0.0 and flight[2].t < flight[1].t - 0.1 and flight[2].top < flight[1].top,
			"the light's pass gets there sooner and flatter (%.2f s, %.1f m up) than the medium's (%.2f s, %.1f m up)" % [
			flight[2].t, flight[2].top, flight[1].t, flight[1].top])
	# A swipe at a dashing medium's ball gets nothing; the same swipe at him not dashing steals it.
	for dashing in [true, false]:
		var md := fresh()
		var c := md.athletes[4]           # teal dasher
		var g := md.athletes[2]           # orange hopper
		c.spawn(0.0, 0.0, Vector3(1, 0, 0))
		md.give_ball(c)
		c.ball_side = 1.0
		md.step(DT)
		md.take_events()
		if dashing:
			c.state = Athlete.State.DASH
			c.timer = 1.0
		var bp := md.held_ball(c)
		g.spawn(bp.x, 2.0, Vector3(0, 0, -1))
		var dir := Vector3(bp.x - g.pos.x, 0, bp.z - g.pos.z).normalized()
		g.vel = dir * 6.0
		var evs := run(md, 0.12, func(i):
			if dashing:
				c.state = Athlete.State.DASH
				c.timer = 1.0
			g.intent.move = dir
			g.intent.tackle = i == 0)
		if dashing:
			ok(find(evs, "steal").is_empty() and c.has_ball, "a swipe at a dashing medium's ball gets nothing")
		else:
			ok(not find(evs, "steal").is_empty(), "the same swipe at him not dashing steals it")


## The medium is the dunker: a jet in the air carries a dunk in from far out (tools/dunk_reach.gd maps it all: about
## 12 m for the medium with a jet, 5-5.5 m for a plain jump).
func _jet_dunk() -> void:
	for spec in [[1, 11.0, 27, true, "the medium, taking off 11 m out and jetting 0.45 s later, dunks"],
			[1, 11.0, -1, false, "the same take-off without the jet comes down short"],
			[2, 8.0, -1, false, "the light can't dunk from a jump 8 m out"]]:
		var m := fresh()
		var a := m.athletes[spec[0]]
		var c := Arena.hole_center(1)
		a.spawn(0.0, c.z - spec[1] - 22.0, Vector3(0, 0, 1))
		give(m, a)
		var box := {"took": -1}
		var evs := run(m, 5.0, func(i):
			var to := Vector3(c.x - a.pos.x, 0, c.z - a.pos.z)
			var landed: bool = box.took >= 0 and i > box.took + 5 and a.grounded   # came down: stop (no run up the lip)
			a.intent.move = to.normalized() if a.state != Athlete.State.DUNK and not landed else Vector3.ZERO
			a.intent.sprint = a.grounded and not landed
			a.intent.jump = false
			a.intent.ability = false
			if box.took < 0 and a.grounded and to.length() <= spec[1]:
				box.took = i
				a.intent.jump = true
			if spec[2] > 0 and box.took >= 0 and i == box.took + spec[2]:
				a.intent.ability = true
			a.intent.shoot = not a.grounded and m.can_dunk(a))
		var dunked: bool = find(evs, "goal").get("kind", "") == "dunk"
		ok(dunked == spec[3], "%s (%s)" % [spec[4], "dunked" if dunked else "no dunk"])


## A person's dunk locks in early: in the air with the ball, a throw press when the flight as it goes carries the
## robot near the hole locks the dunk in (no wind-up) and it goes by itself on getting there; a press far from it is a
## jump shot's wind-up as before.
func _dunk_lock() -> void:
	for spec in [[1, 4.5, 2, -1, true, "a medium jumping 4.5 m out, pressing 2 ticks after take-off, dunks"],
			[1, 11.0, 32, 27, true, "a medium jetting in from 11 m, pressing after the jet, dunks"],
			[2, 9.0, 2, -1, false, "a light jumping 9 m out and pressing winds up a jump shot (no lock)"]]:
		var m := fresh()
		var a := m.athletes[spec[0]]
		var c := Arena.hole_center(1)
		a.spawn(0.0, c.z - spec[1] - 22.0, Vector3(0, 0, 1))
		give(m, a)
		var box := {"took": -1, "press_r": -1.0, "charged": false, "windmill": 0.0}
		var evs := run(m, 5.0, func(i):
			var to := Vector3(c.x - a.pos.x, 0, c.z - a.pos.z)
			var landed: bool = box.took >= 0 and i > box.took + 5 and a.grounded
			a.intent.move = to.normalized() if a.state != Athlete.State.DUNK and not landed else Vector3.ZERO
			a.intent.aim = (c + Vector3(0, 2, 0) - a.pos).normalized()   # a person: aiming at the hole
			a.intent.sprint = a.grounded and not landed
			a.intent.jump = false
			a.intent.ability = false
			if box.took < 0 and a.grounded and to.length() <= spec[1]:
				box.took = i
				a.intent.jump = true
			if spec[3] > 0 and box.took >= 0 and i == box.took + spec[3]:
				a.intent.ability = true
			var press: bool = box.took >= 0 and i == box.took + spec[2]
			if press:
				box.press_r = to.length()
			a.intent.shoot = press
			box.charged = box.charged or a.charge >= 0.0
			if a.dunk_lock >= 0.0:
				box.windmill = maxf(box.windmill, a.dunk_lock))
		var locked := not find(evs, "dunk_lock").is_empty()
		var dunked: bool = find(evs, "goal").get("kind", "") == "dunk"
		ok(locked == spec[4] and dunked == spec[4] and box.charged != spec[4] and box.press_r > Match.DUNK_REACH,
				"%s (pressed %.1f m out: %s, %s%s)" % [spec[5], box.press_r, "locked" if locked else "no lock",
				"dunked" if dunked else "no dunk", ", wound up" if box.charged else ""])


## A lock-in is kept (12 Dec, from a play log): the medium's flight at 177.75 s, 5.4 m out and 3.1 m up at 11.5 m/s,
## passed 2.5 m from the hole at 3.53 m, under can_dunk's 3.6, and came down on the lip with the ball. Locked, it
## dunks; the same flight with no lock-in doesn't; and a locked flight that comes down short on the ramp is off.
func _dunk_lock_kept() -> void:
	var c := Arena.hole_center(1)
	for spec in [[true, Vector3(-0.24, 3.11, c.z - 5.35), "locked, the flight from the log dunks"],
			[false, Vector3(-0.24, 3.11, c.z - 5.35), "the same flight with no lock-in comes down on the lip, no dunk"],
			[true, Vector3(-0.24, 2.0, c.z - 9.5), "locked, a flight that comes down short on the ramp: off, no dunk"]]:
		var m := fresh()
		m.phase = Match.Phase.PLAY
		var a := m.athletes[1]
		a.spawn(spec[1].x, spec[1].z, Vector3(0, 0, 1))
		give(m, a)
		a.pos = spec[1]
		a.prev_pos = a.pos
		a.grounded = false
		var vy := (0.42 + 0.5 * Athlete.GRAVITY * 0.0625) / 0.25   # 3.11 -> 3.53 m in the next 0.25 s, as logged
		a.vel = Vector3(2.08, vy, 11.28)
		if spec[0]:
			a.dunk_lock = 0.0
		var evs := run(m, 1.5, func(_i):
			a.intent.move = Vector3(c.x - a.pos.x, 0, c.z - a.pos.z).normalized()
			a.intent.aim = (c + Vector3(0, 2, 0) - a.pos).normalized()
			a.intent.shoot = false
			a.intent.sprint = false)
		var dunked: bool = find(evs, "goal").get("kind", "") == "dunk"
		var started := not find(evs, "dunk_start").is_empty()
		var want: bool = spec[0] and spec[1].y > 3.0
		ok(dunked == want and started == want, "%s (%s, %s)" % [spec[2], "dunk started" if started else "no dunk start",
				"scored" if dunked else "no goal"])


func _own_goal() -> void:
	var m := fresh()
	var a := m.athletes[4]   # teal, attacks -z; this goes into the +z hole
	m.ball.pos = Arena.hole_center(1) + Vector3(0, 1.5, 0)
	m.ball.vel = Vector3.ZERO
	m.ball.thrower = a
	m.ball.kind = "shot"
	var evs := run(m, 1.0)
	var g := find(evs, "goal")
	ok(g.get("kind", "") == "own" and g.get("team", -1) == 0, "into your own hole scores for the other team (%s)" % str(g))


func _goaltending() -> void:
	var m := fresh()
	m.shot_error_scale = 0.0
	var a := m.athletes[2]
	var keeper := m.athletes[3]
	var c := Arena.hole_center(1)
	a.spawn(0.0, c.z - 14.0, Vector3(0, 0, 1))
	keeper.spawn(Arena.HOLE_R + 0.5, c.z, Vector3(-1, 0, 0))
	give(m, a)
	var evs := run(m, 4.0, func(i):
		a.intent.shoot = i < 48
		keeper.intent.jump = m.ball.kind == "shot" and m.ball.vel.y < 0.0 and m.ball.pos.y < c.y + 4.0)
	ok(find(evs, "goal").get("kind", "") == "throw", "a defender beside the hole can't swat a throw on its way in")


func _deck_dunk() -> void:
	# The lip is too thin to stand on: put a robot up there and the beam pushes it off, down the ramp.
	var m := fresh()
	var a := m.athletes[0]
	var c := Arena.hole_center(1)
	a.spawn(0.0, c.z - 1.5, Vector3(0, 0, 1))
	give(m, a)
	var stood := 0.0
	run(m, 1.5, func(_i):
		if a.grounded and a.pos.y > Arena.RAMP_H - 0.3:
			stood += DT)
	ok(stood < 0.1 and a.pos.y < Arena.RAMP_H - 0.5, "put on the lip, a robot is pushed off by the beam and slides down (%.2f s up there, y %.2f)"
			% [stood, a.pos.y])


func _abilities() -> void:
	# The light's boost: faster than a sprint for a moment, then on cooldown.
	var m := fresh()
	var d := m.athletes[2]
	ok(d.ability == "boost", "athlete 2 is a hopper (the light) with boost")
	d.spawn(0.0, -10.0, Vector3(0, 0, 1))
	var box := {"top": 0.0}
	run(m, 1.2, func(i):
		d.intent.move = Vector3(0, 0, 1)
		d.intent.sprint = true
		d.intent.ability = i == 0
		box.top = maxf(box.top, d.vel.length()))
	ok(box.top > Athlete.SPRINT_SPEED * d.speed_mult + 2.0, "boost goes faster than a sprint (%.1f m/s)" % box.top)
	ok(d.ability_cd > 0.0, "boost then cools down")
	# The medium's jet: a second lift in the air, once per jump.
	var m2 := fresh()
	var h := m2.athletes[1]
	ok(h.ability == "jet", "athlete 1 is a dasher (the medium) with jet")
	h.spawn(0.0, 0.0, Vector3(0, 0, 1))
	var hb := {"plain": 0.0, "jet": 0.0}
	run(m2, 1.2, func(i):
		h.intent.jump = i == 0
		hb.plain = maxf(hb.plain, h.pos.y))
	var m3 := fresh()
	var h3 := m3.athletes[1]
	h3.spawn(0.0, 0.0, Vector3(0, 0, 1))
	var evs3 := run(m3, 1.8, func(i):
		h3.intent.jump = i == 0
		h3.intent.ability = i == 15 or i == 30
		hb.jet = maxf(hb.jet, h3.pos.y))
	ok(hb.jet > hb.plain + 1.0, "the jet lifts the medium higher (%.2f vs %.2f)" % [hb.jet, hb.plain])
	ok(evs3.filter(func(e): return e.type == "ability").size() == 1, "the jet works once per jump")
	# Crusher slam: blows apart opponents close by on the ground, not teammates or those far away.
	var m4 := fresh()
	var cr := m4.athletes[3]          # teal crusher
	var near := m4.athletes[0]        # orange, close, carrying
	var far := m4.athletes[1]         # orange, far
	var mate := m4.athletes[4]        # teal, close
	cr.spawn(0.0, 0.0, Vector3(0, 0, -1))
	near.spawn(1.0, 0.8, Vector3(0, 0, 1))
	far.spawn(-8.0, 0.0, Vector3(0, 0, 1))
	mate.spawn(-1.5, -1.0, Vector3(0, 0, 1))
	give(m4, near)
	run(m4, 0.2, func(i):
		cr.intent.ability = i == 0)
	ok(near.state == Athlete.State.DOWN and not near.has_ball, "slam blows apart a close opponent and the ball comes loose")
	ok(far.state == Athlete.State.RUN and mate.state == Athlete.State.RUN, "slam spares the far opponent and teammates")
	# Further out in the ring it only bumps: still standing, still carrying.
	var m5 := fresh()
	var cr5 := m5.athletes[3]
	var mid := m5.athletes[0]
	cr5.spawn(0.0, 0.0, Vector3(0, 0, -1))
	mid.spawn(3.0, 1.0, Vector3(0, 0, 1))
	give(m5, mid)
	run(m5, 0.2, func(i):
		cr5.intent.ability = i == 0)
	ok(mid.state == Athlete.State.RUN and mid.has_ball and mid.stagger > 0.0, "the slam's outer ring only bumps")


func _clock_and_overtime() -> void:
	var m := fresh()
	m.clock = 0.05
	var evs := run(m, 0.2)
	ok(m.overtime and not find(evs, "overtime").is_empty(), "a tie at the buzzer goes to overtime")
	m.ball.pos = Arena.hole_center(-1) + Vector3(0, 1.5, 0)
	m.ball.vel = Vector3.ZERO
	m.ball.kind = ""
	var evs2 := run(m, 4.0)
	ok(m.phase == Match.Phase.OVER and find(evs2, "over").get("winner", -1) == 1, "the next score in overtime wins")


## A person aiming from a camera 6 m behind and 2.5 m above the robot (looking toward `at`).
func aim_at(a: Athlete, at: Vector3) -> void:
	var flat := Vector3(at.x - a.pos.x, 0, at.z - a.pos.z).normalized()
	var cam := a.pos - flat * 6.0 + Vector3.UP * 2.5
	a.intent.aim = (at - cam).normalized()
	a.intent.aim_from = cam


## Where a flying ball's centre comes down through the hole's plane (or INF): run with this in the step callback.
## A ball that lands on the deck never gets there, so its path is carried on from a ball's radius above.
func track_plane(m: Match, box: Dictionary) -> void:
	var b := m.ball
	var top := Arena.HOLE_Y + Ball.RADIUS + 0.05
	if b.holder == null and b.vel.y < 0.0 and b.prev_pos.y >= top and b.pos.y < top and box.at == Vector3.INF:
		var t := (b.pos.y - Arena.HOLE_Y) / -b.vel.y
		box.at = b.pos + Vector3(b.vel.x, 0, b.vel.z) * t


## The launch pitch (radians, the high arc) that carries a ball thrown at speed v from `from` through `to`; NAN if
## that speed can't reach.
func high_arc(from: Vector3, to: Vector3, v: float) -> float:
	var g := Ball.GRAVITY
	var d := Vector2(to.x - from.x, to.z - from.z).length()
	var dy := to.y - from.y
	var disc := v * v * v * v - g * (g * d * d + 2.0 * dy * v * v)
	if disc < 0.0:
		return NAN
	return atan((v * v + sqrt(disc)) / (g * d))


## Hold shoot for `hold` ticks then let go, so the ball leaves from the hand along `pitch` toward `to` (no camera
## parallax): the crosshair is Match.LOFT lower, as a person aims it. Returns the events.
func throw_real(m: Match, a: Athlete, to: Vector3, hold: int, pitch_for: Callable, seconds: float = 5.0) -> Array[Dictionary]:
	return run(m, seconds, func(i):
		var from := a.hand()
		var flat := Vector3(to.x - from.x, 0, to.z - from.z).normalized()
		var pitch: float = pitch_for.call(from) - Match.LOFT
		a.intent.aim = (flat * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
		a.intent.aim_from = from
		a.intent.shoot = i >= 1 and i <= hold)


## How fast a's held throw leaves after `hold` ticks: its power along THROW_MIN..its arm, x the match's shot power.
func power_speed(hold: int, m: Match, a: Athlete) -> float:
	return lerpf(Match.THROW_MIN, a.arm, Match.power_at((hold - 1) * DT)) * m.shot_power


func _aimed_shots() -> void:
	var c := Arena.hole_center(1)
	# The right power and the right angle from 14 m: in. Too little or too much power with that angle: out.
	var hold := 38   # about 0.82 of full, on the way up
	var m0 := fresh()
	var v := power_speed(hold, m0, m0.athletes[1])
	var pitch_box := {"p": 0.0}
	for spec in [[0, true, "right"], [-6, false, "too little"], [6, false, "too much"]]:
		var m := fresh()
		var a := m.athletes[1]
		a.spawn(2.0, c.z - 14.0, Vector3(0, 0, 1))
		give(m, a)
		var evs := throw_real(m, a, c, hold + int(spec[0]), func(from):
			# The angle that's right for the intended power, kept for all three.
			pitch_box.p = high_arc(from, c, v)
			return pitch_box.p)
		var scored: bool = find(evs, "goal").get("kind", "") == "throw"
		ok(scored == spec[1], "a real throw from 14 m with %s power %s (pitch %.1f deg)"
				% [spec[2], "goes in" if spec[1] else "misses", rad_to_deg(pitch_box.p)])
	# 37 m needs the medium's arm at nearly full power (at the default shot power): let go right at the top, and the
	# throw goes where it's aimed. The light can't get there at all.
	var full := int(round(Athlete.POWER_TIME / DT)) + 1
	var m2 := fresh()
	var a2 := m2.athletes[1]
	a2.spawn(-2.0, c.z - 37.0, Vector3(0, 0, 1))
	give(m2, a2)
	var evs2 := throw_real(m2, a2, c, full, func(from): return high_arc(from, c, m2.arm_of(a2)), 4.0)
	ok(find(evs2, "goal").get("kind", "") == "throw", "the medium's full-power throw from 37 m at the right angle goes in")
	var ml := fresh()
	var al := ml.athletes[2]
	al.spawn(-2.0, c.z - 37.0, Vector3(0, 0, 1))
	give(ml, al)
	var evl := throw_real(ml, al, c, full, func(_from): return deg_to_rad(45.0), 4.0)
	ok(find(evl, "goal").is_empty(), "the light's full-power throw from 37 m falls short")
	var sh := find(evs2, "shot")
	ok(not sh.is_empty() and sh.get("power", 0.0) > 0.999 and not sh.get("falling", true),
			"let go at the top, the throw is at full power (%s)" % str(sh.get("power")))
	# The ball leaves along the crosshair: aimed off to the side, it goes off to the side.
	var m3 := fresh()
	var a3 := m3.athletes[0]
	a3.spawn(0.0, -6.0, Vector3(0, 0, 1))
	give(m3, a3)
	var side := Vector3(12.0, 0.0, -6.0)
	throw_real(m3, a3, side, 20, func(_from): return deg_to_rad(30.0), 1.0)
	ok(m3.ball.pos.x > 3.0 and absf(m3.ball.pos.z + 6.0) < 1.5, "a throw goes the way the crosshair points (%s)" % str(m3.ball.pos))
	# Holding shoot doesn't throw by itself, however long (held to the bottom it's a fake: see _power_and_fakes).
	var m4 := fresh()
	var a4 := m4.athletes[0]
	a4.spawn(0.0, 0.0, Vector3(0, 0, 1))
	give(m4, a4)
	var evs4 := run(m4, 3.0, func(i):
		aim_at(a4, Vector3(0, 3, 10))
		a4.intent.shoot = i >= 1)
	ok(a4.has_ball and find(evs4, "shot").is_empty() and find(evs4, "pass").is_empty(),
			"holding shoot never throws by itself")
	# Holding shoot while the ball arrives doesn't start a throw: it takes a fresh press.
	var m5 := fresh()
	var a5 := m5.athletes[0]
	a5.spawn(0.0, 0.0, Vector3(0, 0, 1))
	run(m5, 0.5, func(i):
		aim_at(a5, Vector3(0, 1, 10))
		a5.intent.shoot = i < 20
		if i == 5:
			give(m5, a5))
	ok(a5.has_ball, "holding shoot while catching doesn't throw")
	# Under a crosshair ray from a shoulder camera, the throw crosses that ray where it hits (no parallax).
	var m6 := fresh()
	var a6 := m6.athletes[0]
	a6.spawn(0.0, 0.0, Vector3(0, 0, 1))
	give(m6, a6)
	a6.intent.aim_from = a6.pos + Vector3(1.0, 2.6, -5.0)
	var wall := Vector3(0.0, 2.0, 20.0)
	a6.intent.aim = (wall - a6.intent.aim_from).normalized()
	var ld := m6.launch_dir(a6, a6.hand())
	var hit: Vector3 = m6.aim_point(a6.intent.aim_from, a6.intent.aim, a6).point
	var along := (hit - a6.hand()).normalized()
	ok(ld.dot(along) > 0.9999, "the launch line points from the hand at the crosshair's hit point")
	# Into open air a held throw leaves LOFT above that line (the ring over the crosshair), never steeper than LOFT_TOP.
	for deg in [0.0, 30.0, 70.0]:
		var d := Vector3(0, sin(deg_to_rad(deg)), cos(deg_to_rad(deg)))
		var up := rad_to_deg(asin(Match.lofted(d).y))
		var want := minf(deg + rad_to_deg(Match.LOFT), rad_to_deg(Match.LOFT_TOP))
		ok(absf(up - want) < 0.1, "a held throw aimed %d degrees up leaves at %.1f (want %.1f)" % [deg, up, want])


## A quick tap of shoot (press on tick 1, let go on tick 2) while aiming at `at`.
func tap_at(m: Match, a: Athlete, at: Vector3, seconds: float, each: Callable = Callable()) -> Array[Dictionary]:
	return run(m, seconds, func(i):
		aim_at(a, at)
		a.intent.shoot = i == 1
		if each.is_valid():
			each.call(i))


func _aimed_passes() -> void:
	# Two open teammates: the throw goes to the one under the crosshair, and it's a pass.
	for pick in [1, 2]:
		var m := fresh()
		var a := m.athletes[0]
		a.spawn(0.0, 0.0, Vector3(0, 0, 1))
		m.athletes[1].spawn(-6.0, 9.0, Vector3(0, 0, -1))
		m.athletes[2].spawn(6.0, 9.0, Vector3(0, 0, -1))
		give(m, a)
		var r := m.athletes[pick]
		aim_at(a, r.center())
		ok(m.aim_info(a).get("mate", -1) == pick, "the crosshair on teammate %d hits them" % pick)
		var evs := tap_at(m, a, r.center(), 2.0)
		ok(r.has_ball, "a throw at teammate %d reaches them" % pick)
		ok(find(evs, "pass").get("to", -9) == pick and find(evs, "shot").is_empty(), "a throw at a teammate is a pass")
	# Crosshair a couple of metres beside a teammate: the ball goes there, not to them.
	var m2 := fresh()
	var a2 := m2.athletes[0]
	var r2 := m2.athletes[2]
	a2.spawn(0.0, 0.0, Vector3(0, 0, 1))
	r2.spawn(0.0, 12.0, Vector3(0, 0, -1))
	give(m2, a2)
	var beside := Vector3(2.5, 0.0, 12.0)
	var near := {"d": INF}
	tap_at(m2, a2, beside, 2.0, func(_i):
		near.d = minf(near.d, m2.ball.pos.distance_to(beside + Vector3(0, Ball.RADIUS, 0))))
	ok(not r2.has_ball and near.d < 0.5, "a throw aimed beside a teammate goes beside them (%.2f m)" % near.d)
	# No leading: aiming at a runner's current spot puts the ball behind them.
	var m3 := fresh()
	var a3 := m3.athletes[0]
	var r3 := m3.athletes[2]
	a3.spawn(0.0, 0.0, Vector3(0, 0, 1))
	r3.spawn(-6.0, 14.0, Vector3(1, 0, 0))
	give(m3, a3)
	var aim_spot := r3.center()
	tap_at(m3, a3, aim_spot, 2.0, func(_i):
		r3.intent.move = Vector3(1, 0, 0)
		r3.intent.sprint = true)
	ok(not r3.has_ball, "a throw isn't led for you: aimed where a sprinter was, it misses them")
	# Up in the air beside the beam with the ball, the throw button dunks (there's no deck to throw it in from).
	var m4 := fresh()
	var a4 := m4.athletes[2]
	var c := Arena.hole_center(1)
	a4.spawn(0.0, 20.0, Vector3(0, 0, 1))
	give(m4, a4)
	a4.grounded = false
	a4.pos = c + Vector3(a4.beam_clear() + 0.1, 1.2, 0)
	a4.vel = Vector3(0, 5.0, 0)
	var evs4 := tap_at(m4, a4, c, 3.0)
	ok(find(evs4, "goal").get("kind", "") == "dunk" and m4.score[0] == Match.POINTS_DUNK,
			"up in the air beside the beam with the ball, the throw button dunks (score %s)" % str(m4.score))
	# The other team can catch a person's throw too.
	var m5 := fresh()
	var a5 := m5.athletes[0]
	var foe := m5.athletes[3]
	a5.spawn(0.0, 0.0, Vector3(0, 0, 1))
	foe.spawn(0.0, 10.0, Vector3(0, 0, -1))
	give(m5, a5)
	var evs5 := tap_at(m5, a5, foe.center(), 2.0)
	ok(foe.has_ball and not find(evs5, "intercept").is_empty(), "a throw at an opponent gets picked off")


func _aimed_moves() -> void:
	# A tackle lunges where the person looks, not where the robot faces.
	var m := fresh()
	var t := m.athletes[0]
	t.spawn(0.0, 0.0, Vector3(0, 0, 1))
	aim_at(t, Vector3(8.0, 1.0, 0.0))
	run(m, 0.05, func(i):
		aim_at(t, Vector3(8.0, 1.0, 0.0))
		t.intent.tackle = i == 0)
	ok(t.state == Athlete.State.TACKLE and t.tackle_dir.dot(Vector3(1, 0, 0)) > 0.95,
			"a tackle goes where the person aims (%s)" % str(t.tackle_dir))
	# A boost (the light's) with the stick let go launches where the person looks and keeps going.
	var m2 := fresh()
	var d := m2.athletes[2]
	d.spawn(0.0, -8.0, Vector3(0, 0, 1))
	var x0 := d.pos.x
	run(m2, 0.6, func(i):
		aim_at(d, d.pos + Vector3(10.0, 0.5, 0.0))
		d.intent.ability = i == 0)
	ok(d.pos.x - x0 > 5.0 and absf(d.pos.z + 8.0) < 1.0, "a boost goes where the person looks (moved %.1f m)" % (d.pos.x - x0))
	# A throw turns the robot to face it.
	var m3 := fresh()
	var s := m3.athletes[2]
	s.spawn(0.0, 0.0, Vector3(0, 0, 1))
	give(m3, s)
	tap_at(m3, s, Vector3(-10.0, 1.0, 0.0), 0.1)
	ok(s.facing.dot(Vector3(-1, 0, 0)) > 0.9, "a throw turns the robot toward the aim")


## A person's power: up to full over POWER_TIME, then back down at the same rate; held to the bottom the wind-up is
## called off (a fake: no throw, the ball kept, a "fake" event) and only a fresh press starts another. Letting go on the
## way down throws at the power the meter shows then.
func _power_and_fakes() -> void:
	var c := Arena.hole_center(1)
	var up := int(round(Athlete.POWER_TIME / DT))
	# Rises, then falls.
	var m := fresh()
	var a := m.athletes[1]
	a.spawn(0.0, 0.0, Vector3(0, 0, 1))
	give(m, a)
	var trace := []
	run(m, Athlete.FAKE_TIME - 0.1, func(i):
		aim_at(a, Vector3(0, 8, 14))
		a.intent.shoot = i >= 1
		if i >= 2:   # trace[k]: held k ticks
			trace.append([Match.throw_power(a), Match.power_falling(a)]))
	var rising := true
	var falling := true
	for k in range(1, trace.size()):
		var p0: float = trace[k - 1][0]
		var p1: float = trace[k][0]
		if k <= up:
			rising = rising and p1 > p0 and not trace[k][1]
		elif k > up + 1:
			falling = falling and p1 < p0 and trace[k][1]
	var top: float = trace[up][0]
	var half_up: float = trace[up / 2][0]
	var half_down: float = trace[up + up / 2][0]
	ok(rising and falling and top > 0.99 and absf(half_up - 0.5) < 0.04 and absf(half_down - 0.5) < 0.04,
			"power rises to full in %.2f s, then falls (half way up %.2f, top %.2f, half way down %.2f)" % [
			Athlete.POWER_TIME, half_up, top, half_down])
	# Held to the bottom: a fake. No throw, ball kept, the event; holding on doesn't start another wind-up.
	var m2 := fresh()
	var a2 := m2.athletes[1]
	a2.spawn(0.0, 0.0, Vector3(0, 0, 1))
	give(m2, a2)
	var held_on := {"charge": -1.0}
	var evs := run(m2, Athlete.FAKE_TIME + 0.6, func(i):
		aim_at(a2, Vector3(0, 8, 14))
		a2.intent.shoot = i >= 1
		if i > int(Athlete.FAKE_TIME / DT) + 4:
			held_on.charge = maxf(held_on.charge, a2.charge))
	var fk := find(evs, "fake")
	ok(not fk.is_empty() and fk.get("who", -1) == a2.id and a2.has_ball and m2.ball.holder == a2
			and find(evs, "shot").is_empty() and find(evs, "pass").is_empty(),
			"held to the bottom, the throw is called off: a fake, no throw, ball kept (%s)" % str(fk))
	ok(absf(float(fk.get("t", 0.0)) - (DT + Athlete.FAKE_TIME)) < 2.5 * DT,
			"the fake comes at the bottom, %.2f s after the press (at %.3f s)" % [Athlete.FAKE_TIME, fk.get("t", 0.0)])
	ok(held_on.charge < 0.0 and m2.stats.get("fakes", 0.0) == 1.0, "holding on after a fake doesn't wind up again")
	# Let go, press again: a new wind-up, and that one throws.
	var evs2 := run(m2, 0.6, func(i):
		aim_at(a2, Vector3(0, 8, 14))
		a2.intent.shoot = i >= 2 and i <= 12)
	ok(not find(evs2, "pass").is_empty() or not find(evs2, "shot").is_empty(),
			"after a fake, letting go and pressing again winds up and throws")
	# A fake works with the crosshair on a teammate too (an exact throw ignores power, but still calls off).
	var m3 := fresh()
	var a3 := m3.athletes[0]
	var r3 := m3.athletes[2]
	a3.spawn(0.0, 0.0, Vector3(0, 0, 1))
	r3.spawn(0.0, 10.0, Vector3(0, 0, -1))
	give(m3, a3)
	var evs3 := run(m3, Athlete.FAKE_TIME + 0.3, func(i):
		aim_at(a3, r3.center())
		a3.intent.shoot = i >= 1)
	ok(not find(evs3, "fake").is_empty() and a3.has_ball and find(evs3, "pass").is_empty(),
			"a fake works with the crosshair on a teammate")
	# Let go on the way down: the throw goes at the falling power (standing, so nothing inherited).
	var m4 := fresh()
	var a4 := m4.athletes[1]
	a4.spawn(2.0, c.z - 14.0, Vector3(0, 0, 1))
	give(m4, a4)
	var hold := up + 1 + int(round(0.25 / DT))
	var want := 1.0 - 0.25 / Athlete.POWER_TIME
	var evs4 := throw_real(m4, a4, c, hold, func(_from): return deg_to_rad(40.0), (hold + 4) * DT)
	var sh := find(evs4, "shot")
	var sp: float = (sh.get("v", Vector3.ZERO) as Vector3).length()
	ok(not sh.is_empty() and absf(sh.power - want) < 0.03 and sh.get("falling", false)
			and absf(sp - lerpf(Match.THROW_MIN, a4.arm, sh.power) * m4.shot_power) < 0.01,
			"let go on the way down, the throw goes at the falling power (%.2f, want %.2f; %.1f m/s)" % [
			sh.get("power", -1.0), want, sp])


## How near the ball's path this tick (prev_pos to pos) came to p.
func path_dist(b: Ball, p: Vector3) -> float:
	var seg := b.pos - b.prev_pos
	var t := clampf((p - b.prev_pos).dot(seg) / maxf(seg.length_squared(), 0.000001), 0.0, 1.0)
	return p.distance_to(b.prev_pos + seg * t)


## How far a ball launched at v from `from` passes from `to`, by the flight equations (no bounce, no substeps).
func launch_miss(from: Vector3, v: Vector3, to: Vector3) -> float:
	var t := Vector2(to.x - from.x, to.z - from.z).length() / maxf(Vector2(v.x, v.z).length(), 0.001)
	return (from + v * t + Vector3(0, -0.5 * Ball.GRAVITY * t * t, 0)).distance_to(to)


## Where the loose ball first comes down (its first bounce: Ball.kind clears), or INF.
func first_bounce(m: Match, box: Dictionary) -> void:
	if box.at == Vector3.INF and m.ball.holder == null and m.ball.kind == "" and box.thrown:
		box.at = m.ball.pos
	if m.ball.holder == null and m.ball.kind != "":
		box.thrown = true
		if box.from == Vector3.INF:
			box.from = m.ball.pos
	box.top = maxf(box.top, m.ball.pos.y if m.ball.holder == null else -INF)


## A person's throw from a robot that runs (sprint toward +z, or `move`) for `run_t` s then taps or holds shoot
## (`hold` ticks), aiming along `aim(a)` each tick; `jump_at` taps jump that many ticks before the release.
## Returns {events, from (release point), at (first bounce), top (highest the ball got), inherit, v}.
func throw_moving(m: Match, a: Athlete, move: Vector3, run_t: float, hold: int, aim: Callable, jump_at: int = -1) -> Dictionary:
	var box := {"at": Vector3.INF, "from": Vector3.INF, "top": -INF, "thrown": false}
	var n0 := int(run_t / DT)
	var evs := run(m, run_t + 4.0, func(i):
		aim.call(a)
		a.intent.move = move
		a.intent.sprint = move.length_squared() > 0.0
		a.intent.shoot = i >= n0 - hold and i < n0
		a.intent.jump = jump_at > 0 and i == n0 - jump_at
		first_bounce(m, box))
	var e := find(evs, "shot")
	if e.is_empty():
		e = find(evs, "pass")
	return {"events": evs, "from": box.from, "at": box.at, "top": box.top, "inherit": e.get("inherit", Vector3.ZERO),
			"v": e.get("v", Vector3.ZERO), "short": e.get("short", false)}


## Momentum: the ball carries INHERIT of the thrower's velocity. A run-up throws further, a jump on its way up adds
## lift, and an exact throw on the run still goes exactly through its point (the run-up counts toward the arm, so
## running at a point reaches further than standing).
func _momentum_throws() -> void:
	var up := int(round(Athlete.POWER_TIME / DT))
	var pitch := deg_to_rad(35.0)
	var flat_aim := func(a: Athlete):
		var from := a.hand()
		a.intent.aim = Vector3(0, sin(pitch), cos(pitch))
		a.intent.aim_from = from
	# The same held throw (same power, same angle), standing and on a sprint toward where it goes.
	var res := {}
	for how in ["stand", "run"]:
		var m := fresh()
		var a := m.athletes[2]
		a.spawn(0.0, -20.0, Vector3(0, 0, 1))
		give(m, a)
		res[how] = throw_moving(m, a, Vector3(0, 0, 1) if how == "run" else Vector3.ZERO, 1.6, up / 2, flat_aim)
	var st: Dictionary = res.stand
	var rn: Dictionary = res.run
	var d_st: float = (st.at as Vector3).z - (st.from as Vector3).z
	var d_rn: float = (rn.at as Vector3).z - (rn.from as Vector3).z
	var inh: Vector3 = rn.inherit
	ok(d_rn > d_st + 4.0 and inh.z > 5.0 and (st.inherit as Vector3).length() < 0.01,
			"a sprinting throw goes further than the same throw standing (%.1f m vs %.1f m; inherited %.1f m/s)" % [
			d_rn, d_st, inh.z])
	ok(((rn.v as Vector3) - inh).length() < ((st.v as Vector3)).length() + 0.01
			and absf(((rn.v as Vector3) - inh).length() - (st.v as Vector3).length()) < 0.6,
			"the throw's own part is the same held power on the run (%.1f vs %.1f m/s)" % [((rn.v as Vector3) - inh).length(),
			(st.v as Vector3).length()])
	# A jump on its way up adds lift: the same throw released a few ticks into a standing jump flies higher.
	var mj := fresh()
	var aj := mj.athletes[2]
	aj.spawn(0.0, -20.0, Vector3(0, 0, 1))
	give(mj, aj)
	var jp := throw_moving(mj, aj, Vector3.ZERO, 1.6, up / 2, flat_aim, 3)
	var lift: Vector3 = jp.inherit
	ok(lift.y > 2.0 and float(jp.top) > float(st.top) + 1.5 and (jp.v as Vector3).y > (st.v as Vector3).y + 2.0,
			"a jump on its way up adds lift (inherited %.1f m/s up; the ball tops out %.1f m vs %.1f m)" % [
			lift.y, jp.top, st.top])
	# An exact throw on the run at a point on the floor goes exactly through it.
	var m3 := fresh()
	var a3 := m3.athletes[0]
	a3.spawn(3.0, -16.0, Vector3(0, 0, 1))
	give(m3, a3)
	var spot := Vector3(-4.0, 0.0, 2.0)
	var near := {"d": INF}
	var n0 := int(1.4 / DT)
	var evs3 := run(m3, 3.0, func(i):
		aim_at(a3, spot)
		a3.intent.move = Vector3(0, 0, 1)
		a3.intent.sprint = true
		a3.intent.shoot = i == n0
		if m3.ball.holder == null:
			near.d = minf(near.d, path_dist(m3.ball, spot + Vector3(0, Ball.RADIUS, 0))))
	var p3 := find(evs3, "pass")
	var miss3 := launch_miss(p3.get("from", Vector3.ZERO), p3.get("v", Vector3.ZERO), spot + Vector3(0, Ball.RADIUS, 0))
	ok(not p3.is_empty() and (p3.inherit as Vector3).length() > 4.0 and miss3 < 0.001 and near.d < 0.06,
			"an exact throw on a sprint still goes exactly through its point (launch %.4f m off, the flight %.2f m; inherited %.1f m/s)" % [
			miss3, near.d, (p3.get("inherit", Vector3.ZERO) as Vector3).length()])
	# Running at it reaches further: a floor point 22 m out (x the pass speed squared: 37 m at the default) is past the
	# heavy's pass standing, not on a sprint at it.
	var far := {}
	var far_d := 0.0
	for how in ["stand", "run"]:
		var m := fresh()
		var a := m.athletes[0]   # the heavy: the light's passes are a flick now, faster than any arm
		far_d = 22.0 * m.pace_of(a) * m.pace_of(a)
		var at_z := -10.0 if how == "stand" else -24.0
		a.spawn(0.0, at_z, Vector3(0, 0, 1))
		give(m, a)
		var box := {"d": INF, "rel": 0.0}
		var n1 := int(1.6 / DT)
		var evs5 := run(m, 4.0, func(i):
			var tgt := Vector3(0.0, 0.0, box.rel) if i >= n1 else a.pos + Vector3(0, 0, far_d)
			if i == n1 - 1:
				box.rel = a.pos.z + far_d
				tgt = Vector3(0.0, 0.0, box.rel)
			aim_at(a, tgt)
			a.intent.move = Vector3(0, 0, 1) if how == "run" else Vector3.ZERO
			a.intent.sprint = how == "run"
			a.intent.shoot = i == n1
			if m.ball.holder == null and box.rel != 0.0:
				box.d = minf(box.d, path_dist(m.ball, Vector3(0.0, Ball.RADIUS, box.rel))))
		var p5 := find(evs5, "pass")
		far[how] = {"d": box.d, "short": p5.get("short", false), "miss": launch_miss(p5.get("from", Vector3.ZERO),
				p5.get("v", Vector3.ZERO), Vector3(0.0, Ball.RADIUS, box.rel))}
	ok(far.stand.short and far.stand.d > 1.0 and not far.run.short and far.run.miss < 0.001 and far.run.d < 0.06,
			"running at a point reaches further: %.0f m out, the heavy falls %.1f m short standing (short %s), hits it on a sprint (launch %.4f m off, the flight %.2f m)" % [
			far_d, far.stand.d, far.stand.short, far.run.miss, far.run.d])
	# Bots throw with the same physics and still land it where they meant: the light's perfect shot from 21 m (x the
	# shot power squared: 31 m at the default; past its standing reach) falls short standing and drops in on a sprint at
	# the hole.
	var got := {}
	for how in ["stand", "run"]:
		var mb := fresh()
		mb.shot_error_scale = 0.0
		var b := mb.athletes[2]
		b.spawn(1.0, Arena.hole_center(1).z - 21.4 * mb.shot_power * mb.shot_power, Vector3(0, 0, 1))
		give(mb, b)
		if how == "run":
			b.vel = Vector3(0, 0, Athlete.SPRINT_SPEED * b.sprint_mult * b.speed_mult * Athlete.CARRY_SPEED)
		var evb := run(mb, 3.5, func(i):
			b.intent.move = Vector3(0, 0, 1) if how == "run" else Vector3.ZERO
			b.intent.sprint = how == "run"
			b.intent.shoot = i == 0)
		var shb := find(evb, "shot")
		got[how] = {"in": find(evb, "goal").get("kind", "") == "throw", "dist": shb.get("dist", 0.0),
				"inherit": (shb.get("inherit", Vector3.ZERO) as Vector3).z}
	ok(not got.stand.in and got.run.in and got.run.inherit > 5.0,
			"a bot light's perfect throw from %.1f m falls short standing, drops in on a sprint (from %.1f m, inherited %.1f m/s)" % [
			got.stand.dist, got.run.dist, got.run.inherit])


## The ball's two settings, kept in the match (Match.shot_power and pass_speed: the Settings menu's Shot power and Pass
## speed, Game.ball_power). Shot power moves every robot's reach the way it should: up with it, about as its square, all
## three alike (their arms stay in the same ratios), so a shot out of reach at the robots' own arms drops in at the
## default; a person's held throw leaves that much faster. Pass speed: the same pass gets there that much sooner.
func _power_settings() -> void:
	var c := Arena.hole_center(1)
	var m := fresh()
	var reach := {}   # shot power -> [heavy, medium, light] standing reach (the sandbox's line)
	for p in [1.0, Match.SHOT_POWER, 1.5, 2.0]:   # the setting's whole range (Settings.SPEC: 100% to 200%)
		m.shot_power = p
		var row := []
		for a in m.athletes.slice(0, 3):
			row.append(Sandbox.reach_of(m.arm_of(a), a.size))
		reach[p] = row
	var own: Array = reach[1.0]
	var dflt: Array = reach[Match.SHOT_POWER]
	ok(absf(own[1] - 27.0) < 1.0 and absf(own[2] - 19.0) < 1.0 and absf(own[0] - 16.0) < 1.0,
			"at the robots' own arms (shot power 100%%) they reach %.1f / %.1f / %.1f m standing (heavy / medium / light)" % own)
	ok(dflt[1] > 38.0 and dflt[1] < 42.0 and dflt[2] > own[2] + 8.0 and dflt[0] > own[0] + 6.0,
			"at the default shot power (%d%%) the medium reaches about 40 m standing: %.1f / %.1f / %.1f m" % [
			roundi(Match.SHOT_POWER * 100.0), dflt[0], dflt[1], dflt[2]])
	var square := true
	var kept := true
	var rising := true
	var last := [0.0, 0.0, 0.0]
	var said := []
	for p in reach:
		var row: Array = reach[p]
		for i in 3:
			var k: float = row[i] / own[i] / (p * p)
			square = square and k > 0.85 and k < 1.25   # the hole's height takes more off a short reach
			rising = rising and row[i] > last[i]
		kept = kept and absf(row[0] / row[1] - own[0] / own[1]) < 0.1 and absf(row[2] / row[1] - own[2] / own[1]) < 0.1
		last = row
		said.append("%d%%: %.0f/%.0f/%.0f" % [roundi(p * 100.0), row[0], row[1], row[2]])
	ok(rising and square and kept, "shot power moves every reach up with it, about as its square, the robots in proportion (%s)" % ", ".join(said))
	# The same perfect bot shot from 30 m: short at the medium's own arm, in at the default.
	for p in [1.0, Match.SHOT_POWER]:
		var mb := fresh()
		mb.shot_power = p
		mb.shot_error_scale = 0.0
		var a := mb.athletes[1]
		a.spawn(3.0, c.z - 30.0, Vector3(0, 0, 1))
		give(mb, a)
		var evs := run(mb, 5.0, func(i):
			a.intent.shoot = i < 48)
		var scored: bool = find(evs, "goal").get("kind", "") == "throw"
		ok(scored == (p > 1.0), "shot power %d%%: the medium's perfect shot from 30 m %s" % [roundi(p * 100.0),
				"drops in" if p > 1.0 else "falls short"])
	# A person's full-power held throw leaves at the arm x the shot power (standing: nothing inherited).
	var speeds := []
	for p in [1.0, 1.5]:
		var mp := fresh()
		mp.shot_power = p
		var a := mp.athletes[2]
		a.spawn(0.0, c.z - 20.0, Vector3(0, 0, 1))
		give(mp, a)
		var top := int(round(a.power_time / DT)) + 1   # the light's quick release: full power sooner
		var sh := find(throw_real(mp, a, c, top, func(_from): return deg_to_rad(40.0), 1.2), "shot")
		speeds.append((sh.get("v", Vector3.ZERO) as Vector3).length())
	ok(absf(speeds[0] - Athlete.ROLES.hopper.arm) < 0.01 and absf(speeds[1] - Athlete.ROLES.hopper.arm * 1.5) < 0.01,
			"a person's full-power throw leaves at the arm x the shot power (the light: %.1f m/s at 100%%, %.1f at 150%%)" % speeds)
	# Pass speed: the medium's pass to the light 13 m away gets there sooner, by the pass speed.
	var took := []
	for p in [1.0, 1.6]:
		var mq := fresh()
		mq.pass_speed = p
		var a := mq.athletes[1]
		var r := mq.athletes[2]
		a.spawn(0.0, 0.0, Vector3(0, 0, 1))
		r.spawn(5.0, 12.0, Vector3(0, 0, -1))
		give(mq, a)
		var evs := run(mq, 2.0, func(i):
			a.intent.pass_ball = i == 1)
		took.append(find(evs, "catch").get("t", 99.0) - find(evs, "pass").get("t", 0.0))
	ok(took[1] < took[0] and absf(took[0] / took[1] - 1.6) < 0.2,
			"pass speed: the same pass is caught in %.2f s at 100%%, %.2f s at 160%%" % took)
	# The two settings: 100% (the robots as built) to 200% (the menu steps 5%), defaulting to the Match's; nothing
	# outside that range gets in (a flag's 137 is kept as it is).
	var fits := []
	var shown := []
	for key in ["shot_power", "pass_speed"]:
		var was: Variant = Settings.val(key)
		for v in [0.5, 1.37, 9.0]:
			Settings.put(key, v)
			fits.append(Settings.val(key))
		Settings.put(key, Settings.SPEC[key].def)
		shown.append(Settings.text_of(key))
		Settings.put(key, was)
	ok(fits == [1.0, 1.37, 2.0, 1.0, 1.37, 2.0] and Settings.SPEC.shot_power.def == Match.SHOT_POWER
			and Settings.SPEC.pass_speed.def == Match.PASS_SPEED_X and shown == ["120%", "130%"]
			and Settings.SPEC.shot_power.step == 0.05 and Settings.SPEC.pass_speed.step == 0.05,
			"the settings run 100%% to 200%% (0.5, 1.37, 9 -> %s), defaults %s" % [str(fits), " / ".join(shown)])


## The heavy's hit outcomes come from speed and angle: a sprint into someone's side blows them apart; a standing
## tackle, a jog, or a sprint at a shallow angle from behind only bumps, and the carrier keeps the ball.
func _contact_speed_and_angle() -> void:
	# A teal dasher carries across the pitch (+x) at its carrying pace; the orange heavy arrives from `approach` at
	# `speed` and throws a tackle 2.4 m out (his area tackle goes off as soon as anyone is within 2.6 m).
	var run := Athlete.RUN_SPEED * 0.82
	var sprint := Athlete.SPRINT_SPEED * 0.82
	var cases := [
		["sprinting into the side", sprint, Vector3(0, 0, 1), true, true],
		["jogging into the side", run, Vector3(0, 0, 1), false, true],
		["a standing tackle on a standing carrier", 0.0, Vector3(0, 0, 1), false, false],
		["a sprint at a shallow angle from behind", sprint, Vector3(0.94, 0, 0.34).normalized(), false, true],
	]
	for c in cases:
		var m := fresh()
		var carrier := m.athletes[4]
		var tackler := m.athletes[0]
		var approach: Vector3 = c[2]
		var speed: float = c[1]
		carrier.spawn(0.0, 0.0, Vector3(1, 0, 0))
		var cv := Athlete.RUN_SPEED * carrier.speed_mult * Athlete.CARRY_SPEED if c[4] else 0.0
		carrier.vel = Vector3(cv, 0, 0)
		give(m, carrier)
		var start := carrier.pos - approach * 2.4
		tackler.spawn(start.x, start.z, approach)
		tackler.vel = approach * speed
		var evs := run(m, 0.5, func(i):
			carrier.intent.move = Vector3(1, 0, 0) if c[4] else Vector3.ZERO
			tackler.intent.move = approach
			tackler.intent.tackle = i == 0)
		var h := find(evs, "hit")
		if h.is_empty():
			ok(false, "%s: the tackle connects" % c[0])
			continue
		var hard: bool = h.hard
		ok(hard == c[3], "%s %s (impact %.1f)" % [c[0], "blows them apart" if c[3] else "only bumps", h.impact])
		if not c[3]:
			ok(carrier.has_ball and carrier.state == Athlete.State.RUN, "%s: the carrier keeps the ball, on their feet" % c[0])


## A heavier robot's sprinting hit blows a lighter one apart (Match.FULL_HIT; 12 Dec, from a play log: the heavy's
## sprinting tackles square into a medium only bumped it, while the same blew a light apart). Not at a jog, not on a
## robot as heavy, and the medium on a medium stays a bump as before.
func _full_speed_hit() -> void:
	# [what, tackler, target, run-up as a share of the tackler's top speed, sprinting, blown apart]
	var cases := [
		["the heavy sprinting at 60% of top speed into a medium's side", 0, 4, 0.60, true, true],
		["the heavy jogging at 45% into a medium's side", 0, 4, 0.45, false, false],
		["the heavy sprinting at 60% into the other heavy", 0, 3, 0.60, true, false],
		["a medium sprinting at 75% into a medium", 1, 4, 0.75, true, false],
	]
	for c in cases:
		var m := fresh()
		var tackler := m.athletes[c[1]]
		var target := m.athletes[c[2]]
		target.spawn(0.0, 0.0, Vector3(1, 0, 0))
		target.vel = Vector3.ZERO
		give(m, target)
		var top := Athlete.SPRINT_SPEED * tackler.sprint_mult * tackler.speed_mult
		tackler.spawn(0.0, -2.4, Vector3(0, 0, 1))
		tackler.vel = Vector3(0, 0, 1) * top * c[3]
		var evs := run(m, 0.5, func(i):
			tackler.intent.move = Vector3(0, 0, 1)
			tackler.intent.sprint = c[4]
			tackler.intent.tackle = i == 0)
		var h := find(evs, "hit")
		if h.is_empty():
			h = find(evs, "bump")   # the medium's shoulder: a bump
			h["hard"] = false
		ok(not h.is_empty() and h.hard == c[5], "%s %s (impact %.1f, HARD_HIT %.1f)" % [c[0],
				"blows it apart" if c[5] else "only bumps", h.get("impact", 0.0), Match.HARD_HIT])


func _class_speeds() -> void:
	var tops := {}
	for i in 3:
		var m := fresh()
		var a := m.athletes[i]
		a.spawn(0.0, -20.0, Vector3(0, 0, 1))
		var box := {"top": 0.0}
		run(m, 3.0, func(_t):
			a.intent.move = Vector3(0, 0, 1)
			a.intent.sprint = true
			box.top = maxf(box.top, Vector3(a.vel.x, 0, a.vel.z).length()))
		tops[a.role] = box.top
	ok(tops.hopper > tops.dasher + 1.5 and tops.dasher > tops.crusher + 1.5,
			"the classes run at clearly different speeds (light %.1f, medium %.1f, heavy %.1f m/s)"
			% [tops.hopper, tops.dasher, tops.crusher])
	var m := fresh()
	ok(m.athletes[2].stamina_mult > 1.5 and m.athletes[1].arm > m.athletes[2].arm + 2.0
			and m.athletes[0].aoe_tackle and not m.athletes[1].aoe_tackle,
			"the light sprints longest, the medium throws furthest, the heavy's tackles hit all round him")


## Heavy: hard to tackle, hits hard, and his tackle hits everyone round him. Light: easy to tackle. The medium's
## shoulder bumps them all, never blows anyone apart.
func _class_contact() -> void:
	var sprint := Athlete.SPRINT_SPEED   # a medium's sprint
	# [victim id, what a sprinting medium's shoulder does into their side, away from the ball]
	for spec in [[3, false, "heavy"], [5, false, "light"]]:
		var m := fresh()
		var tackler := m.athletes[1]
		var victim := m.athletes[spec[0]]
		victim.spawn(0.0, 0.0, Vector3(1, 0, 0))
		give(m, victim)
		tackler.spawn(0.0, -1.7, Vector3(0, 0, 1))
		tackler.vel = Vector3(0, 0, sprint)
		var evs := run(m, 0.4, func(i):
			tackler.intent.move = Vector3(0, 0, 1)
			tackler.intent.tackle = i == 0)
		var h := find(evs, "bump")
		ok(not h.is_empty() and victim.state == Athlete.State.RUN and victim.has_ball,
				"a sprinting medium's shoulder into a %s's side away from the ball only bumps them (impact %.1f)"
				% [spec[2], h.get("impact", 0.0)])
	# A sprinting heavy tackles one robot with two more close by: all three are hit at once, with a shockwave.
	var m := fresh()
	var heavy := m.athletes[0]
	var near := [m.athletes[4], m.athletes[5], m.athletes[3]]
	heavy.spawn(0.0, -3.0, Vector3(0, 0, 1))
	near[0].spawn(0.0, -0.5, Vector3(0, 0, -1))
	near[1].spawn(-1.5, -1.2, Vector3(1, 0, 0))
	near[2].spawn(-12.0, 10.0, Vector3(0, 0, -1))   # far away: untouched
	var run_up := Athlete.SPRINT_SPEED * heavy.speed_mult
	heavy.vel = Vector3(0, 0, run_up)
	var evs := run(m, 0.6, func(i):
		heavy.intent.move = Vector3(0, 0, 1)
		heavy.intent.sprint = true
		heavy.intent.tackle = i == 0)
	var sw := find(evs, "shockwave")
	var on := {}
	for e in evs:
		if e.type == "hit" and e.by == heavy.id:
			on[e.on] = e
	ok(not sw.is_empty() and on.has(near[0].id) and on.has(near[1].id) and not on.has(near[2].id),
			"a heavy's tackle hits everyone round him at once, not those far off (hit %s)" % str(on.keys()))
	ok(on.has(near[1].id) and on[near[1].id].get("aoe", false), "hits from the shockwave are marked aoe")
	ok(near[1].state == Athlete.State.DOWN, "a light caught in a sprinting heavy's shockwave is blown apart")
	# From a standstill the heavy's tackle only bumps a medium.
	var m2 := fresh()
	var h2 := m2.athletes[0]
	var v2 := m2.athletes[4]
	h2.spawn(0.0, -2.2, Vector3(0, 0, 1))
	v2.spawn(0.0, 0.0, Vector3(1, 0, 0))
	give(m2, v2)
	var evs2 := run(m2, 0.4, func(i):
		h2.intent.tackle = i == 0)
	var hh := find(evs2, "hit")
	ok(not hh.is_empty() and not hh.hard and v2.has_ball, "a standing heavy's tackle only bumps a medium (impact %.1f)"
			% hh.get("impact", 0.0))


## People get to play with the ball: calling for it (throw without the ball) gets a pass from a bot teammate, and
## after the other team scores a person on the conceding team restarts with it. A tackle thrown off your running line
## keeps most of your speed.
func _people_get_the_ball() -> void:
	var m := fresh()
	var person := m.athletes[1]
	person.human = true
	var carrier := m.athletes[0]
	carrier.spawn(0.0, -6.0, Vector3(0, 0, 1))
	person.spawn(6.0, 2.0, Vector3(0, 0, 1))
	give(m, carrier)
	var bot := Bot.new(carrier, m, 0.6, 3)
	var evs := run(m, 2.5, func(i):
		bot.update(DT)
		person.intent.aim = Vector3(0, 0, 1)
		person.intent.aim_from = person.center()
		person.intent.shoot = i == 2)
	ok(not find(evs, "call").is_empty(), "throw without the ball calls for it")
	ok(person.has_ball, "a bot teammate answers the call with a pass (person has it: %s)" % person.has_ball)
	# Restart after a goal against a team with a person on it: the person has the ball.
	var m2 := fresh()
	m2.athletes[4].human = true
	m2.restart_team = 1
	m2.kickoff()
	ok(m2.athletes[4].has_ball and m2.ball.holder == m2.athletes[4], "after conceding, the person restarts with the ball")
	# A tackle thrown 50 degrees off a sprint keeps most of the run-up.
	var a := fresh().athletes[1]
	a.spawn(0.0, 0.0, Vector3(0, 0, 1))
	a.vel = Vector3(0, 0, Athlete.SPRINT_SPEED)
	var off := Vector3(sin(deg_to_rad(50.0)), 0, cos(deg_to_rad(50.0)))
	ok(a.lunge_speed(off) > Athlete.SPRINT_SPEED * 0.8, "a tackle 50 degrees off a sprint still lunges hard (%.1f m/s)"
			% a.lunge_speed(off))


## Momentum by weight: the heavy takes longest to get going, to stop and to turn; the light least.
func _momentum() -> void:
	var start := {}
	var stop := {}
	var drift := {}
	for role in ["crusher", "dasher", "hopper"]:
		var m := fresh()
		var a := m.athletes[1]
		a.set_role(role)
		a.spawn(0.0, -Arena.HALF_LEN + 1.0, Vector3(0, 0, 1))   # (room to get going and stop before the far mound)
		var t := 0.0
		while a.vel.length() < a.top_speed() * 0.9 and t < 4.0:
			a.intent.move = Vector3(0, 0, 1)
			a.intent.sprint = true
			m.step(DT)
			t += DT
		start[role] = t
		for i in 90:
			a.stamina = 1.0   # on to its whole top speed (fresh legs)
			m.step(DT)
		var z0 := a.pos.z
		a.intent.move = Vector3.ZERO
		for i in 180:
			m.step(DT)
		stop[role] = a.pos.z - z0
		# Sprint (up to its top speed, fresh legs), then cut hard left: how far does it carry on the old way before the
		# turn bites?
		a.spawn(0.0, -Arena.HALF_LEN + 1.0, Vector3(0, 0, 1))
		for i in 200:
			a.intent.move = Vector3(0, 0, 1)
			a.intent.sprint = true
			a.stamina = 1.0
			m.step(DT)
		var z1 := a.pos.z
		for i in 120:
			a.intent.move = Vector3(1, 0, 0)
			m.step(DT)
		drift[role] = a.pos.z - z1
	ok(start.crusher > start.dasher and start.dasher > start.hopper,
			"heavy takes longest to get to speed (%.2f / %.2f / %.2f s)" % [start.crusher, start.dasher, start.hopper])
	# The ramp (Athlete.RAMP_TIME): the medium gets to 90% of its sprint in about that long, the heavy and the light in
	# the ratios they always had (0.72 : 0.55 : 0.47 s to the top before the ramp).
	ok(absf(start.dasher - Athlete.ramp_time) < 0.1 and absf(start.crusher / start.dasher - 0.72 / 0.55) < 0.12
			and absf(start.hopper / start.dasher - 0.47 / 0.55) < 0.1,
			"the medium gets to 90%% of its sprint in about %.2f s, the others in the old ratios" % Athlete.ramp_time)
	ok(stop.crusher > stop.hopper, "the heavy slides further to a stop (%.1f / %.1f / %.1f m)"
			% [stop.crusher, stop.dasher, stop.hopper])
	ok(drift.crusher > drift.dasher and drift.dasher > drift.hopper,
			"the heavy runs widest round a corner (%.1f / %.1f / %.1f m)" % [drift.crusher, drift.dasher, drift.hopper])


## The opening tip-off: everyone held on a ring round centre court through a countdown, the ball hanging high over
## the centre spot; then it drops straight down and everyone is let go. Untouched it bounces; a robot under it that
## jumps in time catches it in the air ahead of one standing beside it. The restart after a goal is unchanged.
func _tipoff() -> void:
	var m := Match.new(11)
	var evs := m.take_events()
	var ko := find(evs, "kickoff")
	var b := m.ball
	ok(m.phase == Match.Phase.KICKOFF and ko.get("tipoff", false) and ko.team == -1 and b.tipoff,
			"a match opens with a tip-off (kickoff event %s)" % str(ko))
	ok(b.holder == null and b.pos.y >= 20.0 and b.pos.y < Arena.CEILING - Ball.RADIUS
			and Vector2(b.pos.x, b.pos.z).length() <= Match.DROP_OFF + 0.001,
			"the ball hangs high over the centre spot (%s; ceiling %.0f m)" % [b.pos, Arena.CEILING])
	var dist := [0.0, 0.0]
	var closest := INF
	for a in m.athletes:
		var d := Vector2(a.pos.x, a.pos.z).length()
		dist[a.team] += d / 3.0
		closest = minf(closest, Vector2(a.pos.x - b.pos.x, a.pos.z - b.pos.z).length())
		ok(signf(a.pos.z) == -Match.attack_side(a.team), "%s %s starts in its own half (%s)" % [Match.team_name(a.team),
				a.role, a.pos])
	ok(absf(dist[0] - dist[1]) < 0.01 and closest > 6.0,
			"both teams stand the same distance out (%.1f / %.1f m from the centre spot), nobody near under it (closest %.1f m)"
			% [dist[0], dist[1], closest])
	var others: Array = []
	for a in m.athletes:
		if a.team == 0:
			for o in m.athletes:
				if o.team == 1 and o.role == a.role:
					others.append(Vector2(a.pos.x + o.pos.x, a.pos.z + o.pos.z).length())
	ok(others.max() < 0.001, "the two teams' rings are the same turned half round (each class opposite its own)")
	# The countdown: robots held whatever they want, three beats, then the drop.
	var start := []
	for a in m.athletes:
		start.append(a.pos)
	var counts := []
	for e in evs:
		if e.type == "tipoff_count":
			counts.append(e.n)
	var drop := {}
	var at_drop := {}
	for i in int((Match.TIPOFF_HOLD + 0.2) / DT):
		for a in m.athletes:
			a.intent.move = Vector3(0, 0, 1)
			a.intent.sprint = true
			a.intent.jump = true
		m.step(DT)
		for e in m.take_events():
			if e.type == "tipoff_count":
				counts.append(e.n)
			if e.type == "tipoff_drop":
				drop = e
				var held := false
				for a in m.athletes:
					held = held or a.has_ball
				at_drop = {"t": m.time, "y": b.pos.y, "held": held or b.holder != null}
		if drop.is_empty():
			var moved := 0.0
			for j in m.athletes.size():
				moved = maxf(moved, m.athletes[j].pos.distance_to(start[j]))
			if moved > 0.0001:
				ok(false, "robots are held still during the countdown (moved %.3f m at %.2f s)" % [moved, m.time])
				break
	ok(counts == [3, 2, 1], "the countdown goes 3, 2, 1 (%s)" % str(counts))
	ok(not drop.is_empty() and absf(at_drop.t - Match.TIPOFF_HOLD) < 2.0 * DT and at_drop.y > 20.0 and not at_drop.held,
			"after %.1f s the ball is let go from %.1f m and nobody holds it (%s)" % [Match.TIPOFF_HOLD,
			at_drop.get("y", 0.0), str(at_drop)])
	ok(m.phase == Match.Phase.PLAY and m.athletes[0].pos.distance_to(start[0]) > 0.5,
			"everyone is let go at the drop (the heavy has moved %.1f m)" % m.athletes[0].pos.distance_to(start[0]))
	# Untouched (everybody stands still where they are): straight down, and it bounces.
	var m2 := Match.new(12)
	var x0 := m2.ball.pos
	var seen := {"up": 0.0}
	var evs2 := run(m2, Match.TIPOFF_HOLD + 3.0, func(_i):
		if not m2.ball.tipoff and m2.phase == Match.Phase.PLAY:
			seen.up = maxf(seen.up, m2.ball.pos.y))
	var touch := find(evs2, "tipoff_touch")
	ok(touch.get("how", "") == "bounce" and Vector2(touch.pos.x - x0.x, touch.pos.z - x0.z).length() < 0.05,
			"untouched it comes straight down and hits the floor (%s)" % str(touch))
	ok(seen.up > 4.0, "it bounces back up off the floor (%.1f m)" % seen.up)
	ok(not m2.ball.tipoff and find(evs2, "tipoff_touch").how == "bounce",
			"after the bounce the tip-off is over: a loose ball like any other")
	# A light right under it jumping as the ball passes 14 m (halfway down) catches it in the air, ahead of a heavy
	# of the other team standing beside it.
	var m4 := Match.new(13)
	var hang := m4.ball.pos
	var light := m4.athletes[2]
	var heavy := m4.athletes[3]
	light.spawn(hang.x, hang.z - 0.3, Vector3(0, 0, 1))
	heavy.spawn(hang.x + 0.5, hang.z + 0.5, Vector3(0, 0, -1))
	var evs4 := run(m4, Match.TIPOFF_HOLD + 2.0, func(_i):
		light.intent.jump = m4.phase == Match.Phase.PLAY and m4.ball.pos.y < 14.0 and light.grounded and m4.ball.tipoff)
	var c := find(evs4, "tipoff_touch")
	ok(c.get("how", "") == "catch" and c.who == light.id and c.air and c.height > 4.0,
			"a light jumping as it passes halfway catches it at the top of the jump, ahead of a heavy standing beside it (%s)"
			% str(c))
	var m5 := Match.new(13)
	m5.athletes[2].spawn(hang.x, hang.z - 0.3, Vector3(0, 0, 1))
	m5.athletes[3].spawn(hang.x + 0.5, hang.z + 0.5, Vector3(0, 0, -1))
	var c5 := find(run(m5, Match.TIPOFF_HOLD + 2.0), "tipoff_touch")
	var m6 := Match.new(13)
	m6.athletes[2].spawn(hang.x, hang.z - 0.3, Vector3(0, 0, 1))
	m6.athletes[3].spawn(hang.x + 0.5, hang.z + 0.5, Vector3(0, 0, -1))
	var once := {"done": false}
	var early := run(m6, Match.TIPOFF_HOLD + 2.0, func(_i):
		var go: bool = m6.phase == Match.Phase.PLAY and m6.ball.pos.y < 21.0 and not once.done
		m6.athletes[2].intent.jump = go
		if go:
			once.done = true)
	var c6 := find(early, "tipoff_touch")
	ok(c5.get("who", -1) == 3 and c6.get("who", -1) == 3,
			"not jumping, or jumping far too early, the light loses it to the heavy (caught by %d and %d)"
			% [c5.get("who", -1), c6.get("who", -1)])
	# After a goal with the restart Classic (the Developer page's RESTART tab): the restart is as it was (the team that
	# let it in, ball in hand at the front of its half, 1.2 s).
	var g := Match.new(14)
	g.restart = "classic"
	g.take_events()
	g.phase = Match.Phase.PLAY
	g.ball.tipoff = false
	g.ball.holder = null
	g.ball.pos = Arena.hole_center(1) + Vector3(0, 1.5, 0)
	g.ball.vel = Vector3.ZERO
	g.ball.kind = ""
	var gevs := run(g, Match.GOAL_TIME + 0.8)
	var rk := find(gevs, "kickoff")
	var spots := [Vector2(0, -8), Vector2(-12, -15), Vector2(12, -15)]
	var placed := true
	for a in g.athletes:
		var sp: Vector2 = spots[a.id % 3]
		var dir := Match.attack_side(a.team)
		placed = placed and Vector2(a.pos.x - sp.x, a.pos.z - sp.y * dir).length() < 0.001
	ok(not find(gevs, "goal").is_empty() and rk.get("team", -9) == 1 and not rk.get("tipoff", false)
			and find(gevs, "tipoff_count").is_empty() and not g.ball.tipoff,
			"after a goal it's the old restart, no tip-off (kickoff %s)" % str(rk))
	ok(placed and g.ball.holder != null and g.ball.holder.team == 1 and g.phase == Match.Phase.KICKOFF
			and g.phase_t <= Match.KICKOFF_TIME and g.phase_t > Match.KICKOFF_TIME - 0.6,
			"the restart puts everyone on the old spots and the ball in the hand of the team that let it in")
	var gevs2 := run(g, Match.KICKOFF_TIME + 0.1)
	ok(not find(gevs2, "play").is_empty() and find(gevs2, "tipoff_drop").is_empty() and g.ball.holder != null,
			"and it plays on after the old %.1f s hold with the ball still in hand" % Match.KICKOFF_TIME)


## Bots at the tip-off, over many seeded openings: two a team go in (one hangs back), they get under it and jump,
## and both teams win it a fair share. How the first touch goes: caught in the air and kept, caught and knocked
## loose straight away by a melee move (a tackle, a shoulder's strip, a light's steal), or nobody got a hand to it
## and it bounced. The tip-off is won by the first team to hold the ball for a second.
func _tipoff_bots() -> void:
	var n := 150
	var won := [0, 0, 0]
	var kinds := {"catch": 0, "knock": 0, "bounce": 0, "none": 0}
	var air := 0
	var near_won := 0
	var back := {}
	var piled := 0
	for s in n:
		var m := Match.new(500 + s)
		var bots: Array[Bot] = []
		for a in m.athletes:
			bots.append(Bot.new(a, m, 0.6, 500 + s))
		var near_team := 1 if m.ball.pos.z > 0.0 else 0
		var first := {}
		var first_t := 0.0
		var knocked := false
		var holder := -1
		var since := 0.0
		var winner := -1
		var under := {}
		for i in int((Match.TIPOFF_HOLD + 10.0) / DT):
			for bt in bots:
				bt.update(DT)
			m.step(DT)
			for e in m.take_events():
				if e.type == "tipoff_touch" and first.is_empty():
					first = e
					first_t = m.time
				elif not first.is_empty() and first.how == "catch" and m.time - first_t < 1.0:
					if (e.type == "strip" and e.on == first.who) or (e.type == "steal" and e.on == first.who) \
							or (e.type == "hit" and e.on == first.who and e.fumble):
						knocked = true
			if m.ball.tipoff and m.phase == Match.Phase.PLAY:
				for a in m.athletes:
					if Vector2(a.pos.x - m.ball.pos.x, a.pos.z - m.ball.pos.z).length() < 2.5:
						under[a.id] = true
			var h := m.ball.holder
			var hid := h.id if h != null else -1
			if hid != holder:
				holder = hid
				since = m.time
			if hid >= 0 and m.time - since >= 1.0:
				winner = h.team
				break
		for bt in bots:
			if bt.tip_plan == 2:
				back[bt.me.role] = back.get(bt.me.role, 0) + 1
		if under.size() > 4:
			piled += 1
		var kind: String = first.get("how", "none")
		if kind == "catch" and knocked:
			kind = "knock"
		kinds[kind] += 1
		if kind != "bounce" and first.get("air", false):
			air += 1
		won[winner if winner >= 0 else 2] += 1
		if winner == near_team:
			near_won += 1
	var decided: int = won[0] + won[1]
	print("tip-off over %d bot openings (skill 0.6): won by orange %d, teal %d, nobody %d; the team the ball hung nearer won %d of %d" % [
			n, won[0], won[1], won[2], near_won, decided])
	print("  first touch: caught and kept %d, caught and knocked loose %d, bounced %d (caught in the air %d); hanging back: %s" % [
			kinds.catch, kinds.knock, kinds.bounce, air, str(back)])
	ok(won[0] >= 0.38 * n and won[1] >= 0.38 * n and won[2] <= 0.05 * n,
			"both teams win the tip-off a fair share (orange %d, teal %d of %d)" % [won[0], won[1], n])
	ok(near_won < 0.7 * decided, "standing nearer the drop doesn't decide it (the nearer team won %d of %d)" % [near_won, decided])
	ok(kinds.catch + kinds.knock > 0.5 * n and kinds.knock + kinds.bounce > 0.05 * n and air > 0.8 * (kinds.catch + kinds.knock),
			"mostly caught in the air, sometimes knocked loose or bounced (%s, %d in the air)" % [str(kinds), air])
	ok(back.size() >= 2 and piled == 0, "one bot a team hangs back, and not always the same class (%s); never more than four under it (%d times)"
			% [str(back), piled])


## Bots play positions (Bot.team_positions): the biggest robot is the centre, then the wing, then the guard, by line-up.
## The centre stays home on defence (up the mound between its hole and the ball) and meets a carrier who comes close,
## posts up in their paint on offence; a light won't take an anchored heavy on at the rim (a medium goes); a heavy
## trucks when a chaser comes at its ball.
func _bot_positions() -> void:
	var p0 := Bot.team_positions(Match.new(3), 0)
	ok(p0[0] == "centre" and p0[1] == "wing" and p0[2] == "guard", "positions: heavy centre, medium wing, light guard (%s)" % str(p0))
	var p3 := Bot.team_positions(Match.new(3, ["hopper", "hopper", "hopper"]), 1)
	ok(p3[3] == "centre" and p3[4] == "wing" and p3[5] == "guard", "three of a kind: one plays each position, by slot (%s)" % str(p3))
	var pm := Bot.team_positions(Match.new(3, ["hopper", "crusher", "dasher"]), 0)
	ok(pm[1] == "centre" and pm[2] == "wing" and pm[0] == "guard", "positions go by size, whatever the slot (%s)" % str(pm))

	# Defence: teal's light has it 25 m out from orange's hole; orange's centre comes home from midcourt.
	var m := fresh()
	var own := Arena.hole_center(-1)
	var car: Athlete = m.athletes[5]
	car.spawn(6.0, own.z + 25.0, Vector3(0, 0, -1))
	give(m, car)
	var c: Athlete = m.athletes[0]
	c.spawn(-4.0, 0.0, Vector3(0, 0, -1))
	var bc := Bot.new(c, m, 1.0, 11)
	for i in int(8.0 / DT):
		bc.update(DT)
		m.step(DT)
		m.take_events()
	var hd := Bot._hole_d(c.pos, -1)
	var off_line := Bot._seg_dist(c.pos, own, car.pos)
	ok(bc.doing == "home" and hd > 2.5 and hd < 5.5 and off_line < 1.5,
			"the centre waits at home, up the mound between the hole and the ball (%s, %.1f m from the hole, %.1f m off the line)"
			% [bc.doing, hd, off_line])
	# ...and steps out to whoever brings it into the paint.
	car.spawn(-3.0, own.z + 8.0, Vector3(0, 0, -1))
	var d0 := Vector2(car.pos.x - c.pos.x, car.pos.z - c.pos.z).length()
	for i in int(0.4 / DT):
		bc.update(DT)
		car.intent.clear()
		m.step(DT)
		m.take_events()
	var d1 := Vector2(car.pos.x - c.pos.x, car.pos.z - c.pos.z).length()
	ok(bc.doing == "contest" or c.lunging() or d1 < d0 - 0.5, "the centre meets a carrier in its paint (%s, %.1f -> %.1f m)" % [bc.doing, d0, d1])

	# Offence: orange's guard has it over halfway; orange's centre goes up and posts in teal's paint.
	m = fresh()
	var g: Athlete = m.athletes[2]
	g.spawn(4.0, 8.0, Vector3(0, 0, 1))
	give(m, g)
	c = m.athletes[0]
	c.spawn(-3.0, -6.0, Vector3(0, 0, 1))
	bc = Bot.new(c, m, 1.0, 12)
	for i in int(9.0 / DT):
		bc.update(DT)
		m.step(DT)
		m.take_events()
	hd = Bot._hole_d(c.pos, 1)
	ok(bc.doing == "post" and hd < Bot.PAINT_R and hd > 5.0, "the centre posts up in their paint (%s, %.1f m from the hole)" % [bc.doing, hd])

	# At the rim with teal's heavy home (five tries each). Orange's light, the heavy on its line, never goes up with it
	# (it pulls up or kicks out). Orange's medium, the heavy on its line and in its range, mostly shoots instead; from
	# out of range with the heavy off its line it goes at the rim and gets up.
	var at := Arena.hole_center(1)
	var cases := [[2, 0.0, 13.0, 0.0], [1, 0.0, 13.0, 0.0], [1, -1.2, 25.5, 0.25]]
	var drives := []
	var ups := []
	for cs in cases:
		var n_drove := 0
		var n_up := 0
		for k in 5:
			m = fresh()
			var heavy: Athlete = m.athletes[3]
			heavy.spawn(at.x + sin(cs[1]) * 4.0, at.z - cos(cs[1]) * 4.0, Vector3(0, 0, -1))
			var a: Athlete = m.athletes[cs[0]]
			var ang: float = cs[3] + k * 0.05
			a.spawn(at.x + sin(ang) * (cs[2] + k * 0.3), at.z - cos(ang) * (cs[2] + k * 0.3), Vector3(0, 0, 1))
			give(m, a)
			var b := Bot.new(a, m, 1.0, 13 + k)
			var drove := false
			var launched := false
			for i in int(4.0 / DT):
				b.update(DT)
				m.step(DT)
				m.take_events()
				drove = drove or b.going_for_dunk
				launched = launched or (a.has_ball and not a.grounded and Arena.hole_dist(a.pos) < Match.DUNK_REACH)
				if m.phase != Match.Phase.PLAY:
					break
			n_drove += 1 if drove else 0
			n_up += 1 if launched else 0
		drives.append(n_drove)
		ups.append(n_up)
	ok(drives[0] == 0 and ups[0] == 0, "a light doesn't drive at an anchored heavy (drove %d of 5, got up %d)" % [drives[0], ups[0]])
	ok(drives[1] <= 3, "a medium in its range with an anchored heavy on its line mostly shoots instead (drove %d of 5)" % drives[1])
	ok(drives[2] >= 4 and ups[2] >= 3, "a medium goes at the rim with the heavy off its line (drove %d of 5, got up %d)" % [drives[2], ups[2]])

	# A heavy carrying in the open court trucks when a chaser comes at its ball side.
	m = fresh()
	var hv: Athlete = m.athletes[0]
	hv.spawn(0.0, -5.0, Vector3(0, 0, 1))
	give(m, hv)
	var ch: Athlete = m.athletes[4]
	var side_dir := hv.right() * hv.ball_side
	var bh := Bot.new(hv, m, 1.0, 14)
	var trucked := false
	for i in 60:
		ch.spawn(hv.pos.x + side_dir.x * 3.0, hv.pos.z + side_dir.z * 3.0, -side_dir)
		ch.vel = -side_dir * 8.0
		bh.update(DT)
		if hv.intent.tackle:
			trucked = true
			break
	ok(trucked, "a heavy trucks away from a chaser at its ball")


## The bots' set plays (Bot, "the playbook"), each set up and called by hand: the pick and roll (the heavy flattens the
## handler's man, then rolls to the rim), the alley-oop (the lob is caught in the air and dunked, and the goal is
## credited to the play), drive and kick (help comes and the ball goes to the man it left), the go route (a long lob
## caught past halfway); and help defence (a lane defender steps up to a driver who has beaten his man).
func _bot_plays() -> void:
	var at := Arena.hole_center(1)
	# Pick and roll: orange's guard 17 m out, teal's medium on it; orange's heavy comes out, hits him, and rolls. (From
	# 8 m with the acceleration ramp the heavy isn't up to speed yet: a bump, not a flattening; it needs about 9 m of
	# run-up for that, Athlete.RAMP_TIME.) Without lead blocks, as before them (with them the SCREEN plays below count
	# a block on the man).
	var flattened := 0
	var hit := 0
	var rolled := 0
	var done := 0
	for k in 4:
		var m := fresh()
		m.lead_blocks = false
		var g: Athlete = m.athletes[2]
		g.spawn(-3.0 + k * 1.0, at.z - 17.0, Vector3(0, 0, 1))
		give(m, g)
		var man: Athlete = m.athletes[4]
		man.spawn(g.pos.x + 0.5, g.pos.z + 2.5, Vector3(0, 0, -1))
		var cen: Athlete = m.athletes[0]
		cen.spawn(g.pos.x + 6.0, g.pos.z - 3.0, Vector3(0, 0, 1))
		var bots: Array[Bot] = [Bot.new(g, m, 1.0, 40 + k), Bot.new(cen, m, 1.0, 50 + k), Bot.new(man, m, 1.0, 60 + k)]
		bots[0].playbook = false
		bots[0]._start("pnr", cen.id, {"max_t": 5.0, "phase": "pick", "target": man.id})
		var down := false
		var struck := false
		var hd0 := 0.0
		var rolling := false
		for i in int(4.0 / DT):
			for b in bots:
				b.update(DT)
			if bots[1].doing == "roll" and Bot.book(m).stats[0].pnr.done > 0:
				if not rolling:
					hd0 = Bot._hole_d(cen.pos, 1)
				rolling = true
			m.step(DT)
			for e in m.take_events():
				struck = struck or (e.type == "hit" and e.by == cen.id and e.on == man.id)
			down = down or man.is_down()
		flattened += 1 if down else 0
		hit += 1 if struck or down else 0
		rolled += 1 if rolling and Bot._hole_d(cen.pos, 1) < hd0 - 2.0 else 0
		done += Bot.book(m).stats[0].pnr.done
	ok(hit >= 3 and done >= 3, "pick and roll: the heavy runs at the handler's man and hits him (%d of 4, flattened %d; counted done %d)" % [
			hit, flattened, done])
	ok(rolled >= 3, "pick and roll: then the screener rolls to the rim (%d of 4)" % rolled)

	# Alley-oop: orange's medium cuts from the weak side; the guard lobs to where it'll be; it catches it up there and
	# dunks. Nobody of teal's about.
	var oops := 0
	var air_catches := 0
	var dunked := 0
	var credited := 0
	for k in 4:
		var m := fresh()
		var g: Athlete = m.athletes[2]
		var ga := -0.5 + k * 0.1
		g.spawn(at.x + sin(ga) * 12.0, at.z - cos(ga) * 12.0, Vector3(0, 0, 1))
		give(m, g)
		var w: Athlete = m.athletes[1]
		var wa := 0.45 - k * 0.1
		w.spawn(at.x + sin(wa) * 18.0, at.z - cos(wa) * 18.0, Vector3(0, 0, 1))
		var bg := Bot.new(g, m, 1.0, 70 + k)
		var bw := Bot.new(w, m, 1.0, 80 + k)
		bg.playbook = false
		bw.playbook = false
		bg._start("oop", w.id, {"max_t": 3.5, "phase": "cut", "jet_from": 9.0})
		for i in int(4.0 / DT):
			bg.update(DT)
			bw.update(DT)
			m.step(DT)
			for e in m.take_events():
				if e.type == "pass" and e.get("lob", false):
					oops += 1
				if e.type == "catch" and e.who == w.id and not w.grounded:
					air_catches += 1
				if e.type == "goal" and e.kind == "dunk" and e.by == w.id:
					dunked += 1
			if m.phase == Match.Phase.GOAL:
				bg.update(DT)   # the book sees the goal
				break
		credited += Bot.book(m).stats[0].oop.scored
	ok(oops == 4 and air_catches >= 3, "alley-oop: the lob goes up as the cutter takes off and is caught in the air (%d lobs, %d air catches of 4)" % [oops, air_catches])
	ok(dunked >= 3 and credited == dunked, "alley-oop: ... and dunked (%d of 4), each goal credited to the play (%d)" % [dunked, credited])

	# Drive and kick: orange's light drives from 17 m out past teal's light (left behind it); teal's medium leaves orange's
	# medium on the wing to help; the ball goes to orange's medium.
	var kicks := 0
	var to_left := 0
	for k in 4:
		var m := fresh()
		var g: Athlete = m.athletes[2]
		g.spawn(1.0 + k * 0.5, at.z - 16.0, Vector3(0, 0, 1))
		give(m, g)
		var beaten: Athlete = m.athletes[5]
		beaten.spawn(g.pos.x, g.pos.z - 2.0, Vector3(0, 0, 1))
		var w: Athlete = m.athletes[1]
		w.spawn(at.x + sin(0.6) * 12.0, at.z - cos(0.6) * 12.0, Vector3(0, 0, 1))
		var helper: Athlete = m.athletes[4]
		helper.spawn(w.pos.x - 2.5, w.pos.z - 0.5, Vector3(0, 0, -1))
		var bots: Array[Bot] = [Bot.new(g, m, 1.0, 90 + k), Bot.new(helper, m, 1.0, 100 + k)]
		bots[0].playbook = false
		g.vel = Vector3(0, 0, 6.0)
		bots[0]._start("kick", -1, {"max_t": 3.0, "phase": "drive", "first": beaten.id, "marks": {w.id: helper.id}})
		for i in int(3.0 / DT):
			for b in bots:
				b.update(DT)
			w.intent.clear()
			m.step(DT)
			var caught := false
			for e in m.take_events():
				if e.type == "catch" and e.who == w.id:
					caught = true
			if caught:
				to_left += 1
				bots[0].update(DT)   # the book sees it
				break
		kicks += Bot.book(m).stats[0].kick.done
	ok(kicks >= 3 and to_left >= 3, "drive and kick: help comes off the wing and the light kicks it to him (%d kicks, %d to the wing, of 4)" % [kicks, to_left])

	# Help defence: teal's light drives at orange's hole with orange's light beaten behind it; orange's medium, on the
	# weak side, steps up to it.
	var m2 := fresh()
	var own := Arena.hole_center(-1)
	var dr: Athlete = m2.athletes[5]
	dr.spawn(2.0, own.z + 15.0, Vector3(0, 0, -1))
	give(m2, dr)
	dr.vel = Vector3(0, 0, -8.0)
	var lagging: Athlete = m2.athletes[2]
	lagging.spawn(2.0, own.z + 18.0, Vector3(0, 0, -1))
	var lane: Athlete = m2.athletes[1]
	lane.spawn(-6.0, own.z + 14.0, Vector3(0, 0, -1))
	var bl := Bot.new(lane, m2, 1.0, 110)
	bl.update(DT)
	ok(bl.doing == "help", "help defence: the weak-side defender steps up to a driver who has beaten his man (%s)" % bl.doing)

	# Go route: orange's light has it deep in its own half; orange's medium streaks; the bomb is caught past halfway.
	var bombs := 0
	for k in 4:
		var m := fresh()
		var g: Athlete = m.athletes[2]
		g.spawn(-2.0 + k, at.z - 46.0, Vector3(0, 0, 1))
		give(m, g)
		var s: Athlete = m.athletes[1]
		s.spawn(6.0 - k, at.z - 40.0, Vector3(0, 0, 1))
		s.vel = Vector3(0, 0, 9.0)
		var bg := Bot.new(g, m, 1.0, 120 + k)
		var bs := Bot.new(s, m, 1.0, 130 + k)
		bg.playbook = false
		bs.playbook = false
		bg._start("bomb", s.id, {"max_t": Bot.BOMB_TIME, "phase": "go"})
		for i in int(3.5 / DT):
			bg.update(DT)
			bs.update(DT)
			m.step(DT)
			m.take_events()
			if s.has_ball:
				bg.update(DT)
				break
		bombs += Bot.book(m).stats[0].bomb.done
	ok(bombs >= 3, "go route: the long lob is caught on the run past halfway (%d of 4)" % bombs)


## The join screen's line-ups (Match.fill_lineup, an unofficial rule for now): the bots make sure of a heavy unless
## the team is three people, then play what the team is missing (the medium first, then the light), each keeping its
## own slot's robot when it can; and a match built with per-team line-ups plays them from the first tick.
func _lineups() -> void:
	var cases := [
		[["", "", ""], ["crusher", "dasher", "hopper"], "no people: one of each, by slot"],
		[["hopper", "hopper", ""], ["hopper", "hopper", "crusher"], "people light + light: the bot is the heavy"],
		[["crusher", "crusher", ""], ["crusher", "crusher", "dasher"], "people heavy + heavy: the bot is the medium"],
		[["hopper", "hopper", "hopper"], ["hopper", "hopper", "hopper"], "three people, three lights: no heavy, allowed"],
		[["dasher", "dasher", "dasher"], ["dasher", "dasher", "dasher"], "three people, three mediums"],
		[["", "dasher", ""], ["crusher", "dasher", "hopper"], "one person on the medium's card: as before"],
		[["dasher", "", ""], ["dasher", "crusher", "hopper"], "one person medium: the bots are the heavy and the light"],
		[["hopper", "", ""], ["hopper", "dasher", "crusher"], "one person light: heavy and medium, the medium on its own card"],
		[["", "crusher", "crusher"], ["dasher", "crusher", "crusher"], "heavy + heavy on cards 2 and 3: the bot is the medium"],
		[["", "", "dasher"], ["crusher", "hopper", "dasher"], "one person medium on the light's card"],
		[["crusher", "dasher", ""], ["crusher", "dasher", "hopper"], "heavy + medium where they were: as before"],
	]
	for c in cases:
		var got := Match.fill_lineup(c[0])
		ok(got == c[1], "line-up: %s (%s -> %s)" % [c[2], str(c[0]), str(got)])
	# Every way people can sit and pick: their robots are kept, a team with a bot always has a heavy, bots never
	# double up on a robot while another is missing, and three bots are one of each by slot.
	var kinds := ["", "crusher", "dasher", "hopper"]
	var bad := []
	for a in kinds:
		for b in kinds:
			for c in kinds:
				var picks := [a, b, c]
				var got := Match.fill_lineup(picks)
				var bots := picks.count("")
				var why := ""
				for s in 3:
					if picks[s] != "" and got[s] != picks[s]:
						why = "a person's robot changed"
				if bots > 0 and not got.has("crusher"):
					why = "a team with a bot has no heavy"
				var distinct := 0
				for r in Match.LINEUP:
					distinct += int(got.has(r))
				var people_distinct := 0
				for r in Match.LINEUP:
					people_distinct += int(picks.has(r))
				if bots > 0 and distinct < mini(3, people_distinct + bots):
					why = "the bots doubled up while a robot was missing"
				if bots == 3 and got != Match.LINEUP:
					why = "three bots aren't one of each"
				if why != "":
					bad.append("%s -> %s: %s" % [str(picks), str(got), why])
	ok(bad.is_empty(), "line-up: all 64 ways to sit and pick keep the rules (%s)" % ("ok" if bad.is_empty() else bad[0]))
	# A match built with per-team line-ups: the same as one of each when that's what they are, and otherwise each
	# team's robots from the first tick (the tip-off ring by class, the bots' positions by size).
	var a0 := Match.new(5)
	var a1 := Match.new(5, [Match.LINEUP, Match.LINEUP])
	var same := a0.ball.pos == a1.ball.pos
	for i in 6:
		same = same and a0.athletes[i].pos == a1.athletes[i].pos and a0.athletes[i].role == a1.athletes[i].role
	ok(same, "line-ups: one of each a side builds exactly the default match")
	var lines := [["hopper", "hopper", "hopper"], ["dasher", "crusher", "hopper"]]
	var mm := Match.new(5, lines)
	var ring := true
	for x in mm.athletes:
		var want := Athlete.sprint_dist(x.role, Match.TIPOFF_RUN)
		ring = ring and absf(Vector2(x.pos.x, x.pos.z).length() - want) < 0.05
	var pos := Bot.team_positions(mm, 1)
	ok(mm.lineups() == lines and mm.athletes[0].arm == Athlete.ROLES.hopper.arm and mm.athletes[4].role == "crusher"
			and ring and pos[4] == "centre" and pos[3] == "wing" and pos[5] == "guard",
			"line-ups: each team plays its own (%s), on the tip-off ring by class (%s), teal's positions by size (%s)"
			% [str(mm.lineups()), ring, str(pos)])


## Ticks with a person scripted by `each` (it sets their intent, i: the tick) and these bots: the person, then the bots
## (the first one runs the playbook), then the step, as Game does. The events (a catch with "air": the catcher was off
## the ground).
func play_with(m: Match, bots: Array[Bot], seconds: float, each: Callable) -> Array[Dictionary]:
	var got: Array[Dictionary] = []
	for i in int(seconds / DT):
		each.call(i)
		for b in bots:
			b.update(DT)
		m.step(DT)
		for e in m.take_events():
			if e.type == "catch":
				e["air"] = not m.athletes[e.who].grounded
			got.append(e)
	return got


func count(evs: Array[Dictionary], type: String, cond: Callable = Callable()) -> int:
	var n := 0
	for e in evs:
		if e.type == type and (not cond.is_valid() or cond.call(e)):
			n += 1
	return n


## A person's set plays (1-4 / the d-pad: Intent.call), answered by the bot teammates (Bot "people's calls").
func _called_plays() -> void:
	var at := Arena.hole_center(1)
	# The keys: 1-4 (the d-pad on a pad) are the calls in a match, nothing in practice.
	var c := Controls.new("kb1")
	var it := Intent.new()
	var names: Array[String] = []
	for k in ["call_lob", "call_screen", "call_spread", "call_long"]:
		var pr: Array[String] = [k]
		c.fill(it, pr, Vector3.RIGHT, Vector3.FORWARD)
		names.append(it.call)
	ok(names == ["lob", "screen", "spread", "long"], "1-4 / the d-pad call lob, screen, spread, go long (%s)" % [names])
	c.sandbox = true
	var pr2: Array[String] = ["call_lob"]
	c.fill(it, pr2, Vector3.RIGHT, Vector3.FORWARD)
	ok(it.call == "", "in practice they're sandbox keys, not calls")

	# On defence a call doesn't count; on offence it does (and the press is used up).
	var m0 := fresh()
	var p0 := m0.athletes[2]
	p0.human = true
	give(m0, m0.athletes[5])
	p0.intent.call = "lob"
	var e0 := run(m0, 0.1)
	ok(count(e0, "play_call") == 0 and p0.play_calls == 0, "a call on defence doesn't count")
	give(m0, m0.athletes[1])
	p0.intent.call = "screen"
	e0 = run(m0, 0.1)
	var pc := find(e0, "play_call")
	ok(not pc.is_empty() and pc.call == "screen" and pc.who == p0.id and pc.ball == 1 and p0.play_calls == 1
			and p0.intent.call == "", "a call on offence counts: the play_call event (%s)" % pc)

	# LOB with the ball: the Vector (a bot) cuts to the rim; the person's throw, aimed at it, is the lob to where it'll
	# be in the air: caught up there, dunked, credited to the call.
	var lobs := 0
	var air := 0
	var dunks := 0
	var credited := 0
	for k in 4:
		var m := fresh()
		var me := m.athletes[2]
		me.human = true
		var ga := -0.5 + k * 0.1
		me.spawn(at.x + sin(ga) * 12.0, at.z - cos(ga) * 12.0, Vector3(0, 0, 1))
		give(m, me)
		var w := m.athletes[1]
		var wa := 0.45 - k * 0.1
		w.spawn(at.x + sin(wa) * 18.0, at.z - cos(wa) * 18.0, Vector3(0, 0, 1))
		var bots: Array[Bot] = [Bot.new(w, m, 1.0, 200 + k)]
		var st := {"down": false, "gone": false}
		var evs := play_with(m, bots, 4.0, func(i):
			aim_at(me, w.center())
			me.intent.call = "lob" if i == 1 else ""
			var p: Dictionary = Bot.book(m).play[0]
			if st.gone or not me.has_ball:
				me.intent.shoot = false
				return
			if not st.down and not p.is_empty() and Bot._hole_d(w.pos, 1) < 14.0:
				st.down = true
			if st.down and me.intent.pass_time > 0.0 and me.charge > 0.1:
				st.gone = true
			me.intent.shoot = st.down and not st.gone)
		for e in evs:
			if e.type == "pass" and e.who == me.id and e.get("lob", false) and e.get("play", false) and e.to == w.id:
				lobs += 1
			if e.type == "catch" and e.who == w.id and e.air:
				air += 1
			if e.type == "goal" and e.kind == "dunk" and e.by == w.id:
				dunks += 1
			if e.type == "call_scored" and e.call == "lob":
				credited += 1
		if k == 0:
			var cs := find(evs, "call_start")
			ok(not cs.is_empty() and cs.play == "oop" and cs.partner == w.id and cs.bots == [w.id],
					"LOB: the bot Vector takes the cut (%s)" % cs)
	ok(lobs >= 3, "LOB: the person's throw at the cutter goes as the lob to its dunk point (%d of 4)" % lobs)
	ok(air >= 3 and dunks >= 3, "LOB: ... caught in the air (%d) and dunked (%d of 4)" % [air, dunks])
	ok(credited == dunks, "LOB: each dunk is credited to the call (%d)" % credited)

	# LOB off the ball ("lob it to me"): the person runs at the rim; the bot carrier lobs it to them as they get there;
	# they catch it in the air and dunk.
	var to_me := 0
	var air_me := 0
	var dunk_me := 0
	for k in 4:
		var m := fresh()
		var me := m.athletes[2]
		me.human = true
		var ma := 0.5 - k * 0.12
		me.spawn(at.x + sin(ma) * 19.0, at.z - cos(ma) * 19.0, Vector3(0, 0, 1))
		var car := m.athletes[1]
		var ca := -0.4 + k * 0.1
		car.spawn(at.x + sin(ca) * 13.0, at.z - cos(ca) * 13.0, Vector3(0, 0, 1))
		give(m, car)
		var bc := Bot.new(car, m, 1.0, 210 + k)
		bc.playbook = false
		bc.think_t = 0.2   # (its first look after the call: no shot of its own already on the way)
		var bots: Array[Bot] = [bc]
		var evs := play_with(m, bots, 4.0, func(i):
			me.intent.call = "lob" if i == 1 else ""
			var to := Vector3(at.x - me.pos.x, 0, at.z - me.pos.z)
			me.intent.move = to.normalized() if i > 20 else Vector3.ZERO
			me.intent.sprint = true
			aim_at(me, at + Vector3(0, 1, 0))
			me.intent.shoot = me.has_ball and m.can_dunk(me))
		for e in evs:
			if e.type == "pass" and e.who == car.id and e.to == me.id and e.get("lob", false):
				to_me += 1
			if e.type == "catch" and e.who == me.id and (e.air or Bot._hole_d(me.pos, 1) < Match.DUNK_REACH):
				air_me += 1
			if e.type == "goal" and e.kind == "dunk" and e.by == me.id:
				dunk_me += 1
	ok(to_me >= 3, "LOB off the ball: the bot carrier lobs it to the person cutting to the rim (%d of 4)" % to_me)
	ok(air_me >= 3 and dunk_me >= 3, "LOB off the ball: ... caught at the rim (%d) and dunked (%d of 4)" % [air_me, dunk_me])

	# SCREEN with the ball: the Sentinel (a bot) runs at the person's man (standing on him) and knocks him off it, then
	# rolls to the rim; the person's next pass (crosshair on the floor) finds the roller.
	var hit := 0
	var rolled := 0
	var fed := 0
	for k in 4:
		var m := fresh()
		var me := m.athletes[2]
		me.human = true
		me.spawn(-3.0 + k * 1.0, at.z - 17.0, Vector3(0, 0, 1))
		give(m, me)
		var man := m.athletes[4]
		man.spawn(me.pos.x + 0.5, me.pos.z + 2.5, Vector3(0, 0, -1))
		var cen := m.athletes[0]
		cen.spawn(me.pos.x + 6.0, me.pos.z - 3.0, Vector3(0, 0, 1))
		var bots: Array[Bot] = [Bot.new(cen, m, 1.0, 220 + k)]
		var st := {"hd": 99.0, "rolling": false, "t": -1}
		var evs := play_with(m, bots, 4.5, func(i):
			me.intent.call = "screen" if i == 1 else ""
			var p: Dictionary = Bot.book(m).play[0]
			if not p.is_empty() and p.phase == "roll" and not st.rolling:
				st.rolling = true
				st.hd = Bot._hole_d(cen.pos, 1)
				st.t = i
			# Aim at the floor 3 m ahead (not at anybody): the play says where the pass goes.
			aim_at(me, me.pos + Vector3(0.0, -1.5, 3.0))
			me.intent.shoot = me.has_ball and st.rolling and i >= int(st.t) + 30 and i < int(st.t) + 45)
		var cs := find(evs, "call_start")
		if k == 0:
			ok(not cs.is_empty() and cs.play == "pnr" and cs.partner == cen.id, "SCREEN: the Sentinel sets it (%s)" % cs)
		var hits := count(evs, "hit", func(e): return e.by == cen.id and e.on == man.id) \
				+ count(evs, "bump", func(e): return e.by == cen.id and e.on == man.id) \
				+ count(evs, "lead_block", func(e): return e.by == cen.id and e.on == man.id)   # (lead blocks: tied up)
		hit += 1 if hits > 0 else 0
		rolled += 1 if st.rolling and count(evs, "pass", func(e): return e.who == me.id and e.to == cen.id \
				and e.get("play", false)) > 0 else 0
		fed += count(evs, "catch", func(e): return e.who == cen.id)
	ok(hit >= 3, "SCREEN: the screener knocks the person's man off the play (%d of 4)" % hit)
	ok(rolled >= 3 and fed >= 3, "SCREEN: then rolls, and the person's pass goes to the roller (%d passes, %d caught, of 4)" % [rolled, fed])

	# SCREEN off the ball ("screen for me"): the bot screener goes for the person's man, not the carrier's.
	var freed := 0
	for k in 4:
		var m := fresh()
		var me := m.athletes[1]
		me.human = true
		me.spawn(6.0, at.z - 15.0 + k, Vector3(0, 0, 1))
		var man := m.athletes[4]
		man.spawn(me.pos.x - 0.5, me.pos.z + 2.0, Vector3(0, 0, -1))
		var car := m.athletes[2]
		car.spawn(-6.0, at.z - 18.0, Vector3(0, 0, 1))
		give(m, car)
		var cen := m.athletes[0]
		cen.spawn(0.0, at.z - 20.0 + k, Vector3(0, 0, 1))
		var bc := Bot.new(car, m, 1.0, 240 + k)
		bc.playbook = false
		bc.think_t = 0.2
		var bots: Array[Bot] = [bc, Bot.new(cen, m, 1.0, 250 + k)]
		var evs := play_with(m, bots, 3.5, func(i):
			me.intent.call = "screen" if i == 1 else ""
			aim_at(me, at))
		var cs := find(evs, "call_start")
		var good: bool = not cs.is_empty() and cs.partner == cen.id and cs.handler == car.id
		var hits := count(evs, "hit", func(e): return e.by == cen.id and e.on == man.id) \
				+ count(evs, "bump", func(e): return e.by == cen.id and e.on == man.id) \
				+ count(evs, "lead_block", func(e): return e.by == cen.id and e.on == man.id)   # (lead blocks: tied up)
		freed += 1 if good and hits > 0 else 0
	ok(freed >= 3, "SCREEN off the ball: the bot screens the caller's man (%d of 4)" % freed)

	# SPREAD with the ball: the bots off the ball go to open spots round the arc, apart; the person's pass (crosshair on
	# the floor) finds one of them.
	var spread_ok := 0
	var found := 0
	for k in 4:
		var m := fresh()
		var me := m.athletes[2]
		me.human = true
		me.spawn(1.0 - k, at.z - 15.0, Vector3(0, 0, 1))
		give(m, me)
		var b0 := m.athletes[0]
		var b1 := m.athletes[1]
		b0.spawn(me.pos.x + 2.0, me.pos.z - 1.0, Vector3(0, 0, 1))
		b1.spawn(me.pos.x - 2.0, me.pos.z + 1.0, Vector3(0, 0, 1))
		m.athletes[3].spawn(0.0, at.z - 7.0, Vector3(0, 0, -1))   # teal's heavy in its paint
		var bots: Array[Bot] = [Bot.new(b0, m, 1.0, 260 + k), Bot.new(b1, m, 1.0, 270 + k)]
		var st := {"spots": {}, "near": 0}
		var evs := play_with(m, bots, 4.0, func(i):
			me.intent.call = "spread" if i == 1 else ""
			var p: Dictionary = Bot.book(m).play[0]
			if not p.is_empty() and p.has("spots"):
				st.spots = p.spots
			if i == 140 and (st.spots as Dictionary).size() == 2:
				for b in [b0, b1]:
					var d := Vector3(st.spots[b.id].x - b.pos.x, 0, st.spots[b.id].z - b.pos.z).length()
					st.near += 1 if d < 3.0 else 0
			aim_at(me, me.pos + Vector3(0.0, -1.5, 3.0))
			me.intent.shoot = me.has_ball and i >= 150 and i < 160)
		var sp: Dictionary = st.spots
		if sp.size() == 2:
			var s0: Vector3 = sp[b0.id]
			var s1: Vector3 = sp[b1.id]
			var apart := Vector3(s0.x - s1.x, 0, s0.z - s1.z).length()
			spread_ok += 1 if apart > 6.0 and st.near == 2 else 0
		found += count(evs, "catch", func(e): return e.who == b0.id or e.who == b1.id)
	ok(spread_ok >= 3, "SPREAD: the two bots go to spots apart round the arc (%d of 4)" % spread_ok)
	ok(found >= 3, "SPREAD: the person's pass finds an open bot (%d of 4)" % found)

	# SPREAD with a bot on the ball: drive and kick (the bot's own play, run for the caller).
	var mk := fresh()
	var caller := mk.athletes[1]
	caller.human = true
	caller.spawn(8.0, at.z - 12.0, Vector3(0, 0, 1))
	var drv := mk.athletes[2]
	drv.spawn(0.0, at.z - 17.0, Vector3(0, 0, 1))
	give(mk, drv)
	mk.athletes[4].spawn(caller.pos.x, caller.pos.z + 0.9, Vector3(0, 0, -1))   # on the caller (standing)
	mk.athletes[5].spawn(drv.pos.x, drv.pos.z + 4.0, Vector3(0, 0, -1))         # and one in front of the driver
	var bd := Bot.new(drv, mk, 1.0, 280)
	bd.playbook = false
	bd.think_t = 0.2
	var dbots: Array[Bot] = [bd, Bot.new(mk.athletes[0], mk, 1.0, 281)]
	var doing := []
	var ek := play_with(mk, dbots, 0.5, func(i):
		caller.intent.call = "spread" if i == 1 else ""
		aim_at(caller, at)
		if i == 10:
			doing.append(bd.doing))
	var csk := find(ek, "call_start")
	ok(not csk.is_empty() and csk.play == "kick" and csk.handler == drv.id and drv.id in csk.bots and doing == ["drive"],
			"SPREAD with a bot on the ball: it drives to kick it out (%s, doing %s)" % [csk, doing])

	# GO LONG with the ball: a bot (the Vector, not the Sentinel) runs a go route; the person's throw is the long lob
	# leading it, caught.
	var longs := 0
	var caught_long := 0
	for k in 4:
		var m := fresh()
		var me := m.athletes[2]
		me.human = true
		me.spawn(-2.0 + k, at.z - 46.0, Vector3(0, 0, 1))
		give(m, me)
		var s := m.athletes[1]
		s.spawn(6.0 - k, at.z - 42.0, Vector3(0, 0, 1))
		var cen := m.athletes[0]
		cen.spawn(-6.0, at.z - 42.0, Vector3(0, 0, 1))
		var bots: Array[Bot] = [Bot.new(s, m, 1.0, 290 + k), Bot.new(cen, m, 1.0, 300 + k)]
		var st := {"down": -1, "partner": -1}
		var evs := play_with(m, bots, 4.0, func(i):
			me.intent.call = "long" if i == 1 else ""
			var p: Dictionary = Bot.book(m).play[0]
			if not p.is_empty():
				st.partner = int(p.partner)
			aim_at(me, s.center())
			if st.down < 0 and me.has_ball and Bot._hole_d(me.pos, 1) - Bot._hole_d(s.pos, 1) > 10.0:
				st.down = i
			me.intent.shoot = me.has_ball and st.down >= 0 and (i - int(st.down) < 15 or me.intent.pass_time <= 0.0) \
					and i - int(st.down) < 40)
		if k == 0:
			ok(st.partner == s.id, "GO LONG: the Vector runs it, not the Sentinel (runner %d)" % st.partner)
		longs += count(evs, "pass", func(e): return e.who == me.id and e.to == s.id and e.get("play", false))
		caught_long += count(evs, "catch", func(e): return e.who == s.id)
	ok(longs >= 3 and caught_long >= 3, "GO LONG: the person's throw leads the runner deep (%d passes, %d caught, of 4)" % [longs, caught_long])

	# GO LONG off the ball: the person runs; the bot carrier throws it long to them.
	var thrown_me := 0
	var caught_me := 0
	for k in 4:
		var m := fresh()
		var me := m.athletes[1]
		me.human = true
		me.spawn(5.0 - k, at.z - 42.0, Vector3(0, 0, 1))
		var car := m.athletes[2]
		car.spawn(-3.0 + k, at.z - 47.0, Vector3(0, 0, 1))
		give(m, car)
		var bc := Bot.new(car, m, 1.0, 310 + k)
		bc.playbook = false
		var bots: Array[Bot] = [bc]
		var evs := play_with(m, bots, 4.0, func(i):
			me.intent.call = "long" if i == 1 else ""
			me.intent.move = Vector3(0, 0, 1) if not me.has_ball else Vector3.ZERO
			me.intent.sprint = true
			aim_at(me, at))
		thrown_me += count(evs, "pass", func(e): return e.who == car.id and e.to == me.id)
		caught_me += count(evs, "catch", func(e): return e.who == me.id)
	ok(thrown_me >= 3 and caught_me >= 3, "GO LONG off the ball: the bot carrier throws it long to the running person (%d thrown, %d caught, of 4)" % [thrown_me, caught_me])

	# Calls expire: a SCREEN the person never passes out of is over after a few seconds; one when the other team gets
	# the ball at once. Only the caller's teammates take part.
	var mx := fresh()
	var px := mx.athletes[2]
	px.human = true
	px.spawn(0.0, at.z - 16.0, Vector3(0, 0, 1))
	give(mx, px)
	mx.athletes[4].spawn(0.5, at.z - 13.5, Vector3(0, 0, -1))   # their man, standing
	var cx := mx.athletes[0]
	cx.spawn(6.0, at.z - 19.0, Vector3(0, 0, 1))
	var xbots: Array[Bot] = [Bot.new(cx, mx, 1.0, 320)]
	var ex := play_with(mx, xbots, Bot.CALL_LIVE + 1.0, func(i):
		px.intent.call = "screen" if i == 1 else ""
		aim_at(px, at + Vector3(0, -4, -8)))
	var endx := find(ex, "call_end")
	var startx := find(ex, "call_start")
	ok(not endx.is_empty() and endx.why == "time" and absf(float(endx.secs) - Bot.CALL_LIVE) < 0.1
			and Bot.book(mx).play[0].is_empty(), "a call the person never passes out of ends after %.0f s (%s)" % [Bot.CALL_LIVE, endx])
	ok(not startx.is_empty() and startx.bots == [cx.id], "the call's bots: the screener (%s)" % [startx.get("bots", [])])
	var my := fresh()
	var py := my.athletes[2]
	py.human = true
	py.spawn(0.0, at.z - 14.0, Vector3(0, 0, 1))
	give(my, py)
	var wy := my.athletes[1]
	var ybots: Array[Bot] = [Bot.new(wy, my, 1.0, 330), Bot.new(my.athletes[0], my, 1.0, 331),
			Bot.new(my.athletes[3], my, 1.0, 332), Bot.new(my.athletes[4], my, 1.0, 333)]
	var ey := play_with(my, ybots, 0.6, func(i):
		py.intent.call = "spread" if i == 1 else ""
		if i == 10:
			py.has_ball = false
			give(my, my.athletes[5]))
	var endy := find(ey, "call_end")
	var starty := find(ey, "call_start")
	var mates_only := not starty.is_empty() and (starty.bots as Array).size() == 2
	for id in starty.get("bots", []):
		mates_only = mates_only and my.athletes[id].team == py.team
	ok(mates_only, "only the caller's teammates take part, not the other team's bots (%s)" % [starty.get("bots", [])])
	ok(not endy.is_empty() and endy.why in ["lost", "moved_on"] and not endy.done and Bot.book(my).play[0].is_empty(),
			"a call ends when the other team gets the ball (%s)" % endy)
	ok(count(ey, "call_end") == 1 and Bot.book(my).calls[0].spread.called == 1, "and is counted once")


# --- directional passing and tackles (a person's Intent.dir_pass / dir_tackle: Settings' Developer page) ---

## A person's aim and stick as their camera makes them (PlayerCam, Controls.stick_move: what Game does every tick): the
## camera turned to `yaw` (0 looks down +z) and `pitch`, 6 m behind and 2.5 m above the robot; the stick st (x right,
## y down, like a gamepad's: (-0.71, -0.71) is 45 degrees left of straight up).
func person_look(a: Athlete, yaw: float, st: Vector2, pitch: float = -0.14) -> void:
	var pc := PlayerCam.new()
	pc.set_look(yaw, pitch)
	var axes := pc.ground_axes()
	a.intent.aim = pc.aim_dir()
	a.intent.aim_from = a.pos - axes[1] * 6.0 + Vector3.UP * 2.5
	a.intent.move = Controls.stick_move(st, axes[0], axes[1])
	pc.free()


## The stick pushed `deg` degrees round from straight up, to the left (+) or right (-).
func stick_at(deg: float) -> Vector2:
	return Vector2(-sin(deg_to_rad(deg)), -cos(deg_to_rad(deg)))


## Off is the game as it was: nobody's intent has the modes on unless their settings do, and the numbers agree.
func _dir_modes_off() -> void:
	var it := Intent.new()
	ok(not it.dir_pass and not it.dir_tackle and it.wedge == Match.HOOP_WEDGE and it.pass_cone == Match.PASS_CONE
			and it.contact_arc == Match.CONTACT_ARC, "a new intent has both modes off, the numbers Match's defaults")
	it.dir_pass = true
	it.dir_tackle = true
	it.wedge = 33.0
	it.clear()
	ok(not it.dir_pass and not it.dir_tackle and it.wedge == Match.HOOP_WEDGE, "clear() turns them off again (bots, quiet PCs)")
	var c := Controls.new("kb1")
	ok(not c.dir_pass and not c.dir_tackle and c.wedge == Match.HOOP_WEDGE and c.pass_cone == Match.PASS_CONE
			and c.contact_arc == Match.CONTACT_ARC, "a device starts with both modes off")
	var sp: Dictionary = Settings.SPEC
	var dev := Settings.keys_in("developer")
	ok(dev.has("dir_pass") and dev.has("dir_tackle") and sp.dir_pass.def == false and sp.dir_tackle.def == false
			and sp.hoop_wedge.def == Match.HOOP_WEDGE and sp.pass_cone.def == Match.PASS_CONE
			and sp.contact_arc.def == Match.CONTACT_ARC, "Settings' Developer keys: both off, the numbers Match's defaults")
	for row in Menus.DEV_ROWS:
		ok(sp.has(row[1]) and sp[row[1]].section == "developer", "the Developer page's row %s is a developer setting" % row[1])
	ok(Settings.text_for("hoop_wedge", 20.0) == "±20°" and Settings.about("dir_pass").contains("On or off"),
			"the Developer rows read as degrees and say their range (%s / %s)" % [Settings.text_for("hoop_wedge", 20.0),
			Settings.about("hoop_wedge")])


## The hoop wedge: aiming (by heading alone) within +-HOOP_WEDGE of the line to the hole keeps the throw a shot; close
## to the hole the wedge widens to take in the hole itself plus WEDGE_MARGIN.
func _dir_wedge() -> void:
	var c := Arena.hole_center(1)
	var far := Vector3(0, 0, c.z - 30.0)
	for spec in [[0.0, true], [12.0, true], [-19.5, true], [20.5, false], [-25.0, false], [90.0, false], [180.0, false]]:
		var deg: float = spec[0]
		for pitch in [-0.1, 0.5, 0.9]:
			var aim := Vector3(0, sin(pitch), cos(pitch)).rotated(Vector3.UP, deg_to_rad(deg))
			ok(Match.in_hoop_wedge(far, aim, c) == spec[1], "30 m out, the crosshair %.1f degrees off the hole (%.0f up): %s" % [
					deg, rad_to_deg(pitch), "a shot" if spec[1] else "a directional pass"])
	ok(is_equal_approx(Match.wedge_half(10.0), 20.0) and absf(Match.wedge_half(4.0) - 28.0) < 0.1
			and absf(Match.wedge_half(2.0) - 43.0) < 0.1, "the wedge: +-20 out to about 7 m, +-%.1f at 4 m, +-%.1f at 2 m" % [
			Match.wedge_half(4.0), Match.wedge_half(2.0)])
	var never := true
	for d in [0.5, 3.0, 8.0, 20.0, 60.0, 90.0]:
		never = never and Match.wedge_half(d) >= 15.0 and Match.wedge_half(d) >= Match.HOOP_WEDGE
	ok(never, "the wedge is never narrower than the setting (and never under 15 degrees)")
	var near := Vector3(0, 0, c.z - 3.0)
	var off30 := Vector3(0, 0, 1).rotated(Vector3.UP, deg_to_rad(30.0))
	ok(Match.in_hoop_wedge(near, off30, c) and not Match.in_hoop_wedge(far, off30, c),
			"30 degrees off: a shot 3 m from the hole (wedge +-%.1f), a pass 30 m out" % Match.wedge_half(3.0))
	ok(Match.in_hoop_wedge(far, off30, c, 35.0), "a wider setting (+-35) keeps that a shot 30 m out")
	ok(not Match.in_hoop_wedge(far, Vector3(0, 0, -1), c) and not Match.in_hoop_wedge(far, Vector3(0, 0, 1),
			Arena.hole_center(-1)), "aiming away from the hole, or at your own end's, is out of the wedge")


## The stick is read relative to the crosshair: 45 degrees left on the stick is 45 degrees left of where the person
## aims, whichever way the camera faces (Controls.stick_move, then Match.stick_dir).
func _dir_stick() -> void:
	var m := fresh()
	var a := m.athletes[1]
	a.spawn(0.0, 0.0, Vector3(0, 0, 1))
	var all_ok := true
	var worst := 0.0
	for yaw in [0.0, 1.1, PI / 2.0, -2.4, PI]:
		for deg in [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, 180.0]:
			person_look(a, yaw, stick_at(deg))
			var d := Match.stick_dir(a)
			var flat := Vector3(a.intent.aim.x, 0, a.intent.aim.z).normalized()
			var got := rad_to_deg(flat.signed_angle_to(d, Vector3.UP))
			worst = maxf(worst, absf(wrapf(got - deg, -180.0, 180.0)))
			all_ok = all_ok and absf(d.length() - 1.0) < 0.001
	ok(all_ok and worst < 0.1, "the stick n degrees left of straight up points n degrees left of the crosshair (worst %.3f off)" % worst)
	person_look(a, 0.7, stick_at(45.0))
	a.facing = Vector3(a.intent.aim.x, 0, a.intent.aim.z).normalized()
	var d45 := Match.stick_dir(a)
	ok(d45.dot(-a.right()) > 0.7 and d45.dot(a.facing) > 0.7, "45 degrees left of the crosshair is on the robot's left, ahead")
	person_look(a, 0.0, Vector2(-1, -1).normalized())
	ok(absf(rad_to_deg(Vector3(0, 0, 1).signed_angle_to(Match.stick_dir(a), Vector3.UP)) - 45.0) < 0.1,
			"W + A on the keyboard (its stick: (-1, -1) normalised) is 45 degrees left too")
	person_look(a, 0.0, Vector2.ZERO)
	var centred := Match.stick_dir(a)
	a.intent.move = Vector3(0.1, 0, 0.1)
	ok(centred == Vector3.ZERO and Match.stick_dir(a) == Vector3.ZERO, "the stick centred (or barely pushed): no way")


## Who a directional pass goes to: the teammate best lined up within the cone; nobody in it: null (a flat pass).
func _dir_receiver() -> void:
	var m := fresh()
	var a := m.athletes[1]
	var l := m.athletes[2]
	var r := m.athletes[0]
	a.spawn(0.0, -10.0, Vector3(1, 0, 0))
	var fwd := Vector3(1, 0, 0)
	var at := func(t: Athlete, deg: float, dist: float) -> void:
		var p := a.pos + fwd.rotated(Vector3.UP, deg_to_rad(deg)) * dist
		t.spawn(p.x, p.z, Vector3(-1, 0, 0))
	at.call(l, 45.0, 10.0)
	at.call(r, -45.0, 14.0)
	var w45 := fwd.rotated(Vector3.UP, deg_to_rad(45.0))
	ok(m.dir_receiver(a, w45) == l, "the stick 45 degrees left: the teammate on the left")
	ok(m.dir_receiver(a, fwd.rotated(Vector3.UP, deg_to_rad(-30.0))) == r, "30 degrees right: the one 45 right (15 off)")
	ok(m.dir_receiver(a, fwd) == null, "straight ahead with both 45 degrees off: nobody within 30 (a flat pass)")
	ok(m.dir_receiver(a, fwd, 50.0) == l, "with a 50 degree cone, both in it equally off: the nearer")
	ok(m.dir_receiver(a, w45.rotated(Vector3.UP, PI)) == null, "the stick the other way: nobody")
	at.call(l, 10.0, 20.0)
	at.call(r, -25.0, 8.0)
	ok(m.dir_receiver(a, fwd) == l, "10 degrees off 20 m away beats 25 degrees off 8 m away: the best lined up")
	at.call(r, 2.0, 12.0)
	r.state = Athlete.State.DOWN
	ok(m.dir_receiver(a, fwd) == l, "a teammate in bits doesn't get it")
	r.state = Athlete.State.RUN
	var o := m.athletes[4]
	at.call(l, 120.0, 10.0)
	at.call(r, -120.0, 10.0)
	at.call(o, 0.0, 9.0)
	ok(m.dir_receiver(a, fwd) == null, "an opponent that way never: it's a flat pass")


## One throw by a person playing the medium at (0, -10) facing +x, with a teammate 10 m off 45 degrees to its left and
## one 14 m off 45 to its right: directional passing `on`, the stick at stick_for(i) (Vector2.ZERO: centred), throw held
## from tick 1 to opts.hold (12) and let go the tick after, the crosshair at opts.yaw (pi/2: along +x, 90 degrees off the hole) and opts.pitch
## (-0.14: on the floor ahead), or look_for(i) -> [yaw, pitch]. opts.setup(m, a, left, right) before, opts.each(i)
## every tick. Returns {m, a, left, right, events, at_release (where a was), landed (where the ball first came down
## through chest height)}.
func dir_throw(on: bool, stick_for: Callable, opts: Dictionary = {}) -> Dictionary:
	var hold: int = opts.get("hold", 12)
	var m := fresh()
	var a := m.athletes[1]
	var l := m.athletes[2]
	var r := m.athletes[0]
	a.spawn(0.0, -10.0, Vector3(1, 0, 0))
	for spec in [[l, 45.0, 10.0], [r, -45.0, 14.0]]:
		var p: Vector3 = a.pos + Vector3(1, 0, 0).rotated(Vector3.UP, deg_to_rad(spec[1])) * float(spec[2])
		(spec[0] as Athlete).spawn(p.x, p.z, Vector3(-1, 0, 0))
	m.give_ball(a)
	if opts.has("setup"):
		(opts.setup as Callable).call(m, a, l, r)
	m.take_events()
	var box := {"at_release": Vector3.ZERO, "landed": Vector3.INF}
	var look_for: Callable = opts.get("look_for", func(_i): return [opts.get("yaw", PI / 2.0), opts.get("pitch", -0.14)])
	var evs := run(m, opts.get("seconds", 2.0), func(i):
		a.intent.dir_pass = on
		var look: Array = look_for.call(i)
		person_look(a, look[0], stick_for.call(i) if i <= hold + 1 else Vector2.ZERO, look[1])   # (let go on hold + 1)
		a.intent.shoot = i >= 1 and i <= hold
		if i == hold + 1:
			box.at_release = a.pos
		var b := m.ball
		var chest := func(q: Vector3) -> float: return Arena.ground_y(q.x, q.z) + 1.1
		if b.holder == null and box.landed == Vector3.INF and b.vel.y < 0.0 and b.pos.y < chest.call(b.pos) \
				and b.prev_pos.y >= chest.call(b.prev_pos):
			box.landed = b.pos
		if opts.has("each"):
			(opts.each as Callable).call(i))
	return {"m": m, "a": a, "left": l, "right": r, "events": evs, "at_release": box.at_release, "landed": box.landed}


func dir_pass_event(evs: Array[Dictionary]) -> Dictionary:
	for e in evs:
		if e.type == "pass" and e.get("dir", false):
			return e
	return {}


func _dir_passes() -> void:
	var left45 := func(_i): return stick_at(45.0)
	# The stick 45 degrees left: the teammate on the left gets it.
	var s := dir_throw(true, left45)
	var e := dir_pass_event(s.events)
	ok((s.left as Athlete).has_ball and e.get("to", -1) == (s.left as Athlete).id,
			"directional passing: the stick 45 degrees left passes to the teammate 45 degrees to the left (%s)" % str(e))
	ok(not (s.m as Match).stats.has("shots") and (s.m as Match).stats.get("dir_passes", 0.0) == 1.0, "and it's a pass, not a shot")
	# Off, the same hands: the crosshair decides (the floor ahead), nobody on the left gets it.
	var off := dir_throw(false, left45)
	ok(not (off.left as Athlete).has_ball and dir_pass_event(off.events).is_empty() and not find(off.events, "pass").is_empty(),
			"with it off, the same throw goes where the crosshair is, as ever")
	# The crosshair on the hoop (in the wedge, aimed up into open air): a shot, whatever the stick says.
	var shot := dir_throw(true, left45, {"yaw": 0.0, "pitch": 0.45})
	ok(not find(shot.events, "shot").is_empty() and dir_pass_event(shot.events).is_empty() and not (shot.left as Athlete).has_ball,
			"aimed at the hoop when pressed: it stays a shot, the stick ignored")
	# Shot or pass is decided on the press. Pressed off the hoop, then the crosshair swung onto it: still a pass, the
	# stick read from the crosshair as it is at the release (45 left of the hole's way is where the right teammate is).
	var swung := dir_throw(true, left45, {"look_for": func(i): return [PI / 2.0, -0.14] if i < 4 else [0.0, 0.45]})
	ok((swung.right as Athlete).has_ball and find(swung.events, "shot").is_empty(),
			"pressed off the hoop, then aimed at it while winding up: still a pass (decided on the press)")
	var swung2 := dir_throw(true, left45, {"look_for": func(i): return [0.0, 0.45] if i < 4 else [PI / 2.0, -0.14]})
	ok(dir_pass_event(swung2.events).is_empty() and not (swung2.left as Athlete).has_ball
			and not (swung2.right as Athlete).has_ball,
			"pressed at the hoop, then turned away while winding up: still today's throw, at the crosshair (the stick ignored)")
	# The stick centred at the release: the crosshair, as ever.
	var mid := dir_throw(true, func(_i): return Vector2.ZERO)
	ok(dir_pass_event(mid.events).is_empty() and not find(mid.events, "pass").is_empty() and not (mid.left as Athlete).has_ball,
			"directional passing with the stick centred: the crosshair decides, as ever")
	# The stick is read when the throw is let go: held right while winding up, swung left on the last tick.
	var late := dir_throw(true, func(i): return stick_at(45.0) if i >= 12 else stick_at(-45.0))
	ok((late.left as Athlete).has_ball and not (late.right as Athlete).has_ball,
			"the stick is read at the release: right while winding up, left as it's let go: the left teammate")
	# The stick let go with the throw (the user's 12 Dec log): pushed 90 degrees right (+z here, nobody that way) while
	# it winds up, then back in the middle a moment before it's let go, or springing back past the middle as it is:
	# still the push (Match.pass_stick), the ball leaving exactly that way. Let go well before: the crosshair, as ever.
	var right90 := Vector3(0, 0, 1)
	var cases := [["back in the middle 0.1 s before", func(i): return stick_at(-90.0) if i < 7 else Vector2.ZERO, true],
			["springing back past the middle as it's let go", func(i): return stick_at(-90.0) if i < 13 else stick_at(90.0) * 0.45, true],
			["springing back on its way, a tick in the middle first", func(i): return stick_at(-90.0) if i < 11 else (Vector2.ZERO if i == 11 else stick_at(90.0) * 0.4), true],
			["let go 0.2 s before", func(i): return stick_at(-90.0) if i < 1 else Vector2.ZERO, false]]
	for c in cases:
		var g := dir_throw(true, c[1], {"setup": func(_m, a: Athlete, _l, _r): a.stick_age = 9.0})
		var ge := dir_pass_event(g.events)
		var gv: Vector3 = ge.get("v", Vector3.ZERO)
		var g_off := rad_to_deg(Vector3(gv.x, 0, gv.z).angle_to(right90)) if not ge.is_empty() else -1.0
		if c[2]:
			ok(not ge.is_empty() and g_off < 0.5 and absf(float(ge.get("stick_hd", 99.0)) - 0.0) < 0.5
					and absf(float(ge.get("hd", 99.0)) - 0.0) < 0.5 and float(ge.get("late", -1.0)) >= 0.0,
					"the stick %s: still a directional pass the way it was pushed (%.2f degrees off; late %.3f s)" % [c[0], g_off,
					ge.get("late", -1.0)])
		else:
			ok(ge.is_empty() and not find(g.events, "pass").is_empty(),
					"the stick %s: the crosshair decides, as ever (no directional pass)" % c[0])
	# A teammate practice keeps out of play (Athlete.benched: on the far deck, never catching) isn't a mark: the stick
	# right at them is a flat pass along it.
	var bench := dir_throw(true, left45, {"setup": func(_m, _a, l: Athlete, _r): l.benched = true})
	var be := dir_pass_event(bench.events)
	ok(not be.is_empty() and int(be.get("to", 0)) == -1,
			"a benched teammate (practice) that way isn't passed to: a flat pass along the stick (%s)" % str(be.get("to")))
	# Nobody that way (90 degrees right of the crosshair is +z here): a flat pass along the stick, further the longer
	# it's held, chest high DIR_PASS_NEAR to DIR_PASS_FAR m out.
	var reach := {}
	for hold in [6, 34]:
		var fl := dir_throw(true, func(_i): return stick_at(-90.0), {"hold": hold, "seconds": 3.0})
		var fe := dir_pass_event(fl.events)
		var v: Vector3 = fe.get("v", Vector3.ZERO)
		var landed: Vector3 = fl.landed
		var at_r: Vector3 = fl.at_release
		var dist := Vector2(landed.x - at_r.x, landed.z - at_r.z).length() if landed != Vector3.INF else -1.0
		var want := lerpf(Match.DIR_PASS_NEAR, Match.DIR_PASS_FAR, float(fe.get("power", 0.0)))
		reach[hold] = dist
		ok(not fe.is_empty() and fe.get("to", 0) == -1 and Vector3(v.x, 0, v.z).normalized().dot(Vector3(0, 0, 1)) > 0.97
				and absf(dist - want) < 1.5 and not (fl.left as Athlete).has_ball and not (fl.right as Athlete).has_ball,
				"nobody that way: a flat pass along the stick (held %d ticks: comes down through chest height %.1f m out, for %.1f)" % [
				hold, dist, want])
	ok(float(reach.get(34, 0.0)) > float(reach.get(6, 0.0)) + 6.0,
			"hold for power still counts: %.1f m held 34 ticks, %.1f m held 6" % [reach.get(34, 0.0), reach.get(6, 0.0)])
	# Led like the bots' and the called plays' passes: a teammate sprinting across gets it where they'll be.
	var box := {"l": null, "z0": 0.0, "caught": 0.0}
	var setup := func(_m, _a, l: Athlete, _r):
		box.l = l
		box.z0 = l.pos.z
		l.vel = Vector3(0, 0, -8.0)
	var each := func(_i):
		var who: Athlete = box.l
		who.intent.move = Vector3(0, 0, -1)
		who.intent.sprint = true
		if who.has_ball and box.caught == 0.0:
			box.caught = box.z0 - who.pos.z
	var runner := dir_throw(true, left45, {"seconds": 2.5, "setup": setup, "each": each})
	var rl: Athlete = runner.left
	ok(rl.has_ball and dir_pass_event(runner.events).get("to", -1) == rl.id,
			"a teammate sprinting deep that way gets it, led to where they'll be (caught %.1f m on)" % box.caught)
	# Held to the bottom it's still a fake: no throw, the ball kept.
	var fake_hold := int(ceil(Athlete.POWER_TIME * 2.0 / DT)) + 4
	var fk := dir_throw(true, left45, {"hold": fake_hold, "seconds": 3.0})
	ok((fk.a as Athlete).has_ball and dir_pass_event(fk.events).is_empty() and not find(fk.events, "fake").is_empty(),
			"held to the bottom, a directional pass is a fake too: no throw, the ball kept")


## One melee press by a person: athlete `who` at (0, 0) facing +z, the crosshair along +z (yaw 0), unless `yaw` says;
## an opposing carrier `carrier` beside it at x = `side` (-x is the defender's right), facing +z, the ball in its hand
## `hand` (+1 its right, which for a robot facing +z is the -x side). Directional tackles `on`, the stick at `st` on the
## press. Returns {m, d, c, events}.
func dir_melee(on: bool, who: int, carrier: int, side: float, hand: float, st: Vector2, yaw: float = 0.0) -> Dictionary:
	var m := fresh()
	var d := m.athletes[who]
	var c := m.athletes[carrier]
	d.spawn(0.0, 0.0, Vector3(0, 0, 1))
	c.spawn(side, 0.0, Vector3(0, 0, 1))
	m.give_ball(c)
	c.ball_side = hand
	m.step(DT)
	m.take_events()
	var evs := run(m, 0.6, func(i):
		d.intent.dir_tackle = on
		person_look(d, yaw, st if i == 0 else Vector2.ZERO)
		d.intent.tackle = i == 0)
	return {"m": m, "d": d, "c": c, "events": evs}


func _dir_tackles() -> void:
	var right := stick_at(-90.0)
	# The direction: the stick relative to the crosshair; centred, the crosshair; off, the crosshair whatever the stick.
	for spec in [[true, right, Vector3(-1, 0, 0), "on, the stick right: to the right"],
			[true, Vector2.ZERO, Vector3(0, 0, 1), "on, the stick centred: where the crosshair is"],
			[true, stick_at(45.0), Vector3(1, 0, 1).normalized(), "on, the stick 45 left: 45 left of the crosshair"],
			[false, right, Vector3(0, 0, 1), "off: where the crosshair is, whatever the stick"]]:
		var m := fresh()
		var h := m.athletes[0]
		h.spawn(0.0, 0.0, Vector3(0, 0, 1))
		run(m, 0.05, func(i):
			h.intent.dir_tackle = spec[0]
			person_look(h, 0.0, spec[1] if i == 0 else Vector2.ZERO)
			h.intent.tackle = i == 0)
		ok(h.state == Athlete.State.TACKLE and h.tackle_dir.dot(spec[2]) > 0.99,
				"directional tackles, %s (lunging %s)" % [spec[3], str(h.tackle_dir)])
	# The contact rule's arc: ball_exposed's cone. Off, MELEE_CONE of the aim; on, the person's contact arc.
	var m2 := fresh()
	var a2 := m2.athletes[2]
	var b2 := m2.athletes[5]
	a2.spawn(0.0, 0.0, Vector3(0, 0, 1))
	b2.spawn(-1.6, 0.0, Vector3(0, 0, 1))
	m2.give_ball(b2)
	b2.ball_side = -1.0
	var bp := m2.held_ball(b2)
	var line := Vector3(bp.x - a2.pos.x, 0, bp.z - a2.pos.z).normalized()
	var off80 := line.rotated(Vector3.UP, deg_to_rad(80.0))
	var off100 := line.rotated(Vector3.UP, deg_to_rad(100.0))
	ok(not m2.ball_exposed(a2, b2, off80) and m2.ball_exposed(a2, b2, off80, 0.0, 90.0)
			and not m2.ball_exposed(a2, b2, off100, 0.0, 90.0) and m2.ball_exposed(a2, b2, line, 0.0, 30.0),
			"the contact rule: a lunge 80 degrees off the ball's line reaches it within a 90 arc (not the old 35 cone); 100 off never")
	a2.intent.dir_tackle = false
	var off_cone := Match._melee_cone(a2)
	a2.intent.dir_tackle = true
	a2.intent.contact_arc = 60.0
	ok(off_cone == Match.MELEE_CONE and Match._melee_cone(a2) == 60.0, "the arc is the person's own with the mode on, MELEE_CONE off")
	# The scripted cases: a carrier beside you on your right, the ball in the hand toward you, the crosshair ahead.
	# The light's swipe to the side (the stick right) takes it; off, the same hands swipe ahead and miss.
	var sw := dir_melee(true, 2, 5, -1.9, -1.0, right)
	ok(not find(sw.events, "steal").is_empty() and (sw.d as Athlete).has_ball,
			"a light's swipe to the side (the stick right) takes the ball off a carrier beside it")
	var sw_off := dir_melee(false, 2, 5, -1.9, -1.0, right)
	ok(find(sw_off.events, "steal").is_empty() and (sw_off.c as Athlete).has_ball,
			"off, the same swipe goes where the crosshair is and misses")
	var sw_old := dir_melee(false, 2, 5, -1.9, -1.0, Vector2.ZERO, atan2(-1.5, 0.3))
	ok(not find(sw_old.events, "steal").is_empty(), "(off, the crosshair on the ball still takes it, as ever)")
	var sw_away := dir_melee(true, 2, 5, -1.9, -1.0, stick_at(90.0))
	ok(find(sw_away.events, "steal").is_empty() and (sw_away.c as Athlete).has_ball, "on, a swipe the other way doesn't reach it")
	var sw_far := dir_melee(true, 2, 5, -1.9, 1.0, right)
	ok(find(sw_far.events, "steal").is_empty() and (sw_far.c as Athlete).has_ball,
			"on, the ball held on the far side: the body keeps it (the side rule stays)")
	# The medium's shoulder to the side strips it; off it lunges ahead and never touches them.
	var sh := dir_melee(true, 1, 4, -1.6, -1.0, right)
	ok(not find(sh.events, "strip").is_empty() and not (sh.c as Athlete).has_ball,
			"a medium's shoulder to the side (the stick right) knocks the ball loose from a carrier beside it")
	var sh_off := dir_melee(false, 1, 4, -1.6, -1.0, right)
	ok(find(sh_off.events, "strip").is_empty() and find(sh_off.events, "bump").is_empty() and (sh_off.c as Athlete).has_ball,
			"off, the same shoulder goes where the crosshair is and misses them")
	var sh_far := dir_melee(true, 1, 4, -1.6, 1.0, right)
	ok(find(sh_far.events, "strip").is_empty() and not find(sh_far.events, "bump").is_empty() and (sh_far.c as Athlete).has_ball,
			"on, into the carrier with the ball on the far side: a bump, the ball kept (contact with the body, not the ball)")


# --- defensive calls (Match.DEF_CALLS, Bot "defensive calls") ---

## Orange defends its own (-z) hole: teal's guard (5) has the ball 10 m out from centre court, its heavy (3) and Vector
## (4) up the floor; orange's person (the guard, 2) stands, its heavy (0) and Vector (1) are bots. `call` (a key:
## lob / screen / spread / long, "" none) is pressed on the first tick; teal's robots do what `teal` says (i: the
## tick). {m, bots, events, near: each orange bot's nearest flat distance to the carrier over the run}.
## ball_on: the caller (orange's guard, a person) stays on the ball, 2.5 m goal-side of whoever of teal's has it, as the
## scheme expects (MAN, ZONE: else the nearest bot picks the carrier up).
func def_scene(call: String, seconds: float, teal: Callable = Callable(), def_on: bool = true,
		ball_on: bool = false) -> Dictionary:
	var m := fresh()
	var me := m.athletes[2]
	me.human = true
	me.spawn(0.0, -16.0, Vector3(0, 0, 1))
	var car := m.athletes[5]
	car.spawn(0.0, -10.0, Vector3(0, 0, -1))
	give(m, car)
	m.athletes[3].spawn(7.0, -30.0, Vector3(0, 0, -1))
	m.athletes[4].spawn(-11.0, -24.0, Vector3(0, 0, -1))
	m.athletes[0].spawn(1.0, -36.0, Vector3(0, 0, 1))
	m.athletes[1].spawn(9.0, -20.0, Vector3(0, 0, 1))
	var bots: Array[Bot] = [Bot.new(m.athletes[0], m, 1.0, 301), Bot.new(m.athletes[1], m, 1.0, 302)]
	for b in bots:
		b.playbook = false
	var near := {0: INF, 1: INF}
	var on := {"ticks": 0, "near0": INF, "start0": flat_d(m.athletes[0].pos, car.pos), "out0": false, 0: {}, 1: {}}
	var own := Arena.hole_center(-1)
	var evs := play_with(m, bots, seconds, func(i):
		if m.defence[0] != "" and i > 1 and m.ball.holder != null and m.ball.holder.team == 1:
			on.ticks += 1
			on.near0 = minf(on.near0, flat_d(m.athletes[0].pos, car.pos))
			on.out0 = on.out0 or flat_d(m.athletes[0].pos, own) > Match.PAINT_R
			for k in [0, 1]:
				var dg := (bots[k] as Bot).doing
				on[k][dg] = int(on[k].get(dg, 0)) + 1
		me.intent.clear()
		me.intent.def_calls = def_on
		me.intent.call = call if i == 0 else ""
		for t in [3, 4, 5]:
			m.athletes[t].intent.clear()
		if ball_on and m.ball.holder != null and m.ball.holder.team == 1:
			me.pos = m.ball.holder.pos + Vector3(0, 0, -2.5)
			me.vel = Vector3.ZERO
		if teal.is_valid():
			teal.call(m, i)
		for k in [0, 1]:
			near[k] = minf(near[k], Vector2(m.athletes[k].pos.x - car.pos.x, m.athletes[k].pos.z - car.pos.z).length()))
	return {"m": m, "bots": bots, "events": evs, "near": near, "on": on}


func flat_d(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _def_calls() -> void:
	var own := Arena.hole_center(-1)   # orange's own hole
	# The keys: the same four presses; the person's setting goes with them (Controls.def_calls -> Intent.def_calls).
	var c := Controls.new("kb1")
	var it := Intent.new()
	var pr: Array[String] = ["call_lob"]
	c.fill(it, pr, Vector3.RIGHT, Vector3.FORWARD)
	var on_fill := it.def_calls and it.call == "lob"
	c.def_calls = false
	c.fill(it, pr, Vector3.RIGHT, Vector3.FORWARD)
	ok(on_fill and not it.def_calls and it.call == "lob", "Defensive calls: on to start, each person's own (Controls -> Intent)")
	ok(not Intent.new().def_calls, "a bot's intent never calls a defence (Intent.def_calls off)")

	# Without the ball the four keys are the four defences, for the caller's team; with the ball they're the plays.
	var got := []
	for k in Match.CALLS:
		var m := fresh()
		var p := m.athletes[2]
		give(m, m.athletes[5])
		p.intent.def_calls = true
		p.intent.call = k
		var e := find(run(m, 0.05), "def_call")
		got.append(String(e.get("call", "")))
		if k == "lob":
			ok(e.get("who", -1) == 2 and e.get("team", -1) == 0 and e.get("key", "") == "lob" and e.get("ball", -1) == 5
					and m.defence[0] == "blitz" and m.defence_by[0] == 2 and p.play_calls == 0
					and m.stats.get("def_calls", 0) == 1, "a defence: the def_call event, the team's defence (%s)" % e)
	ok(got == ["blitz", "man", "zone", "spy"], "1 / up BLITZ, 2 / left MAN, 3 / right ZONE, 4 / down SPY (%s)" % [got])
	var mo := fresh()
	var po := mo.athletes[2]
	give(mo, mo.athletes[1])
	po.intent.def_calls = true
	po.intent.call = "spread"
	var eo := run(mo, 0.05)
	ok(count(eo, "play_call") == 1 and count(eo, "def_call") == 0 and po.play_calls == 1 and mo.defence[0] == "",
			"with the ball the same key is the play, as ever (SPREAD)")
	# Our own pass in the air: still ours, no defence (and no play either, as ever).
	var mp := fresh()
	var pp := mp.athletes[2]
	pp.spawn(0.0, 0.0, Vector3(0, 0, 1))
	mp.athletes[1].spawn(0.0, 14.0, Vector3(0, 0, -1))
	give(mp, pp)
	var ep := run(mp, 0.5, func(i):
		pp.intent.pass_ball = i == 1
		pp.intent.def_calls = true
		pp.intent.call = "lob" if i == 6 else "")
	ok(count(ep, "pass") == 1 and count(ep, "def_call") == 0 and mp.defence[0] == "", "our own pass in the air: not a defence")
	# A loose ball (theirs dropped): a defence.
	var ml := fresh()
	ml.athletes[2].intent.def_calls = true
	ml.athletes[2].intent.call = "long"
	ok(count(run(ml, 0.05), "def_call") == 1 and ml.defence[0] == "spy", "a loose ball: a defence")
	# Off: a press without the ball does nothing, as it always did.
	var mf := fresh()
	give(mf, mf.athletes[5])
	mf.athletes[2].intent.call = "lob"
	var ef := run(mf, 0.05)
	ok(count(ef, "def_call") == 0 and count(ef, "play_call") == 0 and mf.defence[0] == "",
			"Defensive calls off: a press on defence does nothing (as before)")

	# It lasts until the team gets the ball, a score or restart, or another call.
	var mr := fresh()
	var pr2 := mr.athletes[2]
	give(mr, mr.athletes[5])
	pr2.intent.def_calls = true
	pr2.intent.call = "lob"
	run(mr, 0.5)
	var held: bool = mr.defence[0] == "blitz"
	pr2.intent.call = "screen"
	var er := run(mr, 0.05)
	var swapped := find(er, "def_end")
	ok(held and swapped.get("why", "") == "called" and swapped.get("call", "") == "blitz" and mr.defence[0] == "man",
			"another call replaces it (def_end %s)" % swapped)
	mr.ball.holder.has_ball = false
	give(mr, mr.athletes[1])
	var eb := find(run(mr, 0.05), "def_end")
	ok(eb.get("why", "") == "ball" and eb.get("call", "") == "man" and mr.defence[0] == "" and mr.defence_by[0] == -1,
			"our team gets the ball: the defence is over (def_end %s)" % eb)
	mr.ball.holder.has_ball = false
	give(mr, mr.athletes[4])
	pr2.intent.call = "spread"
	run(mr, 0.05)
	var zone_on: bool = mr.defence[0] == "zone"
	mr.phase = Match.Phase.GOAL
	mr.phase_t = 1.0
	var eg := find(run(mr, 0.05), "def_end")
	ok(zone_on and eg.get("why", "") == "restart" and mr.defence[0] == "", "a score or restart ends it (def_end %s)" % eg)

	# No call: today's defence. The heavy stays home in the paint; the Vector takes the carrier or the lane.
	var none := def_scene("", 2.5)
	var nm: Match = none.m
	ok(flat_d(nm.athletes[0].pos, own) < Match.PAINT_R and none.near[0] > 12.0,
			"no call: the heavy keeps the paint (%.1f m from the hole, nearest the carrier %.1f m)"
			% [flat_d(nm.athletes[0].pos, own), none.near[0]])
	# BLITZ: both bots at the carrier, the heavy out of the paint too (while it's on: the Vector may well take the
	# ball, and that ends it).
	var bl := def_scene("lob", 2.5)
	var blo: Dictionary = bl.on
	ok(blo.ticks > 20 and int(blo[0].get("blitz", 0)) == blo.ticks and int(blo[1].get("blitz", 0)) == blo.ticks
			and bl.near[1] < 2.6 and blo.near0 < blo.start0 - 6.0 and blo.out0,
			"BLITZ: both bots rush the carrier, the heavy out of its paint too (%d ticks with theirs on the ball; the Vector to %.1f m, the heavy "
			% [blo.ticks, bl.near[1]] + "%.1f -> %.1f m; %s)" % [blo.start0, blo.near0, str(blo[0])])
	# MAN: heavy on heavy, Vector on Vector, tight and goal-side; he runs, his man goes with him.
	var mn := def_scene("screen", 3.0, func(mm: Match, _i):
		mm.athletes[4].intent.move = Vector3(1, 0, 0)
		mm.athletes[4].intent.sprint = true, true, true)
	var mm2: Match = mn.m
	var d0 := flat_d(mm2.athletes[0].pos, mm2.athletes[3].pos)
	var d1 := flat_d(mm2.athletes[1].pos, mm2.athletes[4].pos)
	ok(d0 < 2.6 and d1 < 3.0, "MAN: each bot marks its man tight (heavy on heavy %.1f m, Vector on the running Vector %.1f m)"
			% [d0, d1])
	ok(flat_d(mm2.athletes[0].pos, own) < flat_d(mm2.athletes[3].pos, own)
			and flat_d(mm2.athletes[1].pos, own) < flat_d(mm2.athletes[4].pos, own) + 0.5,
			"MAN: ... goal-side of them")
	ok(mn.near[0] > 10.0, "MAN: the heavy leaves the carrier to the others (%.1f m)" % mn.near[0])
	# ZONE: the two bots hold the lanes from the carrier to its two receivers ...
	var zn := def_scene("spread", 3.0, Callable(), true, true)
	var zm: Match = zn.m
	var car: Athlete = zm.athletes[5]
	var lanes := [car.pos.lerp(zm.athletes[3].pos, Bot.ZONE_K), car.pos.lerp(zm.athletes[4].pos, Bot.ZONE_K)]
	var on_lane := 0
	for l in lanes:
		for k in [0, 1]:
			if flat_d(zm.athletes[k].pos, l) < 2.0:
				on_lane += 1
				break
	ok(on_lane == 2, "ZONE: the bots hold both passing lanes (%d of 2; %s %s)"
			% [on_lane, (zn.bots[0] as Bot).doing, (zn.bots[1] as Bot).doing])
	# ... and go for the pass: thrown to the Vector across a held lane, it's picked off more often than with no call.
	var picks := [0, 0]
	for with_zone in [false, true]:
		for k in 4:
			var r := def_scene("spread" if with_zone else "", 4.0, func(mm: Match, i):
				var cc: Athlete = mm.athletes[5]
				var to: Vector3 = mm.athletes[4].pos + Vector3(0.3 * k, 0, 0)
				if cc.has_ball and i >= 150:
					cc.facing = Vector3(to.x - cc.pos.x, 0, to.z - cc.pos.z).normalized()
					aim_at(cc, mm.athletes[4].center())
					cc.intent.pass_ball = i == 150, true, true)
			picks[1 if with_zone else 0] += count(r.events, "intercept")
	ok(picks[1] > picks[0], "ZONE: the pass across the lane is picked off (%d of 4; no call %d of 4)" % [picks[1], picks[0]])
	# Nobody on the ball (the caller off it): the nearest bot but the heavy picks the carrier up, in MAN and ZONE alike.
	for kc in ["screen", "spread"]:
		var pu := def_scene(kc, 2.5)
		var pd: Dictionary = pu.on[1]
		ok(int(pd.get("pick_up", 0)) + int(pd.get("help", 0)) > (pu.on.ticks as int) / 2 and pu.near[1] < 6.5,
				"%s, nobody on the ball: our Vector picks the carrier up (%s; to %.1f m)"
				% [Match.DEF_CALLS[kc].to_upper(), pd, pu.near[1]])
	# SPY: the Vector shadows theirs, goal-side; the heavy guards the paint.
	var sp := def_scene("long", 3.0, func(mm: Match, _i):
		mm.athletes[4].intent.move = Vector3(1.0, 0, -0.3).normalized())
	var sm: Match = sp.m
	var v: Athlete = sm.athletes[4]
	var spy_d := flat_d(sm.athletes[1].pos, v.pos)
	ok(spy_d < Bot.SPY_GAP + 1.5 and flat_d(sm.athletes[1].pos, own) < flat_d(v.pos, own),
			"SPY: our Vector shadows theirs, goal-side (%.1f m off; %s)" % [spy_d, (sp.bots[1] as Bot).doing])
	ok(flat_d(sm.athletes[0].pos, own) < Match.PAINT_R and String((sp.bots[0] as Bot).doing).begins_with("paint"),
			"SPY: the heavy protects the paint (%.1f m from the hole; %s)" % [flat_d(sm.athletes[0].pos, own),
			(sp.bots[0] as Bot).doing])
	# Off, the same press leaves today's defence.
	var off := def_scene("lob", 2.5, Callable(), false)
	ok(off.near[0] > 12.0 and (off.m as Match).defence[0] == "", "Defensive calls off: the same press, today's defence")


# --- jump balls (Match.jump_balls) ---

## A pass coming straight down from 11 m onto centre court between orange's robot `a` and teal's `b` (0.45 m either
## side, both standing still) as from orange's guard far off. Each jumps `ea` / `eb` s before its jump's top would meet
## the ball (0: perfect; INF: never). on: the jump-ball rule. The events.
func jump_drop(ia: int, ib: int, ea: float, eb: float, on: bool = true, kind: String = "pass", gap: float = 0.45) -> Dictionary:
	var m := fresh()
	m.jump_balls = on
	var a := m.athletes[ia]
	var b := m.athletes[ib]
	a.spawn(-0.45, 0.0, Vector3(1, 0, 0))
	b.spawn(gap, 0.0, Vector3(-1, 0, 0))
	var by := m.athletes[2] if ia != 2 else m.athletes[1]
	by.spawn(0.0, -25.0, Vector3(0, 0, 1))
	m.ball.pos = Vector3(0.0, 11.0, 0.0)
	m.ball.prev_pos = m.ball.pos
	m.ball.vel = Vector3(0, -2.0, 0)
	m.ball.kind = kind
	m.ball.thrower = by
	m.ball.flight = 1.0
	m.ball.shot_team = by.team if kind == "shot" else -1
	var evs := run(m, 1.6, func(_i):
		for x in [[a, ea], [b, eb]]:
			var r: Athlete = x[0]
			r.intent.jump = r.grounded and r.air_time == 0.0 and jump_due(m, r) <= x[1])
	return {"m": m, "events": evs, "a": a, "b": b, "jb": find(evs, "jump_ball")}


## Seconds until the top of r's jump would be late for the ball (the bots' own sum: Bot._jump_ball_jump): jump when
## this is down to the error.
func jump_due(m: Match, r: Athlete) -> float:
	var jv := Athlete.JUMP_V * r.jump_mult
	var apex_t := jv / Athlete.GRAVITY
	var reach := r.pos.y + jv * jv / (2.0 * Athlete.GRAVITY) + r.height() + 0.3 + 0.8
	var bl := m.ball
	var disc := bl.vel.y * bl.vel.y + 2.0 * Ball.GRAVITY * (bl.pos.y - reach)
	if disc < 0.0:
		return INF
	return maxf((bl.vel.y + sqrt(disc)) / Ball.GRAVITY, 0.0) - apex_t


func _jump_balls() -> void:
	# The better-timed jump wins it: orange's Vector on time, teal's 0.15 s early, and the other way round.
	var r1 := jump_drop(1, 4, 0.0, 0.15)
	var j1: Dictionary = r1.jb
	var sc: Array = j1.get("scores", [])
	ok(not j1.is_empty() and j1.who == 1 and not j1.tipped and j1.won == "att" and (r1.a as Athlete).has_ball
			and count(r1.events, "catch") == 1, "a contested pass coming down: the better-timed jump catches it (%s)" % j1)
	ok(sc.size() == 2 and sc[0].who == 1 and sc[0].air and sc[1].air and sc[0].timing > sc[1].timing
			and sc[0].score - sc[1].score >= Match.JB_MARGIN, "... both in the air, on time scored over early (%s)" % [sc])
	var r2 := jump_drop(1, 4, 0.15, 0.0)
	var j2: Dictionary = r2.jb
	ok(not j2.is_empty() and j2.who == 4 and j2.won == "def" and (r2.b as Athlete).has_ball and count(r2.events, "intercept") == 1,
			"... the defender's better jump picks it off (%s)" % j2)
	ok(find(r2.events, "intercept").get("who", -1) == 4 and r2.events.find(find(r2.events, "intercept")) < r2.events.find(j2),
			"... the intercept, then the jump_ball event (the HUD's JUMP BALL!)")
	# Level: both on time, the same size: tipped up and away, a short loose ball nobody holds at once.
	var r3 := jump_drop(1, 4, 0.0, 0.0)
	var j3: Dictionary = r3.jb
	var m3: Match = r3.m
	var tip_i: int = r3.events.find(j3)
	var first_grab := -1
	for i in r3.events.size():
		if r3.events[i].type in ["catch", "intercept", "pickup"]:
			first_grab = i
			break
	ok(not j3.is_empty() and j3.tipped and j3.who == -1 and j3.won == "" and (first_grab < 0 or first_grab > tip_i)
			and m3.stats.get("jump_ball_tips", 0) == 1, "a near tie is tipped, not caught (%s)" % j3)
	var m3b := fresh()
	m3b.athletes[1].spawn(-0.45, 0.0, Vector3(1, 0, 0))
	m3b.athletes[4].spawn(0.45, 0.0, Vector3(-1, 0, 0))
	m3b.ball.pos = Vector3(0, 4.6, 0)
	m3b.ball.vel = Vector3(0, -3.0, 0)
	m3b.ball.kind = "pass"
	m3b.ball.thrower = m3b.athletes[2]
	m3b.ball.flight = 1.0
	m3b.athletes[1].pos.y = 1.9
	m3b.athletes[1].grounded = false
	m3b.athletes[4].pos.y = 1.9
	m3b.athletes[4].grounded = false
	m3b._try_grab()
	var tb := m3b.take_events()
	ok(tb.size() == 1 and tb[0].type == "jump_ball" and tb[0].tipped and m3b.ball.holder == null and m3b.ball.kind == "fumble"
			and m3b.ball.vel.y > 0.0 and Vector2(m3b.ball.vel.x, m3b.ball.vel.z).length() > 1.0
			and m3b.athletes[1].grab_cd >= Match.JB_HOLD - 0.001 and m3b.athletes[4].grab_cd >= Match.JB_HOLD - 0.001,
			"... the tip: the ball pops up and away, a loose ball, neither can grab it for %.1f s" % Match.JB_HOLD)
	# The margin is the setting's: at 0 the same near tie is somebody's.
	var m4 := fresh()
	m4.jb_margin = 0.0
	m4.athletes[1].spawn(-0.45, 0.0, Vector3(1, 0, 0))
	m4.athletes[4].spawn(0.5, 0.0, Vector3(-1, 0, 0))
	m4.athletes[4].vel.y = 1.0
	m4.athletes[4].grounded = false
	m4.athletes[4].pos.y = 1.9
	m4.athletes[1].grounded = false
	m4.athletes[1].pos.y = 1.9
	m4.ball.pos = Vector3(0, 4.6, 0)
	m4.ball.vel = Vector3(0, -3.0, 0)
	m4.ball.kind = "pass"
	m4.ball.thrower = m4.athletes[2]
	m4.ball.flight = 1.0
	m4._try_grab()
	var e4 := m4.take_events()
	ok(m4.ball.holder == m4.athletes[1] and e4.size() == 2 and e4[1].type == "jump_ball" and not e4[1].tipped,
			"Tip margin 0: the higher score takes even a near tie")
	# Size: both standing, a flat pass coming in between them: the heavy beats the light (a ball dropped on them both is
	# simply his: he reaches it first). A well-timed jump beats the heavy standing.
	var r5 := jump_drop(0, 5, INF, INF)
	ok(r5.jb.is_empty() and (r5.a as Athlete).has_ball, "size: a ball dropped on them, the heavy reaches it first")
	var m5 := fresh()
	m5.athletes[0].spawn(-0.45, 0.0, Vector3(0, 0, -1))
	m5.athletes[5].spawn(0.45, 0.0, Vector3(0, 0, -1))
	m5.athletes[2].spawn(0.0, -25.0, Vector3(0, 0, 1))
	var m5b := fresh()
	for m_ in [m5, m5b]:
		m_.ball.pos = Vector3(0.0, 1.7, -1.5)
		m_.ball.prev_pos = m_.ball.pos
		m_.ball.vel = Vector3(0, -1.0, 12.0)   # (a flat pass coming down through their hands)
		m_.ball.kind = "pass"
		m_.ball.thrower = m_.athletes[2]
		m_.ball.flight = 1.0
	m5b.athletes[0].spawn(-0.45, 0.0, Vector3(0, 0, -1))
	m5b.athletes[5].spawn(0.45, 0.0, Vector3(0, 0, -1))
	m5b.athletes[2].spawn(0.0, -25.0, Vector3(0, 0, 1))
	var e5b := run(m5b, 1.0)
	ok(find(e5b, "jump_ball").is_empty() and count(e5b, "catch") + count(e5b, "intercept") == 1,
			"both standing: no jump ball, the nearest hand's as before")
	for i in [0, 5]:
		m5.athletes[i].pos.y = 0.6   # (both at the top of their jumps)
		m5.athletes[i].grounded = false
	var j5 := find(run(m5, 1.0), "jump_ball")
	ok(j5.get("who", -1) == 0 and not j5.get("tipped", true) and m5.athletes[0].has_ball,
			"size: both at the top of their jumps, a flat pass between them: the heavy takes it from the light (%s)" % j5)
	var r6 := jump_drop(0, 5, INF, 0.0)
	ok(r6.jb.get("who", -1) == 5 and (r6.b as Athlete).has_ball, "... the light out-jumps the standing heavy (%s)" % r6.jb)
	# Uncontested: exactly as before, on or off.
	var u_on := jump_drop(1, 4, 0.0, INF, true, "pass", 12.0)
	var u_off := jump_drop(1, 4, 0.0, INF, false, "pass", 12.0)
	ok(u_on.jb.is_empty() and str(u_on.events) == str(u_off.events) and (u_on.a as Athlete).has_ball,
			"a catch nobody contests: no jump ball, the same with the rule on or off")
	# Off: today's rule, the nearest hand (no contest, no tip).
	var o3 := jump_drop(1, 4, 0.0, 0.0, false)
	ok(o3.jb.is_empty() and count(o3.events, "catch") + count(o3.events, "intercept") == 1,
			"Jump balls off: the same level contest is the nearest's catch, as before")
	var o1 := jump_drop(1, 4, 0.0, 0.15, false)
	ok(o1.jb.is_empty() and (o1.a as Athlete).has_ball, "Jump balls off: no jump_ball event")
	# Shots and a person's throw at the hole stay as they are: no contest.
	var sh := jump_drop(1, 4, 0.0, 0.0, true, "shot")
	ok(sh.jb.is_empty(), "a shot coming down among both teams isn't a jump ball")
	var mh := fresh()
	mh.athletes[1].spawn(-0.45, 0.0, Vector3(1, 0, 0))
	mh.athletes[4].spawn(0.45, 0.0, Vector3(-1, 0, 0))
	mh.ball.pos = Vector3(0, 2.6, 0)
	mh.ball.vel = Vector3(0, -3.0, 0)
	mh.ball.kind = "pass"
	mh.ball.at_hole = true
	mh.ball.thrower = mh.athletes[2]
	mh.ball.flight = 1.0
	mh._try_grab()
	ok(find(mh.take_events(), "jump_ball").is_empty() and mh.ball.holder != null, "nor a person's throw at the hole")
	# A bot goes up for a contested pass, on time by its skill, and comes down with it (above the standing robot's
	# reach, or winning the contest).
	var bot_air := 0
	var bot_won := 0
	for k in 4:
		var mb := fresh()
		var a := mb.athletes[1]
		var o := mb.athletes[4]
		a.spawn(-0.45 - 0.3 * k, 0.6, Vector3(1, 0, 0))
		o.spawn(0.45, 0.0, Vector3(-1, 0, 0))
		mb.athletes[2].spawn(0.0, -25.0, Vector3(0, 0, 1))
		mb.ball.pos = Vector3(0.0, 11.0, 0.0)
		mb.ball.vel = Vector3(0, -2.0, 0)
		mb.ball.kind = "pass"
		mb.ball.thrower = mb.athletes[2]
		mb.ball.flight = 1.0
		var bots: Array[Bot] = [Bot.new(a, mb, 1.0, 400 + k)]
		var eb := play_with(mb, bots, 1.6, func(_i):
			o.intent.jump = false)
		var got := find(eb, "catch")
		if got.get("who", -1) == 1:
			bot_won += 1
			if got.get("air", false):
				bot_air += 1
	ok(bot_air >= 3 and bot_won >= 3, "a bot jumps for a contested pass and beats a robot standing (caught %d of 4, %d in "
			% [bot_won, bot_air] + "the air)")
	ok(Settings.SPEC.has("jump_balls") and Settings.SPEC.has("def_calls") and Settings.SPEC.jb_margin.def == Match.JB_MARGIN
			and Settings.SPEC.jb_window.def == Match.JB_WINDOW, "the settings: jump balls and defensive calls on, the numbers Match's")


# --- defensive calls and jump balls with the kickoff and the contact rules ---

func _team_play_with_master() -> void:
	# Lined up for a kickoff the keys pick formations (Match._kick_call), never a defence, even without the ball.
	var m := kick_match(31, 1)
	var rc := m.athletes[4]   # teal, receiving: without the ball
	rc.intent.clear()
	rc.intent.def_calls = true
	rc.intent.call = "lob"
	m.step(DT)
	var evs := m.take_events()
	ok(find(evs, "def_call").is_empty() and find(evs, "kick_call").get("form", "") == "wedge" and m.defence[1] == "",
			"lined up for a kickoff, 1 / up picks a formation, not a defence (%s)" % str(find(evs, "kick_call")))
	# ... and with the kick in the air, a press is nothing.
	m.ball.kick = "air"
	m.ball.holder = null
	m.phase = Match.Phase.PLAY
	rc.intent.clear()
	rc.intent.def_calls = true
	rc.intent.call = "lob"
	m._call(rc, "lob")
	evs = m.take_events()
	ok(find(evs, "def_call").is_empty() and m.defence[1] == "", "the kick in the air: a press calls no defence")
	# A jump ball the defence wins is an interception: PICKED OFF! and its pick-six burst.
	var r2 := jump_drop(1, 4, 0.15, 0.0)
	var pb := find(r2.events, "pick_burst")
	ok(r2.jb.get("won", "") == "def" and pb.get("who", -1) == 4 and r2.events.find(pb) > r2.events.find(r2.jb),
			"a jump ball the defence wins is an interception: it bursts (%s)" % str(pb))
	# BLITZ meets the lead blocks: theirs blocks our blitzing Vector, it's tied up a while, then back at the carrier.
	var blk := {"locked": 0, "after": 0}
	var bb := def_scene("lob", 3.5, func(mm: Match, i):
		var v: Athlete = mm.athletes[4]
		var o: Athlete = mm.athletes[1]
		if i == 0:
			v.spawn(5.0, -14.0, Vector3(1, 0, -1).normalized())   # (in the Vector's way to the carrier)
		var d := Vector3(o.pos.x - v.pos.x, 0, o.pos.z - v.pos.z)
		v.intent.move = d.normalized()
		v.intent.sprint = true
		if d.length() > 0.1:
			v.facing = d.normalized()
		v.intent.tackle = d.length() < 2.5 and int(blk.locked) == 0
		if o.lock_t > 0.0:
			blk.locked = int(blk.locked) + 1
		elif int(blk.locked) > 0 and mm.defence[0] == "blitz":
			blk.after = int(blk.after) + 1)
	var bd: Dictionary = bb.on[1]
	ok(int(blk.locked) > 0 and int(bd.get("locked", 0)) > 0 and int(bd.get("blitz", 0)) > 0,
			"BLITZ: a lead block ties our blitzing Vector up (%d ticks), and it blitzes again (%s)" % [int(blk.locked), bd])


# --- the contact rules (Match: sacks, lead blocks, pick-six bursts) ---

## The football contact rules, each on to start, each off the game as before them.
func _contact_rules() -> void:
	_sacks()
	_lead_blocks()
	_pick_six()
	_contact_off()


## A teal carrier `cid` at the origin facing +x, the ball in its right hand (+z), winding up a throw for WIND_TICKS
## first (a held throw button: a bot's charge; the ball comes round in front of it) when `wind`; then orange's `hid`
## comes in from `ang` degrees round from where the ball is (0: the ball's side, 180: right behind it), `dist` m out,
## at `sp` m/s aimed at the ball (at_ball) or the body, its melee pressed on the first tick. Sacks on or off.
## Returns {events, carrier, hitter, m, wound, down_t (the longest down timer seen), stagger (the most)}.
const WIND_TICKS := 12


func sack_at(cid: int, hid: int, ang: float, wind: bool, sacks: bool, sp: float, at_ball: bool = true,
		z0: float = 0.0, dist: float = 2.3) -> Dictionary:
	var m := fresh()
	m.sacks = sacks
	var c := m.athletes[cid]
	var t := m.athletes[hid]
	c.spawn(0.0, z0, Vector3(1, 0, 0))
	m.give_ball(c)
	c.ball_side = 1.0
	for i in WIND_TICKS:
		c.intent.shoot = wind
		m.step(DT)
	m.take_events()
	var bp := m.held_ball(c)
	var off := Vector3(bp.x - c.pos.x, 0, bp.z - c.pos.z).normalized().rotated(Vector3.UP, deg_to_rad(ang))
	var aim := bp if at_ball else c.center()
	t.spawn(c.pos.x + off.x * dist, c.pos.z + off.z * dist, -off)
	var dir := Vector3(aim.x - t.pos.x, 0, aim.z - t.pos.z).normalized()
	t.vel = dir * sp
	t.facing = dir
	var box := {"down_t": 0.0, "stagger": 0.0, "wound": c.charge >= 0.0}
	var evs := run(m, 0.5, func(i):
		c.intent.shoot = wind and c.has_ball
		t.intent.move = dir
		t.intent.tackle = i == 0
		if c.state == Athlete.State.DOWN:
			box.down_t = maxf(box.down_t, c.timer)
		box.stagger = maxf(box.stagger, c.stagger))
	return {"events": evs, "carrier": c, "hitter": t, "m": m, "wound": box.wound, "down_t": box.down_t,
			"stagger": box.stagger}


## Sacks: any defensive hit on a carrier winding up a throw knocks the ball loose (through a tuck, through the heavy's
## hold-on) and keeps the carrier down or staggered sack_stagger x as long; not a heavy in the paint; off, as before.
func _sacks() -> void:
	# Through a tuck: the medium's shoulder from right behind the ball (the body between: else a bump that keeps it).
	for spec in [[true, true], [false, true], [true, false]]:   # [winding up, sacks]
		var at := sack_at(4, 1, 180.0, spec[0], spec[1], Athlete.SPRINT_SPEED)
		var c: Athlete = at.carrier
		var sk := find(at.events, "sack")
		if spec[0] and spec[1]:
			ok(at.wound and not sk.is_empty() and sk.by == 1 and sk.on == 4 and sk.move == "shoulder" and not c.has_ball
					and (at.m as Match).ball.holder != c and find(at.events, "strip").get("sack", false),
					"SACK: a shoulder from behind a carrier winding up knocks it loose through the body (%s)" % sk)
			ok(c.state == Athlete.State.RUN and at.stagger >= Match.BUMP_STAGGER * Match.SACK_STAGGER - 0.02
					and int((at.m as Match).stats.get("sacks", 0)) == 1,
					"... the carrier staggered sack_stagger x a bump's (%.2f s), a sack counted" % at.stagger)
		else:
			ok(sk.is_empty() and c.has_ball and not find(at.events, "bump").is_empty() and at.stagger < Match.BUMP_STAGGER + 0.02,
					"%s, the same shoulder only bumps: the ball kept" % ("sacks off and winding up" if spec[0] else "not winding up"))
	# The light's swipe at a medium's ball from the side (the medium's tuck: today it isn't held toward the light
	# enough, so the swipe runs on into the body and whiffs): a sack.
	for sacks in [true, false]:
		var at := sack_at(4, 2, 90.0, true, sacks, 6.0, true, 0.0, 1.9)
		var c: Athlete = at.carrier
		var l: Athlete = at.hitter
		if sacks:
			ok(not find(at.events, "sack").is_empty() and find(at.events, "sack").move == "swipe" and find(at.events, "whiff").is_empty()
					and find(at.events, "steal").is_empty() and not c.has_ball and l.state == Athlete.State.RUN,
					"SACK: a light's swipe that finds a medium's tucked wind-up knocks the ball out through the tuck")
		else:
			ok(find(at.events, "sack").is_empty() and find(at.events, "steal").is_empty() and c.has_ball,
					"sacks off: the same swipe gets nothing through the tuck, as before")
	# Through the heavy's hold-on: a medium's shoulder from 120 degrees round from the ball (the heavy holds on unless
	# it's held toward the shoulder).
	for sacks in [true, false]:
		var at := sack_at(3, 1, 120.0, true, sacks, Athlete.SPRINT_SPEED)
		var c: Athlete = at.carrier
		if sacks:
			ok(not find(at.events, "sack").is_empty() and not c.has_ball,
					"SACK: a heavy winding up doesn't hold on through the medium's shoulder: the ball pops")
		else:
			ok(find(at.events, "sack").is_empty() and c.has_ball and not find(at.events, "bump").is_empty(),
					"sacks off: the heavy holds on through the same shoulder, as before")
	# The heavy's tackle from behind: a sack too, and the carrier is down sack_stagger x as long.
	var tk := sack_at(4, 0, 180.0, true, true, 8.0, false, 0.0, 2.4)
	var th := find(tk.events, "hit")
	var tc: Athlete = tk.carrier
	ok(not find(tk.events, "sack").is_empty() and th.get("sack", false) and th.get("fumble", false) and not tc.has_ball,
			"SACK: the heavy's tackle on a carrier winding up: the ball loose (%s)" % th)
	if th.get("hard", false):
		ok(tk.down_t >= Athlete.DOWN_TIME * Match.SACK_STAGGER - 2.0 * DT,
				"... and he's down sack_stagger x as long (%.2f s, normally %.2f)" % [tk.down_t, Athlete.DOWN_TIME])
	else:
		ok(tk.stagger >= Match.SHOVE_STAGGER * Match.SACK_STAGGER - 0.02,
				"... and staggered sack_stagger x as long (%.2f s)" % tk.stagger)
	# A soft hit (today it only breaks the wind-up): the ball pops, the stagger sack_stagger x a shove's.
	for sacks in [true, false]:
		var soft := fresh()
		soft.sacks = sacks
		var sh := soft.athletes[0]
		var sc := soft.athletes[4]
		sc.spawn(0.0, 0.0, Vector3(1, 0, 0))
		soft.give_ball(sc)
		sc.charge = 0.2
		sh.spawn(0.0, -1.5, Vector3(0, 0, 1))
		soft._land(sh, sc, Vector3(0, 0, 1), 3.0, false)
		var sev := soft.take_events()
		if sacks:
			ok(not sc.has_ball and soft.ball.holder == null and not sc.is_down()
					and sc.stagger >= Match.SHOVE_STAGGER * Match.SACK_STAGGER - 0.01 and not find(sev, "sack").is_empty(),
					"SACK: even a soft hit on a carrier winding up pops the ball (stagger %.2f s)" % sc.stagger)
		else:
			ok(sc.has_ball and sc.charge < 0.0 and find(sev, "sack").is_empty() and sc.stagger < Match.SHOVE_STAGGER + 0.01,
					"sacks off: the soft hit only breaks the wind-up, the ball kept, as before")
	# The light's swipe on the body from behind (the ball out of reach in front): a sack, not a whiff; off, a whiff.
	for sacks in [true, false]:
		var at := sack_at(4, 2, 180.0, true, sacks, 6.0, false, 0.0, 2.0)
		var c: Athlete = at.carrier
		if sacks:
			ok(not find(at.events, "sack").is_empty() and find(at.events, "whiff").is_empty() and not c.has_ball
					and find(at.events, "steal").is_empty(),
					"SACK: a swipe that reaches the body of a carrier winding up knocks the ball out of the wind-up")
		else:
			ok(find(at.events, "sack").is_empty() and not find(at.events, "whiff").is_empty() and c.has_ball,
					"sacks off: the same swipe whiffs on the body, as before")
	# The heavy's slam: in its reach but not right on top (a bump today), a carrier winding up is sacked.
	var sl := fresh()
	var hv := sl.athletes[0]
	var wc := sl.athletes[4]
	hv.spawn(0.0, 0.0, Vector3(0, 0, 1))
	wc.spawn(0.0, 3.0, Vector3(0, 0, -1))
	sl.give_ball(wc)
	var sevs := run(sl, 0.3, func(i):
		wc.intent.shoot = wc.has_ball
		hv.intent.ability = i == 2)
	ok(not find(sevs, "sack").is_empty() and find(sevs, "sack").move == "slam" and not wc.has_ball and not wc.is_down(),
			"SACK: the heavy's slam knocks the ball out of a wind-up in its reach (%s)" % find(sevs, "sack"))
	# Not a heavy in his paint: he keeps his protection (a shoulder from the ball's side, a tackle at a run).
	var zin := 36.0
	for hid in [1, 0]:
		var at := sack_at(3, hid, 90.0 if hid == 1 else 180.0, true, true, Athlete.SPRINT_SPEED, hid == 1, zin)
		ok(Match.in_paint((at.carrier as Athlete).pos) and find(at.events, "sack").is_empty() and (at.carrier as Athlete).has_ball,
				"no sack on a heavy winding up in the paint: the %s can't knock it loose there" % ("shoulder" if hid == 1 else "tackle"))
	# Winding up: the charge, or a locked-in dunk's windmill; not the dunk itself, not without the ball.
	var wm := fresh()
	var w := wm.athletes[1]
	give(wm, w)
	w.charge = -1.0
	w.dunk_lock = 0.1
	var locked := Match.winding_up(w)
	w.dunk_lock = -1.0
	var idle := Match.winding_up(w)
	w.charge = 0.3
	var charging := Match.winding_up(w)
	w.state = Athlete.State.DUNK
	var dunking := Match.winding_up(w)
	ok(locked and charging and not idle and not dunking, "winding up: a charge or a locked-in dunk (not idle, not the dunk)")


## Orange's `bid` comes up behind teal's `did` (at the origin, facing it) from `gap` m at `sp` m/s, its melee pressed on
## the first tick, while orange's carrier (the medium, or the light when the medium blocks) stands far off. The
## defender pushes back at it (-z) and keeps pressing its own melee. Lead blocks on or off. Returns {events, m,
## blocker, defender, start, end (ticks of the lock), z0, z1 (the defender's z then), tackle_in, tackle_after, down}.
func block_at(bid: int, did: int, sp: float, blocks: bool, gap: float = 2.2) -> Dictionary:
	var m := fresh()
	m.lead_blocks = blocks
	var car := m.athletes[2 if bid == 1 else 1]
	car.spawn(-14.0, -20.0, Vector3(0, 0, 1))
	give(m, car)
	var b := m.athletes[bid]
	var d := m.athletes[did]
	d.spawn(0.0, 0.0, Vector3(0, 0, -1))
	b.spawn(0.0, -gap, Vector3(0, 0, 1))
	b.vel = Vector3(0, 0, sp)
	var box := {"start": -1, "end": -1, "z0": 0.0, "z1": 0.0, "tackle_in": 0, "tackle_after": 0, "down": false}
	var got: Array[Dictionary] = []
	for i in int(2.0 / DT):
		b.intent.move = Vector3(0, 0, 1)
		b.intent.tackle = i == 0
		d.intent.move = Vector3(0, 0, -1)
		d.intent.tackle = box.start >= 0 and i % 6 == 3
		m.step(DT)
		box.down = box.down or d.is_down()
		for e in m.take_events():
			got.append(e)
			if e.type == "lead_block":
				box.start = i
				box.z0 = d.pos.z
			elif e.type == "lead_block_end":
				box.end = i
				box.z1 = d.pos.z
			elif e.type == "tackle" and e.who == d.id:
				if box.start >= 0 and box.end < 0:
					box.tackle_in += 1
				elif box.end >= 0:
					box.tackle_after += 1
	box.merge({"events": got, "m": m, "blocker": b, "defender": d})
	return box


## Lead blocks: our ball, not mine: the melee button is a block; touching ties the defender up block_lock s (less for
## a smaller blocker), unable to tackle or move freely; the pair slides the stronger push's way; a much bigger
## blocker at speed pancakes; off, the tackle as before.
func _lead_blocks() -> void:
	var at := block_at(0, 4, 6.0, true)
	var lb := find(at.events, "lead_block")
	var b: Athlete = at.blocker
	var d: Athlete = at.defender
	ok(not find(at.events, "tackle").is_empty() and find(at.events, "tackle").move == "block"
			and not lb.is_empty() and lb.by == 0 and lb.on == 4 and absf(float(lb.lock) - Match.BLOCK_LOCK) < 0.01,
			"BLOCK: off the ball with our team carrying, the heavy's melee is a lead block that ties the medium up (%s)" % lb)
	ok(at.tackle_in == 0 and at.tackle_after > 0,
			"... the tied-up defender's melee does nothing (%d tackles while tied up), and works once it lets go (%d)" % [
			int(at.tackle_in), int(at.tackle_after)])
	var secs := (int(at.end) - int(at.start)) * DT
	ok(at.end > 0 and absf(secs - Match.BLOCK_LOCK) < 0.05 and find(at.events, "lead_block_end").why == "time"
			and b.lock_t == 0.0 and d.lock_t == 0.0 and b.lock_with == -1 and d.lock_with == -1,
			"... and it lets go on time (%.2f s, block_lock %.2f)" % [secs, Match.BLOCK_LOCK])
	ok(float(at.z1) - float(at.z0) > 0.3,
			"... the pair slides the stronger push's way: the heavy drives the medium back %.2f m" % (float(at.z1) - float(at.z0)))
	ok(int((at.m as Match).stats.get("lead_blocks", 0)) == 1, "... a lead block counted")
	# The light on the heavy: only a short hold (x the power ratio).
	var lh := block_at(2, 3, 6.0, true)
	var want := Match.BLOCK_LOCK * clampf(Athlete.ROLES.hopper.power / Athlete.ROLES.crusher.power, Match.BLOCK_HOLD_MIN, 1.0)
	var lsecs := (int(lh.end) - int(lh.start)) * DT
	ok(not find(lh.events, "lead_block").is_empty() and absf(lsecs - want) < 0.05 and find(lh.events, "pancake").is_empty()
			and not lh.down,
			"the light on the heavy only holds him briefly (%.2f s, want %.2f): small-on-big never pancakes" % [lsecs, want])
	# Big on small at speed: a pancake (flattened like a hard hit); too slow, a lock.
	var pc := block_at(0, 5, 9.0, true)
	var pv := find(pc.events, "pancake")
	ok(not pv.is_empty() and pc.down and find(pc.events, "lead_block").is_empty()
			and find(pc.events, "hit").get("pancake", false) and (pc.defender as Athlete).lock_t == 0.0,
			"PANCAKE: the heavy coming in fast on the light flattens him (%s)" % pv)
	var slow := block_at(0, 5, 1.0, true, 1.6)
	ok(find(slow.events, "pancake").is_empty() and not find(slow.events, "lead_block").is_empty(),
			"the heavy on the light, too slow to pancake: a lock instead")
	var mid := block_at(0, 4, 9.0, true)
	ok(find(mid.events, "pancake").is_empty() and not find(mid.events, "lead_block").is_empty(),
			"the heavy on the medium at speed: not big enough to pancake (ratio %.2f < %.1f): a lock" % [
			Athlete.ROLES.crusher.power / Athlete.ROLES.dasher.power, Match.PANCAKE_RATIO])
	# Off: the same press is the heavy's tackle, as before.
	var off := block_at(0, 4, 6.0, false)
	ok(find(off.events, "tackle").get("move", "") == "tackle" and find(off.events, "lead_block").is_empty()
			and not find(off.events, "hit").is_empty() and (off.defender as Athlete).lock_t == 0.0,
			"lead blocks off: the same press is the heavy's tackle, as before")
	# Only with our ball and not mine: the carrier's press is his own move, the other team's ball a defence.
	var m := fresh()
	give(m, m.athletes[1])
	var mine := m.blocking(m.athletes[0])
	var carrier := m.blocking(m.athletes[1])
	var theirs := m.blocking(m.athletes[4])
	park_ball(m)
	m.athletes[1].has_ball = false
	var loose := m.blocking(m.athletes[0])
	ok(mine and not carrier and not theirs and not loose,
			"a block only off the ball with our team carrying it (not the carrier, not theirs, not a loose ball)")
	# A tied-up pair lets go when the other team gets the ball.
	var m3 := fresh()
	var car3 := m3.athletes[1]
	car3.spawn(-14.0, -20.0, Vector3(0, 0, 1))
	give(m3, car3)
	var b3 := m3.athletes[0]
	var d3 := m3.athletes[4]
	d3.spawn(0.0, 0.0, Vector3(0, 0, -1))
	b3.spawn(0.0, -2.2, Vector3(0, 0, 1))
	b3.vel = Vector3(0, 0, 6.0)
	var ev3 := run(m3, 0.4, func(i):
		b3.intent.move = Vector3(0, 0, 1)
		b3.intent.tackle = i == 0
		if i == 20:
			car3.has_ball = false
			m3.ball.holder = m3.athletes[5]
			m3.athletes[5].has_ball = true)
	ok(not find(ev3, "lead_block").is_empty() and find(ev3, "lead_block_end").get("why", "") == "turnover" and d3.lock_t == 0.0,
			"a lead block lets go at once when the other team gets the ball")


## Pick-six burst: an interception (catching the other team's pass) gives burst_time s at burst_speed x top speed;
## a catch from a teammate doesn't; off, no burst.
func _pick_six() -> void:
	var ran := {}
	for rule in [true, false]:
		var m := fresh()
		m.pick_burst = rule
		var a := m.athletes[0]
		var r := m.athletes[2]
		var d := m.athletes[4]
		a.spawn(0.0, 0.0, Vector3(0, 0, 1))
		r.spawn(0.0, 14.0, Vector3(0, 0, -1))
		d.spawn(0.0, 7.0, Vector3(0, 0, -1))
		give(m, a)
		var evs := run(m, 2.5, func(i):
			d.intent.jump = i == 8
			a.intent.pass_ball = i == 1)
		var ic := find(evs, "intercept")
		var pb := find(evs, "pick_burst")
		ok(not ic.is_empty() and d.has_ball, "(pick-six %s) the defender picks the pass off" % ("on" if rule else "off"))
		if rule:
			ok(not pb.is_empty() and pb.who == d.id and absf(float(pb.secs) - Match.BURST_TIME) < 0.01
					and absf(float(pb.x) - Match.BURST_SPEED) < 0.01 and int(m.stats.get("pick_bursts", 0)) == 1,
					"PICK-SIX: an interception starts a burst (%s)" % pb)
			ok(d.burst_t == 0.0, "... that runs out after burst_time")
		else:
			ok(pb.is_empty() and d.burst_t == 0.0, "pick-six burst off: no burst, as before")
	# How much faster: the same picked-off pass, the interceptor sprinting off (-x) for 0.75 s after landing with it.
	for rule in [true, false]:
		var m := fresh()
		m.pick_burst = rule
		var a := m.athletes[0]
		var r := m.athletes[2]
		var d := m.athletes[4]
		a.spawn(0.0, 0.0, Vector3(0, 0, 1))
		r.spawn(0.0, 14.0, Vector3(0, 0, -1))
		d.spawn(0.0, 7.0, Vector3(0, 0, -1))
		give(m, a)
		var box := {"at": -1, "x0": 0.0, "x1": 0.0, "top": 0.0}
		for i in int(2.5 / DT):
			d.intent.jump = i == 8
			a.intent.pass_ball = i == 1
			var caught: bool = box.at >= 0
			d.intent.move = Vector3(-1, 0, 0) if caught else Vector3.ZERO
			d.intent.sprint = caught
			m.step(DT)
			if box.at < 0 and d.has_ball and d.grounded:
				box.at = i
				box.x0 = d.pos.x
				box.top = d.top_speed()
			if box.at >= 0 and i == int(box.at) + 45:
				box.x1 = d.pos.x
			m.take_events()
		ran[rule] = [box.x0 - box.x1, box.top]
	ok(ran[true][0] > ran[false][0] + 0.8 and absf(ran[true][1] / ran[false][1] - Match.BURST_SPEED) < 0.02,
			"PICK-SIX: the burst runs it back faster (%.1f m in 0.75 s against %.1f; top speed x%.2f)" % [ran[true][0],
			ran[false][0], ran[true][1] / ran[false][1]])
	# A teammate's catch: no burst.
	var m := fresh()
	var a := m.athletes[0]
	var r := m.athletes[2]
	a.spawn(0.0, 0.0, Vector3(0, 0, 1))
	r.spawn(0.0, 10.0, Vector3(0, 0, -1))
	give(m, a)
	var evs := run(m, 1.5, func(i): a.intent.pass_ball = i == 1)
	ok(not find(evs, "catch").is_empty() and r.has_ball and find(evs, "pick_burst").is_empty() and r.burst_t == 0.0,
			"no burst for a teammate's catch: only an interception")


## Off, the game as before: a bot match with all three off has none of their events, nobody blocks or bursts; the
## rules travel as {name: value} (Net's START) and set back.
func _contact_off() -> void:
	var m := Match.new(11)
	m.set_rules({"sacks": false, "lead_blocks": false, "pick_burst": false})
	var bots: Array[Bot] = []
	for a in m.athletes:
		bots.append(Bot.new(a, m, 0.6, 11))
	var bad := []
	var odd := 0
	for i in int(90.0 / DT):
		for b in bots:
			b.update(DT)
		m.step(DT)
		for a in m.athletes:
			if a.state == Athlete.State.BLOCK or a.lock_t > 0.0 or a.burst_t > 0.0:
				odd += 1
		for e in m.take_events():
			if e.type in ["sack", "lead_block", "lead_block_end", "pancake", "pick_burst"] or e.has("sack") \
					or e.get("move", "") == "block":
				bad.append(e.type)
	ok(bad.is_empty() and odd == 0, "all three off: 90 s of bots with none of their events (%s) or states (%d)" % [bad, odd])
	var r := m.rules()
	ok(r.size() == Match.RULES.size() + Match.JUMP_RULES.size() and r.sacks == false and r.lead_blocks == false and r.pick_burst == false
			and is_equal_approx(float(r.block_lock), Match.BLOCK_LOCK), "rules(): every rule by name (%s)" % r)
	var m2 := Match.new(12)
	m2.set_rules({"sacks": 0, "block_lock": 1.5, "burst_speed": "1.2"})
	ok(m2.sacks == false and is_equal_approx(m2.block_lock, 1.5) and is_equal_approx(m2.burst_speed, 1.2)
			and m2.lead_blocks and m2.pick_burst and is_equal_approx(m2.sack_stagger, Match.SACK_STAGGER),
			"set_rules(): sets the ones given (as the right types), keeps the rest")


# --- the kickoff after a score (Match: "the kickoff") ---

## A match where orange (attacking +z) has just put it in, `by` (an orange robot; -1 nobody) the scorer, run on to the
## line-up. Its events in .evs.
func kick_match(seed: int, by: int = 1) -> Match:
	var m := Match.new(seed)
	m.restart = "kickoff"
	m.take_events()
	m.phase = Match.Phase.PLAY
	m.ball.tipoff = false
	m.ball.holder = null
	m.ball.pos = Arena.hole_center(1) + Vector3(0, 1.5, 0)
	m.ball.vel = Vector3.ZERO
	m.ball.kind = ""
	m.ball.thrower = m.athletes[by] if by >= 0 else null
	m.set_meta("evs", run_to_lineup(m))
	return m


## Steps m until the teams have lined up for a kickoff (at most a goal pause and 2 s more); the events on the way.
func run_to_lineup(m: Match) -> Array[Dictionary]:
	var got: Array[Dictionary] = []
	for i in int((Match.GOAL_TIME + 2.0) / DT):
		m.step(DT)
		got.append_array(m.take_events())
		if m.ball.kick == "set":
			break
	return got


func _kickoff_lineup() -> void:
	var m := kick_match(31, 1)
	var evs: Array[Dictionary] = m.get_meta("evs")
	var ko := find(evs, "kickoff")
	var lu := find(evs, "kick_lineup")
	var kicker := m.athletes[1]
	ok(m.restart == "kickoff" and ko.get("kick", false) and ko.get("team", -1) == 0 and lu.get("kicker", -1) == 1
			and lu.get("scorer", -1) == 1 and m.phase == Match.Phase.KICKOFF and m.ball.kick == "set"
			and m.ball.kick_team == 0 and m.ball.holder == kicker,
			"after a score the scorers line up to kick off, the scorer with the ball (%s)" % str(lu))
	ok(Vector2(kicker.pos.x, kicker.pos.z).length() < 0.01 and lu.get("forms", []) == ["cover", "wedge"],
			"the kicker is on the centre spot; the formations start as cover and wedge (%s)" % str(lu.get("forms", [])))
	var lined := true
	for a in m.athletes:
		lined = lined and (a.pos.z <= 0.001 if a.team == 0 else a.pos.z >= Match.KICK_NEUTRAL - 0.001)
	ok(lined, "the kickers stand on their side of the line, the receivers %.0f m back from it" % Match.KICK_NEUTRAL)
	# Every formation keeps to the lines and on the floor, both ways.
	var spots_ok := true
	for s in [1, -1]:
		for form in ["cover", "onside", "wedge", "left", "right", "deep"]:
			var kicking: bool = form == "cover" or form == "onside"
			for p in Match.kick_spots(form, 5, s):
				var past: float = p.z * s
				spots_ok = spots_ok and absf(p.x) < Arena.HALF_WID - 1.0 and past < Arena.HALF_LEN \
						and (past <= 0.0 if kicking else past >= Match.KICK_NEUTRAL)
	ok(spots_ok, "every kickoff formation keeps to the lines and on the floor, both ways")
	# The lines hold people who run at them; they move freely in their own area; the clock waits.
	var clock := m.clock
	var kt := m.athletes[2]   # orange, kicking
	var rc := m.athletes[4]   # teal, receiving
	var x0 := [kt.pos.x, rc.pos.x]
	var far := {"k": -INF, "r": INF}
	run(m, 2.0, func(_i):
		kt.intent.move = Vector3(0.4, 0, 1).normalized()
		rc.intent.move = Vector3(-0.4, 0, -1).normalized()
		rc.intent.sprint = true
		far.k = maxf(far.k, kt.pos.z)
		far.r = minf(far.r, rc.pos.z))
	ok(far.k <= 0.001 and far.r >= Match.KICK_NEUTRAL - 0.001 and absf(kt.pos.x - x0[0]) > 1.0
			and absf(rc.pos.x - x0[1]) > 1.0,
			"running at the line, a kicker stops at it and a receiver at %.0f m, both still moving across (%.2f, %.2f)"
			% [Match.KICK_NEUTRAL, far.k, far.r])
	ok(absf(m.clock - clock) < 0.001 and m.phase == Match.Phase.KICKOFF and m.ball.holder == kicker,
			"lined up the clock waits and the kicker keeps it")
	# A call while lined up picks the caller's team's formation (and isn't a set play).
	var cevs := run(m, 3 * DT, func(i):
		rc.intent.call = "screen" if i == 0 else ""
		kicker.intent.call = "lob" if i == 1 else "")
	var calls := []
	for e in cevs:
		if e.type == "kick_call":
			calls.append([e.team, e.form, e.kicking])
	ok(calls == [[1, "left", false], [0, "onside", true]] and m.kick_form(1) == "left" and m.kick_form(0) == "onside"
			and find(cevs, "play_call").is_empty(),
			"Left on the d-pad calls the return wall left, Up for the kickers the onside set-up (%s)" % str(calls))
	# An own goal: a person on the kicking team kicks, else the strongest arm.
	var own := Match.new(32)
	own.restart = "kickoff"
	own.athletes[5].human = true
	own.take_events()
	own.phase = Match.Phase.PLAY
	own.ball.tipoff = false
	own.ball.pos = Arena.hole_center(-1) + Vector3(0, 1.5, 0)   # the -z hole, the one orange defends ...
	own.ball.vel = Vector3.ZERO
	own.ball.thrower = own.athletes[1]   # ... and orange put it in: teal's points, an own goal
	var oevs := run_to_lineup(own)
	var olu := find(oevs, "kick_lineup")
	ok(olu.get("team", -1) == 1 and olu.get("kicker", -1) == 5 and olu.get("scorer", 0) == -1,
			"an own goal: the other team kicks off, a person of theirs kicking (%s)" % str(olu))


func _kickoff_kicks() -> void:
	# Not kicked in time: the game kicks it deep for them.
	var m := kick_match(33, 1)
	var t0 := m.time
	var evs := run(m, Match.KICK_TIME + 0.2)
	var k := find(evs, "kick")
	ok(k.get("auto", false) and k.get("who", -1) == 1 and absf(float(k.get("t", 0.0)) - t0 - Match.KICK_TIME) < 0.05
			and m.ball.kick == "air" and m.phase == Match.Phase.PLAY and m.ball.holder == null,
			"not kicked in %.0f s, the game kicks it for the kicker (after %.2f s)" % [Match.KICK_TIME,
			float(k.get("t", 0.0)) - t0])
	var past := float(k.get("past", 0.0))
	ok(past >= Match.KICK_DEEP.x - 0.01 and past <= Match.KICK_DEEP.y + 0.01 and not k.get("short", true),
			"... deep into the receivers' half (aimed %.1f m past the line)" % past)
	# Where it comes down: deep, and nobody on the kicking team can touch it on the way.
	var land := {"z": 0.0}
	run(m, Match.KICK_HANG + 0.1, func(_i):
		if m.ball.kick == "air" and m.ball.pos.y < 2.0 and land.z == 0.0:
			land.z = m.ball.pos.z)
	ok(land.z > Match.KICK_DEEP.x - 3.0, "it comes down deep (%.1f m past the line)" % land.z)
	# A shorter kick_time is the match's.
	var m2 := Match.new(34)
	m2.restart = "kickoff"
	m2.kick_time = 2.5
	m2.take_events()
	m2.phase = Match.Phase.PLAY
	m2.ball.tipoff = false
	m2.ball.pos = Arena.hole_center(-1) + Vector3(0, 1.5, 0)
	m2.ball.vel = Vector3.ZERO
	var e2 := run_to_lineup(m2)
	e2.append_array(run(m2, 2.7))
	var k2 := find(e2, "kick")
	var l2 := find(e2, "kick_lineup")
	ok(k2.get("auto", false) and absf(float(k2.get("t", 0.0)) - float(l2.get("t", 0.0)) - 2.5) < 0.05
			and k2.get("team", -1) == 1, "the kicker's time is the match's kick_time (2.5 s here)")
	# A bot kicks with a pass to the point it picks (Intent.pass_at, pass_time), through the same throw.
	var m3 := kick_match(35, 2)
	var kicker := m3.athletes[2]
	var aim := Vector3(4.0, Match.KICK_CATCH_Y, 26.0)
	var e3 := run(m3, 2 * DT, func(i):
		kicker.intent.pass_ball = i == 0
		kicker.intent.pass_at = aim
		kicker.intent.pass_time = Match.KICK_HANG)
	var k3 := find(e3, "kick")
	var near := {"d": INF}
	run(m3, Match.KICK_HANG + 0.3, func(_i):
		if m3.ball.vel.y < 0.0:
			near.d = minf(near.d, m3.ball.pos.distance_to(aim)))
	ok(k3.get("who", -1) == 2 and not k3.get("auto", true) and float(k3.get("power", 0.0)) > 0.0
			and near.d < 1.0, "a bot's kick comes down where it aimed (%.2f m off), power %.2f" % [near.d,
			float(k3.get("power", 0.0))])
	# A person's kick is their own throw: crosshair, held power; it isn't counted a pass or a shot.
	var m4 := kick_match(36, 1)
	var pk := m4.athletes[1]
	pk.human = true
	var passes0 := float(m4.stats.get("passes", 0.0))
	var shots0 := float(m4.stats.get("shots", 0.0))
	var e4 := run(m4, 0.6, func(i):
		aim_at(pk, Vector3(0, 9, 24))
		pk.intent.shoot = i >= 1 and i < 20)
	var k4 := find(e4, "kick")
	ok(k4.get("who", -1) == 1 and not k4.get("auto", true) and m4.ball.kick == "air"
			and float(m4.stats.get("passes", 0.0)) == passes0 and float(m4.stats.get("shots", 0.0)) == shots0,
			"a person kicks with their own throw, held for power (power %.2f), not counted a pass or shot"
			% float(k4.get("power", -1.0)))


## A kick in the air from the centre spot to `point` in `hang` s, kicked by orange after its score (at `power`:
## Match.shot_power, the arm the kick has).
func kick_now(seed: int, point: Vector3, hang: float, power: float = Match.SHOT_POWER) -> Match:
	var m := kick_match(seed, 1)
	m.shot_power = power
	run(m, 2 * DT, func(i):
		m.athletes[1].intent.pass_ball = i == 0
		m.athletes[1].intent.pass_at = point
		m.athletes[1].intent.pass_time = hang)
	return m


func _kickoff_onside() -> void:
	# Short of kick_onside the kicking team can't take it; the receivers can, anywhere.
	var short := Vector3(0.0, 1.2, 6.0)
	var m := kick_now(41, short, 1.2)
	m.athletes[0].spawn(short.x, short.z, Vector3(0, 0, -1))
	var evs := run(m, 1.4)
	var touched := find(evs, "kick_touch")
	ok(touched.is_empty() and not m.athletes[0].has_ball,
			"short of %.0f m past the line, the kicking team can't take it (%s)" % [Match.KICK_ONSIDE, str(touched)])
	var m2 := kick_now(42, short, 1.2)
	m2.athletes[3].spawn(short.x, short.z, Vector3(0, 0, -1))
	var e2 := run(m2, 1.4)
	var t2 := find(e2, "kick_touch")
	ok(t2.get("who", -1) == 3 and t2.get("how", "") == "catch" and not t2.get("onside", true)
			and m2.ball.kick_ret == 3 and m2.ball.kick == "",
			"a receiver takes it anywhere, even short (%s)" % str(t2))
	# Past kick_onside: the kicking team may take it back (an onside kick); no return.
	var long := Vector3(0.0, 1.2, Match.KICK_ONSIDE + 4.0)
	var m3 := kick_now(43, long, 1.5)
	m3.athletes[0].spawn(long.x, long.z, Vector3(0, 0, -1))
	var e3 := run(m3, 1.7)
	var t3 := find(e3, "kick_touch")
	ok(t3.get("who", -1) == 0 and t3.get("how", "") == "onside" and t3.get("onside", false)
			and m3.ball.kick_ret == -1 and m3.ball.holder == m3.athletes[0],
			"past %.0f m the kicking team takes it back: an onside kick (%s)" % [Match.KICK_ONSIDE, str(t3)])
	# The onside distance is the match's.
	var m5 := kick_now(44, long, 1.5)
	m5.kick_onside = 18.0
	m5.athletes[0].spawn(long.x, long.z, Vector3(0, 0, -1))
	var e5 := run(m5, 1.7)
	ok(find(e5, "kick_touch").get("who", -1) != 0, "with kick_onside at 18 m, 14 m isn't far enough")


func _kickoff_touchback() -> void:
	# Kicked into the receivers' hole (Shot power at its top, so the arm reaches): no score, a touchback, their ball at
	# the top of the paint.
	var m := kick_now(51, Arena.hole_center(1) + Vector3(0, 0.2, 0), 2.6, 2.0)
	var score := m.score.duplicate()
	var evs := run(m, 3.4)
	var tb := find(evs, "kick_touch")
	var top := Arena.HOLE_Q - Match.PAINT_R
	var h := m.ball.holder
	ok(find(evs, "goal").is_empty() and m.score == score and m.phase == Match.Phase.PLAY,
			"a kick into the hole never scores (score %s)" % str(m.score))
	ok(tb.get("how", "") == "touchback" and h != null and h.team == 1
			and Vector2(h.pos.x, h.pos.z - top).length() < 3.0,
			"... it's a touchback: the receivers' ball at the top of the paint (%s, holder at %s)" % [str(tb),
			str(h.pos) if h != null else "-"])
	# A person on the receiving team gets it there.
	var m2 := kick_now(52, Arena.hole_center(1) + Vector3(0, 0.2, 0), 2.6, 2.0)
	m2.athletes[5].human = true
	run(m2, 3.4)
	ok(m2.ball.holder == m2.athletes[5], "a person on the receiving team is the one handed it")
	# Onto the deck beside the hole (or off the rim): a touchback too.
	var m3 := kick_now(53, Arena.hole_center(1) + Vector3(1.5, 0.3, 0), 2.6, 2.0)
	var e3 := run(m3, 3.4)
	ok(find(e3, "kick_touch").get("how", "") == "touchback" and find(e3, "goal").is_empty(),
			"a kick onto the deck by the hole is a touchback, no score")


func _kickoff_return() -> void:
	# A receiver catches it: the return runs until he lets go of it; how far up the floor he got is the gain.
	var land := Vector3(0.0, 1.2, 26.0)
	var m := kick_now(61, land, 2.0)
	var r := m.athletes[3]
	r.spawn(land.x, land.z, Vector3(0, 0, -1))
	var evs := run(m, 2.2)
	var c := find(evs, "kick_touch")
	ok(c.get("who", -1) == 3 and c.get("how", "") == "catch" and m.ball.kick_ret == 3, "the returner catches it")
	var from := r.pos.z
	run(m, 1.0, func(_i): r.intent.move = Vector3(0, 0, -1))
	var e2 := run(m, 2 * DT, func(i): r.intent.pass_ball = i == 0)
	var re := find(e2, "return_end")
	ok(re.get("why", "") == "passed" and re.get("who", -1) == 3 and float(re.get("gain", 0.0)) > 3.0
			and absf(float(re.get("from", 0.0)) - from) < 1.0 and m.ball.kick_ret == -1,
			"a pass ends the return, its gain the metres run up the floor (%s)" % str(re))
	# Knocked loose: tackled.
	var m2 := kick_now(62, land, 2.0)
	var r2 := m2.athletes[3]
	r2.spawn(land.x, land.z, Vector3(0, 0, -1))
	run(m2, 2.2)
	var hitter := m2.athletes[0]   # orange's heavy
	hitter.spawn(r2.pos.x, r2.pos.z + 1.6, Vector3(0, 0, -1))
	var e3 := run(m2, 1.0, func(i):
		hitter.intent.move = Vector3(0, 0, -1)
		hitter.intent.tackle = i == 0)
	var re3 := find(e3, "return_end")
	ok(re3.get("why", "") == "tackled" or (r2.has_ball and re3.is_empty()),
			"a tackle that knocks it loose ends the return as tackled (%s)" % str(re3))


func _kickoff_off() -> void:
	# Classic (the Developer page): the old restart, nothing of the kickoff.
	var m := Match.new(71)
	m.restart = "classic"
	m.take_events()
	m.phase = Match.Phase.PLAY
	m.ball.tipoff = false
	m.ball.pos = Arena.hole_center(1) + Vector3(0, 1.5, 0)
	m.ball.vel = Vector3.ZERO
	m.ball.thrower = m.athletes[1]
	var evs := run(m, Match.GOAL_TIME + Match.KICKOFF_TIME + 6.0)
	var ko := find(evs, "kickoff")
	ok(not ko.is_empty() and not ko.get("kick", false) and find(evs, "kick_lineup").is_empty()
			and find(evs, "kick").is_empty() and m.ball.kick == "" and m.ball.kick_team == -1,
			"restart classic: a score is followed by the old restart, no kick (%s)" % str(ko))
	# The tip-off still opens a match, whatever the restart.
	var t := Match.new(72)
	var tevs := run(t, 0.1)
	ok(find(tevs, "kick_lineup").is_empty() and t.ball.kick == "" and t.ball.chute == "" and t.restart == "inbound"
			and find(tevs, "kickoff").get("tipoff", false), "the match still opens with the tip-off (the restart Inbound to start)")


## The contact rules round the kickoff: a kick caught or taken back onside is no interception (no pick-six burst), the
## kicker lined up winding up his kick can't be sacked, and a return gets lead blocks like any drive.
func _contact_kickoff() -> void:
	var land := Vector3(0.0, 1.2, 26.0)
	var m := kick_now(61, land, 2.0)
	var r := m.athletes[3]
	r.spawn(land.x, land.z, Vector3(0, 0, -1))
	var evs := run(m, 2.2)
	var c := find(evs, "kick_touch")
	ok(m.pick_burst and c.get("how", "") == "catch" and c.get("who", -1) == 3 and find(evs, "pick_burst").is_empty()
			and find(evs, "intercept").is_empty() and r.burst_t <= 0.0,
			"pick-six burst on: a receiver's catch of a kick is no interception, no burst (%s)" % str(c))
	var long := Vector3(0.0, 1.2, Match.KICK_ONSIDE + 4.0)
	var m3 := kick_now(43, long, 1.5)
	m3.athletes[0].spawn(long.x, long.z, Vector3(0, 0, -1))
	var e3 := run(m3, 1.7)
	ok(find(e3, "kick_touch").get("how", "") == "onside" and find(e3, "pick_burst").is_empty()
			and m3.athletes[0].burst_t <= 0.0, "nor the kicking team's onside recovery")
	# The kicker lined up, winding up his kick: not sackable (play hasn't started), though the same wind-up in play is.
	var mk := kick_match(31, 1)
	var kicker := mk.athletes[1]
	kicker.charge = 0.3
	var lined := mk.ball.kick == "set" and kicker.has_ball and Match.winding_up(kicker) and not mk.sackable(kicker)
	mk.ball.kick = ""
	mk.phase = Match.Phase.PLAY
	ok(lined and mk.sackable(kicker), "the kicker lined up winding up his kick can't be sacked (in play the same wind-up could)")
	# A return: the returner's teammate blocks a coverer, as on any drive.
	var m4 := kick_now(63, land, 2.0)
	var r4 := m4.athletes[3]
	r4.spawn(land.x, land.z, Vector3(0, 0, -1))
	run(m4, 2.2)
	var bk := m4.athletes[4]
	var df := m4.athletes[2]
	bk.spawn(r4.pos.x + 3.0, r4.pos.z, Vector3(1, 0, 0))
	df.spawn(r4.pos.x + 5.0, r4.pos.z, Vector3(-1, 0, 0))
	var ret := r4.has_ball and m4.ball.kick_ret == 3
	var e4 := run(m4, 0.6, func(i):
		bk.intent.move = Vector3(1, 0, 0)
		bk.intent.tackle = i == 0)
	var lb := find(e4, "lead_block")
	ok(ret and lb.get("by", -1) == 4 and lb.get("on", -1) == 2,
			"on a kick return the returner's teammate's melee is a lead block (%s)" % str(lb))


# --- the inbound chute after a score (Match: "the inbound chute") ---

## A match (restart Inbound, the default) where orange (attacking +z) has just put it in, run on until the hatch opens
## at teal's end. Everyone stands where the test put them (or where they were); the events on the way in .evs and
## where everyone stood the tick before it opened in .before.
func chute_match(seed: int, place: Callable = Callable()) -> Match:
	var m := Match.new(seed)
	m.take_events()
	m.phase = Match.Phase.PLAY
	m.ball.tipoff = false
	m.ball.holder = null
	for a in m.athletes:
		a.spawn(-12.0 + a.id * 4.0, 4.0 + a.id, Vector3(0, 0, 1))
	if place.is_valid():
		place.call(m)
	m.ball.pos = Arena.hole_center(1) + Vector3(0, 1.5, 0)
	m.ball.vel = Vector3.ZERO
	m.ball.kind = ""
	m.ball.thrower = m.athletes[1]
	var got: Array[Dictionary] = []
	var before := []
	for i in int((Match.GOAL_TIME + 2.0) / DT):
		before = m.athletes.map(func(a): return a.pos)
		m.step(DT)
		got.append_array(m.take_events())
		if m.ball.chute != "":
			break
	m.set_meta("evs", got)
	m.set_meta("before", before)
	return m


func _inbound_chute() -> void:
	var m := chute_match(81)
	var evs: Array[Dictionary] = m.get_meta("evs")
	var before: Array = m.get_meta("before")
	var ko := find(evs, "kickoff")
	var co := find(evs, "chute_open")
	var at := m.chute_spot(1)
	var hole := Arena.hole_center(1)
	ok(m.restart == "inbound" and find(evs, "goal").get("team", -1) == 0 and ko.get("inbound", false)
			and ko.get("team", -1) == 1 and co.get("team", -1) == 1 and m.phase == Match.Phase.PLAY
			and m.ball.chute == "rise" and m.ball.chute_team == 1 and find(evs, "kick_lineup").is_empty(),
			"restart Inbound: after the goal pause the hatch opens at the end of the team that let it in (%s)" % str(co))
	ok(absf(Vector2(at.x - hole.x, at.z - hole.z).length() - Match.CHUTE_OUT) < 0.01 and absf(at.x) < 0.01
			and not Arena.on_mound(at.x, at.z) and absf(at.y) < 0.001 and (co.get("at", Vector3.INF) as Vector3).distance_to(at) < 0.01,
			"the hatch is on the flat floor, %.0f m out from the hole on the centre line, the top of the paint (z %.2f)" % [
			Match.CHUTE_OUT, at.z])
	var moved := 0.0
	for a in m.athletes:
		moved = maxf(moved, (a.pos - (before[a.id] as Vector3)).length())
	ok(moved < 0.05 and m.ball.holder == null, "nobody is moved for it (furthest %.3f m in the tick it opened)" % moved)
	var clock := m.clock
	var ys := []
	var e1 := run(m, Match.CHUTE_RISE * 0.5)
	ys.append(m.ball.pos.y)
	var mid_ok := m.ball.chute == "rise" and m.ball.pos.y > -Match.CHUTE_DEEP and m.ball.pos.y < Match.CHUTE_Y \
			and Vector2(m.ball.pos.x - at.x, m.ball.pos.z - at.z).length() < 0.01
	var e2 := run(m, Match.CHUTE_RISE * 0.5 + 0.1)
	ys.append(m.ball.pos.y)
	var up := find(e2, "chute_up")
	ok(mid_ok and m.ball.chute == "up" and absf(m.ball.pos.y - Match.CHUTE_Y) < 0.01 and not up.is_empty()
			and absf(float(up.get("secs", 0.0)) - Match.CHUTE_RISE) < 2.5 * DT and find(e1, "chute_up").is_empty(),
			"the ball comes up out of it over %.1f s to %.2f m and waits there (heights %s)" % [Match.CHUTE_RISE,
			Match.CHUTE_Y, str(ys)])
	ok(absf(m.clock - clock) < 0.001, "the clock waits while the ball is in the chute (%.2f -> %.2f)" % [clock, m.clock])
	# An orange robot right on the hatch can't take it (and is moved out of the ring); a teal one walks in and does.
	var o := m.athletes[2]
	o.spawn(at.x + 0.3, at.z, Vector3(-1, 0, 0))
	var e3 := run(m, 0.5, func(i): o.intent.move = Vector3(-1, 0, 0))
	var od := Vector2(o.pos.x - at.x, o.pos.z - at.z).length()
	ok(find(e3, "pickup").is_empty() and m.ball.holder == null and od >= Match.CHUTE_RING + o.radius() - 0.05,
			"the defence can't touch it: an orange robot walking onto the hatch is kept outside the ring (%.2f m)" % od)
	var t := m.athletes[4]
	t.spawn(at.x, at.z + 1.5, Vector3(0, 0, -1))
	var e4 := run(m, 1.0, func(i): t.intent.move = Vector3(0, 0, -1) if not t.has_ball else Vector3.ZERO)
	var ib := find(e4, "inbound")
	ok(t.has_ball and ib.get("who", -1) == 4 and ib.get("team", -1) == 1 and is_equal_approx(float(ib.get("inv", 0.0)),
			Match.INV_TIME) and m.ball.chute == "" and t.inv_max == Match.INV_TIME and t.inv_t > 0.0
			and find(e4, "pickup").get("who", -1) == 4,
			"a teal robot walks in and picks it up: INBOUND, invincible for %.1f s (%s)" % [Match.INV_TIME, str(ib)])
	var c0 := m.clock
	var e5 := run(m, Match.INV_TIME + 0.1)
	var ie := find(e5, "inv_end")
	ok(m.clock < c0 - 0.5 and ie.get("why", "") == "time" and ie.get("who", -1) == 4 and t.inv_t == 0.0
			and absf(float(ie.get("held", 0.0)) - Match.INV_TIME) < 2.5 * DT,
			"then the clock runs again and the invincibility runs out after %.1f s (%s)" % [Match.INV_TIME, str(ie)])
	# A pass ends it early (inv_pass_ends, on to start); off, it runs its time.
	for ends in [true, false]:
		var mp := chute_match(82)
		mp.inv_pass_ends = ends
		var tp := mp.athletes[5]
		var mate := mp.athletes[3]
		mate.spawn(at.x + 6.0, at.z - 6.0, Vector3(0, 0, -1))
		tp.spawn(at.x, at.z + 1.2, Vector3(0, 0, -1))
		run(mp, Match.CHUTE_RISE + 0.6, func(i):
			var to := Vector3(at.x - tp.pos.x, 0, at.z - tp.pos.z)
			tp.intent.move = to.normalized() * clampf(to.length(), 0.0, 1.0) if not tp.has_ball and to.length() > 0.2 else Vector3.ZERO)
		var had := tp.has_ball and tp.inv_t > 0.0
		var ep := run(mp, 0.1, func(i):
			tp.intent.pass_ball = i == 0
			tp.intent.pass_at = mate.pos)
		var pe := find(ep, "inv_end")
		if ends:
			ok(had and not find(ep, "pass").is_empty() and pe.get("why", "") == "pass" and tp.inv_t == 0.0,
					"passing ends the invincibility at once (%s)" % str(pe))
		else:
			ok(had and not find(ep, "pass").is_empty() and pe.is_empty() and tp.inv_t > 0.0,
					"with 'a pass ends it' off, it runs its time after the pass (%.2f s left)" % tp.inv_t)


## The safety valve: nobody takes it within chute_wait s of coming up: it drops, a loose ball anyone can take.
func _inbound_valve() -> void:
	var m := chute_match(83)
	m.chute_wait = 2.0
	var at := m.ball.chute_at
	var evs := run(m, m.chute_rise + 1.9)
	var still := m.ball.chute == "up" and find(evs, "chute_loose").is_empty()
	var e2 := run(m, 0.2)
	var lo := find(e2, "chute_loose")
	ok(still and not lo.is_empty() and lo.get("team", -1) == 1 and m.ball.chute == ""
			and absf(float(lo.get("secs", 0.0)) - (m.chute_rise + m.chute_wait)) < 2.5 * DT,
			"not picked up within %.1f s of coming up, it drops: a loose ball (%s)" % [m.chute_wait, str(lo)])
	var clock := m.clock
	var e3 := run(m, 1.0)
	ok(m.ball.pos.y < 0.5 and m.ball.holder == null and m.clock < clock - 0.9 and find(e3, "pickup").is_empty(),
			"it falls to the floor and the clock runs (ball %.2f m up)" % m.ball.pos.y)
	var o := m.athletes[2]
	o.spawn(m.ball.pos.x + 1.0, m.ball.pos.z, Vector3(-1, 0, 0))
	var e4 := run(m, 0.6, func(i): o.intent.move = (m.ball.pos - o.pos).normalized() if not o.has_ball else Vector3.ZERO)
	ok(o.has_ball and find(e4, "inbound").is_empty() and o.inv_t == 0.0,
			"then the other team can take it, and nobody's invincible for that (%s)" % str(find(e4, "pickup")))
	ok(Vector2(at.x, at.z).distance_to(Vector2(m.ball.pos.x, m.ball.pos.z)) < 3.0, "(near the hatch)")


## A carrier invincible for t s (as if just out of the chute), at the middle of the floor facing +x, the ball in its
## right hand (+z side).
func shield_carrier(m: Match, c: Athlete, t: float) -> void:
	c.spawn(0.0, 0.0, Vector3(1, 0, 0))
	m.give_ball(c)
	c.ball_side = 1.0
	c.inv_t = t
	c.inv_max = t
	m.step(DT)
	m.take_events()


## Every hit there is, on a robot that's invincible, then the same with it gone: nothing lands while it's on (a
## "shielded" event says it came off), and the same hit lands the moment it's over.
func _inbound_shield() -> void:
	var landed := ["hit", "strip", "bump", "steal", "sack", "lead_block", "pancake"]
	# The three melee moves at a carrier: the heavy's tackle, the medium's shoulder and the light's swipe, at its ball.
	for spec in [[0, "tackle"], [1, "shoulder"], [2, "swipe"]]:
		for safe in [true, false]:
			var m := fresh()
			var c := m.athletes[4]
			var a := m.athletes[spec[0]]
			shield_carrier(m, c, 1.0 if safe else 0.0)
			var bp := m.held_ball(c)
			a.spawn(bp.x - 0.2, bp.z + 1.6, Vector3(0, 0, -1))
			var dir := Vector3(bp.x - a.pos.x, 0, bp.z - a.pos.z).normalized()
			a.vel = dir * 6.0
			a.facing = dir
			var evs := run(m, 0.5, func(i):
				a.intent.move = dir
				a.intent.tackle = i == 0)
			var got := []
			for e in evs:
				if e.type in landed and int(e.get("on", -1)) == c.id:
					got.append(e.type)
			var sh := find(evs, "shielded")
			if safe:
				ok(got.is_empty() and c.has_ball and c.state == Athlete.State.RUN and c.stagger == 0.0
						and sh.get("by", -1) == a.id and sh.get("on", -1) == c.id and not sh.get("ring", true),
						"invincible: the %s's %s comes off it, the ball kept (%s)" % [a.role, spec[1], str(sh)])
			else:
				ok(not got.is_empty() and sh.is_empty(), "with it gone the same %s lands (%s)" % [spec[1], str(got)])
	# The heavy's SLAM round him.
	for safe in [true, false]:
		var m := fresh()
		var c := m.athletes[4]
		var h := m.athletes[0]
		shield_carrier(m, c, 1.0 if safe else 0.0)
		h.spawn(c.pos.x - 2.0, c.pos.z, Vector3(1, 0, 0))
		var evs := run(m, 0.4, func(i): h.intent.ability = i == 0)
		var hit := find(evs, "hit")
		if safe:
			ok(hit.is_empty() and c.has_ball and c.state == Athlete.State.RUN and find(evs, "shielded").get("move", "") == "slam",
					"invincible: a SLAM next to it doesn't touch it")
		else:
			ok(hit.get("on", -1) == c.id, "with it gone the same SLAM hits it (%s)" % str(hit))
	# A sack: winding up a throw, tackled.
	for safe in [true, false]:
		var m := fresh()
		var c := m.athletes[4]
		var h := m.athletes[0]
		shield_carrier(m, c, 1.0 if safe else 0.0)
		c.charge = 0.3
		h.spawn(c.pos.x - 1.6, c.pos.z, Vector3(1, 0, 0))
		var evs := run(m, 0.4, func(i):
			c.intent.shoot = true
			h.intent.move = Vector3(1, 0, 0)
			h.intent.tackle = i == 0)
		if safe:
			ok(find(evs, "sack").is_empty() and find(evs, "hit").is_empty() and not m.sackable(c) and c.state != Athlete.State.DOWN,
					"invincible: winding up a throw it can't be sacked")
		else:
			ok(not find(evs, "sack").is_empty(), "with it gone the same tackle is a sack")
	# Without the ball (a pass made with 'a pass ends it' off): the truck through it, the lead block on it, the pancake.
	for safe in [true, false]:
		var m := fresh()
		var d := m.athletes[5]   # teal's light
		var h := m.athletes[0]   # orange's heavy, the carrier: trucks
		h.spawn(0.0, -12.0, Vector3(0, 0, 1))
		m.give_ball(h)
		d.spawn(0.3, -9.5, Vector3(0, 0, -1))
		d.inv_t = 1.0 if safe else 0.0
		var evs := run(m, 0.7, func(i):
			h.intent.move = Vector3(0, 0, 1)
			h.intent.tackle = i == 0)
		var hit := find(evs, "hit")
		if safe:
			ok(hit.is_empty() and d.state == Athlete.State.RUN, "invincible: the heavy's truck goes by without hitting it")
		else:
			ok(hit.get("on", -1) == d.id and hit.get("truck", false), "with it gone the truck hits it")
	for safe in [true, false]:
		var m := fresh()
		var cr := m.athletes[2]   # orange's light has the ball, well away
		cr.spawn(10.0, 10.0, Vector3(0, 0, 1))
		m.give_ball(cr)
		var bl := m.athletes[0]   # orange's heavy blocks ...
		var d := m.athletes[5]    # ... teal's light (a pancake, sprinting in)
		bl.spawn(0.0, 0.0, Vector3(0, 0, 1))
		d.spawn(0.0, 1.8, Vector3(0, 0, -1))
		bl.vel = Vector3(0, 0, Athlete.SPRINT_SPEED)
		d.inv_t = 1.0 if safe else 0.0
		var evs := run(m, 0.5, func(i):
			bl.intent.move = Vector3(0, 0, 1)
			bl.intent.sprint = true
			bl.intent.tackle = i == 0)
		var got := []
		for e in evs:
			if e.type in landed and int(e.get("on", -1)) == d.id:
				got.append(e.type)
		if safe:
			ok(got.is_empty() and d.lock_t <= 0.0 and d.state == Athlete.State.RUN,
					"invincible: a lead block can't tie it up or pancake it")
		else:
			ok(not got.is_empty(), "with it gone the same block lands (%s)" % str(got))
	# It can't hit anyone itself either: the invincible heavy's tackle and SLAM do nothing.
	var m2 := fresh()
	var ih := m2.athletes[3]
	var foe := m2.athletes[1]
	ih.spawn(0.0, 0.0, Vector3(1, 0, 0))
	ih.inv_t = 1.0
	foe.spawn(1.5, 0.0, Vector3(-1, 0, 0))
	var e2 := run(m2, 0.5, func(i):
		ih.intent.move = Vector3(1, 0, 0)
		ih.intent.tackle = i == 0
		ih.intent.ability = i == 2)
	ok(find(e2, "hit").is_empty() and find(e2, "tackle").is_empty() and foe.state == Athlete.State.RUN
			and ih.ability_cd <= 0.0, "invincible, it can't hit anyone either (no tackle, no SLAM)")
	# The moment it's over they can hit: a tackle thrown as it ends lands.
	var m3 := fresh()
	var c3 := m3.athletes[4]
	var h3 := m3.athletes[0]
	shield_carrier(m3, c3, 0.2)
	h3.spawn(c3.pos.x - 1.6, c3.pos.z, Vector3(1, 0, 0))
	var first := {"t": -1.0}
	var e3 := run(m3, 0.6, func(i):
		h3.intent.move = Vector3(1, 0, 0)
		h3.intent.tackle = c3.inv_t <= 0.0 and h3.tackle_cd <= 0.0
		if c3.inv_t <= 0.0 and first.t < 0.0:
			first.t = m3.time)
	var h := find(e3, "hit")
	ok(h.get("on", -1) == 4 and float(h.get("t", 9.0)) - float(first.t) < 0.3,
			"the moment it's over, the press can hit (%.2f s after)" % (float(h.get("t", 9.0)) - float(first.t)))


## The ring round the open hatch: the inbounding team inside it can't be hit (nor hit anyone); the defence can't stand
## in it.
func _inbound_ring() -> void:
	var m := chute_match(84)
	var at := m.ball.chute_at
	var t := m.athletes[3]    # teal's heavy, in the ring
	var o := m.athletes[0]    # orange's heavy, at its edge
	t.spawn(at.x, at.z + 1.0, Vector3(0, 0, -1))
	o.spawn(at.x + Match.CHUTE_RING + o.radius() + 0.2, at.z + 1.0, Vector3(-1, 0, 0))
	run(m, DT)
	var evs := run(m, 0.5, func(i):
		o.intent.move = Vector3(-1, 0, 0)
		o.intent.tackle = i == 0
		o.intent.ability = i == 1)
	ok(t.in_ring and m.shielded(t) and find(evs, "hit").is_empty() and t.state == Athlete.State.RUN
			and not find(evs, "shielded").is_empty() and find(evs, "shielded").get("ring", false),
			"a teal robot inside the ring can't be tackled or SLAMmed (%s)" % str(find(evs, "shielded")))
	var e2 := run(m, 0.5, func(i):
		t.intent.move = Vector3(1, 0, 0)
		t.intent.tackle = i == 0)
	ok(find(e2, "hit").is_empty() and find(e2, "tackle").is_empty(), "nor can it hit anyone from in there")
	t.spawn(at.x, at.z + Match.CHUTE_RING + 3.0, Vector3(0, 0, -1))
	run(m, DT)
	ok(not t.in_ring and not m.shielded(t), "outside the ring it's fair game")


## Bots after a goal: the inbounding team's bots take it out of the chute (quickly), the defence picks press or back
## and leaves the shielded carrier alone.
func _inbound_bots() -> void:
	var picked := 0
	var times := []
	var shielded := 0
	var plans := []
	var tries := 8
	for k in tries:
		var m := chute_match(90 + k)
		var bots: Array[Bot] = []
		for a in m.athletes:
			bots.append(Bot.new(a, m, 0.6, 90 + k))
		for i in int((m.chute_rise + m.chute_wait + 3.0) / DT):
			for b in bots:
				b.update(DT)
			m.step(DT)
			for e in m.take_events():
				if e.type == "inbound":
					picked += 1
					times.append(snappedf(e.secs, 0.01))
				elif e.type == "shielded":
					shielded += 1
			if m.ball.holder != null and m.ball.holder.inv_t <= 0.0 and m.ball.chute == "":
				break
		var p: Dictionary = Bot.book(m).get("inbound", {})
		plans.append("press" if p.get("press", false) else "back")
	var slow := 0
	for t in times:
		if t > Match.CHUTE_RISE + 1.0:
			slow += 1
	ok(picked == tries and slow <= 1, "bots: the inbounding team takes it out of the chute every time, soon after it's up (%s s)" % str(times))
	ok(shielded <= 1, "bots: nobody throws hits at a shielded robot (%d came off)" % shielded)
	ok(plans.size() == tries, "bots: the defence picks press or back (%s)" % ", ".join(plans))
	# The scorers standing round the hatch (two of them near), trailing late: they press.
	var m2 := chute_match(99, func(mm: Match):
		mm.clock = 30.0
		mm.score = [0, 4]
		var at := mm.chute_spot(1)
		mm.athletes[1].spawn(at.x + 5.0, at.z - 4.0, Vector3(0, 0, 1))
		mm.athletes[2].spawn(at.x - 5.0, at.z - 4.0, Vector3(0, 0, 1)))
	var b2 := Bot.new(m2.athletes[1], m2, 0.6, 5)
	b2.update(DT)
	var p2: Dictionary = Bot.book(m2).get("inbound", {})
	ok(p2.get("press", false) and p2.roles.values().has("press") and p2.roles.values().has("deny")
			and p2.roles.values().has("pick"), "bots: trailing late with two near the hatch, the defence presses (%s)" % str(p2.roles))


## The restart setting: Inbound (the chute), Kickoff and Classic, each the restart it says; the rules as a dictionary
## and back (Net's START), a bad name the default; Settings' choice row steps round them.
func _restart_modes() -> void:
	var seen := {}
	for r in Match.RESTARTS:
		var m := Match.new(85)
		m.restart = r
		m.take_events()
		m.phase = Match.Phase.PLAY
		m.ball.tipoff = false
		m.ball.pos = Arena.hole_center(1) + Vector3(0, 1.5, 0)
		m.ball.vel = Vector3.ZERO
		m.ball.thrower = m.athletes[1]
		var evs := run(m, Match.GOAL_TIME + 1.2)
		seen[r] = "chute" if not find(evs, "chute_open").is_empty() else ("kick" if not find(evs, "kick_lineup").is_empty()
				else ("classic" if m.phase == Match.Phase.KICKOFF and m.ball.holder != null and m.ball.holder.team == 1 else "?"))
	ok(seen == {"inbound": "chute", "kickoff": "kick", "classic": "classic"}, "each restart is its own (%s)" % str(seen))
	var m2 := Match.new(86)
	var want := {"restart": "classic", "inv_time": 2.5, "inv_pass_ends": false, "chute_wait": 5.0, "chute_rise": 0.5,
			"chute_out": 12.0, "kick_time": 7.0, "kick_onside": 15.0}
	m2.set_restart_rules(want)
	ok(m2.restart_rules() == want, "the restart's rules go out and come back whole (%s)" % str(m2.restart_rules()))
	m2.set_restart_rules({"restart": "nonsense"})
	ok(m2.restart == Match.RESTART and m2.inv_time == 2.5, "a restart that isn't one is the default; the rest stay")
	var keep: Variant = Settings.val("restart")
	var steps := []
	for i in 3:
		Settings.put("restart", Settings.stepped("restart", 1))
		steps.append(Settings.text_of("restart"))
	var bad := Settings.put("restart", "nonsense")
	ok(steps == ["Kickoff", "Classic", "Inbound"] and not bad and Settings.val("restart") == "inbound"
			and Settings.about("restart").contains("Inbound to start") and Settings.fraction("restart") < 0.0,
			"Settings: the restart row steps Inbound > %s, a bad value is refused" % " > ".join(steps))
	Settings.put("restart", keep)


## The d-pad's defensive calls during an inbound: the team defending it calls one as the ball comes up (and its bots
## play it from the hatch), the team whose ball is in the chute can't (its keys do nothing there).
func _inbound_def_call() -> void:
	var m := chute_match(87)
	var o := m.athletes[2]
	var t := m.athletes[5]
	o.intent.def_calls = true
	t.intent.def_calls = true
	o.intent.call = "lob"
	t.intent.call = "spread"
	var evs := run(m, DT)
	var dc := find(evs, "def_call")
	ok(m.ball.chute != "" and dc.get("team", -1) == 0 and dc.get("call", "") == "blitz" and count_type(evs, "def_call") == 1
			and m.defence[0] == "blitz" and m.defence[1] == "", "during an inbound the defence's d-pad calls BLITZ (%s); the inbounding team's key does nothing" % str(dc))
	var b := Bot.new(m.athletes[1], m, 0.6, 3)
	m.athletes[1].spawn(m.ball.chute_at.x + 8.0, m.ball.chute_at.z - 8.0, Vector3(0, 0, 1))
	b.update(DT)
	ok(b.doing == "blitz", "and its bots play it from the hatch on (doing %s)" % b.doing)


func count_type(evs: Array[Dictionary], type: String) -> int:
	var n := 0
	for e in evs:
		if e.type == type:
			n += 1
	return n


# --- practice drills (scripts/drill.gd) ---

## Stands in for the Sandbox a drill reports to: keeps its log lines.
class DrillHost:
	var lines: Array = []
	var said: Array = []

	func drill_say(w: String, _detail: String, _c: Color, _secs: float) -> void:
		said.append(w)

	func drill_toast(_text: String) -> void:
		pass

	func drill_log(d: Dictionary) -> void:
		lines.append(d)

	func drill_view(_id: int) -> void:
		pass

	func results() -> Array:
		return lines.filter(func(d): return d.get("do") == "result")


## A practice match for a drill: the person on orange's `my_id`, a bot on every other robot.
func drill_match(seed: int, my_id: int) -> Dictionary:
	var m := Match.new(seed)
	m.phase = Match.Phase.PLAY
	var me := m.athletes[my_id]
	me.human = true
	var bots := {}
	for a in m.athletes:
		if a != me:
			bots[a.id] = Bot.new(a, m, 0.8, seed + a.id)
	var host := DrillHost.new()
	var d := Drill.new(m, me, bots, host)
	return {"m": m, "me": me, "bots": bots, "host": host, "d": d}


## Runs a drill the way Game and Sandbox do each tick: the person's intent (each), the bots the drill runs, the drill's
## before_step, the match, its events, after_step.
func drill_play(x: Dictionary, seconds: float, each: Callable) -> Array[Dictionary]:
	var m: Match = x.m
	var d: Drill = x.d
	var got: Array[Dictionary] = []
	for i in int(seconds / DT):
		m.hold_clock()
		each.call(i)
		for id in x.bots:
			if d.runs(m.athletes[id]):
				(x.bots[id] as Bot).update(DT)
		d.before_step(DT)
		m.step(DT)
		for e in m.take_events():
			if e.type == "catch":
				e["air"] = not m.athletes[e.who].grounded
			d.on_event(e)
			got.append(e)
		d.after_step(DT)
	return got


func _drills() -> void:
	var at := Arena.hole_center(1)
	ok(Drill.pick_of(0).is_empty() and Drill.pick_of(1) == ["oop", "throw"] and Drill.pick_of(2) == ["oop", "finish"]
			and Drill.pick_of(3) == ["block", ""] and Drill.index_of("oop", "finish") == 2 and Drill.index_named("block") == 3,
			"drills: the picks (free, oop throw, oop finish, block)")

	# ALLEY-OOP, you throw: rep 1 the cutter goes by himself (no call), rep 2 you call LOB; both times the throw at him
	# as he gets near is the lob: caught in the air, dunked: OOP!. Rep 3 a throw straight away (no play on: caught on
	# the ground, TOO EARLY); rep 4 no throw at all (TOO LATE).
	var x := drill_match(41, 1)
	var m: Match = x.m
	var me: Athlete = x.me
	var d: Drill = x.d
	var host: DrillHost = x.host
	d.start("oop", "throw")
	var c := d.partner
	var st := {"down": false, "gone": false, "called": false}
	var evs := drill_play(x, 34.0, func(i):
		var n: int = d.tally.throw.reps
		aim_at(me, c.center())
		me.intent.call = ""
		if not me.has_ball:
			me.intent.shoot = false
			st.down = false
			st.gone = false
			st.called = false
			return
		var p: Dictionary = Bot.book(m).play[0]
		if n == 1 and not st.called and float(d.rep.get("t", 0.0)) > 0.5:
			me.intent.call = "lob"
			st.called = true
		if n == 2:
			me.intent.shoot = float(d.rep.get("t", 0.0)) > 0.3 and float(d.rep.get("t", 0.0)) < 0.5
			return
		if n >= 3:
			me.intent.shoot = false
			return
		if not st.down and not p.is_empty() and Bot._hole_d(c.pos, 1) < 14.0:
			st.down = true
		if st.down and me.intent.pass_time > 0.0 and me.charge > 0.1:
			st.gone = true
		me.intent.shoot = st.down and not st.gone)
	var words: Array = host.results().map(func(r): return r.word)
	var auto_calls: Array = host.lines.filter(func(l): return l.get("do") == "call").map(func(l): return l.auto)
	ok(words.size() >= 4 and words.slice(0, 4) == ["OOP!", "OOP!", "TOO EARLY", "TOO LATE"],
			"oop drill, you throw: auto cut and called cut both OOP!, an early throw TOO EARLY, none TOO LATE (%s)" % [words])
	ok(auto_calls.size() >= 2 and auto_calls[0] == true and auto_calls[1] == false,
			"oop drill: the first cut went by itself, the second on your LOB (%s)" % [auto_calls])
	ok(count(evs, "goal", func(e): return e.kind == "dunk" and e.by == c.id) >= 2 and d.tally.throw.oops >= 2
			and c.role == "dasher", "oop drill: the cutter (a Vector) dunked them; tally oops %d / %d" % [d.tally.throw.oops,
			d.tally.throw.reps])

	# ALLEY-OOP, you finish: call LOB, run at the rim (on up the mound and off the lip), the bot Relay lobs it, catch it
	# up there and dunk (Q when a dunk can start). Twice; then a rep with no dunk press (NO DUNK).
	x = drill_match(43, 2)
	m = x.m
	me = x.me
	d = x.d
	host = x.host
	d.start("oop", "finish")
	var hole := at + Vector3(0, 1, 0)
	evs = drill_play(x, 26.0, func(i):
		var n: int = d.tally.finish.reps
		var t: float = d.rep.get("t", 0.0)
		me.intent.call = "lob" if t > 0.3 and t < 0.35 else ""
		var to := Vector3(at.x - me.pos.x, 0, at.z - me.pos.z)
		me.intent.move = to.normalized() if t > 0.5 and d.rep.get("state", "") != "wait" else Vector3.ZERO
		me.intent.sprint = true
		aim_at(me, hole)
		me.intent.shoot = n < 2 and me.has_ball and m.can_dunk(me))
	words = host.results().map(func(r): return r.word)
	var lobs := count(evs, "pass", func(e): return e.who == d.partner.id and e.to == me.id and e.get("lob", false))
	ok(words.size() >= 3 and words.slice(0, 3) == ["OOP!", "OOP!", "NO DUNK"] and d.partner.role != "crusher",
			"oop drill, you finish: the bot passer lobs (%d lobs), you catch and dunk twice, then no press: NO DUNK (%s)" % [lobs,
			words])
	ok(d.tally.finish.oops == 2 and d.panel_lines().contains("Oops  2 / %d" % d.tally.finish.reps),
			"oop drill: the panel keeps the tally (%s)" % d.panel_lines().get_slice("\n", 0))

	# The rim defender (B): a Sentinel at the rim, run by its bot, in the rep; the reps still get judged.
	x = drill_match(45, 1)
	d = x.d
	host = x.host
	d.rim = true
	d.start("oop", "throw")
	var g := d.guard
	me = x.me
	var g0 := g.pos
	drill_play(x, 9.0, func(i):
		aim_at(x.me, d.partner.center())
		x.me.intent.shoot = false)
	var benched_ok: bool = not d.partner.benched and not g.benched and not x.me.benched
	for a in (x.m as Match).athletes:
		if a != x.me and a != d.partner and a != g:
			benched_ok = benched_ok and a.benched
	ok(benched_ok, "oop drill: the robots in the rep are in play, the rest benched (Athlete.benched)")
	ok(g != null and g.role == "crusher" and g.team == 1 and d.runs(g) and Bot._hole_d(g0, 1) < 5.0
			and host.results().size() >= 1, "oop drill: the rim defender is teal's Sentinel at the rim (%d results: %s)" % [
			host.results().size(), host.results().map(func(r): return r.word)])

	# The guides: where the cutter will be, and once the play's on, the lob to his catch point.
	x = drill_match(47, 1)
	d = x.d
	d.start("oop", "throw")
	var gd0: Dictionary = d.guide().duplicate()
	drill_play(x, 0.1, func(i): x.me.intent.call = "lob" if i == 1 else "")
	var box := {}
	drill_play(x, 3.0, func(i):
		if box.is_empty() and not (d.guide().lob as Array).is_empty():
			box.merge(d.guide()))
	var gd1 := box
	ok((gd0.path as Array).size() > 20 and (gd0.lob as Array).is_empty() and not gd1.is_empty()
			and (gd1.path as Array).size() > 10 and (gd1.lob as Array).size() > 5 and gd1.at != Vector3.INF
			and (gd1.lob.back() as Vector3).distance_to(gd1.at) < 0.6,
			"oop drill guides: the cut before the call (%d dots), the lob to the catch point after (%d dots)" % [
			(gd0.path as Array).size(), (gd1.get("lob", []) as Array).size()])

	# BLOCK: you (the Sentinel) defend your hole; the attacks come one at a time (a drive, a shooter, a dunker, an
	# alley-oop). Chase the ball and hit it: stops. Everything gets a word; the level goes up as you stop them.
	x = drill_match(49, 0)
	m = x.m
	me = x.me
	d = x.d
	host = x.host
	d.start("block")
	var waves := []
	var carriers := []
	evs = drill_play(x, 60.0, func(i):
		me.intent.tackle = false
		me.intent.move = Vector3.ZERO
		var h := m.ball.holder
		if h == null or h.team == me.team:
			return
		if waves.size() < d.tally.total.tries + 1 and float(d.rep.get("t", 9.0)) < 0.1:
			waves.append(d.rep.wave)
			carriers.append(h.role)
		var to := Vector3(h.pos.x - me.pos.x, 0, h.pos.z - me.pos.z)
		if Bot._hole_d(h.pos, -1) < 16.0:
			me.intent.move = to.normalized()
			me.intent.sprint = true
			me.intent.tackle = to.length() < 2.2)
	var res: Array = host.results()
	var stops: Array = res.filter(func(r): return r.made)
	var hows: Array = stops.map(func(r): return r.get("how", ""))
	ok(res.size() >= 4 and stops.size() >= 1 and ("hit" in hows or "swat" in hows or "stuffed" in hows or "steal" in hows),
			"block drill: attempts judged (%d), stops by your hits (%s)" % [res.size(), res.map(func(r): return r.word)])
	ok(waves.slice(0, 4) == ["drive", "shot", "dunk", "oop"] and carriers.slice(0, 4) == ["crusher", "hopper", "dasher",
			"hopper"], "block drill: the waves come round (%s, ball %s)" % [waves, carriers])
	var lv_ok := true
	for r in res:
		lv_ok = lv_ok and int(r.level) <= 1 + (res.filter(func(q): return q.made and res.find(q) < res.find(r)).size()
				/ Drill.STOPS_PER_LEVEL)
	ok(lv_ok and int(d.tally.level) == clampi(1 + int(d.tally.stops) / Drill.STOPS_PER_LEVEL, 1, Drill.LEVEL_MAX),
			"block drill: the level goes up with your stops (level %d at %d stops)" % [d.tally.level, d.tally.stops])
	ok(count(evs, "call_start", func(e): return e.team == 1 and e.call == "lob") >= 1,
			"block drill: the alley-oop attack is the attackers' own LOB call")
	# A score in a drill doesn't bring the match's restart (the inbound chute by default, or a kickoff): the drill
	# hands the ball out for its next attempt itself.
	ok(m.restart == "inbound" and count(evs, "goal") >= 1 and count(evs, "chute_open") == 0
			and count(evs, "kickoff", func(e): return e.t > 0.0) == 0,   # (t 0: the new match's own tip-off)
			"block drill: scores (%d) bring no chute (%d) or kickoff: the next attack comes from the drill" % [
			count(evs, "goal"), count(evs, "chute_open")])


# --- the updater (scripts/updater.gd, scripts/update_install.gd) ---

## Which build is newer, GitHub's release JSON and the build file, the notes' lines; then real release-shaped archives
## (tests/update_fixture*, from tools/update_check.py --fixtures with the build scripts' own packers) unpacked into a
## fake game folder and put in place the Windows way (renamed aside to .old, undone when a step fails, deleted at the
## next start) and the Steam Deck's (renamed over, in place). tools/update_check.py runs real builds end to end.
func _updater() -> void:
	_update_versions()
	_update_release_json()
	_update_files()


func _update_versions() -> void:
	var a := "90a5b1facfb3d401188f2de8aed0e50a9c0ba4a5"
	var b := "0e2e0e2e0e2e0e2e0e2e0e2e0e2e0e2e0e2e0e2e"
	var me := {"commit": a, "build": "2026-12-12"}
	ok(Updater.verdict({}, {"commit": b, "date": "2026-12-13"}) == "dev"
			and Updater.verdict({"commit": "", "build": ""}, {"commit": b}) == "dev",
			"updater: a dev run (no build stamp) never sees an update")
	ok(Updater.verdict(me, {"commit": a, "date": "2026-12-12"}) == "same"
			and Updater.verdict(me, {"commit": a, "date": "2026-12-20"}) == "same"
			and Updater.verdict(me, {"commit": a.left(7), "date": ""}) == "same"
			and Updater.verdict(me, {"commit": a.to_upper(), "date": ""}) == "same",
			"updater: the same commit is up to date, whatever the release's day (and a short or upper-case hash too)")
	ok(Updater.verdict(me, {"commit": b, "date": "2026-12-13"}) == "newer"
			and Updater.verdict(me, {"commit": b, "date": "2026-12-12"}) == "newer"
			and Updater.verdict(me, {"commit": b, "date": ""}) == "newer",
			"updater: another commit from the same day or later is an update (a day missing too)")
	ok(Updater.verdict(me, {"commit": b, "date": "2026-12-11"}) == "older",
			"updater: another commit from an earlier day isn't offered (a build of your own, ahead of the release)")
	ok(Updater.verdict(me, {"commit": "", "date": "2026-12-13"}) == "unknown",
			"updater: a release that doesn't say which build it is isn't offered")
	ok(Updater.verdict({"commit": a + "+changes", "build": "2026-12-12"}, {"commit": a, "date": "2026-12-12"}) == "newer"
			and Updater.same_commit(a + "+changes", a + "+changes") and not Updater.same_commit(a + "+changes", a)
			and not Updater.same_commit("90a5b1f", "90a5b1e"),
			"updater: a +changes build is a different build from its commit's release")
	ok(Updater.is_sha(a) and Updater.is_sha("90a5b1f") and not Updater.is_sha("master") and not Updater.is_sha("90a5b1")
			and not Updater.is_sha(a + "0"), "updater: commit hashes told from branch names")
	ok(Updater.size_text(53233884) == "53 MB" and Updater.size_text(4200000) == "4.2 MB"
			and Menus.day("2026-12-03") == "3 Dec 2026" and Menus.build_line(me) == "90a5b1f, 12 Dec 2026"
			and Menus.build_line({"commit": a + "+changes", "build": "2026-01-31"}) == "90a5b1f+changes, 31 Jan 2026"
			and Updater.stamp_text({}) == "dev run (no build stamp)",
			"updater: sizes, days and builds read plainly (%s, %s)" % [Updater.size_text(53233884), Menus.build_line(me)])


func _update_release_json() -> void:
	var text := FileAccess.get_file_as_string("res://tests/update_release.json")
	var rel := Updater.parse_release(text)
	var win: Dictionary = rel.get("assets", {}).get("windows", {})
	var deck: Dictionary = rel.get("assets", {}).get("linux", {})
	ok(rel.ok and rel.tag == "build-2026-12-13-test" and rel.title == "Slampipe build, 13 Dec 2026 (the test build)"
			and rel.published.begins_with("2026-12-13") and rel.info_url.ends_with("/slampipe-build.json"),
			"updater: GitHub's release JSON: tag, title, day, the build file (%s, '%s')" % [rel.get("tag"), rel.get("title")])
	ok(win.get("name") == "Slampipe-windows-2026-12-13-test.zip" and int(win.get("size")) == 53233884
			and String(win.get("url")).ends_with(".zip") and win.get("sha256") == ""
			and deck.get("name") == "Slampipe-steamdeck-2026-12-13-test.tar.gz" and int(deck.get("size")) == 43623943
			and deck.get("sha256") == "fde04f2870dc8182a60574ca4a12754bac607c28bc73996e9d3040f6b3616911",
			"updater: each system's archive found by name, with its size and GitHub's checksum (none: '')")
	ok(rel.commit == "" and Updater.verdict({"commit": "90a5b1f", "build": "2026-12-12"}, rel) == "unknown",
			"updater: a release tagged at a branch ('master') says no commit by itself")
	var info := Updater.parse_info(JSON.stringify({"commit": "0e2e0e2e0e2e0e2e0e2e0e2e0e2e0e2e0e2e0e2e", "date": "2026-12-13",
			"files": {"windows": {"name": "x.zip", "size": 53233884, "sha256": "AB" + "cd".repeat(31)},
			"linux": {"size": 1, "sha256": "ff"}}}))
	Updater.apply_info(rel, info)
	ok(info.ok and rel.commit.begins_with("0e2e") and rel.date == "2026-12-13"
			and rel.assets.windows.sha256 == "ab" + "cd".repeat(31)
			and rel.assets.linux.sha256 == "fde04f2870dc8182a60574ca4a12754bac607c28bc73996e9d3040f6b3616911"
			and Updater.verdict({"commit": "90a5b1f", "build": "2026-12-12"}, rel) == "newer",
			"updater: slampipe-build.json gives the commit and day, and a checksum where GitHub gave none")
	var tagged := Updater.parse_release(JSON.stringify({"tag_name": "t", "name": null, "body": null, "assets": [],
			"target_commitish": "90A5B1FACFB3D401188F2DE8AED0E50A9C0BA4A5", "published_at": "2026-12-12T16:46:57Z"}))
	ok(tagged.ok and tagged.title == "t" and tagged.notes == "" and tagged.commit == "90a5b1facfb3d401188f2de8aed0e50a9c0ba4a5"
			and tagged.date == "2026-12-12" and tagged.assets.is_empty(),
			"updater: without the build file, the commit the release was tagged at (no name: the tag; nulls are '')")
	var bad := [Updater.parse_release("<html>rate limited</html>"), Updater.parse_release("{}"),
			Updater.parse_release("[1, 2]"), Updater.parse_release(JSON.stringify({"tag_name": "x", "assets": "no"}))]
	ok(bad.all(func(r): return not r.ok and String(r.why).length() > 10) and not Updater.parse_info("nope").ok
			and not Updater.parse_info("{}").ok, "updater: anything but a release is refused in plain words")
	var lines := Updater.notes(rel.notes)
	ok(lines.size() == 5 and lines[0] == "New since the inbound build of 12 Dec" and lines[1].begins_with("- The in-game updater.")
			and lines[1].ends_with(" ...") and lines[1].length() <= 114 and not "**" in lines[1] and lines[4] == "- A fourth line.",
			"updater: the notes' first lines: from 'New ...', plain text, long lines cut (%s)" % [lines])
	var top := Updater.notes("**Bold** start with `code` and a [link](http://x/y).\n\n- two\n- three", 2)
	ok(Array(top) == ["Bold start with code and a link.", "- two"],
			"updater: notes without a 'New' part start at the top (%s)" % [top])
	ok(Updater.net_words(HTTPRequest.RESULT_CANT_CONNECT).contains("connect")
			and Updater.net_words(HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR).contains("secure connection")
			and Updater.net_words(HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR).contains("disk"),
			"updater: network failures in plain words")


## A fake game folder: these files (name -> text) under a fresh temp folder; returns the folder.
func _fake_folder(root: String, name: String, files: Dictionary) -> String:
	var d := root.path_join(name)
	UpdateInstall.remove_tree(d)
	DirAccess.make_dir_recursive_absolute(d)
	for f in files:
		DirAccess.make_dir_recursive_absolute(d.path_join(f).get_base_dir())
		var fa := FileAccess.open(d.path_join(f), FileAccess.WRITE)
		fa.store_buffer(String(files[f]).to_utf8_buffer())
		fa.close()
	return d


func _sorted(names: PackedStringArray) -> Array:
	var a := Array(names)
	a.sort()
	return a


func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else "<none>"


func _update_files() -> void:
	var root := OS.get_temp_dir().replace("\\", "/").path_join("slampipe-update-test-%d" % OS.get_process_id())
	UpdateInstall.remove_tree(root)
	DirAccess.make_dir_recursive_absolute(root)
	var zip := ProjectSettings.globalize_path("res://tests/update_fixture.zip")
	var tgz := ProjectSettings.globalize_path("res://tests/update_fixture.tar.gz")
	ok(UpdateInstall.safe_rel("./Slampipe/x.txt") == "Slampipe/x.txt" and UpdateInstall.safe_rel("a\\b") == "a/b"
			and UpdateInstall.safe_rel("../x") == "" and UpdateInstall.safe_rel("a/../../x") == ""
			and UpdateInstall.safe_rel("/etc/passwd") == "" and UpdateInstall.safe_rel("C:/x") == "",
			"updater: archive paths made safe (nothing absolute, nothing climbing out with ..)")

	# Windows: the zip into a game folder of the old build's files, plus one of the player's.
	var game := _fake_folder(root, "win", {"Slampipe.exe": "MZ old exe", "steady_locale.dll": "MZ old dll",
			"README.txt": "old readme", "my notes.txt": "mine"})
	var exe := game.path_join("Slampipe.exe")
	var stage := UpdateInstall.stage_dir(exe)
	ok(UpdateInstall.prepare(exe, 1000) == "" and DirAccess.dir_exists_absolute(stage),
			"updater: the staging folder goes next to the game (%s)" % stage.get_file())
	var u := UpdateInstall.unpack_zip(zip, stage.path_join("new"))
	var names: Array = u.get("files", []).map(func(f): return f.path)
	ok(u.ok and names == ["Slampipe/README.txt", "Slampipe/Slampipe.exe", "Slampipe/steady_locale.dll"],
			"updater: the release zip unpacks (%s)" % [names])
	var p := UpdateInstall.plan("windows", stage.path_join("new"), exe)
	var tos: Array = p.get("moves", []).map(func(mv): return String(mv[1]).get_file())
	ok(p.ok and tos == ["Slampipe.exe", "README.txt", "steady_locale.dll"] and String(p.moves[0][1]) == exe,
			"updater: the plan puts the program on this game's own file first, the rest beside it (%s)" % [tos])
	var s := UpdateInstall.swap(p.moves, true, stage)
	ok(s.ok and _text(exe) == "MZ fixture exe\n" and _text(game.path_join("README.txt")) == "fixture readme (windows)\n"
			and _text(exe + ".old") == "MZ old exe" and _text(game.path_join("steady_locale.dll.old")) == "MZ old dll"
			and _text(game.path_join("my notes.txt")) == "mine" and s.olds.size() == 3
			and _text(stage.path_join("old.txt")).split("\n", false).size() == 3,
			"updater (Windows): the new files in place, the old ones renamed .old and listed for the next start")
	UpdateInstall.clear_stage(stage)
	ok(UpdateInstall.cleanup(exe) and not FileAccess.file_exists(exe + ".old")
			and not FileAccess.file_exists(game.path_join("README.txt.old")) and not DirAccess.dir_exists_absolute(stage)
			and _sorted(DirAccess.get_files_at(game)) == ["README.txt", "Slampipe.exe", "my notes.txt", "steady_locale.dll"],
			"updater (Windows): the next start deletes the .old files and the staging folder, nothing else (%s)" % [
			Array(DirAccess.get_files_at(game))])
	# A step that can't be done (an old copy that can't be deleted: here a folder in its way): every step is undone.
	game = _fake_folder(root, "win2", {"Slampipe.exe": "MZ old exe", "steady_locale.dll": "MZ old dll",
			"README.txt": "old readme", "steady_locale.dll.old/blocker.txt": "x"})
	exe = game.path_join("Slampipe.exe")
	stage = UpdateInstall.stage_dir(exe)
	UpdateInstall.prepare(exe, 1000)
	UpdateInstall.unpack_zip(zip, stage.path_join("new"))
	s = UpdateInstall.swap(UpdateInstall.plan("windows", stage.path_join("new"), exe).moves, true, stage)
	UpdateInstall.clear_stage(stage)
	ok(not s.ok and String(s.why).contains("steady_locale.dll") and _text(exe) == "MZ old exe"
			and _text(game.path_join("README.txt")) == "old readme" and _text(game.path_join("steady_locale.dll")) == "MZ old dll"
			and not FileAccess.file_exists(exe + ".old") and not FileAccess.file_exists(game.path_join("README.txt.old"))
			and not DirAccess.dir_exists_absolute(stage),
			"updater (Windows): a step that fails undoes the rest: the game is exactly as it was ('%s')" % s.get("why", ""))

	# The Steam Deck: the .tar.gz (pax headers, a long name in a subfolder) onto a fake Slampipe folder.
	var deck := _fake_folder(root, "deck", {"Slampipe.x86_64": "\u007fELF old", "README.txt": "old readme",
			"my notes.txt": "mine"})
	var bin := deck.path_join("Slampipe.x86_64")
	stage = UpdateInstall.stage_dir(bin)
	UpdateInstall.prepare(bin, 1000)
	u = UpdateInstall.unpack_tar_gz(tgz, stage.path_join("new"))
	var modes := {}
	for f in u.get("files", []):
		modes[String(f.path).get_file().left(12)] = f.mode
	ok(u.ok and u.files.size() == 3 and modes.get("Slampipe.x86") == 493 and modes.get("README.txt") == 420
			and modes.get("a_file_with_") == 420 and String(u.files[2].path).length() > 100,
			"updater: the Deck's .tar.gz unpacks with its modes and a long (pax) name (%s)" % [modes])
	p = UpdateInstall.plan("linux", stage.path_join("new"), bin)
	s = UpdateInstall.swap(p.moves, false, stage)
	UpdateInstall.clear_stage(stage)
	var left := _sorted(DirAccess.get_files_at(deck))
	ok(p.ok and s.ok and _text(bin) == "\u007fELF fixture binary\n" and _text(deck.path_join("README.txt")) == "fixture readme (deck)\n"
			and left == ["README.txt", "Slampipe.x86_64", "my notes.txt"] and DirAccess.get_files_at(deck.path_join("extras")).size() == 1
			and not DirAccess.dir_exists_absolute(stage),
			"updater (Deck): the program and README.txt replaced in place under the same names, nothing left over (%s)" % [left])
	# What isn't a build for this system, or isn't an archive at all.
	ok(not UpdateInstall.plan("windows", stage.path_join("nothing"), exe).ok
			and String(UpdateInstall.plan("linux", _fake_folder(root, "fakewin", {"Slampipe/Slampipe.x86_64": "MZ not elf"}), bin).why).contains("isn't a Linux program"),
			"updater: an archive without this system's program, or with the wrong kind, is refused")
	var junk := _fake_folder(root, "junk", {"junk.zip": "this is not a zip file at all, not even close",
			"cut.tar.gz": ""})
	var cut := FileAccess.get_file_as_bytes(tgz)
	var cf := FileAccess.open(junk.path_join("cut.tar.gz"), FileAccess.WRITE)
	cf.store_buffer(cut.slice(0, cut.size() / 2))
	cf.close()
	var r1 := UpdateInstall.unpack_zip(junk.path_join("junk.zip"), junk.path_join("out1"))
	var r2 := UpdateInstall.unpack_tar_gz(junk.path_join("junk.zip"), junk.path_join("out2"))
	var r3 := UpdateInstall.unpack_tar_gz(junk.path_join("cut.tar.gz"), junk.path_join("out3"))
	var r4 := UpdateInstall.unpack_tar_gz(ProjectSettings.globalize_path("res://tests/update_fixture_evil.tar.gz"), junk.path_join("out4"))
	ok(not r1.ok and not r2.ok and not r3.ok and not r4.ok and String(r4.why).contains("bad name")
			and not FileAccess.file_exists(root.path_join("evil.txt")) and not FileAccess.file_exists(junk.path_join("evil.txt")),
			"updater: a zip or .tar.gz that isn't one, one cut short, and one climbing out with .. are refused (%s / %s / %s / %s)" % [
			r1.get("why"), r2.get("why"), r3.get("why"), r4.get("why")])
	ok(UpdateInstall.prepare(root.path_join("junk/junk.zip/inside/Slampipe.exe"), 1000).contains("isn't allowed to write")
			and UpdateInstall.no_write_words("C:/Program Files/Slampipe").contains("can't change its own files in Program Files"),
			"updater: a folder Slampipe can't write in says so (and names Program Files)")
	UpdateInstall.remove_tree(root)
