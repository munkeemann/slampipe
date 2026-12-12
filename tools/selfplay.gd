extends SceneTree
## Bots play whole matches headless; prints what happened so the rules and bots can be tuned.
##   Godot_console.exe --headless --path . --script res://tools/selfplay.gd -- --games=6 --skill=0.6 [--skill2=0.6]
##   [--seed=1] [--trace=path.json]   (trace: positions every 0.1 s of the first game, for tools/plot_trace.py)
##   [--orange=crusher,crusher,crusher --teal=hopper,hopper,hopper] or [--teams=crusher:hopper] (3 of a class a side):
##   who plays on each side (default crusher,dasher,hopper both sides); prints a per-side, per-class block at the end.
##   [--noplays=orange|teal|both]   (that side's bots call no set plays: the playbook's worth, A/B)
##   [--out=path.jsonl]  appends one JSON line a game: per-robot stats, goals, the tip-off (tools/balance_report.py)
##   [--shot-power=120 --pass-speed=130]  the match's shot power and pass speed in % (the Settings; default
##   Match.SHOT_POWER / PASS_SPEED_X; 100 is the robots' own arms)
##   [--speed-scale=145 --accel-ramp=1.75 --accel-curve=on --mound-fix=100]  the Developer settings (Match.speed_scale
##   in %, accel_ramp in s, accel_curve on/off, mound_fix in %; defaults Match.SPEED_SCALE / ACCEL_RAMP, on, 100)
##   [--restart=inbound|kickoff|classic --inv-time=1 --chute-wait=3 --chute-rise=1 --chute-out=10 --inv-pass-ends=1
##   --kick-time=5 --kick-onside=10]  the restart after a score (Match.restart; default inbound: the chute, Match: "the
##   inbound chute"; kickoff, Match: "the kickoff"; classic, the old restart with the ball in hand) and its numbers.
##   (--kickoff=1 / 0 is the old switch: kickoff / classic.)
## Ends with a pace block: points a match, seconds from one score to the next, seconds a possession, and how often the
## team restarting after a score still has the ball 5 s after it first had it (the inbound: its pick-up; the kickoff:
## the receivers' catch or touchback; the old restart: the restart's ball in hand as play starts); how far up the floor
## the ball is 5 s after that (m, toward the hole the restarting team attacks); how often that first holder gets hit in
## the 2 s after its invincibility (the inbound's; for the others the same second after the first touch) and in it;
## with the kickoff, how its kicks went; with the inbound, how its chutes went (pick-up time, safety valves, presses).
##   [--sacks=0|1 --blocks=0|1 --burst=0|1] or [--contact=off|on]  the contact rules (Match: sacks, lead blocks, pick-six
##   bursts; default on, as the Developer page starts); prints a "contact" block: points, turnovers and seconds per
##   possession, and how often each rule came up, per game.
##   [--jump-balls=off] [--jb-margin=8] [--jb-window=0.25]  the jump-ball rule (Match.jump_balls, on to start) and its
##   numbers
##   [--defcall=blitz|man|zone|spy --defteam=orange|teal]  a stand-in person on that side (its guard: its bot plays
##   it as ever) calls that defence every time the side is without the ball (Match DEF_CALLS: the caller's two bot
##   teammates play it), to measure what a call is worth against the same seeds without (--defcall=none: the same
##   side, nobody calls)
##   [--autodef=blitz|man|zone|spy --defteam=...]  that side's bots all play that defence with nobody calling it (an
##   automatic choice for a team with no person)
## Ends with a team-play block: turnovers (the ball going to the other team in play without a shot), interceptions,
## jump balls (won by the passer's side, the other side, tipped), defensive calls and points against per side.
## Always ends with a "by position" block: each robot by its class and the position its bot plays (Bot.position:
## centre / wing / guard), with where it stands (average flat distance from its own hole while the other team has the
## ball, from theirs while its team has it, and the share of that time inside the paint, Match.PAINT_R of the hole), and what
## it does with the ball (passes, shots, dunks, points).

const DT := 1.0 / 60.0


func _init() -> void:
	var opts := {"games": "6", "skill": "0.6", "seed": "1"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var kv := a.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1]
	var games := int(opts.games)
	var skill := float(opts.skill)
	var shot_power := float(opts.get("shot-power", Match.SHOT_POWER * 100.0)) / 100.0
	var pass_speed := float(opts.get("pass-speed", Match.PASS_SPEED_X * 100.0)) / 100.0
	var all_on := String(opts.get("contact", "on")) != "off"
	var rules := {"sacks": opts.get("sacks", "1" if all_on else "0") != "0",
			"lead_blocks": opts.get("blocks", "1" if all_on else "0") != "0",
			"pick_burst": opts.get("burst", "1" if all_on else "0") != "0"}
	var flow := {"turnovers": 0.0, "possessions": 0.0, "play_s": 0.0}
	var speed_scale := float(opts.get("speed-scale", Match.SPEED_SCALE * 100.0)) / 100.0
	var accel_ramp := float(opts.get("accel-ramp", Match.ACCEL_RAMP))
	var accel_curve: bool = opts.get("accel-curve", "on") != "off"
	var mound_fix := float(opts.get("mound-fix", 100.0)) / 100.0
	var skill2 := float(opts.get("skill2", opts.skill))
	var teams = _team_roles(opts)
	if teams == null:
		quit(1)
		return
	var total := {}
	var wins := [0, 0, 0]
	var points := [0, 0]
	var by_class := {}   # "side/role" -> summed per-robot stats over all games
	var by_pos := {}     # "role/position" (with --teams also by side) -> summed per-robot stats over all games
	var plays := [{}, {}]   # per side: play -> {called, done, scored} summed over all games (Bot.book)
	var team_play := {}     # the team-play block (DefCaller.finish), summed over all games
	var pace := {}          # summed over all games (Tally.pace)
	var out: FileAccess = null
	if opts.has("out"):
		out = FileAccess.open(opts.out, FileAccess.READ_WRITE if FileAccess.file_exists(opts.out) else FileAccess.WRITE)
		out.seek_end()
	var t0 := Time.get_ticks_msec()
	for g in games:
		var seed_value := int(opts.seed) + g
		# Per-team line-ups the way the join screen's picks reach a match (Game._start_match).
		var m := Match.new(seed_value) if teams.is_empty() else Match.new(seed_value, teams)
		m.shot_power = shot_power
		m.pass_speed = pass_speed
		m.speed_scale = speed_scale
		m.accel_ramp = accel_ramp
		m.accel_curve = accel_curve
		m.mound_fix = mound_fix
		m.set_restart_rules({"restart": _restart_of(opts), "kick_time": float(opts.get("kick-time", Match.KICK_TIME)),
				"kick_onside": float(opts.get("kick-onside", Match.KICK_ONSIDE)),
				"inv_time": float(opts.get("inv-time", Match.INV_TIME)),
				"inv_pass_ends": opts.get("inv-pass-ends", "1" if Match.INV_PASS_ENDS else "0") != "0",
				"chute_wait": float(opts.get("chute-wait", Match.CHUTE_WAIT)),
				"chute_rise": float(opts.get("chute-rise", Match.CHUTE_RISE)),
				"chute_out": float(opts.get("chute-out", Match.CHUTE_OUT))})
		m.set_rules(rules)
		m.jump_balls = String(opts.get("jump-balls", "on")) != "off"
		m.jb_margin = float(opts.get("jb-margin", Match.JB_MARGIN))
		m.jb_window = float(opts.get("jb-window", Match.JB_WINDOW))
		var defs := DefCaller.new(m, opts)
		var bots: Array[Bot] = []
		for a in m.athletes:
			bots.append(Bot.new(a, m, skill if a.team == 0 else skill2, seed_value))
			bots[-1].playbook = not (opts.get("noplays", "") in ["both", Match.team_name(a.team).to_lower()])
		var tally := Tally.new(m)
		var trace := []
		var goals := []
		var max_down := 0.0
		var stuck := 0
		var ticks := 0
		while m.phase != Match.Phase.OVER and ticks < int(400.0 / DT):
			for b in bots:
				b.update(DT)
			defs.before_step()
			m.step(DT)
			ticks += 1
			tally.tick(DT)
			for e in m.take_events():
				tally.event(e)
				defs.event(e)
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
		tally.finish()
		for k in tally.pace:
			pace[k] = (pace.get(k, []) as Array) + (tally.pace[k] as Array)
		for k in m.stats:
			total[k] = total.get(k, 0.0) + m.stats[k]
		defs.finish(team_play)
		for k in flow:
			flow[k] += tally.get(k)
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
		for a in m.athletes:
			var pname = bots[a.id].get("position")
			var pkey := "%s/%s" % [a.role, pname if pname != null else "-"]
			if not teams.is_empty():
				pkey = "%s/%s" % [Match.team_name(a.team), pkey]
			var psum: Dictionary = by_pos.get(pkey, {})
			var pst: Dictionary = tally.per[a.id]
			for k in pst:
				if typeof(pst[k]) == TYPE_FLOAT or typeof(pst[k]) == TYPE_INT:
					psum[k] = psum.get(k, 0.0) + pst[k]
			psum["robots"] = psum.get("robots", 0.0) + 1.0
			by_pos[pkey] = psum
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
		var bk := Bot.book(m)
		for t in 2:
			for pn in bk.stats[t]:
				var acc: Dictionary = plays[t].get(pn, {"called": 0, "done": 0, "scored": 0})
				for k in acc:
					acc[k] += bk.stats[t][pn][k]
				plays[t][pn] = acc
		if out != null:
			out.store_line(JSON.stringify(tally.record(seed_value, [skill, skill2], m)))
	if out != null:
		out.close()
	print("--- %d games, %.1f s real time, shot power %d%%, pass speed %d%%, speed %d%%, ramp %s, mounds %d%%" % [games,
			(Time.get_ticks_msec() - t0) / 1000.0, roundi(shot_power * 100.0), roundi(pass_speed * 100.0),
			roundi(speed_scale * 100.0), ("%.2f s" % accel_ramp) if accel_curve else "off", roundi(mound_fix * 100.0)])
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
	_print_positions(by_pos, games)
	_print_plays(plays, games, not teams.is_empty())
	_print_pace(pace, points, games, total, _restart_of(opts))
	print("--- contact (sacks %s, lead blocks %s, pick-six burst %s; per game)" % ["on" if rules.sacks else "off",
			"on" if rules.lead_blocks else "off", "on" if rules.pick_burst else "off"])
	print("  points %.2f  turnovers %.2f  s/possession %.2f  sacks %.2f  lead_blocks %.2f  pancakes %.2f  pick_bursts %.2f"
			% [(points[0] + points[1]) / float(games), flow.turnovers / games, flow.play_s / maxf(flow.possessions, 1.0),
			total.get("sacks", 0.0) / games, total.get("lead_blocks", 0.0) / games, total.get("pancakes", 0.0) / games,
			total.get("pick_bursts", 0.0) / games])
	_print_team_play(team_play, games, opts)
	quit()


## The restart after a score the options ask for (--restart, or the old --kickoff switch; else Match.RESTART).
static func _restart_of(opts: Dictionary) -> String:
	if opts.has("restart"):
		return String(opts.restart)
	if opts.has("kickoff"):
		return "kickoff" if opts.kickoff != "0" else "classic"
	return Match.RESTART


static func _mean(a: Array) -> float:
	var t := 0.0
	for v in a:
		t += float(v)
	return t / maxf(a.size(), 1)


static func _median(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var b := a.duplicate()
	b.sort()
	return float(b[b.size() / 2]) if b.size() % 2 == 1 else 0.5 * (float(b[b.size() / 2 - 1]) + float(b[b.size() / 2]))


## The pace block (see the top).
func _print_pace(pace: Dictionary, points: Array, games: int, total: Dictionary, restart: String) -> void:
	var kick := restart == "kickoff"
	print("--- pace (%s)" % {"inbound": "the inbound chute after a score", "kickoff": "the kickoff after a score",
			"classic": "the old restart after a score"}.get(restart, restart))
	print("  points a match (both teams)        %6.1f" % [float(points[0] + points[1]) / games])
	var gaps: Array = pace.get("gap", [])
	print("  s from a score to the next score   %6.1f mean, %5.1f median (%d gaps; match time, pauses included)" % [
			_mean(gaps), _median(gaps), gaps.size()])
	var play_gaps: Array = pace.get("play_gap", [])
	print("  ... of it with the clock running   %6.1f mean" % _mean(play_gaps))
	var poss: Array = pace.get("poss", [])
	print("  s a possession                     %6.1f mean, %5.1f median (%d possessions, %.1f a match)" % [_mean(poss),
			_median(poss), poss.size(), float(poss.size()) / games])
	var kept: Array = pace.get("kept", [])
	print("  restarting team has it 5 s later   %5.0f%% (%d restarts)" % [100.0 * _mean(kept), kept.size()])
	var up: Array = pace.get("up5", [])
	print("  ball up the floor 5 s after         %6.1f m mean, %5.1f median (from %.1f m past halfway to %.1f; + toward their hole)" % [
			_mean(pace.get("gain5", [])), _median(pace.get("gain5", [])), _mean(pace.get("from5", [])), _mean(up)])
	var hit_in: Array = pace.get("hit_in", [])
	var hit_after: Array = pace.get("hit_after", [])
	print("  first holder hit while shielded     %5.0f%%   in the 2 s after   %5.0f%% (%d restarts)" % [
			100.0 * _mean(hit_in), 100.0 * _mean(hit_after), hit_after.size()])
	if restart == "inbound":
		print("  chutes %d (%.1f a match): picked up %d after %.2f s on average (of it up %.2f s), safety valves %d; shielded hits %d; passes ended %d shields early" % [
				total.get("chutes", 0.0), total.get("chutes", 0.0) / games, total.get("inbounds", 0.0),
				_mean(pace.get("pick_s", [])), maxf(_mean(pace.get("pick_s", [])) - Match.CHUTE_RISE, 0.0),
				total.get("chute_loose", 0.0), total.get("shielded", 0.0), total.get("inv_ends_pass", 0.0)])
		var pr: Array = pace.get("press", [])
		print("  the defence pressed %d of %d (the bots' plan): kept 5 s %.0f%% pressed, %.0f%% not; hit in the 2 s after %.0f%% / %.0f%%" % [
				pr.count(1.0), pr.size(), 100.0 * _mean(pace.get("kept_press", [])), 100.0 * _mean(pace.get("kept_back", [])),
				100.0 * _mean(pace.get("hit_press", [])), 100.0 * _mean(pace.get("hit_back", []))])
	if kick:
		var n := maxf(total.get("kicks", 0.0), 1.0)
		print("  kicks %d (%.1f a match): caught %d, picked up %d, onside recoveries %d, touchbacks %d; auto %d" % [
				total.get("kicks", 0.0), total.get("kicks", 0.0) / games, total.get("kick_catches", 0.0),
				total.get("kick_pickups", 0.0), total.get("onside_recoveries", 0.0), total.get("touchbacks", 0.0),
				pace.get("auto", []).size()])
		print("  returns %d, %.1f m gained on average; formations called %d; kick %.1f s after the line-up on average" % [
				total.get("returns", 0.0), total.get("return_gain", 0.0) / maxf(total.get("returns", 0.0), 1.0),
				total.get("kick_calls", 0.0), _mean(pace.get("kick_wait", []))])
		var why := {}
		for w in pace.get("ret_why", []):
			why[w] = why.get(w, 0) + 1
		print("  returns ended: %s (of %.0f kicks)" % [str(why), n])




## Turnovers, interceptions, jump balls, defensive calls and points against, per game (DefCaller).
func _print_team_play(tp: Dictionary, games: int, opts: Dictionary) -> void:
	var g := float(maxi(games, 1))
	var what := "jump balls %s (margin %s, window %s s)" % [opts.get("jump-balls", "on"),
			opts.get("jb-margin", str(Match.JB_MARGIN)), opts.get("jb-window", str(Match.JB_WINDOW))]
	if opts.has("defcall"):
		what += "; %s's stand-in person calls %s" % [opts.get("defteam", "teal"), opts.defcall]
	if opts.has("autodef"):
		what += "; %s's bots all play %s" % [opts.get("defteam", "teal"), opts.autodef]
	print("--- team play (per game; %s)" % what)
	for t in 2:
		var nm := Match.team_name(t).to_lower()
		print("  %-6s turnovers %5.2f  intercepts %5.2f  possessions %5.2f  points against %5.2f  per possession %5.3f  def calls %5.2f" % [
				nm, tp.get("turnovers_%d" % t, 0.0) / g, tp.get("intercepts_%d" % t, 0.0) / g,
				tp.get("poss_%d" % t, 0.0) / g, tp.get("against_%d" % t, 0.0) / g,
				tp.get("against_%d" % t, 0.0) / maxf(tp.get("poss_%d" % (1 - t), 0.0), 1.0),
				tp.get("def_calls_%d" % t, 0.0) / g])
	print("  jump balls %5.2f: won by the passer's side %5.2f, by the other side %5.2f, tipped %5.2f" % [
			tp.get("jump_balls", 0.0) / g, tp.get("jump_att", 0.0) / g, tp.get("jump_def", 0.0) / g,
			tp.get("jump_tips", 0.0) / g])
	print("  points per match %5.2f (orange %5.2f, teal %5.2f)" % [(tp.get("points_0", 0.0) + tp.get("points_1", 0.0)) / g,
			tp.get("points_0", 0.0) / g, tp.get("points_1", 0.0) / g])


## --defcall / --autodef (the header), and the team-play counts: turnovers (the ball to the other team in play
## without a shot: a pass picked off or dropped, a steal, a strip, a fumble; not a missed shot's rebound or a restart
## after a score), interceptions by side, possessions (a side getting the ball), jump balls.
class DefCaller:
	var m: Match
	var call := ""               # the key (Match.DEF_CALLS) the stand-in presses, or "" none
	var auto := ""               # the defence the side's bots all play
	var team := 1
	var caller: Athlete = null
	var last_team := -1
	var shot_out := false        # the side with the ball shot it: the ball going over next is a miss, not a turnover
	var c := {}

	func _init(match_ref: Match, opts: Dictionary) -> void:
		m = match_ref
		team = 0 if String(opts.get("defteam", "teal")) == "orange" else 1
		var want := String(opts.get("defcall", ""))
		for k in Match.DEF_CALLS:
			if Match.DEF_CALLS[k] == want:
				call = k
		auto = String(opts.get("autodef", ""))
		if call != "":
			var pos := Bot.team_positions(m, team)
			for id in pos:
				if pos[id] == "guard":
					caller = m.athletes[id]

	func _theirs() -> bool:
		var h := m.ball.holder
		if h != null:
			return h.team != team
		return not (m.ball.kind == "pass" and m.ball.thrower != null and m.ball.thrower.team == team)

	## After the bots wrote their intents: the stand-in's press (its bot plays it otherwise), or the bots' defence.
	func before_step() -> void:
		if m.phase != Match.Phase.PLAY or m.ball.kick != "" or m.defence[team] != "" or not _theirs():
			return
		if caller != null:
			caller.intent.def_calls = true
			caller.intent.call = call
		elif auto != "":
			m.set_defence(team, auto, -1)

	func _add(k: String, n: float = 1.0) -> void:
		c[k] = c.get(k, 0.0) + n

	func event(e: Dictionary) -> void:
		match String(e.type):
			"pickup", "catch", "intercept", "block":
				var t: int = m.athletes[e.who].team
				if t != last_team:
					if last_team >= 0:
						_add(("misses_%d" if shot_out else "turnovers_%d") % last_team)
					_add("poss_%d" % t)
				last_team = t
				shot_out = false
				if e.type == "intercept":
					_add("intercepts_%d" % t)
			"shot", "dunk_start":
				shot_out = true
			"give":
				last_team = m.athletes[e.who].team
			"kick":
				last_team = -1   # (a kickoff's kick in the air: nobody's, so the catch is no turnover)
			"kickoff":
				last_team = int(e.team)
				if last_team >= 0:
					_add("poss_%d" % last_team)
			"goal":
				_add("points_%d" % int(e.team), float(e.points))
				_add("against_%d" % (1 - int(e.team)), float(e.points))
				last_team = -1
			"def_call":
				_add("def_calls_%d" % int(e.team))
			"jump_ball":
				_add("jump_balls")
				_add("jump_tips" if e.tipped else ("jump_att" if e.won == "att" else "jump_def"))

	func finish(into: Dictionary) -> void:
		for k in c:
			into[k] = into.get(k, 0.0) + c[k]


## The bots' set plays (Bot.PLAYS), per game: how often called, done (did its job: the pick knocked its man over, the
## oop was caught in the air, the kick-out caught, the bomb caught past halfway) and scored (a goal within
## Bot.SCORE_WINDOW s of done, the ball kept). Both teams together; with --teams also per side.
func _print_plays(plays: Array, games: int, by_side: bool) -> void:
	print("--- playbook (per game; done = did its job, scored = a goal within %.0f s of that)" % Bot.SCORE_WINDOW)
	print("  %-14s %8s %8s %8s %8s %8s" % ["", "called", "done", "scored", "done%", "scored%"])
	var rows := [["both", [0, 1]]]
	if by_side:
		rows.append(["orange", [0]])
		rows.append(["teal", [1]])
	for row in rows:
		for pn in Bot.PLAYS:
			var c := 0.0
			var d := 0.0
			var sc := 0.0
			for t in row[1]:
				var st: Dictionary = plays[t].get(pn, {})
				c += st.get("called", 0)
				d += st.get("done", 0)
				sc += st.get("scored", 0)
			print("  %-14s %8.2f %8.2f %8.2f %7.0f%% %7.0f%%" % ["%s %s" % [row[0], pn], c / games, d / games, sc / games,
					100.0 * d / maxf(c, 1.0), 100.0 * sc / maxf(c, 1.0)])


## Per robot per game, by class and position: where it stands and what it does.
##   def_hole: average flat distance from its own hole while the other team holds the ball; def_paint: share of that
##   time within PAINT_R of it; def_set: the average distance in set play only (the carrier within SET_R of our hole:
##   the half court, not the run up the floor); def_sett: settled set play (and the possession SETTLED s old, so
##   everyone has had time to get there). att_hole / att_set / att_sett / att_paint: the same from the hole it attacks
##   while its team holds the ball.
func _print_positions(by_pos: Dictionary, games: int) -> void:
	print("--- by position (per robot per game; distances in m, paint = share of the time within %.0f m of the hole)" % Tally.PAINT_R)
	var cols := ["def_hole", "def_set", "def_settled", "def_paint", "att_hole", "att_set", "att_settled", "att_paint",
			"ball_s", "passes", "shots", "shots_made", "dunk_tries", "dunks", "points", "trucks", "dashes", "spins",
			"steals_given", "strips_given", "blown_given", "blocks", "swats"]
	print("  %-24s %s" % ["", " ".join(cols.map(func(c): return "%9s" % c.replace("_settled", "_sett").substr(0, 9)))])
	var ks := by_pos.keys()
	ks.sort()
	for k in ks:
		var s: Dictionary = by_pos[k]
		var vals := []
		for c in cols:
			var v := 0.0
			match c:
				"def_hole":
					v = s.get("def_hd", 0.0) / maxf(s.get("def_s", 0.0), 0.001)
				"def_paint":
					v = 100.0 * s.get("def_paint_s", 0.0) / maxf(s.get("def_s", 0.0), 0.001)
				"att_hole":
					v = s.get("att_hd", 0.0) / maxf(s.get("att_s", 0.0), 0.001)
				"att_paint":
					v = 100.0 * s.get("att_paint_s", 0.0) / maxf(s.get("att_s", 0.0), 0.001)
				"def_set":
					v = s.get("def_set_hd", 0.0) / maxf(s.get("def_set_s", 0.0), 0.001)
				"att_set":
					v = s.get("att_set_hd", 0.0) / maxf(s.get("att_set_s", 0.0), 0.001)
				"def_settled":
					v = s.get("def_late_hd", 0.0) / maxf(s.get("def_late_s", 0.0), 0.001)
				"att_settled":
					v = s.get("att_late_hd", 0.0) / maxf(s.get("att_late_s", 0.0), 0.001)
				_:
					v = s.get(c, 0.0) / s.robots
			vals.append(("%9.1f" % v) if (c.ends_with("hole") or c.ends_with("paint") or c.ends_with("set") or c.ends_with("settled")) \
					else ("%9.2f" % v))
		print("  %-24s %s" % ["%s x%d" % [k, int(s.robots / games)], " ".join(vals)])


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
	const PAINT_R := Match.PAINT_R  # m, flat from the hole: the paint
	const SET_R := 30.0           # m: the carrier this close to the hole in play counts as set play (the half court)
	const SETTLED := 5.0          # s: ...and a possession this old (the same team holding it, passes included) as settled
	var poss_team := -1
	var poss_since := 0.0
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
	var turnovers := 0.0          # the other team got the ball in play (a pass picked off, a steal, a strip, a loose ball)
	var possessions := 0.0        # stretches of one team holding it (passes and loose balls inside one included)
	var play_s := 0.0             # s in play
	# The pace block: per game lists (gap: s between scores; play_gap: the same, clock time; poss: s a possession;
	# kept: 1/0 per restart; auto, kick_wait, ret_why: the kickoff's).
	var pace := {"gap": [], "play_gap": [], "poss": [], "kept": [], "auto": [], "kick_wait": [], "ret_why": [],
			"gain5": [], "from5": [], "up5": [], "hit_in": [], "hit_after": [], "pick_s": [], "press": [],
			"kept_press": [], "kept_back": [], "hit_press": [], "hit_back": []}
	var pressing := -1            # the inbound under way: 1 the bots' defence pressed it, 0 fell back, -1 not an inbound
	var p_team := -1              # who has possession now (the last team to take the ball), -1 nobody
	var p_t0 := 0.0
	var last_goal_t := -1.0
	var last_goal_clock := 0.0
	var due := []                 # restarts to judge: [time due, team]
	var first := {}               # the restart's first holder: {who, team, t (the touch), z0 (the ball's), safe (its
	                              # shield's end: the touch + Match.inv_time), hit_in, hit_after}
	var goals_by := [0, 0]
	var lineup_t := 0.0

	func _possess(t: int, at: float) -> void:
		if t == p_team:
			return
		if p_team >= 0:
			pace.poss.append(at - p_t0)
		p_team = t
		p_t0 = at

	func _restart(t: int, at: float) -> void:
		due.append([at + 5.0, t, goals_by[t], m.ball.pos.z, pressing])
		if m.ball.holder != null:
			_first_hold(m.ball.holder, at)

	## The restart's first holder: watched for hits through its shield and the 2 s after (the inbound's; the others the
	## same second, inv_time, after the touch).
	func _first_hold(a: Athlete, at: float) -> void:
		_first_done()
		first = {"who": a.id, "t": at, "safe": at + m.inv_time, "hit_in": 0.0, "hit_after": 0.0, "press": pressing}

	func _first_done() -> void:
		if first.is_empty():
			return
		pace.hit_in.append(first.hit_in)
		pace.hit_after.append(first.hit_after)
		if int(first.get("press", -1)) >= 0:
			pace["hit_press" if int(first.press) == 1 else "hit_back"].append(first.hit_after)
		first = {}

	func finish() -> void:
		_first_done()
		if p_team >= 0:
			pace.poss.append(m.time - p_t0)
		p_team = -1

	func _init(match_ref: Match) -> void:
		m = match_ref
		for a in m.athletes:
			per[a.id] = {"shot_list": []}

	func _add(id: int, key: String, n: float = 1.0) -> void:
		if id < 0 or not per.has(id):
			return
		per[id][key] = per[id].get(key, 0.0) + n

	func tick(dt: float) -> void:
		while not due.is_empty() and m.time >= float(due[0][0]):
			var d: Array = due.pop_front()
			pace.kept.append(1.0 if p_team == int(d[1]) or goals_by[int(d[1])] > int(d[2]) else 0.0)
			if int(d[4]) >= 0:
				pace["kept_press" if int(d[4]) == 1 else "kept_back"].append(pace.kept[-1])
			if goals_by[int(d[1])] == int(d[2]) and m.phase == Match.Phase.PLAY:
				var s := Match.attack_side(int(d[1]))
				pace.gain5.append((m.ball.pos.z - float(d[3])) * s)
				pace.from5.append(float(d[3]) * s)
				pace.up5.append(m.ball.pos.z * s)
		if not first.is_empty() and m.time > float(first.safe) + 2.0:
			_first_done()
		if m.phase != Match.Phase.PLAY:
			poss_team = -1
		if m.phase == Match.Phase.PLAY:
			play_s += dt
		if m.phase == Match.Phase.PLAY and m.ball.holder != null:
			_add(m.ball.holder.id, "ball_s", dt)
			var ht := m.ball.holder.team
			if ht != poss_team:
				possessions += 1.0
				if poss_team >= 0:
					turnovers += 1.0
				poss_team = ht
				poss_since = m.time
			var settled := m.time - poss_since >= SETTLED
			for a in m.athletes:
				var side := Match.attack_side(a.team)
				var hole := Arena.hole_center(side if a.team == ht else -side)
				var hd := Vector2(a.pos.x - hole.x, a.pos.z - hole.z).length()
				var pre := "att_" if a.team == ht else "def_"
				_add(a.id, pre + "s", dt)
				_add(a.id, pre + "hd", hd * dt)
				if hd < PAINT_R:
					_add(a.id, pre + "paint_s", dt)
				# Set play: the carrier within SET_R of the hole in play (the half court, not the run up the floor).
				var chd := Vector2(m.ball.holder.pos.x - hole.x, m.ball.holder.pos.z - hole.z).length()
				if chd < SET_R:
					_add(a.id, pre + "set_s", dt)
					_add(a.id, pre + "set_hd", hd * dt)
					if settled:
						_add(a.id, pre + "late_s", dt)
						_add(a.id, pre + "late_hd", hd * dt)

	func _grabbed(e: Dictionary) -> void:
		if tip_open:
			tip_open = false
			var a: Athlete = m.athletes[e.who]
			tip = {"team": a.team, "role": a.role, "who": a.id, "t": e.t - tip_drop_t,
					"how": "after_bounce" if tip_bounced else e.type}
			_add(a.id, "tip_won")

	func event(e: Dictionary) -> void:
		if not first.is_empty() and e.type in ["hit", "strip", "bump", "steal", "sack", "pancake", "lead_block"] \
				and int(e.get("on", -1)) == int(first.who):
			if e.t < float(first.safe):
				first.hit_in = 1.0
			elif e.t <= float(first.safe) + 2.0:
				first.hit_after = 1.0
		match e.type:
			"pickup", "catch", "intercept", "block", "steal", "give":
				_possess(m.athletes[e.who].team, e.t)
			"goal":
				pressing = -1
				goals_by[e.team] += 1
				if p_team >= 0:
					pace.poss.append(e.t - p_t0)
				p_team = -1
				if last_goal_t >= 0.0:
					pace.gap.append(e.t - last_goal_t)
					pace.play_gap.append(last_goal_clock - m.clock if not m.overtime else e.t - last_goal_t)
				last_goal_t = e.t
				last_goal_clock = m.clock
			"play":
				# The old restart: the team that let it in has it in hand as play starts.
				if m.ball.holder != null and m.restart == "classic":
					_possess(m.ball.holder.team, e.t)
					_restart(m.ball.holder.team, e.t)
			"chute_open":
				var bk := Bot.book(m)
				if bk.has("inbound"):
					pace.press.append(1.0 if bk.inbound.press else 0.0)
					pressing = 1 if bk.inbound.press else 0
			"inbound":
				# The inbound: the team that let it in picks it up out of the chute.
				pace.pick_s.append(e.secs)
				_restart(e.team, e.t)
			"chute_loose":
				_restart(e.team, e.t)
			"kick_lineup":
				lineup_t = e.t
			"kick":
				pace.kick_wait.append(e.t - lineup_t)
				if e.auto:
					pace.auto.append(1)
			"kick_touch":
				if not e.onside:
					_restart(e.team, e.t)
				if e.how == "touchback":
					_possess(e.team, e.t)
			"return_end":
				pace.ret_why.append(e.why)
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
				if e.kind != "own":
					_add(e.by, "points", e.points)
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
				_add(e.who, e.type + ("es" if e.type == "dash" else "s"))
			"ability":
				_add(e.who, "abilities")
			"hit":
				var src := "slam" if e.get("slam", false) else ("truck" if e.get("truck", false) else "tackle")
				if e.get("swat", false):
					_add(e.by, "swats")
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
