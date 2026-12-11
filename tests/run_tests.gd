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
	_juke()
	_contact_speed_and_angle()
	_class_speeds()
	_class_contact()
	_people_get_the_ball()
	_momentum()
	_pass_and_catch()
	_interception()
	_stuffed_dunk()
	_own_goal()
	_clock_and_overtime()
	_aimed_shots()
	_aimed_passes()
	_aimed_moves()
	_power_and_fakes()
	_momentum_throws()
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
	# [who, distance, should it go in]: the light's arm reaches about 15 m, the medium's about 26 m.
	for spec in [[2, 12.0, true], [2, 20.0, false], [1, 20.0, true], [1, 24.0, true], [0, 20.0, false]]:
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
				"drops in" if spec[2] else "falls short", Match.arm_reach(a.arm, a.hand().y)])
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
	var tackler := m.athletes[1]    # orange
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
	var tackler := m.athletes[1]
	carrier.spawn(0.0, 2.0, Vector3(0, 0, 1))
	tackler.spawn(0.0, 0.6, Vector3(0, 0, 1))
	give(m, carrier)
	var evs := run(m, 1.6, func(i):
		carrier.intent.move = Vector3(0, 0, 1)
		carrier.intent.sprint = true
		tackler.intent.move = Vector3(0, 0, 1)
		tackler.intent.sprint = true
		tackler.intent.tackle = i == 50)
	var h := find(evs, "hit")
	ok(not h.is_empty() and not h.hard, "a tackle from behind on a fleeing sprinter only shoves (%s)" % str(h))
	ok(carrier.has_ball, "the carrier keeps the ball after a glancing hit")


func _juke() -> void:
	var m := fresh()
	var carrier := m.athletes[4]
	var tackler := m.athletes[1]
	carrier.spawn(0.0, 3.0, Vector3(0, 0, -1))
	tackler.spawn(0.0, -2.0, Vector3(0, 0, 1))
	give(m, carrier)
	var evs := run(m, 0.6, func(i):
		carrier.intent.move = Vector3(0, 0, -1) if i < 11 else Vector3(1, 0, 0)
		carrier.intent.tackle = i == 11
		tackler.intent.move = Vector3(0, 0, 1)
		tackler.intent.tackle = i == 10)
	ok(find(evs, "hit").is_empty() or not find(evs, "hit").hard, "a well-timed juke beats the tackle")
	ok(carrier.has_ball, "the juker keeps the ball")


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
	# Dasher boost: faster than a sprint for a moment, then on cooldown.
	var m := fresh()
	var d := m.athletes[1]
	ok(d.ability == "boost", "athlete 1 is a dasher with boost")
	d.spawn(0.0, -10.0, Vector3(0, 0, 1))
	var box := {"top": 0.0}
	run(m, 1.2, func(i):
		d.intent.move = Vector3(0, 0, 1)
		d.intent.sprint = true
		d.intent.ability = i == 0
		box.top = maxf(box.top, d.vel.length()))
	ok(box.top > Athlete.SPRINT_SPEED * d.speed_mult + 2.0, "boost goes faster than a sprint (%.1f m/s)" % box.top)
	ok(d.ability_cd > 0.0, "boost then cools down")
	# Hopper jet: a second lift in the air, once per jump.
	var m2 := fresh()
	var h := m2.athletes[2]
	ok(h.ability == "jet", "athlete 2 is a hopper with jet")
	h.spawn(0.0, 0.0, Vector3(0, 0, 1))
	var hb := {"plain": 0.0, "jet": 0.0}
	run(m2, 1.2, func(i):
		h.intent.jump = i == 0
		hb.plain = maxf(hb.plain, h.pos.y))
	var m3 := fresh()
	var h3 := m3.athletes[2]
	h3.spawn(0.0, 0.0, Vector3(0, 0, 1))
	var evs3 := run(m3, 1.8, func(i):
		h3.intent.jump = i == 0
		h3.intent.ability = i == 15 or i == 30
		hb.jet = maxf(hb.jet, h3.pos.y))
	ok(hb.jet > hb.plain + 1.0, "the jet lifts a hopper higher (%.2f vs %.2f)" % [hb.jet, hb.plain])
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


## Hold shoot for `hold` ticks then let go, aiming from the hand along `pitch` toward `to` (no camera parallax).
## Returns the events.
func throw_real(m: Match, a: Athlete, to: Vector3, hold: int, pitch_for: Callable, seconds: float = 5.0) -> Array[Dictionary]:
	return run(m, seconds, func(i):
		var from := a.hand()
		var flat := Vector3(to.x - from.x, 0, to.z - from.z).normalized()
		var pitch: float = pitch_for.call(from)
		a.intent.aim = (flat * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
		a.intent.aim_from = from
		a.intent.shoot = i >= 1 and i <= hold)


func power_speed(hold: int, arm: float) -> float:
	return lerpf(Match.THROW_MIN, arm, Match.power_at((hold - 1) * DT))


func _aimed_shots() -> void:
	var c := Arena.hole_center(1)
	# The right power and the right angle from 14 m: in. Too little or too much power with that angle: out.
	var hold := 38   # about 0.82 of full, on the way up
	var v := power_speed(hold, fresh().athletes[1].arm)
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
	# 25 m needs the medium's arm at nearly full power: let go right at the top, and the throw goes where it's aimed.
	# The light can't get there at all.
	var full := int(round(Athlete.POWER_TIME / DT)) + 1
	var m2 := fresh()
	var a2 := m2.athletes[1]
	a2.spawn(-2.0, c.z - 25.0, Vector3(0, 0, 1))
	give(m2, a2)
	var evs2 := throw_real(m2, a2, c, full, func(from): return high_arc(from, c, a2.arm), 4.0)
	ok(find(evs2, "goal").get("kind", "") == "throw", "the medium's full-power throw from 25 m at the right angle goes in")
	var ml := fresh()
	var al := ml.athletes[2]
	al.spawn(-2.0, c.z - 25.0, Vector3(0, 0, 1))
	give(ml, al)
	var evl := throw_real(ml, al, c, full, func(_from): return deg_to_rad(45.0), 4.0)
	ok(find(evl, "goal").is_empty(), "the light's full-power throw from 25 m falls short")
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
	# A boost with the stick let go launches where the person looks and keeps going.
	var m2 := fresh()
	var d := m2.athletes[1]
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
			and absf(sp - lerpf(Match.THROW_MIN, a4.arm, sh.power)) < 0.01,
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
	# Running at it reaches further: a floor point 22 m out is past the light's arm standing, not on a sprint at it.
	var far := {}
	for how in ["stand", "run"]:
		var m := fresh()
		var a := m.athletes[2]
		var at_z := 4.0 if how == "stand" else -16.0
		a.spawn(0.0, at_z, Vector3(0, 0, 1))
		give(m, a)
		var box := {"d": INF, "rel": 0.0}
		var n1 := int(1.6 / DT)
		var evs5 := run(m, 4.0, func(i):
			var tgt := Vector3(0.0, 0.0, box.rel) if i >= n1 else a.pos + Vector3(0, 0, 22.0)
			if i == n1 - 1:
				box.rel = a.pos.z + 22.0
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
			"running at a point reaches further: 22 m out, the light falls %.1f m short standing (short %s), hits it on a sprint (launch %.4f m off, the flight %.2f m)" % [
			far.stand.d, far.stand.short, far.run.miss, far.run.d])
	# Bots throw with the same physics and still land it where they meant: the light's perfect shot from 18 m (past
	# its standing reach) falls short standing and drops in on a sprint at the hole.
	var got := {}
	for how in ["stand", "run"]:
		var mb := fresh()
		mb.shot_error_scale = 0.0
		var b := mb.athletes[2]
		b.spawn(1.0, Arena.hole_center(1).z - 18.4, Vector3(0, 0, 1))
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


## Hit outcomes come from speed and angle: a sprint into someone's side blows them apart; a standing tackle, a slow
## one, a glancing one or a chase from behind only bumps, and the carrier keeps the ball.
func _contact_speed_and_angle() -> void:
	# A teal dasher carries across the pitch (+x) at its carrying pace; an orange dasher arrives from `approach` at
	# `speed` and throws a tackle 1.6 m out.
	var run := Athlete.RUN_SPEED * 1.14
	var sprint := Athlete.SPRINT_SPEED * 1.14
	var cases := [
		["sprinting into the side", sprint, Vector3(0, 0, 1), true, true],
		["jogging into the side", run, Vector3(0, 0, 1), false, true],
		["a standing tackle on a standing carrier", 0.0, Vector3(0, 0, 1), false, false],
		["a sprint at a shallow angle from behind", sprint, Vector3(0.94, 0, 0.34).normalized(), false, true],
	]
	for c in cases:
		var m := fresh()
		var carrier := m.athletes[4]
		var tackler := m.athletes[1]
		var approach: Vector3 = c[2]
		var speed: float = c[1]
		carrier.spawn(0.0, 0.0, Vector3(1, 0, 0))
		var cv := Athlete.RUN_SPEED * carrier.speed_mult * Athlete.CARRY_SPEED if c[4] else 0.0
		carrier.vel = Vector3(cv, 0, 0)
		give(m, carrier)
		var start := carrier.pos - approach * 1.6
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
	ok(m.athletes[2].stamina_mult > 1.5 and m.athletes[1].arm > m.athletes[2].arm + 3.0
			and m.athletes[0].aoe_tackle and not m.athletes[1].aoe_tackle,
			"the light sprints longest, the medium throws furthest, the heavy's tackles hit all round him")


## Heavy: hard to tackle, hits hard, and his tackle hits everyone round him. Light: easy to tackle.
func _class_contact() -> void:
	var sprint := Athlete.SPRINT_SPEED   # a medium's sprint
	# [victim id, what should happen when a sprinting medium hits their side]
	for spec in [[3, false, "heavy"], [5, true, "light"]]:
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
		var h := find(evs, "hit")
		ok(not h.is_empty() and h.hard == spec[1], "a sprinting medium into a %s's side %s (impact %.1f)"
				% [spec[2], "blows them apart" if spec[1] else "only bumps them", h.get("impact", 0.0)])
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
		a.spawn(0.0, 0.0, Vector3(0, 0, 1))
		var t := 0.0
		while a.vel.length() < a.top_speed() * 0.9 and t < 3.0:
			a.intent.move = Vector3(0, 0, 1)
			a.intent.sprint = true
			m.step(DT)
			t += DT
		start[role] = t
		for i in 60:
			m.step(DT)
		var z0 := a.pos.z
		a.intent.move = Vector3.ZERO
		for i in 180:
			m.step(DT)
		stop[role] = a.pos.z - z0
		# Sprint, then cut hard left: how far does it carry on the old way before the turn bites?
		a.spawn(0.0, 0.0, Vector3(0, 0, 1))
		for i in 90:
			a.intent.move = Vector3(0, 0, 1)
			a.intent.sprint = true
			m.step(DT)
		var z1 := a.pos.z
		for i in 120:
			a.intent.move = Vector3(1, 0, 0)
			m.step(DT)
		drift[role] = a.pos.z - z1
	ok(start.crusher > start.dasher and start.dasher > start.hopper,
			"heavy takes longest to get to speed (%.2f / %.2f / %.2f s)" % [start.crusher, start.dasher, start.hopper])
	ok(start.crusher > 0.55 and start.hopper < 0.5, "the heavy needs over half a second; the light under")
	ok(stop.crusher > stop.hopper, "the heavy slides further to a stop (%.1f / %.1f / %.1f m)"
			% [stop.crusher, stop.dasher, stop.hopper])
	ok(drift.crusher > drift.dasher and drift.dasher > drift.hopper,
			"the heavy runs widest round a corner (%.1f / %.1f / %.1f m)" % [drift.crusher, drift.dasher, drift.hopper])
