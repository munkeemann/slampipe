extends SceneTree
## Bots play whole matches headless; prints what happened so the rules and bots can be tuned.
##   Godot_console.exe --headless --path . --script res://tools/selfplay.gd -- --games=6 --skill=0.6 [--skill2=0.6]
##   [--seed=1] [--trace=path.json]   (trace: positions every 0.1 s of the first game, for tools/plot_trace.py)
##   [--orange=crusher,crusher,crusher --teal=hopper,hopper,hopper] or [--teams=crusher:hopper] (3 of a class a side):
##   who plays on each side (default crusher,dasher,hopper both sides); prints a per-side, per-class block at the end.
##   [--out=path.jsonl]  appends one JSON line a game: per-robot stats, goals, the tip-off (tools/balance_report.py)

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
	var teams = _team_roles(opts)
	if teams == null:
		quit(1)
		return
	var total := {}
	var wins := [0, 0, 0]
	var points := [0, 0]
	var by_class := {}   # "side/role" -> summed per-robot stats over all games
	var out: FileAccess = null
	if opts.has("out"):
		out = FileAccess.open(opts.out, FileAccess.READ_WRITE if FileAccess.file_exists(opts.out) else FileAccess.WRITE)
		out.seek_end()
	var t0 := Time.get_ticks_msec()
	for g in games:
		var seed_value := int(opts.seed) + g
		var m: Match
		if teams.is_empty():
			m = Match.new(seed_value)
		else:
			m = Match.new(seed_value, teams[0])
			for a in m.athletes:
				a.set_role(teams[a.team][a.id % teams[0].size()])
			# Start again as if built with these roles: the same rng draws, and the tip-off ring by class.
			m.rng.seed = seed_value
			m.kickoff()
			m.take_events()
		var bots: Array[Bot] = []
		for a in m.athletes:
			bots.append(Bot.new(a, m, skill if a.team == 0 else skill2, seed_value))
		var tally := Tally.new(m)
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
			tally.tick(DT)
			for e in m.take_events():
				tally.event(e)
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
		if not teams.is_empty():
			for a in m.athletes:
				var key := "%s/%s" % [Match.team_name(a.team), a.role]
				var sum: Dictionary = by_class.get(key, {})
				var st: Dictionary = tally.per[a.id]
				for k in st:
					if typeof(st[k]) == TYPE_FLOAT or typeof(st[k]) == TYPE_INT:
						sum[k] = sum.get(k, 0.0) + st[k]
				sum["robots"] = sum.get("robots", 0.0) + 1.0
				by_class[key] = sum
		if out != null:
			out.store_line(JSON.stringify(tally.record(seed_value, [skill, skill2], m)))
	if out != null:
		out.close()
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
	if not teams.is_empty():
		print("--- by side and class (per robot per game)")
		var cols := ["ball_s", "passes", "passes_done", "shots", "shots_made", "dunk_tries", "dunks", "tackles",
				"blown_given", "blown_taken", "bumps_given", "bumps_taken", "strips_given", "strips_taken",
				"steals_given", "steals_taken", "fumbles", "tip_won"]
		print("  %-16s %s" % ["", " ".join(cols.map(func(c): return "%12s" % c))])
		var ck := by_class.keys()
		ck.sort()
		for k in ck:
			var sum: Dictionary = by_class[k]
			var n: float = sum.robots / games
			print("  %-16s %s" % ["%s x%d" % [k, int(n)], " ".join(cols.map(func(c): return "%12.2f" % (sum.get(c, 0.0) / sum.robots)))])
	quit()


## The per-side rosters from --orange / --teal (comma lists) or --teams=a:b (3 of each); [] when none is given,
## null (after printing why) when a name isn't a robot or the sides differ in size.
func _team_roles(opts: Dictionary):
	var lists := [[], []]
	if opts.has("teams"):
		var two: PackedStringArray = opts.teams.split(":")
		if two.size() != 2:
			printerr("--teams wants orange:teal, e.g. --teams=crusher:hopper")
			return null
		for t in 2:
			lists[t] = [two[t], two[t], two[t]]
	if opts.has("orange"):
		lists[0] = Array(opts.orange.split(","))
	if opts.has("teal"):
		lists[1] = Array(opts.teal.split(","))
	if lists[0].is_empty() and lists[1].is_empty():
		return []
	for t in 2:
		if lists[t].is_empty():
			lists[t] = ["crusher", "dasher", "hopper"]
		for r in lists[t]:
			if not Athlete.ROLES.has(r):
				printerr("no robot called '%s' (crusher, dasher, hopper)" % r)
				return null
	if lists[0].size() != lists[1].size():
		printerr("both sides need the same number of robots")
		return null
	return lists


## Counts what each robot did, from the match's events (and who holds the ball each tick).
class Tally:
	var m: Match
	var per := {}                 # athlete id -> stats
	var goals := []
	var tip := {}                 # the opening tip-off: who first held it and how
	var tip_open := false
	var tip_bounced := false
	var tip_drop_t := 0.0
	var pending_pass := -1        # who threw the ball now in the air as a pass
	var last_release := {}        # the last throw: {"kind": "shot"|"pass", "who", "i" (index in its shots)}
	var first_goal := -1

	func _init(match_ref: Match) -> void:
		m = match_ref
		for a in m.athletes:
			per[a.id] = {"shot_list": []}

	func _add(id: int, key: String, n: float = 1.0) -> void:
		if id < 0 or not per.has(id):
			return
		per[id][key] = per[id].get(key, 0.0) + n

	func tick(dt: float) -> void:
		if m.phase == Match.Phase.PLAY and m.ball.holder != null:
			_add(m.ball.holder.id, "ball_s", dt)

	func _grabbed(e: Dictionary) -> void:
		if tip_open:
			tip_open = false
			var a: Athlete = m.athletes[e.who]
			tip = {"team": a.team, "role": a.role, "who": a.id, "t": e.t - tip_drop_t,
					"how": "after_bounce" if tip_bounced else e.type}
			_add(a.id, "tip_won")

	func event(e: Dictionary) -> void:
		match e.type:
			"tipoff_drop":
				tip_open = true
				tip_bounced = false
				tip_drop_t = e.t
			"tipoff_touch":
				if e.how == "bounce":
					tip_bounced = true
				elif e.how == "catch" and not tip.is_empty() and tip.who == e.who:
					tip.how = "air_catch" if e.air else "ground_catch"
			"pickup", "catch", "intercept", "block":
				_grabbed(e)
				_add(e.who, e.type + "s")
				if e.type == "catch" and pending_pass >= 0:
					_add(pending_pass, "passes_done")
				elif e.type == "intercept" and pending_pass >= 0:
					_add(pending_pass, "passes_picked")
				pending_pass = -1
			"pass":
				_add(e.who, "passes")
				pending_pass = e.who
				last_release = {"kind": "pass", "who": e.who}
			"shot":
				_add(e.who, "shots")
				_add(e.who, "shot_dist", e.dist)
				per[e.who].shot_list.append([snappedf(e.dist, 0.1), 0])
				pending_pass = -1
				last_release = {"kind": "shot", "who": e.who, "i": per[e.who].shot_list.size() - 1}
			"dunk_start":
				_add(e.who, "dunk_tries")
				last_release = {"kind": "dunk", "who": e.who}
			"goal":
				goals.append({"team": e.team, "kind": e.kind, "points": e.points, "by": e.by, "t": e.t})
				if first_goal < 0:
					first_goal = e.team
				if e.kind == "dunk":
					_add(e.by, "dunks")
				elif e.kind == "throw":
					if last_release.get("kind", "") == "shot" and last_release.who == e.by:
						_add(e.by, "shots_made")
						_add(e.by, "made_dist", per[e.by].shot_list[last_release.i][0])
						per[e.by].shot_list[last_release.i][1] = 1
					else:
						_add(e.by, "pass_goals")
				else:
					_add(e.by, "own_goals")
				last_release = {}
			"tackle":
				_add(e.who, "tackles")
			"spin", "dash", "truck":
				_add(e.who, "moves")
			"ability":
				_add(e.who, "abilities")
			"hit":
				var src := "slam" if e.get("slam", false) else ("truck" if e.get("truck", false) else "tackle")
				if e.hard:
					_add(e.by, "blown_given")
					_add(e.on, "blown_taken")
					_add(e.by, "blown_by_" + src)
					if e.fumble:
						_add(e.on, "fumbles")
					if e.stuffed:
						_add(e.on, "dunks_stuffed")
						_add(e.by, "stuffs")
				else:
					_add(e.by, "bumps_given")
					_add(e.on, "bumps_taken")
			"bump":
				_add(e.by, "bumps_given")
				_add(e.on, "bumps_taken")
			"strip":
				_add(e.by, "strips_given")
				_add(e.on, "strips_taken")
				_add(e.on, "fumbles")
				if e.stuffed:
					_add(e.on, "dunks_stuffed")
					_add(e.by, "stuffs")
			"steal":
				_add(e.who, "steals_given")
				_add(e.on, "steals_taken")
				if e.stuffed:
					_add(e.on, "dunks_stuffed")
					_add(e.who, "stuffs")
			"whiff":
				_add(e.who, "whiffs")
			"clash":
				_add(e.a, "clashes")
				_add(e.b, "clashes")

	func record(seed_value: int, skills: Array, mt: Match) -> Dictionary:
		var roles := [[], []]
		var ath := []
		for a in mt.athletes:
			roles[a.team].append(a.role)
			ath.append({"id": a.id, "team": a.team, "role": a.role, "s": per[a.id]})
		return {"seed": seed_value, "skill": skills, "roles": roles, "score": mt.score, "ot": mt.overtime,
				"time": snappedf(mt.time, 0.1), "possession": [snappedf(mt.possession[0], 0.1),
				snappedf(mt.possession[1], 0.1)], "goals": goals, "tip": tip, "first_goal": first_goal, "ath": ath}
