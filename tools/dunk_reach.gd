extends SceneTree
## How far out each robot can take off and still dunk, running straight at the hole with the ball: a sweep over the
## distance from the hole's centre where it presses jump (and, for the medium, when in the air it fires JET, or JET
## from the ground: the big leap). A dunk counts only if it goes in. Prints the farthest take-off per robot and way.
##
##   Godot_console --headless --path . --script res://tools/dunk_reach.gd -- --x [--side=1.5] [--fresh]
##
## --side: start that many metres off the straight line (a run at the hole from a little to one side).
## --fresh: legs kept fresh on the 22 m run-up (stamina topped up), so every take-off is at the full carrying sprint.
## Without it a slow starter may tire on the run-up (the sprint tank lasts seconds, not metres: at a faster pace it
## gets further on it), so the take-off speed, and the reach, depend on the pace as well as on the air.

const DT := 1.0 / 60.0

var fresh := false


func _init() -> void:
	var side := 0.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--side="):
			side = float(a.substr(7))
		if a == "--fresh":
			fresh = true
	var rows := []
	for spec in [[0, "jump"], [2, "jump"], [1, "jump"], [1, "jet in the air"], [1, "jet from the ground"]]:
		var best := -1.0
		var best_note := ""
		var tried := 0
		var made := 0
		var r := 2.0
		while r <= 16.0:
			var delays: Array = [0]
			if spec[1] == "jet in the air":
				delays = range(3, 66, 3)
			for dl in delays:
				var res := _try(spec[0], spec[1], r, dl, side)
				tried += 1
				if res.in:
					made += 1
					if r > best:
						best = r
						best_note = "jet %d ticks after take-off, started the dunk %.1f m out at %.1f m up" % [dl, res.at_r, res.at_y] \
								if spec[1] == "jet in the air" else "started the dunk %.1f m out at %.1f m up" % [res.at_r, res.at_y]
			r += 0.25
		var role: String = Match.new(7).athletes[spec[0]].role
		if spec[1] == "jet in the air":
			# When in the air the jet works, by take-off distance (seconds after take-off).
			for rr in [5.0, 7.0, 9.0, 11.0, 12.0]:
				var ok_t := []
				for dl in range(3, 66, 3):
					if _try(spec[0], spec[1], rr, dl, side).in:
						ok_t.append(dl / 60.0)
				rows.append("  medium jet from %4.1f m out: works %s" % [rr,
						("%.2f-%.2f s after take-off (%d of 21 timings)" % [ok_t.min(), ok_t.max(), ok_t.size()]) if not ok_t.is_empty() else "never"])
		rows.append("%-8s %-20s farthest take-off %s  (%s; %d of %d tries in)" % [role, spec[1],
				("%.2f m" % best) if best > 0.0 else "none", best_note, made, tried])
	for row in rows:
		print(row)
	quit()


## One run: robot `who` (orange, attacking +z) sprints at the +z hole with the ball and presses jump `r` m from the
## hole's centre ("jet from the ground": fires JET there instead); "jet in the air" fires JET `delay` ticks later.
## Shoot is held whenever a dunk can start. {in, at_r, at_y}: whether a dunk went in, and where it started.
func _try(who: int, how: String, r: float, delay: int, side: float) -> Dictionary:
	var m := Match.new(7)
	m.phase = Match.Phase.PLAY
	for i in m.athletes.size():
		m.athletes[i].spawn(-14.0, -25.0 + i * 2.0, Vector3(1, 0, 0))
	var a: Athlete = m.athletes[who]
	var c := Arena.hole_center(1)
	var start_z := c.z - r - 22.0
	a.spawn(side, start_z, Vector3(0, 0, 1))
	m.give_ball(a)
	m.take_events()
	var took := -1
	var res := {"in": false, "at_r": 0.0, "at_y": 0.0}
	for i in int(6.0 / DT):
		var it := a.intent
		var to := Vector3(c.x - a.pos.x, 0, c.z - a.pos.z)
		var hd := to.length()
		it.move = to.normalized() if a.state != Athlete.State.DUNK else Vector3.ZERO
		it.sprint = a.grounded
		it.jump = false
		it.ability = false
		if took < 0 and a.grounded and hd <= r:
			took = i
			if how == "jet from the ground":
				it.ability = true
			else:
				it.jump = true
		if how == "jet in the air" and took >= 0 and i == took + delay and not a.grounded:
			it.ability = true
		it.shoot = not a.grounded and m.can_dunk(a)
		if fresh and took < 0:
			a.stamina = 1.0
		if it.shoot and res.at_r == 0.0:
			res.at_r = hd
			res.at_y = a.pos.y
		m.step(DT)
		for e in m.take_events():
			if e.type == "goal":
				res.in = e.get("kind", "") == "dunk"
				return res
		if took >= 0 and a.grounded and a.state != Athlete.State.DUNK and i > took + 5 and res.at_r == 0.0:
			break   # came down without a dunk (after one, wait: the goal comes a tick or two after the landing)
		if a.is_down():
			break
	return res
