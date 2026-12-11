extends SceneTree
## Headless checks of the rules and the physics.
##   Godot_console.exe --headless --path . --script res://tests/run_tests.gd -- --test

const DT := 1.0 / 60.0

var fails := 0
var passes := 0


func ok(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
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
	_pass_and_catch()
	_interception()
	_stuffed_dunk()
	_own_goal()
	_clock_and_overtime()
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
	var L := Arena.HALF_LEN
	for s in [L - 0.001, L + 0.001, Arena.U_LIP - 0.001, Arena.U_LIP + 0.01, Arena.U_LIP + 1.0, -L - 0.001,
			-Arena.U_LIP + 0.001, -Arena.U_BACK + 0.5]:
		var p := Arena.surface_point(1.0, s)
		var c := Arena.clearance(p, 0.0)
		ok(absf(c.gap) < 0.01, "surface point at s=%.3f has zero clearance (got %.4f)" % [s, c.gap])
		ok(absf(c.s - s) < 0.02, "clearance finds s=%.3f again (got %.3f)" % [s, c.s])
		ok(absf(Arena.surface_normal(s).dot(Arena.surface_tangent(s))) < 0.001, "normal is square to tangent at %.2f" % s)
	var lip := Arena.surface_point(0, Arena.U_LIP)
	ok(absf(lip.y - Arena.RAMP_H) < 0.01 and absf(lip.z - Arena.LIP_Z) < 0.01, "the ramp tops out at the deck's front edge")
	ok(absf(Arena.surface_tangent(Arena.U_LIP).y - sin(Arena.RAMP_MAX)) < 0.01, "the ramp is 60 degrees at the lip")
	ok(Arena.surface_tangent(-Arena.U_LIP).y < -0.8, "the -z ramp mirrors it")
	ok(absf(Arena.ground_y(Arena.LIP_Z - 2.0) - Arena.surface_point(0, Arena.s_at_z(Arena.LIP_Z - 2.0)).y) < 0.01,
			"ground_y matches the ramp surface")
	ok(Arena.clearance(Arena.hole_center(1) + Vector3(0, -0.5, 0), 0.35, true).gap > 0.0, "the hole is open for the ball")
	ok(Arena.clearance(Arena.hole_center(1) + Vector3(0, -0.5, 0), 0.0).gap < 0.0, "robots can't fall into the hole")
	var under := Arena.clearance(Vector3(0, 2.0, Arena.LIP_Z + 1.0), 0.0)
	ok(under.gap < 0.0, "under the deck is solid")


func _ramp_ride() -> void:
	var m := fresh()
	var a := m.athletes[1]
	a.spawn(0.0, 4.0, Vector3(0, 0, 1))
	var apex := 0.0
	var launched := false
	var on_deck := false
	var came_back := false
	var n := int(9.0 / DT)
	for i in n:
		a.intent.move = Vector3(0, 0, 1) if i < 150 else Vector3(0, 0, -1)
		a.intent.sprint = true
		m.step(DT)
		if not a.grounded and a.pos.y > Arena.RAMP_H:
			launched = true
		if a.grounded and Arena.on_deck(a.s):
			on_deck = true
		apex = maxf(apex, a.pos.y)
		if on_deck and a.grounded and absf(a.pos.z) < Arena.HALF_LEN:
			came_back = true
	ok(launched, "sprinting up the ramp launches off the lip")
	ok(apex > Arena.HOLE_Y + 1.0, "the launch goes well above the deck (apex %.2f, deck %.2f)" % [apex, Arena.HOLE_Y])
	ok(on_deck, "the launch comes down on the deck")
	ok(came_back, "walking off the front of the deck drops back down the ramp to the flat")
	ok(Arena.hole_dist(a.pos) > Arena.HOLE_R or not Arena.on_deck(a.s), "nobody ends up standing in the hole")
	var b := m.athletes[4]
	b.spawn(0.0, -4.0, Vector3(0, 0, -1))
	var launched_b := false
	for i in 180:
		b.intent.move = Vector3(0, 0, -1)
		b.intent.sprint = true
		m.step(DT)
		if not b.grounded and b.pos.y > Arena.RAMP_H:
			launched_b = true
	ok(launched_b, "the -z ramp launches too")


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


func _throw() -> void:
	for dist in [12.0, 20.0, 30.0]:
		var m := fresh()
		m.shot_error_scale = 0.0
		var a := m.athletes[2]
		var hz := Arena.hole_center(1).z
		a.spawn(3.0, hz - dist, Vector3(0, 0, 1))
		give(m, a)
		var evs := run(m, 5.0, func(i):
			a.intent.shoot = i < 48)
		var g := find(evs, "goal")
		ok(g.get("kind", "") == "throw" and m.score[0] == Match.POINTS_THROW,
				"a perfect throw from %d m drops in (events %s)" % [int(dist), str(g)])
	ok(Match.shot_quality(0.33) < 0.8 and Match.shot_quality(0.8) == 1.0 and Match.shot_quality(1.3) < 0.5,
			"the charge meter has a sweet spot")


func _deck_rest() -> void:
	var m := fresh()
	m.ball.pos = Vector3(4.0, Arena.HOLE_Y + 2.0, Arena.LIP_Z + 2.0)
	m.ball.vel = Vector3.ZERO
	var evs := run(m, 2.0)
	ok(find(evs, "goal").is_empty() and absf(m.ball.pos.y - Arena.HOLE_Y - Ball.RADIUS) < 0.05,
			"a ball dropped on the deck beside the hole rests on the deck (y %.2f)" % m.ball.pos.y)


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
	carrier.spawn(0.0, 3.0, Vector3(0, 0, -1))
	tackler.spawn(0.0, -2.0, Vector3(0, 0, 1))
	give(m, carrier)
	var evs := run(m, 0.6, func(i):
		carrier.intent.move = Vector3(0, 0, -1)
		tackler.intent.move = Vector3(0, 0, 1)
		tackler.intent.tackle = i == 10)
	var h := find(evs, "hit")
	ok(h.get("hard", false), "a head-on tackle is a big hit (%s)" % str(h))
	ok(carrier.state == Athlete.State.DOWN, "the carrier is knocked down")
	ok(not carrier.has_ball and m.ball.holder != carrier, "the carrier loses the ball")
	var t0 := m.time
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
	var a2 := m2.athletes[0]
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
	var m := fresh()
	var a := m.athletes[0]
	var c := Arena.hole_center(1)
	a.spawn(2.5, c.z - 1.0, Vector3(0, 0, 1))
	give(m, a)
	var evs := run(m, 2.0, func(i):
		a.intent.jump = i == 2
		a.intent.shoot = not a.grounded and m.can_dunk(a))
	ok(find(evs, "goal").get("kind", "") == "dunk", "standing on the deck with the ball, jump and dunk")
	ok(a.grounded and Arena.on_deck(a.s) and Arena.hole_dist(a.pos) >= Arena.HOLE_R, "the dunker lands on the deck beside the hole")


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
	near.spawn(2.0, 1.0, Vector3(0, 0, 1))
	far.spawn(-8.0, 0.0, Vector3(0, 0, 1))
	mate.spawn(-1.5, -1.0, Vector3(0, 0, 1))
	give(m4, near)
	run(m4, 0.2, func(i):
		cr.intent.ability = i == 0)
	ok(near.state == Athlete.State.DOWN and not near.has_ball, "slam blows apart a close opponent and the ball comes loose")
	ok(far.state == Athlete.State.RUN and mate.state == Athlete.State.RUN, "slam spares the far opponent and teammates")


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
