class_name Drill
extends RefCounted
## Practice drills (scripts/sandbox.gd runs one; pick one on practice setup, in the pause menu or with V): the
## person's own robot against a set-up rep that starts over by itself, each rep judged in a word.
##
## ALLEY-OOP ("oop"), two sides (T / R3 switches):
##   you throw   you hold the ball at the top of the key; a bot Vector (the jetter) waits on a wing. Call LOB (1 /
##               d-pad up) or wait AUTO_CUT s and it goes by itself: it cuts at the rim and takes off (the called
##               play, Bot "people's calls"). Your throw, aimed anywhere but the hole, is the play's lob: it leads him
##               to where he'll be. He catches it up there and dunks.
##   you finish  a bot Relay holds the ball at the top of the key. Call LOB ("lob it to me"), run at the rim, jump or
##               JET; he lobs it to where you'll be; catch it up there and dunk (Q / LT, or locked in on the way).
##   B / d-pad down puts a Sentinel at the rim to swat (the harder level). A rep ends OOP! (+3) or says why not:
##   TOO EARLY, TOO LATE, TOO SHORT, SWATTED, NO DUNK, ON THE GROUND, NO LOB, SHOT. Tally: oops / reps per side.
## BLOCK ("block"): you defend your own hole from 7 m out; teal bots attack it, one attempt at a time, a round of
##   ROUND: the big man (the Sentinel inside), a shot (the Relay), a dunk (the Vector), an alley-oop (the Relay lobs to the
##   Vector), round and round. Whatever stops a score counts (Match's own rules: a swat or a hard hit on a dunker, a
##   tackle that knocks it loose, a strip, a steal, a block or a pick-off, a sack, a contested miss, running them out of
##   time); a score says how it went in. Every STOPS_PER_LEVEL stops the level goes up: more attackers, better bots.
##   T / R3 starts a new round.
## The bots are the game's own (Bot): the drill only places them, holds them still between reps and makes the calls a
## person would. Results and changes go to the play log as sandbox lines (Sandbox._log): {do: "drill", drill, side,
## rim} and {do: "result", what: "oop" / "block", word, ...}.

const PICKS := ["free", "oop_throw", "oop_finish", "block"]   # practice setup's / the pause menu's Drill row
const REP_GAP := 2.2            # s after a rep is judged before the next starts (its word showing)
const ROUND_GAP := 4.5          # ... and after a block round's last attempt
const AUTO_CUT := 3.0           # s: you throw: the cutter goes by himself this long into the rep
const REP_MAX := 10.0           # s: a rep that's been going this long since the call is judged
const THROW_R := 13.0           # m from the hole: the thrower (you, or the bot passer) at the top of the key
const CUT_R := 18.0             # the cutter's wing (you throw)
const CUT_ANG := 0.42           # rad round the hole (Bot._round_hole); the wings swap every rep
const FINISH_R := 19.0          # your wing (you finish)
const FINISH_ANG := 0.35
const RIM_R := 4.0              # the rim defender's spot, up his mound
const LIP_WAIT := 1.6           # s: a catch on the lip gets this long to go up and dunk
const ROUND := 10               # attempts in a block round
const ATTEMPT_MAX := 12.0       # s: an attempt that hasn't scored by now is held up (a stop)
const GUARD_R := 7.0            # m out from your hole where you start
const START_R := 25.0           # the attack starts this far out
const LEVEL_MAX := 4
const STOPS_PER_LEVEL := 2
const LEVEL_SKILL := [0.5, 0.7, 0.85, 1.0]
const WAVES := ["drive", "shot", "dunk", "oop"]
const WAVE_BALL := {"drive": "crusher", "shot": "hopper", "dunk": "dasher", "oop": "hopper"}
# Who joins the ball carrier at each level (by role), in order: level 2 adds the first, 4 the second.
const WAVE_HELP := {"drive": ["hopper", "dasher"], "shot": ["dasher", "crusher"], "dunk": ["hopper", "crusher"],
		"oop": ["dasher", "crusher"]}
const GOOD := Color(0.4, 1.0, 0.45)
const BAD := Color(1.0, 0.5, 0.35)
const SWAT_C := Color(0.78, 0.6, 1.0)
const GOLD := Color(1.0, 0.85, 0.3)
const GUIDE_LOOK := 0.1         # s: the guides' lob and paths are worked out again this often

var m: Match
var me: Athlete
var host: Object = null         # Sandbox (or null in tests): drill_say, drill_log, drill_toast, drill_view, bench_at
var bots := {}                  # athlete id -> its Bot (the game's)
var kind := "oop"               # "oop" / "block"
var side := "throw"             # oop: "throw" (you throw) / "finish" (you finish)
var rim := false                # oop: a Sentinel at the rim
var tally := {}                 # oop: {throw: {reps, oops}, finish: {...}, streak, best, words}; block: see _block_tally
var rep := {}                   # the rep (or attempt) going on
var word := ""                  # the last word shown
var partner: Athlete = null     # oop: the bot in it with you (the cutter / the passer)
var guard: Athlete = null       # oop: the rim defender (rim on)
var attackers: Array[Athlete] = []   # block: this attempt's

var _gap := -1.0                # s to the next rep (counting down while a word shows)
var _roles := {}                # athlete id -> its role before the drill changed it
var _bot_was := {}              # athlete id -> [skill, playbook] before the drill changed them
var _flip := 1.0                # the wings swap every rep
var _calc: Bot                  # a bot to work lobs out with (Bot._cut_lob)
var _guide := {}
var _guide_t := -INF


## The pick (PICKS' index) -> [kind, side]; 0 is free practice ([]).
static func pick_of(i: int) -> Array:
	match PICKS[clampi(i, 0, PICKS.size() - 1)]:
		"oop_throw":
			return ["oop", "throw"]
		"oop_finish":
			return ["oop", "finish"]
		"block":
			return ["block", ""]
	return []


## The PICKS index of a drill and side.
static func index_of(k: String, s: String) -> int:
	if k == "oop":
		return 2 if s == "finish" else 1
	return 3 if k == "block" else 0


## The pick named on the command line (--drill=oop|oop_throw|oop_finish|block): its PICKS index (0: none).
static func index_named(n: String) -> int:
	if n == "oop":
		return 1
	return maxi(PICKS.find(n), 0)


func _init(match_ref: Match, person: Athlete, bot_map: Dictionary, host_ref: Object = null) -> void:
	m = match_ref
	me = person
	bots = bot_map
	host = host_ref
	_calc = Bot.new(me, m, 1.0, 0)
	tally = {"throw": {"reps": 0, "oops": 0}, "finish": {"reps": 0, "oops": 0}, "streak": 0, "best": 0, "words": {}}
	_block_tally()


func _block_tally() -> void:
	tally["round"] = int(tally.get("round", 0)) + 1
	tally["tries"] = 0
	tally["stops"] = 0
	tally["level"] = 1
	tally["b_streak"] = 0
	tally["b_best"] = int(tally.get("b_best", 0))
	if not tally.has("rounds"):
		tally["rounds"] = []
	if not tally.has("total"):
		tally["total"] = {"tries": 0, "stops": 0}


## Starts (or switches to) a drill: k "oop" / "block", s the oop side.
func start(k: String, s: String = "throw") -> void:
	kind = k
	if s != "":
		side = s
	_cast()
	_log({"do": "drill", "drill": kind, "side": side if kind == "oop" else "", "rim": rim})
	_next(true)


## Ends the drill: the robots and bots as they were.
func stop() -> void:
	_clear_plays()
	for id in _roles:
		var a := m.athletes[id]
		if a.role != _roles[id]:
			a.set_role(_roles[id])
			_view(a.id)
	_roles.clear()
	for id in _bot_was:
		if bots.has(id):
			var b: Bot = bots[id]
			b.skill = _bot_was[id][0]
			b.playbook = _bot_was[id][1]
	_bot_was.clear()
	_gap = -1.0
	rep = {}


func set_side(s: String) -> void:
	side = s
	_cast()
	_log({"do": "drill", "drill": kind, "side": side, "rim": rim})
	_next(true)


func set_rim(on: bool) -> void:
	rim = on
	_cast()
	_log({"do": "drill", "drill": kind, "side": side, "rim": rim})
	_next(true)


## The rep over again (R / Back, a new robot): oop: a fresh rep; block: the same attempt again, not counted.
func restart(why: String = "key") -> void:
	if kind == "oop":
		_cast()
	_log({"do": "rep", "why": why})
	_begin_rep()


## A new block round (T / R3).
func new_round() -> void:
	if kind != "block":
		return
	_block_tally()
	_say("NEW ROUND", "%d attempts: stop as many as you can" % ROUND, GOLD, 1.6)
	_log({"do": "round", "round": tally.round})
	_begin_rep()


## Whether a's bot plays this tick (the rest stand still where the drill put them).
func runs(a: Athlete) -> bool:
	if a == me:
		return false
	if kind == "oop":
		return a == partner or (rim and a == guard)
	return a in attackers


## Which of the person's call keys count here: only LOB, in the alley-oop drill, while the rep waits for one.
func call_ok(call: String) -> bool:
	return kind == "oop" and call == "lob" and _gap < 0.0 and not rep.is_empty() and rep.state == "wait" \
			and not rep.get("sent", false) and Bot.book(m).play[me.team].is_empty()


# --- every tick ---

## After the bots' intents, before Match.step: hold whoever waits, make the drill's own calls.
func before_step(dt: float) -> void:
	if not call_ok(me.intent.call):
		me.intent.call = ""
	elif me.intent.call != "":
		rep.sent = true   # (one call a rep: a second before it's answered would start it over)
	if _gap >= 0.0:
		_gap -= dt
		_hold_all()
		if m.phase == Match.Phase.GOAL:
			m.phase_t = maxf(m.phase_t, 0.5)   # (no kickoff: the next rep starts from its own spots)
		if _gap < 0.0:
			_next(false)
		return
	if rep.is_empty():
		return
	rep.t += dt
	if kind == "oop":
		_oop_before()
	else:
		_block_before()
	for a in m.athletes:
		if a != me and not runs(a):
			_hold(a)


## One sim event.
func on_event(e: Dictionary) -> void:
	if rep.is_empty() or _gap >= 0.0:
		return
	if kind == "oop":
		_oop_event(e)
	else:
		_block_event(e)


## After Match.step: follow the rep and judge it once it's over.
func after_step(dt: float) -> void:
	if rep.is_empty() or _gap >= 0.0:
		return
	if kind == "oop":
		_oop_after(dt)
	else:
		_block_after(dt)


# --- the cast and the reps ---

## Picks who's in it: the oop's bot (a Vector to cut, a Relay to pass) and the rim defender.
func _cast() -> void:
	partner = null
	guard = null
	attackers.clear()
	for id in _roles:
		var r := m.athletes[id]
		if r.role != _roles[id]:
			r.set_role(_roles[id])
			_view(r.id)
	_roles.clear()
	var mates: Array[Athlete] = []
	for a in m.athletes:
		if a.team == me.team and a != me:
			mates.append(a)
	if kind == "oop":
		if side == "throw":
			for a in mates:
				if a.role == "dasher":
					partner = a
			if partner == null:
				partner = mates[mates.size() - 1]
				_set_role(partner, "dasher")   # the cutter is a jetter (the Vector)
		else:
			for a in mates:
				if a.role == "hopper" and partner == null:
					partner = a
			if partner == null:
				partner = mates[0] if mates[0].role != "crusher" or mates.size() < 2 else mates[1]
		_tune(partner, 1.0, false)
		for a in m.athletes:
			if a.team != me.team and a.role == "crusher":
				guard = a
		if guard != null:
			_tune(guard, 0.8, false)


func _set_role(a: Athlete, role: String) -> void:
	if not _roles.has(a.id):
		_roles[a.id] = a.role
	a.set_role(role)
	_view(a.id)


## A bot's skill and whether it calls its own plays, kept to put back afterwards.
func _tune(a: Athlete, skill: float, playbook: bool) -> void:
	if not bots.has(a.id):
		return
	var b: Bot = bots[a.id]
	if not _bot_was.has(a.id):
		_bot_was[a.id] = [b.skill, b.playbook]
	b.skill = skill
	b.playbook = playbook


## The next rep (or the first: fresh).
func _next(fresh: bool) -> void:
	if kind == "block" and not fresh and int(tally.tries) >= ROUND:
		tally.rounds.append({"round": tally.round, "stops": tally.stops, "tries": tally.tries})
		_block_tally()
	_begin_rep()


func _begin_rep() -> void:
	_gap = -1.0
	_guide_t = -INF
	_clear_plays()
	if kind == "oop":
		_oop_rep()
	else:
		_block_rep()


func _clear_plays() -> void:
	var bk := Bot.book(m)
	for t in 2:
		bk.play[t] = {}
		bk.last[t] = {}
		bk.next[t] = 0.0
	for a in m.athletes:
		bk.seen[a.id] = a.play_calls


## Puts a at p facing the hole at `face_side` (or away from it: out), fresh for a rep.
func _put(a: Athlete, p: Vector3, face: Vector3) -> void:
	a.spawn(p.x, p.z, face)
	a.intent.clear()
	a.ability_cd = 0.0
	a.ability_t = 0.0
	a.jet_used = false
	a.dunk_lock = -1.0
	a.call_t = 0.0
	if bots.has(a.id):
		var b: Bot = bots[a.id]
		b.going_for_dunk = false
		b.jet_at = 0.0
		b.hold_t = 0.0
		b.think_t = 0.2


## Everyone not in the rep off to the far deck, out of play (Athlete.benched: never a directional pass's mark); the
## ones in it in play.
func _bench_all(keep: Array) -> void:
	var k := 0
	for a in m.athletes:
		a.benched = false
		if a == me or a in keep:
			continue
		var at := _bench_at(k)
		k += 1
		_put(a, Vector3(at.x, 0, at.y), Vector3(0, 0, -signf(at.y)))
		a.grab_cd = 0.5
		a.benched = true


## Robot k's bench spot: along the far end glass away from the play (the block drill's attack is at your own end).
func _bench_at(k: int) -> Vector2:
	var at := Vector2([-18.0, -14.0, 10.0, 14.0, 18.0][k % 5], -Match.attack_side(me.team) * (Arena.BACK_Z - 1.0))
	if host != null and host.has_method("bench_at"):
		at = host.bench_at(k)
	return Vector2(at.x, -at.y) if kind == "block" else at


## Stands a held robot still (walks it back if it got knocked off its spot).
func _hold(a: Athlete) -> void:
	a.intent.clear()
	var home: Vector3 = rep.get("homes", {}).get(a.id, a.pos)
	if a.state != Athlete.State.RUN or not a.grounded:
		return
	var to := Vector3(home.x - a.pos.x, 0, home.z - a.pos.z)
	var d := to.length()
	if d > 0.4:
		a.intent.move = to / d * clampf(d / 1.5, 0.3, 1.0)
	if not a.has_ball:
		a.grab_cd = maxf(a.grab_cd, 0.1 if a in attackers or a == partner or a == guard else 0.5)


func _hold_all() -> void:
	for a in m.athletes:
		if a != me:
			_hold(a)


## The rep's judged: the word, the tally, the log, and the next one after the gap.
func _result(w: String, detail: String, made: bool, color: Color, extra: Dictionary = {}) -> void:
	if rep.get("done", false):
		return
	rep.done = true
	var res := {"do": "result", "what": kind, "word": w, "detail": detail, "made": made, "role": me.role,
			"secs": snappedf(float(rep.get("t", 0.0)), 0.01)}
	if kind == "oop":
		var s: Dictionary = tally[side]
		s.reps += 1
		if made:
			s.oops += 1
		res["side"] = side
		res["rim"] = rim
		res["partner"] = partner.role if partner != null else ""
		tally.streak = int(tally.streak) + 1 if made else 0
		tally.best = maxi(int(tally.best), int(tally.streak))
	else:
		tally.tries += 1
		tally.total.tries += 1
		if made:
			tally.stops += 1
			tally.total.stops += 1
		tally.b_streak = int(tally.b_streak) + 1 if made else 0
		tally.b_best = maxi(int(tally.b_best), int(tally.b_streak))
		res["wave"] = rep.wave
		res["level"] = tally.level
		res["attackers"] = rep.who
		var lv := clampi(1 + int(tally.stops) / STOPS_PER_LEVEL, 1, LEVEL_MAX)
		if lv != int(tally.level):
			tally.level = lv
			_toast("LEVEL %d: %s" % [lv, level_text(lv).to_upper()])
			_log({"do": "level", "level": lv})
	tally.words[w] = int(tally.words.get(w, 0)) + 1
	res.merge(extra)
	_log(res)
	_say(w, detail, color, REP_GAP + 0.4)
	_gap = REP_GAP
	if kind == "block" and int(tally.tries) >= ROUND:
		_gap = ROUND_GAP
		var line := "Round %d: you stopped %d of %d   (best streak %d)" % [tally.round, tally.stops, tally.tries,
				tally.b_best]
		_say(w, detail + "\n" + line, color, ROUND_GAP + 0.3)
		_log({"do": "round_end", "round": tally.round, "stops": tally.stops, "tries": tally.tries})


# --- alley-oop ---

func _oop_rep() -> void:
	var s := Match.attack_side(me.team)
	_flip = -_flip
	var c := Arena.hole_center(s)
	var face := Vector3(0, 0, s)
	var keep: Array = [partner]
	if rim and guard != null:
		keep.append(guard)
	_bench_all(keep)
	var homes := {}
	var top := Bot._round_hole(s, -0.15 * _flip, THROW_R)
	if side == "throw":
		_put(me, top, face)
		var w := Bot._round_hole(s, CUT_ANG * _flip, CUT_R)
		_put(partner, w, (c - w).normalized())
		homes[partner.id] = w
		m.give_ball(me)
	else:
		var mine := Bot._round_hole(s, FINISH_ANG * _flip, FINISH_R)
		_put(me, mine, (c - mine).normalized())
		_put(partner, top, face)
		homes[partner.id] = top
		m.give_ball(partner)
	if rim and guard != null:
		var g := Bot._round_hole(s, 0.0, RIM_R)
		_put(guard, g, -face)
		homes[guard.id] = g
	var pc = _cam()
	if pc != null:
		pc.reset_behind(me)
	rep = {"state": "wait", "t": 0.0, "homes": homes, "thrown": false, "caught": false, "air": false, "up_t": -1.0,
			"down_t": -1.0, "catch_t": -1.0, "near": INF, "snap": {}, "auto": false, "lob": false, "play": false,
			"at": Vector3.INF, "done": false}
	_log({"do": "rep", "why": "start", "side": side, "rim": rim, "partner": partner.role})
	if side == "throw":
		_say("YOU THROW", "Call LOB (1 / d-pad up) or he cuts in %d s. Throw at him as he goes up." % roundi(AUTO_CUT),
				GOLD, 2.0)
	else:
		_say("YOU FINISH", "Call LOB (1 / d-pad up), run at the rim, jump or jet: catch it up there and dunk (Q / LT).",
				GOLD, 2.4)


## The one who catches and dunks: the bot cutter, or you.
func _finisher() -> Athlete:
	return partner if side == "throw" else me


func _thrower() -> Athlete:
	return me if side == "throw" else partner


func _oop_before() -> void:
	var p: Dictionary = Bot.book(m).play[me.team]
	if rep.state == "wait" and p.is_empty():
		_hold(partner)   # (till the call's answered: the cutter on his wing, the passer at the top)
		if side == "throw" and rep.t >= AUTO_CUT and me.has_ball and me.intent.call == "":
			me.intent.call = "lob"   # he goes by himself: the drill calls it for you
			rep.auto = true
			rep.sent = true


func _oop_event(e: Dictionary) -> void:
	var f := _finisher()
	var th := _thrower()
	match String(e.type):
		"call_start":
			if int(e.team) == me.team and rep.state == "wait":
				rep.state = "on"
				rep.call_t = m.time
				_log({"do": "call", "auto": rep.auto, "play": e.play, "partner": int(e.partner), "bots": e.bots})
		"call_end":
			if int(e.team) != me.team or rep.thrown or rep.caught or e.why == "called":
				return
			if e.why == "nobody":
				_result("NO CUTTER", "nobody to run it", false, BAD)
			elif side == "throw":
				if rep.up_t >= 0.0:
					_result("TOO LATE", "he came down before you threw: throw as he takes off", false, BAD)
				else:
					_result("TOO LATE", "no throw: let it go as he takes off", false, BAD)
			else:
				_result("NO LOB", "get inside 15 m running hard at the rim, or go up: then he lobs it", false, BAD)
		"shot":
			if int(e.who) == th.id and side == "throw":
				rep.thrown = true
				_result("SHOT", "the crosshair was on the hole: aim off it (at him) and the throw is the lob", false, BAD)
		"pass":
			if int(e.who) != th.id:
				return
			rep.thrown = true
			rep.throw_t = m.time
			rep.lob = e.get("lob", false)
			rep.play = e.get("play", false) or side == "finish"
			rep.from = th.throw_point()
			rep.f_up = not f.grounded
			if th.intent.pass_time > 0.0:
				rep.at = th.intent.pass_at
				rep.due = m.time + th.intent.pass_time
			rep.state = "flying"
			_log({"do": "throw", "lob": rep.lob, "play": rep.play, "up": rep.f_up, "to": int(e.get("to", -1)),
					"at": rep.at if rep.at != Vector3.INF else Vector3.ZERO})
		"catch", "pickup", "intercept", "block":
			var who := m.athletes[int(e.who)]
			if who == f:
				rep.caught = true
				rep.air = not f.grounded
				rep.catch_t = m.time
				var hd := Bot._hole_d(f.pos, Match.attack_side(me.team))
				if not rep.air and hd > Match.DUNK_REACH:
					_ground_catch()
			elif who.team != me.team:
				_result("SWATTED", "picked off by %s" % _the(who), false, SWAT_C, {"by": who.role})
			elif who == th and rep.thrown:
				_result("NO CATCH", "it came back to the passer", false, BAD)
		"jump_ball":
			if int(e.get("by", -1)) == th.id and (e.tipped or e.won == "def"):
				_result("SWATTED", "tipped away at the rim" if e.tipped else "won in the air by the defender", false,
						SWAT_C)
		"hit":
			if int(e.on) == f.id and (e.get("stuffed", false) or e.get("swat", false) or (e.get("fumble", false)
					and rep.caught)):
				_result("SWATTED", "%s by %s" % ["dunk swatted" if e.get("swat", false) else "knocked loose",
						_the(m.athletes[int(e.by)])], false, SWAT_C)
		"steal", "strip":
			var on := int(e.get("on", -1))
			if on == f.id:
				_result("SWATTED", "the ball taken by %s" % _the(m.athletes[int(e.get("who", e.get("by", 0)))]), false,
						SWAT_C)
		"dunk_start":
			if int(e.who) == f.id:
				rep.dunking = true
		"goal":
			if int(e.team) == me.team and e.kind == "dunk" and int(e.by) == f.id:
				var how := "caught in the air" if rep.air else "caught on the lip"
				_result("OOP!", "+%d   %s and dunked" % [int(e.points), how], true, GOOD,
						{"air": rep.air, "jet": f.jet_used})
			elif int(e.team) == me.team:
				_result("NOT AN OOP", "it went in, but not off the lob and a dunk", false, GOLD)
			else:
				_result("SWATTED", "the other team scored", false, SWAT_C)


func _ground_catch() -> void:
	if side == "throw":
		if rep.up_t < 0.0:
			_result("TOO EARLY", "caught on the ground before he went up: call LOB and throw as he takes off", false,
					BAD)
		else:
			_result("TOO LATE", "he'd come down already: throw as he takes off", false, BAD)
	else:
		if rep.up_t < 0.0:
			_result("ON THE GROUND", "you caught it standing: go up for it (Space / A, then F / Y to jet)", false, BAD)
		else:
			_result("TOO EARLY", "you'd come down already: go up later, as the lob drops", false, BAD)


func _oop_after(_dt: float) -> void:
	var f := _finisher()
	var s := Match.attack_side(me.team)
	if not f.grounded and rep.up_t < 0.0 and rep.state != "wait":
		rep.up_t = m.time
	if f.grounded and rep.up_t >= 0.0 and rep.down_t < 0.0 and f.state == Athlete.State.RUN:
		rep.down_t = m.time
	var b := m.ball
	if rep.state == "flying" and b.holder == null:
		var d := b.pos.distance_to(f.center())
		if d < float(rep.near):
			rep.near = d
			rep.snap = {"t": m.time, "f": f.center(), "ball": b.pos, "up": rep.up_t >= 0.0, "landed": rep.down_t >= 0.0,
					"air": not f.grounded, "f_hd": Bot._hole_d(f.pos, s), "b_hd": Bot._hole_d(b.pos, s)}
	if rep.caught and not rep.done:
		if f.has_ball and f.grounded and f.state == Athlete.State.RUN and m.time - float(rep.catch_t) > 0.15:
			var lip: bool = not rep.air and Bot._hole_d(f.pos, s) <= Match.DUNK_REACH
			if not lip or m.time - float(rep.catch_t) > LIP_WAIT:
				if side == "throw":
					_result("TOO LATE", "caught coming down, too low to dunk: throw as he takes off", false, BAD)
				else:
					_result("NO DUNK", "caught it, but no dunk: press Q / LT up there by the rim", false, GOLD)
		elif not f.has_ball and b.holder == null and not rep.get("dunking", false):
			_result("DROPPED", "it came loose", false, BAD)
	elif rep.thrown and not rep.caught and b.holder == null and b.kind == "":
		_missed()
	elif rep.thrown and not rep.caught and b.holder != null and b.holder.team == me.team and b.holder != f:
		_result("NO CATCH", "it went to the wrong robot", false, BAD)
	if not rep.done and rep.state != "wait" and m.time - float(rep.get("call_t", m.time)) > REP_MAX:
		_result("TOO LATE", "the play ran out", false, BAD)


## The lob came down without anyone catching it: why, from where it passed nearest the finisher.
func _missed() -> void:
	var sn: Dictionary = rep.snap
	if sn.is_empty():
		_result("MISSED", "", false, BAD)
		return
	var far := "%.1f m off" % float(rep.near)
	if side == "throw":
		if not rep.play:
			_result("TOO EARLY", "no play on yet: call LOB (or wait for the cut), then throw (%s)" % far, false, BAD)
			return
		var from: Vector3 = rep.from
		var to_f := Vector3(sn.f.x - from.x, 0, sn.f.z - from.z)
		var down := m.ball.pos
		var along := Vector3(down.x - from.x, 0, down.z - from.z).dot(to_f.normalized())
		if along < to_f.length() - 2.0 and (sn.ball as Vector3).y < (sn.f as Vector3).y:
			_result("TOO SHORT", "it came down %.1f m short of him: closer, or a stronger arm" % (to_f.length() - along),
					false, BAD)
		elif not sn.up:
			_result("TOO EARLY", "it got there before he went up (%s)" % far, false, BAD)
		elif sn.landed or float(sn.b_hd) > float(sn.f_hd) + 0.5:
			_result("TOO LATE", "he was past it (%s): throw as he takes off" % far, false, BAD)
		else:
			_result("TOO EARLY", "it went ahead of him (%s)" % far, false, BAD)
	else:
		if sn.landed:
			_result("TOO EARLY", "you came down before it got there (%s): go up later" % far, false, BAD)
		elif not sn.up:
			_result("TOO LATE", "you were still on the ground (%s): go up as it comes" % far, false, BAD)
		elif float(sn.b_hd) < float(sn.f_hd) - 0.5:
			_result("TOO LATE", "it got to the rim before you (%s)" % far, false, BAD)
		else:
			_result("TOO EARLY", "you got ahead of it (%s)" % far, false, BAD)


# --- block ---

func _block_rep() -> void:
	var s := Match.attack_side(me.team)
	var d := -s                       # the hole you defend
	var hole := Arena.hole_center(d)
	var wave: String = WAVES[int(tally.tries) % WAVES.size()]
	var lv := int(tally.level)
	attackers.clear()
	var by_role := {}
	for a in m.athletes:
		if a.team != me.team:
			by_role[a.role] = a
	var carrier: Athlete = by_role.get(WAVE_BALL[wave])
	if carrier == null:
		carrier = by_role.values()[0]
	attackers.append(carrier)
	var help: Array = WAVE_HELP[wave]
	var n_help := (1 if lv >= 2 or wave == "oop" else 0) + (1 if lv >= 4 else 0)
	for i in n_help:
		var h: Athlete = by_role.get(help[i])
		if h != null and not h in attackers:
			attackers.append(h)
	_bench_all(attackers)
	_flip = -_flip
	var homes := {}
	_put(me, Bot._round_hole(d, 0.0, GUARD_R), Vector3(0, 0, -d))
	for i in attackers.size():
		var a := attackers[i]
		var ang: float = [0.0, 0.55, -0.55][i] * _flip + (0.15 * _flip if i == 0 else 0.0)
		var p := Bot._round_hole(d, ang, START_R + (0.0 if i == 0 else -4.0))
		_put(a, p, (hole - p).normalized())
		_tune(a, LEVEL_SKILL[lv - 1], wave != "oop")
		homes[a.id] = p
		if wave == "dunk" and i == 0 and bots.has(a.id):
			var b: Bot = bots[a.id]
			b.going_for_dunk = true   # (the dunker's set on taking it to the rim: the long JET dunk, or off the lip)
			b.jet_from = lerpf(8.5, 10.5, b.skill)
	m.give_ball(carrier)
	var pc = _cam()
	if pc != null:
		pc.reset_behind(me)
	var who := []
	for a in attackers:
		who.append(a.role)
	rep = {"t": 0.0, "wave": wave, "who": who, "homes": homes, "shot": {}, "oop": wave == "oop", "called": false,
			"loose_t": 0.0, "done": false}
	_log({"do": "attempt", "n": int(tally.tries) + 1, "wave": wave, "level": lv, "attackers": who})
	_say("%d / %d  %s" % [int(tally.tries) + 1, ROUND, wave_word(wave)], "Level %d: %s" % [lv, level_text(lv)], GOLD,
			1.4)


static func wave_word(w: String) -> String:
	return {"drive": "BIG MAN", "shot": "SHOOTER", "dunk": "DUNKER", "oop": "ALLEY-OOP"}.get(w, w.to_upper())


static func level_text(lv: int) -> String:
	return ["one at a time", "two on one", "two on one, sharper", "three on one"][clampi(lv, 1, LEVEL_MAX) - 1]


func _block_before() -> void:
	# The alley-oop: the carrier calls LOB as a person would (Bot "people's calls" with a bot on the ball: it lobs to
	# the cutter as it reaches the rim).
	if rep.oop and not rep.called and rep.t > 0.1 and attackers.size() >= 2:
		var h := m.ball.holder
		if h != null and h in attackers:
			h.intent.call = "lob"
			rep.called = true


func _block_event(e: Dictionary) -> void:
	var t := String(e.type)
	var mine := int(e.get("who", e.get("by", -1))) == me.id
	match t:
		"goal":
			if int(e.team) != me.team:
				var by := m.athletes[int(e.by)] if int(e.by) >= 0 else null
				var how := "a dunk" if e.kind == "dunk" else "a throw"
				if rep.get("lob", false) and e.kind == "dunk":
					how = "an alley-oop dunk"
				var tip := _tip(String(e.kind), by)
				_result("SCORED", "%s by %s: %s" % [how, _the(by) if by != null else "them", tip], false, BAD,
						{"kind": e.kind})
			else:
				_result("STOPPED", "and you scored at the other end", true, GOOD)
		"shot":
			var a := m.athletes[int(e.who)]
			if a in attackers:
				var k := m.contest(a)
				rep.shot = {"by": a.id, "contested": k > 1.01, "dist": float(e.get("dist", 0.0)),
						"me_d": a.center().distance_to(me.center()), "t": m.time}
		"pass":
			if e.get("lob", false):
				rep.lob = true
		"hit":
			if int(e.by) == me.id:
				if e.get("swat", false):
					_result("SWAT!", "the dunk swatted out of the air", true, SWAT_C, {"how": "swat"})
				elif e.get("stuffed", false):
					_result("STUFFED!", "the dunker flattened mid-dunk", true, GOOD, {"how": "stuffed"})
				elif e.get("fumble", false):
					_result("HIT!", "flattened: the ball's loose", true, GOOD, {"how": "hit"})
		"steal":
			if mine:
				_result("STUFFED!" if e.get("stuffed", false) else "STEAL!", "swiped clean", true, GOOD, {"how": "steal"})
		"strip":
			if int(e.by) == me.id:
				_result("STRIP!", "shouldered loose", true, GOOD, {"how": "strip"})
		"sack":
			if int(e.by) == me.id:
				_result("SACK!", "caught winding up", true, GOOD, {"how": "sack"})
		"block":
			if mine:
				_result("BLOCKED!", "the shot taken out of the air", true, SWAT_C, {"how": "block"})
		"intercept":
			if mine:
				_result("PICKED OFF!", "the pass is yours", true, GOOD, {"how": "intercept"})
		"jump_ball":
			if int(e.who) == me.id:
				_result("JUMP BALL!", "won in the air", true, GOOD, {"how": "jump_ball"})
		"pickup", "catch":
			if mine:
				_result("BALL WON", "you came up with it", true, GOOD, {"how": "pickup"})


## A short line on stopping what scored.
func _tip(kind_: String, by: Athlete) -> String:
	if kind_ == "dunk":
		if me.anchor:
			return "stay in your paint and jump as he goes up: the swat"
		return "hit him before he takes off, or jump into a lighter dunker"
	if by != null and me.center().distance_to(by.center()) > 4.0:
		return "close out: a hand up within 2.5 m spoils the shot"
	return "get there sooner: a hit or a swipe while he winds up is a sack"


func _block_after(dt: float) -> void:
	var b := m.ball
	if not rep.shot.is_empty() and b.holder == null and b.kind == "" and m.phase == Match.Phase.PLAY:
		rep.shot["down"] = float(rep.shot.get("down", 0.0)) + dt
	if not rep.shot.is_empty() and float(rep.shot.get("down", 0.0)) > 0.8 and m.phase == Match.Phase.PLAY:
		var sh: Dictionary = rep.shot
		if sh.contested:
			_result("CONTESTED!", "you got a hand up: the %.0f m shot missed" % float(sh.dist), true, GOOD,
					{"how": "contest"})
		else:
			_result("MISSED", "an open %.0f m shot that missed: close out to make them" % float(sh.dist), true, GOLD,
					{"how": "miss"})
		return
	if not rep.shot.is_empty() and b.holder != null and b.holder in attackers and m.time - float(rep.shot.t) > 0.4:
		rep.shot = {}   # (their rebound: it goes on)
	if b.holder == null and b.kind == "" and m.phase == Match.Phase.PLAY:
		rep.loose_t += dt
		if rep.loose_t > 2.5:
			_result("LOOSE BALL", "nobody's: the attack's over", true, GOLD, {"how": "loose"})
			return
	else:
		rep.loose_t = 0.0
	if b.holder == me:
		_result("BALL WON", "it's yours", true, GOOD, {"how": "pickup"})
	elif b.holder != null and b.holder.team == me.team:
		_result("BALL WON", "your team has it", true, GOOD, {"how": "pickup"})
	elif rep.t > ATTEMPT_MAX:
		_result("HELD UP", "%.0f s and no score: they ran out of time" % ATTEMPT_MAX, true, GOOD, {"how": "time"})


# --- the guides ---

## What the drill's guides show now: {path (where the cutter will be: the bot, or you), lob (the ball's way there),
## at (the catch point, or INF), ok (a lob that gets there), ring (draw the dunk-reach ring), mine (the path is
## yours)}. Worked out every GUIDE_LOOK s.
func guide() -> Dictionary:
	if m.time - _guide_t < GUIDE_LOOK and not _guide.is_empty():
		return _guide
	_guide_t = m.time
	_guide = _work_guide()
	return _guide


func _work_guide() -> Dictionary:
	var out := {"path": [], "lob": [], "at": Vector3.INF, "ok": false, "ring": false, "mine": side == "finish"}
	if kind != "oop" or rep.is_empty() or _gap >= 0.0 or partner == null:
		return out
	var s := Match.attack_side(me.team)
	out.ring = side == "finish"
	var p: Dictionary = Bot.book(m).play[me.team]
	var f := _finisher()
	var th := _thrower()
	if rep.state == "flying" and m.ball.holder == null:
		out.lob = ball_path(m.ball, 2.5)
		out.at = rep.at
		out.ok = rep.at != Vector3.INF
		return out
	if not th.has_ball:
		return out
	var jf := 0.0
	var jet := 0.0
	if side == "throw":
		if p.is_empty() or not p.has("call"):
			jf = lerpf(8.3, 9.4, bots[partner.id].skill if bots.has(partner.id) else 1.0)
			jet = 0.4   # the cut he'll make when it's called
		elif not p.get("lip", false):
			jf = float(p.get("jet_from", 0.0))
			jet = float(p.get("jet_at", 0.0))
	var path := Bot.cut_path(f, s, jf, jet, Bot.CUT_LOOK)
	for st in path:
		out.path.append(st[1])
	if rep.state == "wait":
		return out   # (no lob till it's called: just where the cut goes)
	var lob := _calc._cut_lob(th, f, s, jf, jet, false)
	if not lob.is_empty():
		out.at = lob.at
		out.ok = true
		out.lob = lob_points(m, th, lob.at, float(lob.t))
	return out


## The flight of a pass from a's hand through `at` `t` s from now (Match.pass_to_point's launch), point by point.
static func lob_points(mt: Match, a: Athlete, at: Vector3, t: float) -> Array:
	var from := a.throw_point()
	var pace := mt.pace_of(a)
	t = maxf(t, 0.25 / pace)
	var d := at - from
	var v := Vector3(d.x / t, (d.y + 0.5 * Ball.GRAVITY * t * t) / t, d.z / t)
	v = Match.within_arm(from, at, v, a.arm * pace, Match.inherited(a))
	var out := []
	var k := 0.0
	while k <= t + 0.001:
		out.append(from + v * k + Vector3.DOWN * (0.5 * Ball.GRAVITY * k * k))
		k += 1.0 / 30.0
	return out


## Where a loose ball in flight goes from here (the real ball's physics), till it lands or `secs` pass.
static func ball_path(b: Ball, secs: float) -> Array:
	var g := Ball.new()
	g.pos = b.pos
	g.prev_pos = b.pos
	g.vel = b.vel
	g.kind = "pass"
	var out := [g.pos]
	var t := 0.0
	while t < secs:
		var sc := g.fly(1.0 / 60.0)
		t += 1.0 / 60.0
		if int(t * 60.0) % 2 == 0:
			out.append(g.pos)
		if sc != 0 or g.kind == "" or g.rimmed:
			break
	return out


# --- what it shows ---

## The practice panel's lines after the robot's (Sandbox.panel_text).
func panel_lines() -> String:
	if kind == "oop":
		var s: Dictionary = tally[side]
		var who := "Cutter" if side == "throw" else "Passer"
		return "Alley-oop: %s      Oops  %d / %d      Streak %d (best %d)\n%s: %s      Rim defender: %s" % [
				"YOU THROW" if side == "throw" else "YOU FINISH", s.oops, s.reps, tally.streak, tally.best, who,
				Sandbox._name(partner.role) if partner != null else "-", "ON" if rim else "off"]
	var wave: String = rep.get("wave", WAVES[0])
	return "Block      Stops  %d / %d   (round %d of %d)      Streak %d (best %d)\nLevel %d: %s      Now: %s" % [
			tally.stops, tally.tries, tally.round, ROUND, tally.b_streak, tally.b_best, tally.level,
			level_text(int(tally.level)), wave_word(wave).to_lower()]


func summary() -> String:
	if kind == "oop":
		return "drill oop %s, oops %d/%d" % [side, tally[side].oops, tally[side].reps]
	return "drill block, stops %d/%d (round %d)" % [tally.stops, tally.tries, tally.round]


static func _the(a: Athlete) -> String:
	return "the %s" % Sandbox._name(a.role)


func _say(w: String, detail: String, c: Color, secs: float) -> void:
	word = w
	if host != null:
		host.drill_say(w, detail, c, secs)


func _toast(text: String) -> void:
	if host != null:
		host.drill_toast(text)


func _log(d: Dictionary) -> void:
	if host != null:
		host.drill_log(d)


func _view(id: int) -> void:
	if host != null:
		host.drill_view(id)


func _cam():
	if host != null and host.has_method("drill_cam"):
		return host.drill_cam()
	return null
