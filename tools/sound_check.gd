extends SceneTree
## Headless check of the sound (scripts/audio.gd). Under --headless the audio driver is the dummy one: everything
## runs, nothing is heard.
##   - every sound in Audio.SOUNDS has its file (assets/audio/sfx/<name>.wav) and it loads, unless picks.json has it
##     picked none ([]: no file, plays nothing), every .wav there is in SOUNDS (or one of its variants, <name>-2.wav
##     up to Audio.VARIANTS), the variants match tools/make_sfx.py's picks.json,
##     every hook (Audio.HOOKS) names sounds that exist, every sound is on some hook, and every sim event a hook
##     listens for is one Match can send; the lengths are sane (tools/sfx_check.py has the full numbers);
##   - the buses: a limiter on Master, a small reverb on SFX, World sending into SFX;
##   - variants rotate (never the same one twice running, all of them used) with a pitch and volume spread;
##   - a score ducks the World bus and it comes back;
##   - the music loads, loops, and is 60 to 120 s long;
##   - a missing file plays nothing (and no error);
##   - the volume settings reach the Music and SFX buses (0 mutes) and are never saved headless;
##   - the distance rule: full volume near the listener, FAR_DB down far away;
##   - a whole bot match: how often each sound started, that the ones a bot match must make all did, and that the
##     repeaters are thinned (no footsteps without a person, skids and landings rare);
##   - the moments with sounds of their own, each event fed in by hand: a lunge (not the dash), a whiff (and the
##     carrier it reached holding on), a steal and an interception, a strip, STUFFED (a swat, a stuffed steal or
##     strip) and BLOCKED, a carrier holding on through a soft hit or a shoulder (not one without the ball), a
##     contested shot (louder the bigger the defender; none when open; picked none, only the contest the event
##     noted), an alley-oop (a catch in the air, then the dunk; none from a catch on the ground); replays play them
##     again from what the event noted, never from the match as it is by then;
##   - the play calls (1-4 / the d-pad): a "play_call" event plays its own chirp (call_lob, call_screen, call_spread,
##     call_long) once where a person on the caller's team plays here, nothing for the other team's call, the same in
##     a replay; and a call made in play through Game's own tick plays it exactly once;
##   - two --humans players (bots with cameras): the throw's charge hum starts and stops; footsteps only from their
##     own robots;
##   - the menus click (move, accept, back).
##
##   Godot_console --headless --path . --script res://tools/sound_check.gd -- --x

const GAME := preload("res://scripts/game.gd")
const AUDIO := preload("res://scripts/audio.gd")
## A bot match must make these (every one has a sim event or a state bots reach in three minutes).
const BOT_MATCH := ["whistle", "throw", "shot", "catch", "pickup", "ball_floor", "skrrt", "jump", "land",
		"bump", "blowup", "reassemble", "lunge", "steal", "buzzer", "banner"]
const PICKS := "res://assets/audio/sfx/picks.json"
## Sim events made by name at run time (match.gd's `how` and the shoulder's "strip" / "bump").
const DYNAMIC_EVENTS := ["catch", "pickup", "block", "intercept", "strip", "bump"]


class ErrorLog extends Logger:
	var count := 0
	var warnings := 0
	var first := ""

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_WARNING:
			warnings += 1
			return
		count += 1
		if first == "":
			first = "%s:%d %s: %s %s" % [file, line, function, code, rationale]

	func _log_message(_message: String, _error: bool) -> void:
		pass


var _log := ErrorLog.new()
var _fails := 0
var _none := []   # sounds picked none in picks.json: no file, the game plays nothing for them


func _initialize() -> void:
	OS.add_logger(_log)
	_main.call_deferred()


func _report(what: String, ok: bool, detail: String = "") -> void:
	if ok:
		print("PASS  ", what)
	else:
		_fails += 1
		print("FAIL  ", what, "  --  ", detail)


func _main() -> void:
	AUDIO.headless_play = true   # start the players for real (dummy driver): everything else stays silent headless
	_check_files()
	await _check_game()
	_report("no engine or script errors (%d warnings)" % _log.warnings, _log.count == 0,
			"%d errors, first: %s" % [_log.count, _log.first])
	print("ALL PASS" if _fails == 0 else "FAILED: %d check(s)" % _fails)
	await create_timer(0.3).timeout   # the audio thread lets go of the stopped sounds
	quit(1 if _fails > 0 else 0)


func _check_files() -> void:
	var dir := AUDIO.SFX_DIR
	var picks = JSON.parse_string(FileAccess.get_file_as_string(PICKS))
	var missing := []
	var none_has := []
	for n in AUDIO.SOUNDS:
		if picks is Dictionary and picks.get(n) is Array and (picks[n] as Array).is_empty():
			_none.append(n)
			if FileAccess.file_exists(dir + n + ".wav"):
				none_has.append(n)
		elif not FileAccess.file_exists(dir + n + ".wav"):
			missing.append(n)
	_report("every sound has its file (%d sounds; picked none, no file: %s)" % [AUDIO.SOUNDS.size(),
			", ".join(_none) if not _none.is_empty() else "nobody"], missing.is_empty() and none_has.is_empty(),
			"missing: %s; picked none but has a file: %s" % [str(missing), str(none_has)])
	var extra := []
	var vars := {}
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".wav"):
			continue
		var base := f.get_basename()
		var v := 1
		if "-" in base:
			v = int(base.get_slice("-", 1))
			base = base.get_slice("-", 0)
		if not AUDIO.SOUNDS.has(base) or v < 1 or v > AUDIO.VARIANTS:
			extra.append(f)
		else:
			vars[base] = maxi(int(vars.get(base, 0)), v)
	_report("every file in %s is a sound the game plays, or one of its variants" % dir, extra.is_empty(),
			"not in Audio.SOUNDS: %s" % str(extra))
	var off := []
	var multi := 0
	var most := 0
	for n in AUDIO.SOUNDS:
		var want: int = (picks[n] as Array).size() if picks is Dictionary and picks.has(n) else -1
		if want != int(vars.get(n, 0)):
			off.append("%s: %d files, %d picked" % [n, int(vars.get(n, 0)), want])
		if want > 1:
			multi += 1
		most = maxi(most, want)
	_report("the variant files match picks.json (%d sounds rotate 2 to %d takes; the game takes up to %d)" % [multi, most,
			AUDIO.VARIANTS],
			off.is_empty() and multi >= 8, str(off))
	var used := {}
	var unknown := []
	for h in AUDIO.HOOKS:
		for n in AUDIO.HOOKS[h]:
			used[n] = true
			if not AUDIO.SOUNDS.has(n):
				unknown.append("%s -> %s" % [h, n])
	_report("every hook names a sound that exists (%d hooks)" % AUDIO.HOOKS.size(), unknown.is_empty(), str(unknown))
	var idle := []
	for n in AUDIO.SOUNDS:
		if not used.has(n):
			idle.append(n)
	_report("every sound is on a hook", idle.is_empty(), "never played: %s" % str(idle))
	# the events a hook listens for are ones the sim sends
	var src := FileAccess.get_file_as_string("res://scripts/sim/match.gd")
	var re := RegEx.create_from_string("\"type\": \"(\\w+)\"")
	var sent := {}
	for r in re.search_all(src):
		sent[r.get_string(1)] = true
	for n in DYNAMIC_EVENTS:
		sent[n] = true
	var deaf := []
	for h in AUDIO.HOOKS:
		if not String(h).begins_with("@") and not sent.has(h):
			deaf.append(h)
	_report("every hooked event is one Match sends (%d event types found)" % sent.size(), deaf.is_empty(),
			"no such event: %s" % str(deaf))


func _check_game() -> void:
	root.size = Vector2i(1600, 900)
	await process_frame
	var game = GAME.new()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	var au = game.audio
	# --- the files load
	var bad := []
	var how := {}
	var nv := 0
	for n in AUDIO.SOUNDS:
		var set: Array = au._streams.get(n, [])
		how[au.loaded.get(n, "?")] = int(how.get(au.loaded.get(n, "?"), 0)) + 1
		if n in _none:
			if not set.is_empty():
				bad.append("%s picked none but loaded" % n)
			continue
		if set.is_empty():
			bad.append("%s missing" % n)
		for s in set:
			nv += 1
			if s == null or (s as AudioStream).get_length() < 0.06 or (s as AudioStream).get_length() > 3.0:
				bad.append("%s %.2f s" % [n, (s as AudioStream).get_length() if s != null else -1.0])
	_report("every sound loads, 0.06 to 3 s long (%d files with the variants; loaded: %s)" % [nv, str(how)], bad.is_empty(), str(bad))
	# --- the buses: a gentle limiter on Master, a small reverb on SFX, World into SFX
	var wi := AudioServer.get_bus_index("World")
	var lim := AUDIO._effect(0, "AudioEffectHardLimiter") as AudioEffectHardLimiter
	var rv := AUDIO._effect(AudioServer.get_bus_index("SFX"), "AudioEffectReverb") as AudioEffectReverb
	_report("buses: Master limiter (ceiling %.1f dB), SFX reverb (wet %.2f, room %.2f), World -> %s" % [
			lim.ceiling_db if lim != null else 0.0, rv.wet if rv != null else -1.0, rv.room_size if rv != null else -1.0,
			AudioServer.get_bus_send(wi) if wi >= 0 else &"none"],
			lim != null and lim.ceiling_db <= 0.0 and lim.ceiling_db >= -3.0 and rv != null and rv.wet > 0.0 and rv.wet <= 0.2
			and wi >= 0 and AudioServer.get_bus_send(wi) == &"SFX")
	# --- variants rotate with a spread; robot sounds on World, game-wide ones on SFX
	var seq := []
	var pitches := {}
	for i in 24:
		au.play("catch", 0.0, 1.0, false)
		seq.append(au._last_var["catch"])
		for j in au.VOICES:
			if au._voice_name[j] == "catch":
				pitches[snappedf(au._voices[j].pitch_scale, 0.0001)] = true
	var repeats := 0
	for i in range(1, seq.size()):
		if seq[i] == seq[i - 1]:
			repeats += 1
	var used_all := true
	for v in au.variants("catch"):
		used_all = used_all and v in seq
	var bus_w: StringName = &""
	for j in au.VOICES:
		if au._voice_name[j] == "catch":
			bus_w = au._voices[j].bus
	au.play("goal")
	var gslot := 0
	for j in au.VOICES:
		if au._voice_name[j] == "goal":
			gslot = j
	_report("variants rotate: catch x24 over %d takes, %d repeats in a row, all used %s, %d pitches; catch on World, goal on %s" % [
			au.variants("catch"), repeats, used_all, pitches.size(), au._voices[gslot].bus],
			au.variants("catch") >= 2 and repeats == 0 and used_all and pitches.size() >= 10 and bus_w == &"World"
			and au._voices[gslot].bus == &"SFX")
	var hum := au._first("charge") as AudioStreamWAV
	_report("the charge hum loops", hum != null and hum.loop_mode == AudioStreamWAV.LOOP_FORWARD)
	var mus: AudioStream = au.music.stream
	var mlen := mus.get_length() if mus != null else 0.0
	_report("music: %s, %.2f s, loops, playing on the Music bus (%s)" % [AUDIO.MUSIC_FILE, mlen, au.loaded.get("music", "?")],
			mus is AudioStreamOggVorbis and (mus as AudioStreamOggVorbis).loop and mlen >= 60.0 and mlen <= 120.0
			and au.music.playing and au.music.bus == &"Music")
	# --- a missing file plays nothing
	var keep: Array = au._streams["rim"]
	au._streams["rim"] = []
	var before := int(au.plays.get("rim", 0))
	au.play("rim")
	au.play("no_such_sound")
	_report("a missing file plays nothing, without an error", int(au.plays.get("rim", 0)) == before and _log.count == 0)
	au._streams["rim"] = keep
	# --- the volume settings
	var mi := AudioServer.get_bus_index("Music")
	var si := AudioServer.get_bus_index("SFX")
	var def_ok := mi > 0 and si > 0 and AudioServer.get_bus_send(mi) == &"Master" and AudioServer.get_bus_send(si) == &"Master"
	game.menus.show_screen("settings")
	var p0: int = au.plays.get("ui_move", 0)
	game.menus._setting_step(-1, "music_vol")
	var m_db := AudioServer.get_bus_volume_db(mi)
	for i in 12:
		game.menus._setting_step(-1, "sfx_vol")
	var muted := AudioServer.is_bus_mute(si) and Settings.text_of("sfx_vol") == "Off"
	var moved: int = int(au.plays.get("ui_move", 0)) - p0
	_report("volume settings: Music %s -> bus %.1f dB, Effects to %s mutes the SFX bus; Master / Music / SFX buses (%s); not saved headless (%d writes)" % [
			Settings.text_of("music_vol"), m_db, Settings.text_of("sfx_vol"), def_ok, Settings.saves],
			def_ok and absf(m_db - linear_to_db(0.6)) < 0.05 and muted and Settings.saves == 0 and not Settings.save())
	game.menus.press("settings_reset")
	_report("Defaults puts the volumes back (Music %s, Effects %s, SFX bus %.1f dB)" % [Settings.text_of("music_vol"),
			Settings.text_of("sfx_vol"), AudioServer.get_bus_volume_db(si)], not AudioServer.is_bus_mute(si)
			and absf(AudioServer.get_bus_volume_db(si) - linear_to_db(0.9)) < 0.05)
	# --- the menus click
	var a0: int = au.plays.get("ui_accept", 0)
	var b0: int = au.plays.get("ui_back", 0)
	await process_frame
	game.menus.back()
	await process_frame
	game.menus.press("howto")
	_report("the menus click: a setting stepped (%d moves), Back (%d), a button (%d)" % [moved,
			int(au.plays.get("ui_back", 0)) - b0, int(au.plays.get("ui_accept", 0)) - a0],
			moved >= 13 and int(au.plays.get("ui_back", 0)) > b0 and int(au.plays.get("ui_accept", 0)) > a0)
	game.enter_menu()
	# --- a score ducks the World bus, then it comes back
	au.duck()
	await create_timer(0.3).timeout
	var low_db := AudioServer.get_bus_volume_db(wi)
	await create_timer(AUDIO.DUCK_SECS + 1.0).timeout
	var back_db := AudioServer.get_bus_volume_db(wi)
	_report("a score ducks the World bus: %.1f dB after 0.3 s, back to %.1f dB" % [low_db, back_db],
			low_db <= AUDIO.DUCK_DB + 1.0 and absf(back_db) < 0.01)
	# --- a whole bot match
	var duck0: float = au._duck_until
	au.plays.clear()
	au.replay_plays.clear()
	var shown0: int = game.replays_shown
	game.watch_bots()
	_report("bots only: the listener is the ball (%d listener)" % au.listeners().size(),
			au.listeners().size() == 1 and (au.listeners()[0] as Vector3) == game.m.ball.pos)
	var ticks := 0
	while game.mode == game.Mode.MATCH and ticks < 60 * 400:
		game.step_tick(1.0 / 60.0)
		if game.in_replay():
			game.step_frame(1.0 / 60.0)   # a goal's replay plays on frames
		ticks += 1
		if ticks % 900 == 0:
			await process_frame
	var over: bool = game.mode == game.Mode.OVER
	var counts: Dictionary = au.plays.duplicate()
	var lines := []
	for n in AUDIO.SOUNDS:
		lines.append("%s %d" % [n, int(counts.get(n, 0))])
	print("      plays in a %.0f s bot match (score %s): %s" % [ticks / 60.0, str(game.m.score), ", ".join(lines)])
	var silent := []
	for n in BOT_MATCH:
		if int(counts.get(n, 0)) == 0:
			silent.append(n)
	var goals: int = int(counts.get("goal", 0)) + int(counts.get("dunk", 0))
	var scored: int = 0
	for e in game.m.stats.keys():
		if String(e).begins_with("goals_"):
			scored += int(game.m.stats[e])
	_report("a bot match makes every sound it must (%s)" % ", ".join(BOT_MATCH), over and silent.is_empty(),
			"over %s, never played: %s" % [over, str(silent)])
	_report("one horn per score (%d horns, %d scores) and one swish each (%d)" % [goals, scored, int(counts.get("swish", 0))],
			goals == scored and int(counts.get("swish", 0)) == scored)
	var skids: int = counts.get("skrrt", 0)
	var secs := ticks / 60.0
	_report("thinned: skids %d, landings %d, footsteps %d in %.0f s (skids under one every %.1f s, no footsteps without a person)" % [
			skids, int(counts.get("land", 0)), int(counts.get("step", 0)), secs, AUDIO.SKID_ALL],
			skids > 0 and skids <= secs / 2.0 and int(counts.get("land", 0)) <= secs / 6.0 and int(counts.get("step", 0)) == 0)
	_report("goals ducked the robots (ducking now or a goal played: %s)" % [goals > 0], goals > 0 and au._duck_until > duck0)
	_report("no charge hum in a bots-only match (nobody has a camera)", int(counts.get("charge", 0)) == 0)
	var shown: int = game.replays_shown - shown0
	var rs: Array = au.replay_plays.get("swish", [0, 9.0])
	var r_all := 0
	for k in au.replay_plays:
		r_all += int(au.replay_plays[k][0])
	_report("replays: %d shown, each with its swish again (%d), pitched down in the slow motion (lowest %.2f); %d sounds replayed in all, no whistle or buzzer" % [
			shown, int(rs[0]), float(rs[1]), r_all], shown > 0 and int(rs[0]) == shown and float(rs[1]) < 0.75
			and r_all > shown * 3 and not au.replay_plays.has("whistle") and not au.replay_plays.has("buzzer"))
	# --- the ball: dropped on the floor, a ramp and the rim, thrown at the side glass; held, it makes no bounce
	var m: Match = game.m
	if m.ball.holder != null:
		m.ball.holder.has_ball = false
		m.ball.holder = null
	var c := Arena.hole_center(1)
	var drops := [["ball_floor", Vector3(0, 5, 0), Vector3.ZERO],
			["ball_ramp", Vector3(0, Arena.ground_y(0, Arena.HALF_LEN + 4.0) + 3.0, Arena.HALF_LEN + 4.0), Vector3.ZERO],
			["rim", c + Vector3(Arena.HOLE_R, 2.5, 0), Vector3.ZERO],
			["ball_glass", Vector3(17, 3, 0), Vector3(22, 3, 0)]]
	var heard := []
	var ok_ball := true
	for d in drops:
		var n0: int = au.plays.get(d[0], 0)
		var others := 0
		for k in ["ball_floor", "ball_ramp", "ball_glass", "rim"]:
			others += int(au.plays.get(k, 0))
		m.ball.pos = d[1]
		m.ball.prev_pos = d[1]
		m.ball.vel = d[2]
		m.ball.kind = ""
		au.tick(1.0 / 60.0)
		var first := ""
		for i in 50:
			var was := {}
			for k in ["ball_floor", "ball_ramp", "ball_glass", "rim"]:
				was[k] = int(au.plays.get(k, 0))
			m.ball.fly(1.0 / 60.0)
			au.tick(1.0 / 60.0)
			for k in was:
				if first == "" and int(au.plays.get(k, 0)) > was[k]:
					first = k
		heard.append("%s -> %s" % [d[0], first if first != "" else "nothing"])
		ok_ball = ok_ball and first == d[0]
	var held0 := 0
	for k in ["ball_floor", "ball_ramp", "ball_glass", "rim"]:
		held0 += int(au.plays.get(k, 0))
	m.ball.holder = m.athletes[0]
	for i in 30:
		au.tick(1.0 / 60.0)
	var held1 := 0
	for k in ["ball_floor", "ball_ramp", "ball_glass", "rim"]:
		held1 += int(au.plays.get(k, 0))
	m.ball.holder = null
	_report("the ball's first hit is heard as what it hit: %s; nothing while held" % ", ".join(heard), ok_ball and held0 == held1)
	_check_moments(au, m)
	# --- the distance rule
	var lp: Vector3 = au.listeners()[0]
	var near: float = au.distance_db(lp + Vector3(3, 0, 0))
	var mid: float = au.distance_db(lp + Vector3(0, 0, 27.5))
	var far: float = au.distance_db(lp + Vector3(0, 0, 80))
	_report("distance: 3 m %.1f dB, 27.5 m %.1f dB, 80 m %.1f dB" % [near, mid, far], near == 0.0
			and absf(mid + AUDIO.FAR_DB * 0.5) < 0.01 and far == -AUDIO.FAR_DB)
	game.queue_free()
	await process_frame
	await process_frame
	# --- two people's views (bots with cameras): the charge hum
	var g2 = GAME.new()
	g2.fake_humans = 2
	root.add_child(g2)
	g2.set_process(false)
	g2.set_physics_process(false)
	await process_frame
	var au2 = g2.audio
	var ls: Array = au2.listeners()
	_report("two views: two listeners, each player's robot (%d)" % ls.size(), ls.size() == 2
			and ls[0] == g2.m.athletes[int(g2.players[0].id)].pos)
	var held := 0
	var stopped := true
	var own := {}
	for p in g2.players:
		own[int(p.id)] = true
	var foreign := 0
	var ran := 0.0
	# At least 90 s, and on (up to 4 min) until one of the two has held a throw and let go: how soon one shoots
	# depends on how the match goes.
	for i in 60 * 240:
		if i >= 60 * 90 and held > 0 and int(au2.plays.get("charge", 0)) > 0 and not _holding(g2):
			break
		ran += 1.0 / 60.0
		# Nobody's held a throw yet (the views may be on robots that seldom shoot): every 15 s hand one of them the
		# ball in open play, and its bot winds up a throw soon enough.
		if held == 0 and i >= 60 * 30 and i % (60 * 15) == 0 and g2.m.phase == Match.Phase.PLAY and not g2.in_replay():
			var pick: Athlete = g2.m.athletes[int(g2.players[(i / (60 * 15)) % 2].id)]
			if not pick.is_down() and pick.grounded:
				g2.m.give_ball(pick)
		var st0: int = au2.plays.get("step", 0)
		g2.step_tick(1.0 / 60.0)
		if g2.in_replay():
			g2.step_frame(1.0 / 60.0)   # a goal's replay plays on frames
		if int(au2.plays.get("step", 0)) > st0:
			var any_own := false
			for id in own:
				var a2: Athlete = g2.m.athletes[id]
				any_own = any_own or (a2.intent.sprint and a2.grounded)
			if not any_own:
				foreign += 1
		for p in g2.players:
			var a: Athlete = g2.m.athletes[int(p.id)]
			var h: AudioStreamPlayer = au2._hums.get(a.id)
			var on: bool = au2.hum_on(a.id) and h != null and h.playing
			if a.has_ball and a.charge >= 0.0:
				held += 1
			elif on:
				stopped = false
		if i % 900 == 0:
			await process_frame
	_report("the charge hum runs while a person-view robot holds a throw (%d ticks held, %d hums started in %.0f s) and stops when it lets go" % [
			held, int(au2.plays.get("charge", 0)), ran], held > 0 and int(au2.plays.get("charge", 0)) > 0 and stopped)
	_report("footsteps only from the two views' own sprinting robots: %d in %.0f s, %d from anyone else" % [
			int(au2.plays.get("step", 0)), ran, foreign], int(au2.plays.get("step", 0)) > 0 and foreign == 0)
	g2.queue_free()
	await process_frame
	await _check_calls()
	# --- an ordinary headless run (smoke runs, tests, the other tools): counts, starts nothing
	AUDIO.headless_play = false
	var g3 = GAME.new()
	root.add_child(g3)
	g3.set_process(false)
	g3.set_physics_process(false)
	await process_frame
	g3.watch_bots()
	for i in 60 * 20:
		g3.step_tick(1.0 / 60.0)
		if g3.in_replay():
			g3.step_frame(1.0 / 60.0)   # a goal's replay plays on frames
	var au3 = g3.audio
	var started := 0
	var counted := 0
	for n in au3.plays:
		counted += int(au3.plays[n])
	for ch in au3.get_children():
		if ch is AudioStreamPlayer and (ch as AudioStreamPlayer).playing:
			started += 1
	_report("an ordinary headless run is silent: %d sounds counted in 20 s of bots, %d players running" % [counted, started],
			counted > 0 and started == 0)
	g3.queue_free()
	await process_frame


## The sounds one event starts: name -> how many (live, or with replay true as the replay reaches it at full speed).
func _fired(au, e: Dictionary, replay: bool = false) -> Dictionary:
	var before: Dictionary = (au.replay_plays if replay else au.plays).duplicate(true)
	if replay:
		au.replay_event(e, 1.0)
	else:
		au.event(e)
	var now: Dictionary = au.replay_plays if replay else au.plays
	var out := {}
	for n in now:
		var c := int(now[n][0]) if replay else int(now[n])
		var b := (int(before[n][0]) if replay else int(before[n])) if before.has(n) else 0
		if c > b:
			out[n] = c - b
	return out


## Whether the sounds an event started are exactly `want` (names, any order).
func _is(got: Dictionary, want: Array) -> bool:
	if got.size() != want.size():
		return false
	for n in want:
		if not got.has(n):
			return false
	return true


## The moments with sounds of their own (see the top), each event fed in by hand on the finished bot match.
func _check_moments(au, m: Match) -> void:
	var by_role := {}
	for a in m.athletes:
		a.state = Athlete.State.RUN   # nobody down (a contest only counts defenders on their feet)
		a.has_ball = false
		by_role["%s%d" % [a.role, a.team]] = a
	var light: Athlete = by_role.get("hopper0", m.athletes[0])
	var big: Athlete = by_role.get("crusher1", m.athletes[m.athletes.size() - 1])
	var mid: Athlete = by_role.get("dasher1", big)
	var mate: Athlete = by_role.get("dasher0", light)
	var lines := []
	var ok := true
	var cases := [
		["tackle shoulder", {"type": "tackle", "who": mid.id, "move": "shoulder"}, ["lunge"]],
		["tackle (the Sentinel's)", {"type": "tackle", "who": big.id, "move": "tackle"}, ["lunge"]],
		["tackle swipe", {"type": "tackle", "who": light.id, "move": "swipe"}, ["swipe"]],
		["whiff, ran out", {"type": "whiff", "who": light.id, "on": -1}, ["whiff"]],
		["whiff on a carrier", {"type": "whiff", "who": light.id, "on": big.id}, ["whiff", "hold"]],
		["steal", {"type": "steal", "who": light.id, "on": mid.id, "stuffed": false}, ["steal"]],
		["steal of a dunk", {"type": "steal", "who": light.id, "on": mid.id, "stuffed": true}, ["steal", "stuff"]],
		["intercept", {"type": "intercept", "who": light.id}, ["steal"]],
		["strip", {"type": "strip", "by": mid.id, "on": light.id, "ball": true, "stuffed": false}, ["bump", "strip"]],
		["strip of a dunk", {"type": "strip", "by": mid.id, "on": light.id, "ball": true, "stuffed": true}, ["bump", "stuff"]],
		["shoulder on a carrier who keeps it", {"type": "bump", "by": mid.id, "on": light.id, "ball": true}, ["bump", "hold"]],
		["shoulder on no ball", {"type": "bump", "by": mid.id, "on": light.id, "ball": false}, ["bump"]],
		["swat (STUFFED)", {"type": "hit", "by": big.id, "on": light.id, "hard": true, "stuffed": true, "swat": true,
				"fumble": true}, ["stuff", "blowup"]],
		["hard hit", {"type": "hit", "by": big.id, "on": light.id, "hard": true, "fumble": false}, ["tackle", "blowup"]],
		["block", {"type": "block", "who": big.id}, ["catch", "stuff"]],
	]
	for c in cases:
		var got := _fired(au, c[1])
		var good := _is(got, c[2])
		ok = ok and good
		lines.append("%s -> %s%s" % [c[0], ",".join(got.keys()), "" if good else " (want %s)" % ",".join(c[2])])
	_report("the new moments' sounds: " + "; ".join(lines), ok)
	# a soft hit: the carrier holding on (noted in the event), not one without the ball
	big.has_ball = true
	var held := {"type": "hit", "by": mid.id, "on": big.id, "hard": false, "fumble": false}
	var g1 := _fired(au, held)
	big.has_ball = false
	var loose := {"type": "hit", "by": mid.id, "on": big.id, "hard": false, "fumble": false}
	var g2 := _fired(au, loose)
	var r1 := _fired(au, held.duplicate(), true)
	_report("a soft hit on a carrier: %s (noted held %s), on no ball: %s; its replay: %s" % [",".join(g1.keys()),
			held.get("sfx_held"), ",".join(g2.keys()), ",".join(r1.keys())],
			_is(g1, ["bump", "hold"]) and held.get("sfx_held") == true and _is(g2, ["bump"]) and _is(r1, ["bump", "hold"]))
	# a contested shot: a bigger robot right in the shooter's face, then nobody near
	var spot := Vector3(0.0, Arena.ground_y(0.0, 2.0), 2.0)
	light.pos = spot
	for a in m.athletes:
		if a.team != light.team:
			a.pos = spot + Vector3(14.0 + a.id, 0.0, 0.0)
	big.pos = spot + Vector3(1.2, 0.0, 0.0)
	var kc := m.contest(light)
	var shot := {"type": "shot", "who": light.id}
	var g3 := _fired(au, shot)
	big.pos = spot + Vector3(14.0, 0.0, 0.0)
	var ko := m.contest(light)
	var open := {"type": "shot", "who": light.id}
	var g4 := _fired(au, open)
	big.pos = spot + Vector3(1.2, 0.0, 0.0)   # the replay must not look at the match as it is now
	var r2 := _fired(au, shot.duplicate(), true)
	var r3 := _fired(au, open.duplicate(), true)
	var r4 := _fired(au, {"type": "shot", "who": light.id}, true)
	# picked none (no file): the contest is still seen and noted, and plays nothing
	var with_c := ["shot"] if "contest" in _none else ["shot", "contest"]
	_report("a contested shot (contest %.2f, noted %.2f%s): %s; open (%.2f): %s; replays: %s / %s / never noted %s" % [kc,
			float(shot.get("sfx_contest", 0.0)), ", picked none: no sound" if "contest" in _none else "",
			",".join(g3.keys()), ko, ",".join(g4.keys()), ",".join(r2.keys()), ",".join(r3.keys()), ",".join(r4.keys())],
			kc >= AUDIO.CONTEST_MIN and float(shot.get("sfx_contest", 0.0)) >= AUDIO.CONTEST_MIN and _is(g3, with_c)
			and ko == 1.0 and _is(g4, ["shot"]) and _is(r2, with_c) and _is(r3, ["shot"]) and _is(r4, ["shot"]))
	# an alley-oop: caught in the air, dunked, scored; then the same from a catch on the ground
	mate.grounded = false
	_fired(au, {"type": "catch", "who": mate.id})
	_fired(au, {"type": "dunk_start", "who": mate.id})
	var oop := {"type": "goal", "team": mate.team, "points": 3, "kind": "dunk", "by": mate.id}
	var g5 := _fired(au, oop)
	mate.grounded = true
	_fired(au, {"type": "catch", "who": mate.id})
	mate.grounded = false
	_fired(au, {"type": "dunk_start", "who": mate.id})
	var plain := {"type": "goal", "team": mate.team, "points": 3, "kind": "dunk", "by": mate.id}
	var g6 := _fired(au, plain)
	mate.grounded = true
	var r5 := _fired(au, oop.duplicate(), true)
	var r6 := _fired(au, plain.duplicate(), true)
	_report("an alley-oop: %s; a dunk from a catch on the ground: %s; replays: %s / %s" % [",".join(g5.keys()),
			",".join(g6.keys()), ",".join(r5.keys()), ",".join(r6.keys())],
			_is(g5, ["swish", "dunk", "oop"]) and _is(g6, ["swish", "dunk"]) and _is(r5, ["swish", "dunk", "oop"])
			and _is(r6, ["swish", "dunk"]))


## The play calls (see the top): one person here (a bot with a camera) on orange; a call event from them, from a bot
## teammate and from teal, live and in a replay; then a call made in play, through Game's tick.
func _check_calls() -> void:
	var g = GAME.new()
	g.fake_humans = 1
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	await process_frame
	var au = g.audio
	var m: Match = g.m
	var me: Athlete = m.athletes[int(g.players[0].id)]
	var mate: Athlete = null
	var foe: Athlete = null
	for a in m.athletes:
		if a.team == me.team and a != me and mate == null:
			mate = a
		if a.team != me.team and foe == null:
			foe = a
	var heard := []
	var ok: bool = au.team_here(me.team) and not au.team_here(foe.team)
	for c in Match.CALLS:
		var got := _fired(au, {"type": "play_call", "who": me.id, "call": c, "ball": mate.id})
		ok = ok and _is(got, ["call_" + c]) and int(got["call_" + c]) == 1
		heard.append("%s: %s" % [c, ",".join(got.keys())])
	var by_mate := _fired(au, {"type": "play_call", "who": mate.id, "call": "screen", "ball": me.id})
	var theirs := _fired(au, {"type": "play_call", "who": foe.id, "call": "lob", "ball": foe.id})
	var r_ours := _fired(au, {"type": "play_call", "who": me.id, "call": "long", "ball": mate.id}, true)
	var r_theirs := _fired(au, {"type": "play_call", "who": foe.id, "call": "long", "ball": foe.id}, true)
	_report("play calls: our person's %s; a teammate's: %s; the other team's: %s; replays ours %s, theirs %s" % [
			", ".join(heard), ",".join(by_mate.keys()), ",".join(theirs.keys()) if not theirs.is_empty() else "nothing",
			",".join(r_ours.keys()), ",".join(r_theirs.keys()) if not r_theirs.is_empty() else "nothing"],
			ok and _is(by_mate, ["call_screen"]) and theirs.is_empty() and _is(r_ours, ["call_long"])
			and r_theirs.is_empty())
	# In play, orange on the ball: the person's call (as Match.step takes Intent.call) goes out as one event, and
	# Game's tick hands it to the sound once.
	for i in 60 * 10:
		if m.phase == Match.Phase.PLAY:
			break
		g.step_tick(1.0 / 60.0)
	m.give_ball(mate)
	var before := int(au.plays.get("call_spread", 0))
	var all_before := 0
	for c in Match.CALLS:
		all_before += int(au.plays.get("call_" + c, 0))
	m._call(me, "spread")
	var evs := 0
	for e in m.events:
		evs += int(e.type == "play_call")
	for i in 30:
		g.step_tick(1.0 / 60.0)
	var all_after := 0
	for c in Match.CALLS:
		all_after += int(au.plays.get("call_" + c, 0))
	var once := int(au.plays.get("call_spread", 0)) - before
	_report("a call in play (phase %d): %d play_call event, call_spread played %d time(s), %d play-call chirps in all" % [
			int(m.phase), evs, once, all_after - all_before], m.phase == Match.Phase.PLAY and evs == 1 and once == 1
			and all_after - all_before == 1)
	# A defence (the same keys without the ball, Match.DEF_CALLS): the key's chirp, the caller's team only.
	var dheard := []
	var dok := true
	for k in Match.DEF_CALLS:
		var got := _fired(au, {"type": "def_call", "who": me.id, "team": me.team, "call": Match.DEF_CALLS[k], "key": k,
				"ball": foe.id})
		dok = dok and _is(got, ["call_" + k]) and int(got["call_" + k]) == 1
		dheard.append("%s: %s" % [Match.DEF_CALLS[k], ",".join(got.keys())])
	var dtheirs := _fired(au, {"type": "def_call", "who": foe.id, "team": foe.team, "call": "zone", "key": "spread",
			"ball": me.id})
	_report("defensive calls: our person's %s; the other team's: %s" % [", ".join(dheard),
			",".join(dtheirs.keys()) if not dtheirs.is_empty() else "nothing"], dok and dtheirs.is_empty())
	# In play, the other team on the ball: the person's press goes out as one def_call event, one chirp (LOB's).
	if m.ball.holder != null:
		m.ball.holder.has_ball = false
		m.ball.holder = null
	m.give_ball(foe)
	var lob_before := int(au.plays.get("call_lob", 0))
	all_before = 0
	for c in Match.CALLS:
		all_before += int(au.plays.get("call_" + c, 0))
	me.intent.def_calls = true
	m.events.clear()
	m._call(me, "lob")
	var devs := 0
	for e in m.events:
		devs += int(e.type == "def_call")
	for i in 30:
		g.step_tick(1.0 / 60.0)
	all_after = 0
	for c in Match.CALLS:
		all_after += int(au.plays.get("call_" + c, 0))
	_report("a defensive call in play: %d def_call event, call_lob played %d time(s), %d chirps in all" % [devs,
			int(au.plays.get("call_lob", 0)) - lob_before, all_after - all_before], devs == 1
			and int(au.plays.get("call_lob", 0)) - lob_before == 1 and all_after - all_before == 1)
	# A jump ball: one clank of bodies where it was.
	var jb := _fired(au, {"type": "jump_ball", "who": me.id, "team": me.team, "tipped": false, "pos": me.pos, "scores": []})
	_report("a jump ball: %s" % ",".join(jb.keys()), _is(jb, ["bump"]))
	g.queue_free()
	await process_frame


## Whether a person-view robot is holding a throw right now.
func _holding(g) -> bool:
	for p in g.players:
		var a: Athlete = g.m.athletes[int(p.id)]
		if a.has_ball and a.charge >= 0.0:
			return true
	return false
