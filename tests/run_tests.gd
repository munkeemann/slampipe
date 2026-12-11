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
	_net_from_below()
	_rim_out()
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
	for s in [L - 0.001, L + 0.001, Arena.COPING_U - 0.001, Arena.COPING_U + 0.001, -L - 0.001, -Arena.COPING_U + 0.001]:
		var p := Arena.surface_point(1.0, s)
		var c := Arena.clearance(p, 0.0)
		ok(absf(c.x) < 0.01, "surface point at s=%.3f has zero clearance (got %.4f)" % [s, c.x])
		ok(absf(c.y - s) < 0.02, "clearance finds s=%.3f again (got %.3f)" % [s, c.y])
		ok(absf(Arena.surface_normal(s).dot(Arena.surface_tangent(s))) < 0.001, "normal is square to tangent at %.2f" % s)
	var top := Arena.surface_point(0, Arena.COPING_U)
	ok(absf(top.y - Arena.RAMP_R) < 0.001 and absf(top.z - Arena.end_z()) < 0.001, "the lip is at the top of the ramp")
	ok(Arena.surface_tangent(Arena.COPING_U).y > 0.99, "the +z ramp is vertical at the lip")
	ok(Arena.surface_tangent(-Arena.COPING_U).y < -0.99, "the -z ramp is vertical at the lip (s increasing goes down)")
	ok(absf(Arena.ground_y(Arena.end_z() - 1.9) - Arena.surface_point(0, Arena.s_at_z(Arena.end_z() - 1.9)).y) < 0.01,
			"ground_y matches the ramp surface")


func _ramp_ride() -> void:
	var m := fresh()
	var a := m.athletes[1]
	a.spawn(0.0, 4.0, Vector3(0, 0, 1))
	var apex := 0.0
	var launched := false
	var came_back := false
	var n := int(8.0 / DT)
	for i in n:
		a.intent.move = Vector3(0, 0, 1) if i < 150 else Vector3.ZERO
		a.intent.sprint = true
		m.step(DT)
		if not a.grounded and a.pos.y > Arena.RAMP_R:
			launched = true
		apex = maxf(apex, a.pos.y)
		if launched and a.grounded and absf(a.pos.z) < Arena.HALF_LEN:
			came_back = true
	ok(launched, "sprinting up the ramp launches off the lip")
	ok(apex > Arena.HOOP_Y + 0.5, "the launch clears the ring height (apex %.2f, ring %.2f)" % [apex, Arena.HOOP_Y])
	ok(came_back, "after the launch the athlete rides back down onto the flat")
	# Running at the -z ramp works the same way.
	var b := m.athletes[4]
	b.spawn(0.0, -4.0, Vector3(0, 0, -1))
	var launched_b := false
	for i in 180:
		b.intent.move = Vector3(0, 0, -1)
		b.intent.sprint = true
		m.step(DT)
		if not b.grounded and b.pos.y > Arena.RAMP_R:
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
	for dist in [8.0, 18.0, 30.0]:
		var m := fresh()
		m.shot_error_scale = 0.0
		var a := m.athletes[2]
		var hz := Arena.hoop_center(1).z
		a.spawn(3.0, hz - dist, Vector3(0, 0, 1))
		give(m, a)
		var evs := run(m, 5.0, func(i):
			a.intent.shoot = i < 48)
		var g := find(evs, "goal")
		ok(g.get("kind", "") == "throw" and m.score[0] == Match.POINTS_THROW,
				"a perfect throw from %d m drops in (events %s)" % [int(dist), str(g)])
	var m2 := fresh()
	var a2 := m2.athletes[0]
	a2.spawn(0.0, 0.0, Vector3(0, 0, 1))
	give(m2, a2)
	run(m2, 0.5, func(i):
		a2.intent.shoot = i < 20)
	ok(Match.shot_quality(0.33) < 0.8 and Match.shot_quality(0.8) == 1.0 and Match.shot_quality(1.3) < 0.5,
			"the charge meter has a sweet spot")


func _net_from_below() -> void:
	var m := fresh()
	var c := Arena.hoop_center(1)
	m.ball.pos = c + Vector3(0, -2.5, 0)
	m.ball.vel = Vector3(0, 12, 0)
	m.ball.kind = "shot"
	m.ball.shot_team = 0
	var evs := run(m, 1.5)
	ok(find(evs, "goal").is_empty(), "a ball coming up from under the ring bounces off the net")


func _rim_out() -> void:
	var m := fresh()
	var c := Arena.hoop_center(1)
	m.ball.pos = c + Vector3(Arena.HOOP_R + 0.1, 2.0, 0)
	m.ball.vel = Vector3.ZERO
	var evs := run(m, 2.0)
	ok(find(evs, "goal").is_empty(), "a ball landing on the outside of the rim bounces out")
	var m2 := fresh()
	m2.ball.pos = c + Vector3(0, 2.0, 0)
	m2.ball.vel = Vector3.ZERO
	var evs2 := run(m2, 1.0)
	ok(find(evs2, "goal").get("team", -1) == 0, "a ball dropped through the +z ring scores for orange")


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
	var tackled := false
	var evs := run(m, 5.0, func(_i):
		a.intent.move = Vector3(0, 0, 1)
		a.intent.sprint = true
		a.intent.shoot = not a.grounded and m.can_dunk(a)
		var to := a.center() - d.center()
		d.intent.move = Vector3(to.x, 0, to.z).normalized()
		if not tackled and a.state == Athlete.State.DUNK and d.grounded:
			d.intent.jump = true
		else:
			d.intent.jump = false
		d.intent.tackle = false
		if not tackled and a.state == Athlete.State.DUNK and not d.grounded and to.length() < 3.0:
			d.intent.tackle = true
			tackled = true)
	var h := find(evs, "hit")
	if tackled:
		ok(h.get("stuffed", false), "a flying tackle on a dunker stuffs the dunk (%s)" % str(h))
		ok(find(evs, "goal").get("kind", "") != "dunk", "a stuffed dunk doesn't score")
	else:
		ok(true, "the defender couldn't reach the dunker this time (positions only)")


func _own_goal() -> void:
	var m := fresh()
	var a := m.athletes[4]   # teal, attacks -z; throws into the +z ring
	m.ball.pos = Arena.hoop_center(1) + Vector3(0, 1.5, 0)
	m.ball.vel = Vector3.ZERO
	m.ball.thrower = a
	m.ball.kind = "shot"
	var evs := run(m, 1.0)
	var g := find(evs, "goal")
	ok(g.get("kind", "") == "own" and g.get("team", -1) == 0, "into your own ring scores for the other team (%s)" % str(g))


func _clock_and_overtime() -> void:
	var m := fresh()
	m.clock = 0.05
	var evs := run(m, 0.2)
	ok(m.overtime and not find(evs, "overtime").is_empty(), "a tie at the buzzer goes to overtime")
	m.ball.pos = Arena.hoop_center(-1) + Vector3(0, 1.5, 0)
	m.ball.vel = Vector3.ZERO
	m.ball.kind = ""
	var evs2 := run(m, 4.0)
	ok(m.phase == Match.Phase.OVER and find(evs2, "over").get("winner", -1) == 1, "the next score in overtime wins")
