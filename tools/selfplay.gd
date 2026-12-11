extends SceneTree
## Bots play whole matches headless; prints what happened so the rules and bots can be tuned.
##   Godot_console.exe --headless --path . --script res://tools/selfplay.gd -- --games=6 --skill=0.6 [--skill2=0.6]
##   [--seed=1] [--trace=path.json]   (trace: positions every 0.1 s of the first game, for tools/plot_trace.py)

const DT := 1.0 / 60.0


func _init() -> void:
	var opts := {"games": "6", "skill": "0.6", "seed": "1"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var kv := a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1]
	var games := int(opts.games)
	var skill := float(opts.skill)
	var skill2 := float(opts.get("skill2", opts.skill))
	var total := {}
	var wins := [0, 0, 0]
	var points := [0, 0]
	var t0 := Time.get_ticks_msec()
	for g in games:
		var seed_value := int(opts.seed) + g
		var m := Match.new(seed_value)
		var bots: Array[Bot] = []
		for a in m.athletes:
			bots.append(Bot.new(a, m, skill if a.team == 0 else skill2, seed_value))
		var trace := []
		var goals := []
		var max_down := 0.0
		var stuck := 0
		var ticks := 0
		while m.phase != Match.Phase.OVER and ticks < int(400.0 / DT):
			for b in bots:
				b.update(DT)
			m.step(DT)
			ticks += 1
			for e in m.take_events():
				if e.type == "goal":
					goals.append("%s %s %d @%.0fs%s" % [Match.team_name(e.team), e.kind, e.points, e.t, " (rim)" if e.rimmed else ""])
			for a in m.athletes:
				if not is_finite(a.pos.x) or absf(a.pos.z) > Arena.end_z() + 0.01 or a.pos.y < -0.5 or absf(a.pos.x) > Arena.HALF_WID:
					stuck += 1
			if g == 0 and opts.has("trace") and ticks % 6 == 0:
				var row := {"t": m.time, "ball": [m.ball.pos.x, m.ball.pos.y, m.ball.pos.z], "p": []}
				for a in m.athletes:
					row.p.append([a.pos.x, a.pos.y, a.pos.z, a.state, 1 if a.has_ball else 0])
				trace.append(row)
		for k in m.stats:
			total[k] = total.get(k, 0.0) + m.stats[k]
		total["possession_0"] = total.get("possession_0", 0.0) + m.possession[0]
		total["possession_1"] = total.get("possession_1", 0.0) + m.possession[1]
		points[0] += m.score[0]
		points[1] += m.score[1]
		var w := 2 if m.score[0] == m.score[1] else (0 if m.score[0] > m.score[1] else 1)
		wins[w] += 1
		print("game %d (seed %d): ORANGE %d - %d TEAL  %s  %.0fs%s" % [g + 1, seed_value, m.score[0], m.score[1],
				"OT" if m.overtime else "", m.time, "  OUT-OF-BOUNDS TICKS %d" % stuck if stuck > 0 else ""])
		for line in goals:
			print("    ", line)
		if g == 0 and opts.has("trace"):
			var f := FileAccess.open(opts.trace, FileAccess.WRITE)
			f.store_string(JSON.stringify(trace))
			f.close()
	print("--- %d games, %.1f s real time" % [games, (Time.get_ticks_msec() - t0) / 1000.0])
	print("wins: orange %d, teal %d, unfinished %d; points %d - %d" % [wins[0], wins[1], wins[2], points[0], points[1]])
	var keys := total.keys()
	keys.sort()
	for k in keys:
		print("  %-16s %8.1f   per game %6.1f" % [k, total[k], total[k] / games])
	if total.get("shots", 0.0) > 0:
		print("  throw accuracy   %.0f%% (avg distance %.1f m)" % [100.0 * total.get("goals_throw", 0.0) / total.shots,
				total.get("shot_dist", 0.0) / total.shots])
	if total.get("dunk_tries", 0.0) > 0:
		print("  dunk success     %.0f%%" % [100.0 * total.get("goals_dunk", 0.0) / total.dunk_tries])
	quit()
