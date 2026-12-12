class_name Audio
extends Node
## All of Slampipe's sound: the music loop and the sound effects. Game adds one Audio node, hands it every sim event
## (event) and calls tick() after every match tick; Menus calls Audio.ui() for its clicks. Everything else (ball
## bounces, skids, take-offs, landings, footsteps, robots flying back together, the throw's charge hum) has no sim
## event, so tick() reads it off the robots and the ball.
##
## Files: assets/audio/music/arena.ogg (tools/make_music.py, then tools/loop_music.py cuts it on bar lines) and
## assets/audio/sfx/<name>.wav for every name in SOUNDS (tools/make_sfx.py), plus <name>-2.wav up to <name>-6.wav
## (VARIANTS) for the sounds that repeat a lot: play() rotates through them (never the same one twice running) with a
## small random pitch and volume spread (SOUNDS "pv", "dv"), so a run of bounces or catches isn't one sample
## machine-gunned. A file that is missing plays nothing (a sound picked none in make_sfx.py has no file). Each file
## loads through Godot's import when there is one, else straight from the file (a fresh checkout run from play.bat
## has no import cache), so nothing has to be imported first.
##
## Buses (default_bus_layout.tres; made here if the layout is missing): Master (a gentle limiter), Music, SFX (a
## small arena reverb) and World, which sends into SFX. Robot and ball sounds play on World; the game-wide ones
## (GLOBAL: horns, whistle, buzzer, banners, clicks) on SFX. A score ducks World for a moment (DUCK_DB, DUCK_SECS)
## so the horn and the crowd have room. The two volume settings (Settings "music_vol" / "sfx_vol") set the Music
## and SFX buses (apply_settings).
##
## Distance: a sound made by a robot (or the ball) is quieter the further it is from the nearest robot that has a
## camera (each person's own robot; with --humans also the bots' that have one): full within NEAR metres, falling
## evenly in dB to FAR_DB down at FAR metres and beyond. One listener rule for one to six views, no panning. With
## no one playing (watching bots) the listener is the ball, which the broadcast camera follows. Game-wide sounds
## (whistle, horns, buzzer, banners, menus) are never attenuated.
##
## A set play's call (the "play_call" event: LOB, SCREEN, SPREAD, GO LONG) is a team chirp: it plays only where a
## person on the caller's team plays on this PC (team_here), at full volume. A defence called with the same keys
## ("def_call": BLITZ, MAN, ZONE, SPY) chirps the same as its key's play.
##
## Replays (scripts/view/replay.gd): the match's own sounds play again as the replay reaches them (replay_event),
## from the replay's camera (no distance), pitched down with its speed: REPLAY_PITCH at the slowest, so the hits,
## the swish and the dunk come out deep and drawn out in the slow motion. replay(true) whooshes it in.
##
## A few sounds hang on what the match looked like at that moment, not just on the event: a contested shot (a
## defender close enough to widen it), a carrier who kept the ball through a soft hit, an alley-oop (a pass caught in
## the air and dunked). event() notes what it saw in the event itself ("sfx_contest", "sfx_held", "sfx_oop"; see
## _noted) the first time it hears it, before Game tapes the event for the replay and a host sends it to its clients,
## so the replay and every online PC play the same sounds without looking at a match that has moved on.
##
## Headless runs stay silent: everything runs and plays counts every sound that would start, but no player starts
## (a sound still playing when a smoke run quits would outlive it). tools/sound_check.gd sets headless_play to start
## them anyway, on the dummy audio driver.

const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_FILE := "res://assets/audio/music/arena.ogg"

## name -> db: the mix (on top of the file's own level, set by make_sfx.py), max: how many may play at once,
## pv / dv: the random spread on every play (pitch, as a share either way; volume, dB either way). Sounds with
## variants (<name>-2.wav ...) get the wider spread; game-wide sounds none.
const SOUNDS := {
	"ball_floor": {"db": 0.0, "max": 2, "pv": 0.05, "dv": 1.5}, "ball_ramp": {"db": 0.0, "max": 2, "pv": 0.05, "dv": 1.5},
	"ball_glass": {"db": 0.0, "max": 2, "pv": 0.04, "dv": 1.5}, "rim": {"db": 0.0, "max": 2, "pv": 0.03, "dv": 1.0},
	"swish": {"db": -1.0, "max": 1}, "catch": {"db": -3.0, "max": 2, "pv": 0.05, "dv": 1.5},
	"pickup": {"db": -4.0, "max": 2, "pv": 0.05, "dv": 1.5},
	"skrrt": {"db": -4.0, "max": 2, "pv": 0.06, "dv": 2.0}, "dash": {"db": -2.0, "max": 2, "pv": 0.04, "dv": 1.0},
	"boost": {"db": -3.0, "max": 2, "pv": 0.03, "dv": 1.0}, "jet": {"db": -2.0, "max": 2, "pv": 0.04, "dv": 1.0},
	"truck": {"db": -1.0, "max": 2, "pv": 0.03, "dv": 1.0}, "spin": {"db": -2.0, "max": 2, "pv": 0.04, "dv": 1.0},
	"launch": {"db": -2.0, "max": 2, "pv": 0.04, "dv": 1.0}, "land": {"db": -3.0, "max": 2, "pv": 0.05, "dv": 1.5},
	"jump": {"db": -7.0, "max": 2, "pv": 0.06, "dv": 1.5}, "step": {"db": -15.0, "max": 2, "pv": 0.08, "dv": 2.0},
	"reassemble": {"db": -5.0, "max": 3, "pv": 0.04, "dv": 1.0},
	"bump": {"db": -2.0, "max": 3, "pv": 0.05, "dv": 1.5}, "swipe": {"db": -3.0, "max": 3, "pv": 0.05, "dv": 1.5},
	"lunge": {"db": -5.0, "max": 3, "pv": 0.05, "dv": 1.5}, "whiff": {"db": -3.0, "max": 2, "pv": 0.05, "dv": 1.0},
	"stuff": {"db": 0.0, "max": 2, "pv": 0.03, "dv": 0.5}, "strip": {"db": -2.0, "max": 2, "pv": 0.04, "dv": 1.0},
	"steal": {"db": -2.0, "max": 2, "pv": 0.05, "dv": 1.5}, "hold": {"db": -3.0, "max": 2, "pv": 0.05, "dv": 1.5},
	"tackle": {"db": 0.0, "max": 3, "pv": 0.04, "dv": 1.0}, "blowup": {"db": 0.0, "max": 3, "pv": 0.04, "dv": 1.0},
	"slam": {"db": 0.0, "max": 2, "pv": 0.03, "dv": 0.5}, "shockwave": {"db": -1.0, "max": 2, "pv": 0.03, "dv": 0.5},
	"throw": {"db": -3.0, "max": 2, "pv": 0.05, "dv": 1.5}, "shot": {"db": -2.0, "max": 2, "pv": 0.04, "dv": 1.0},
	"contest": {"db": -4.0, "max": 2, "pv": 0.04, "dv": 1.0},
	"charge": {"db": -6.0, "max": 6}, "fake": {"db": -3.0, "max": 2}, "call": {"db": -4.0, "max": 2, "pv": 0.03},
	"whistle": {"db": -3.0, "max": 1}, "goal": {"db": -2.0, "max": 1}, "dunk": {"db": -1.0, "max": 1}, "oop": {"db": -3.0, "max": 1},
	"buzzer": {"db": -2.0, "max": 1}, "banner": {"db": -5.0, "max": 1},
	"ui_move": {"db": -4.0, "max": 2}, "ui_accept": {"db": -3.0, "max": 2}, "ui_back": {"db": -3.0, "max": 2},
	# the play calls (1-4 / the d-pad: LOB, SCREEN, SPREAD, GO LONG): a team chirp on the "play_call" event
	"call_lob": {"db": -4.0, "max": 2}, "call_screen": {"db": -4.0, "max": 2}, "call_spread": {"db": -4.0, "max": 2},
	"call_long": {"db": -4.0, "max": 2},
}
## Game-wide sounds: on the SFX bus, never ducked (everything else plays on World, which a score ducks).
const GLOBAL := ["swish", "goal", "dunk", "oop", "whistle", "buzzer", "banner", "ui_move", "ui_accept", "ui_back"]
const VARIANTS := 6            # <name>.wav, <name>-2.wav ... <name>-6.wav (make_sfx.py MAX_VARS)

## What plays when: sim event type -> the sounds it can start (event()); "@..." are read off the sim each tick
## (tick()) or come from the menus (ui()). tools/sound_check.gd checks every sound here has a file, every file is
## here, and every sound is used.
const HOOKS := {
	"kickoff": ["whistle"], "tipoff_count": ["ui_move"], "tipoff_drop": ["whistle"],
	"goal": ["swish", "goal", "dunk", "oop"],
	"over": ["buzzer", "banner"],
	"overtime": ["banner"],
	"pass": ["throw"], "shot": ["shot", "contest"], "dunk_start": ["throw"],
	"catch": ["catch"], "pickup": ["pickup"], "give": ["pickup"], "intercept": ["steal"], "block": ["catch", "stuff"],
	"tackle": ["swipe", "lunge"], "whiff": ["whiff", "hold"],
	"hit": ["tackle", "blowup", "bump", "stuff", "hold"],
	"shockwave": ["shockwave"],
	"bump": ["bump", "hold"], "strip": ["bump", "strip", "stuff"], "steal": ["steal", "stuff"], "clash": ["bump"],
	"spin": ["spin"], "dash": ["dash"], "truck": ["truck"],
	"lead_block": ["bump"], "pick_burst": ["boost"],   # the contact rules (a pancake is a "hit", a sack its hit's)
	"ability": ["boost", "jet", "slam"],
	"jump": ["jump"], "fake": ["fake"], "call": ["call"],
	"play_call": ["call_lob", "call_screen", "call_spread", "call_long"],   # a set play called (1-4 / the d-pad)
	"def_call": ["call_lob", "call_screen", "call_spread", "call_long"],    # a defence called (the same keys)
	"jump_ball": ["bump"],
	"chute_open": ["jet"], "inbound": ["boost"], "shielded": ["hold"], "inv_end": ["whiff"],   # the inbound chute
	"kick_call": ["call_lob", "call_screen", "call_spread", "call_long"],   # lined up for a kickoff: a formation
	"@ball": ["ball_floor", "ball_ramp", "ball_glass", "rim"],
	"@skrrt": ["skrrt"], "@launch": ["launch"], "@land": ["land"], "@step": ["step"], "@reassemble": ["reassemble"],
	"@charge": ["charge"], "@start": ["banner"],
	"@ui": ["ui_move", "ui_accept", "ui_back"],
}

const VOICES := 24             # one-shot players
const REPLAY_PITCH := 0.6       # a replay's sounds at its slowest (Replay.SLOW): this pitch; 1 at normal speed
const REPLAY_SKIP := ["kickoff", "tipoff_count", "tipoff_drop", "over", "overtime"]
const NEAR := 7.0              # metres: full volume this close to the listener
const FAR := 48.0              # and FAR_DB down from here on
const FAR_DB := 18.0
const MUSIC_DB := {"menu": -5.0, "lobby": -5.0, "match": -9.0, "pause": -13.0, "over": -6.0}
const DUCK_DB := -9.0          # a score: the World bus dips this far ...
const DUCK_SECS := 1.6         # ... for this long, then comes back up
const DUCK_IN := 90.0          # dB a second down
const DUCK_OUT := 14.0         # and back up

# skids: a truly sharp cut at speed. Over the last SKID_WIN ticks the run swung by at least SKID_ANGLE while going at
# least SKID_FAST before and still moving after; or a stop from a full sprint. At most one per robot every SKID_GAP
# seconds, one from anyone every SKID_ALL seconds, and only within SKID_NEAR dB of a listener (about 26 m). Speeds here
# (SKID_FAST, STEP_SPRINT) are at pace 1: x Athlete.pace, the match's speed scale, like the robots' own.
const SKID_WIN := 12
const SKID_ANGLE := 1.3        # 75 degrees
const SKID_FAST := 8.0
const SKID_GAP := 1.6
const SKID_ALL := 0.4
const SKID_NEAR := -8.0
const BOUNCE_DV := 2.5         # m/s the ball's velocity jumps by (beyond gravity) in a tick: it hit something
# landings: only after a real drop: falling faster than the robot's own plain jump lands (DROP_JUMP times its take-off
# speed, and at least DROP_V m/s), or off the ground at least DROP_AIR s
const DROP_V := 10.5
const DROP_JUMP := 1.2
const DROP_AIR := 1.1
# footsteps: only your own robot's (each person's), only while it sprints, one per stride
const CADENCE := {"crusher": 1.5, "dasher": 1.7, "hopper": 1.9}   # strides a second, + 0.05 per m/s
const STEP_SPRINT := 7.5       # m/s: faster than this (and sprinting) to be heard
const PITCH := {"crusher": 0.82, "dasher": 1.0, "hopper": 1.18}
const OOP_SECS := 2.0          # an alley-oop: the goal within this long of starting the dunk from a catch in the air
# a contested shot: heard from Match.contest() CONTEST_MIN (a defender about the shooter's size; not a smaller one on
# a bigger shooter), quiet there and full from CONTEST_FULL (a much bigger robot, a Sentinel in his paint)
const CONTEST_MIN := 1.25
const CONTEST_FULL := 2.0

static var current: Node = null    # the one playing (Menus calls Audio.ui through it)
static var headless_play := false  # tools: start the players under the headless display too

var game: Node                     # scripts/game.gd
var plays := {}                    # name -> how many times it started (tools/sound_check.gd counts these)
var replay_plays := {}             # the same, in replays: name -> [times, lowest pitch]
var _rate := 1.0                   # a replay's event: every sound's pitch times this
var _replaying := false            # playing a replay's event (no distance; counted in replay_plays)
var loaded := {}                   # name -> how it loaded: "import", "file" or "missing"
var music: AudioStreamPlayer
var _streams := {}                 # name -> Array of AudioStream, its variants (empty: missing)
var _last_var := {}                # name -> the variant it played last (the next one is another)
var _voices: Array[AudioStreamPlayer] = []
var _voice_name: Array[String] = []
var _voice_t: Array[float] = []    # when each voice started (to steal the oldest)
var _hums := {}                    # athlete id -> AudioStreamPlayer: a person's charge hum
var _hum_on := {}                  # athlete id -> true while its hum runs
var _silent := false               # headless: count, don't start
var _clock := 0.0                  # real seconds (menus, the hums' timeout, sounds waiting to start)
var _sim_t := 0.0                  # match seconds, from tick(): the skids' and bounces' spacing
var _tick_at := -1.0               # the last time tick() ran: no ticks (pause, menus) and the hums stop
var _later: Array = []             # [time, name]: sounds waiting to start
var _m: Object = null              # the match the robot memory below belongs to
var _hist := []                    # athlete id -> Array of flat velocities, the last SKID_WIN ticks
var _skid_t := []                  # athlete id -> _sim_t of its last skid
var _was_ground := []
var _air := []                     # athlete id -> seconds off the ground
var _fall := []                    # athlete id -> the fastest it fell (m/s) this time off the ground
var _skid_all := -10.0             # _sim_t of anyone's last skid
var _duck_until := -1.0            # _clock until which the World bus stays ducked
var _was_state := []
var _stride := []                  # athlete id -> how far into the current step (0..1)
var _own := {}                    # athlete id -> true: a person's own robot (its footsteps are heard)
var _jumped := {}                  # athlete id -> true: a jump event this tick (so leaving the ground isn't a launch)
var _ball_v := Vector3.ZERO
var _ball_p := Vector3.ZERO
var _ball_free := false
var _ball_t := -1.0                # _sim_t of the last bounce sound
var _air_catch := {}               # athlete id -> true: caught a pass in the air and hasn't landed since
var _oops := {}                    # athlete id -> _sim_t it started a dunk from such a catch (an alley-oop on the way)


func _ready() -> void:
	current = self
	_silent = DisplayServer.get_name() == "headless" and not headless_play
	_make_buses()
	for n in SOUNDS:
		var set: Array[AudioStream] = []
		var s := _load(SFX_DIR + n + ".wav", n)
		if s != null:
			set.append(s)
			for v in range(2, VARIANTS + 1):
				var sv := _load(SFX_DIR + "%s-%d.wav" % [n, v], "%s-%d" % [n, v])
				if sv == null:
					loaded.erase("%s-%d" % [n, v])
					break
				set.append(sv)
		_streams[n] = set
	var hum := _first("charge") as AudioStreamWAV
	if hum != null:
		hum.loop_mode = AudioStreamWAV.LOOP_FORWARD
		hum.loop_begin = 0
		hum.loop_end = maxi(1, int(hum.get_length() * hum.mix_rate) - 1)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_voices.append(p)
		_voice_name.append("")
		_voice_t.append(-1.0)
	music = AudioStreamPlayer.new()
	music.bus = &"Music"
	music.volume_db = MUSIC_DB.menu
	add_child(music)
	var ms: AudioStream = _load(MUSIC_FILE, "music")
	if ms is AudioStreamOggVorbis:
		(ms as AudioStreamOggVorbis).loop = true
	if ms != null:
		music.stream = ms
		if not _silent:
			music.play()
	apply_settings()
	get_viewport().gui_focus_changed.connect(func(_c: Control) -> void: ui("move"))


func _exit_tree() -> void:
	if current == self:
		current = null
	# let go of every stream and playback now: a sound still playing at quit would outlive the node
	for p in _voices + [music] + _hums.values():
		if p != null:
			(p as AudioStreamPlayer).stop()
			(p as AudioStreamPlayer).stream = null
	_streams.clear()
	var wi := AudioServer.get_bus_index("World")
	if wi >= 0:
		AudioServer.set_bus_volume_db(wi, 0.0)


## A sound's first (main) take, or null.
func _first(name: String) -> AudioStream:
	var set: Array = _streams.get(name, [])
	return null if set.is_empty() else set[0]


## How many variants a sound has loaded (0: missing).
func variants(name: String) -> int:
	return (_streams.get(name, []) as Array).size()


## The imported resource if Godot has imported the file, else the raw file read directly; null if there's none.
func _load(path: String, key: String) -> AudioStream:
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		s = load(path) as AudioStream
		loaded[key] = "import"
	elif FileAccess.file_exists(path):
		if path.ends_with(".wav"):
			s = AudioStreamWAV.load_from_file(path)
		elif path.ends_with(".ogg"):
			s = AudioStreamOggVorbis.load_from_file(path)
		loaded[key] = "file"
	if s == null:
		loaded[key] = "missing"
	return s


## Master, Music, SFX and World, and their effects (default_bus_layout.tres has them all; this covers a missing
## layout): a gentle limiter on Master, a small arena reverb on SFX.
static func _make_buses() -> void:
	for pair in [["Music", &"Master"], ["SFX", &"Master"], ["World", &"SFX"]]:
		if AudioServer.get_bus_index(pair[0]) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, pair[0])
			AudioServer.set_bus_send(i, pair[1])
	if _effect(0, "AudioEffectHardLimiter") == null:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		lim.release = 0.12
		AudioServer.add_bus_effect(0, lim)
	var si := AudioServer.get_bus_index("SFX")
	if _effect(si, "AudioEffectReverb") == null:
		var rv := AudioEffectReverb.new()
		rv.room_size = 0.45
		rv.damping = 0.6
		rv.spread = 0.6
		rv.hipass = 0.3
		rv.predelay_msec = 28.0
		rv.predelay_feedback = 0.2
		rv.dry = 1.0
		rv.wet = 0.1
		AudioServer.add_bus_effect(si, rv)


## The bus's first effect of that class, or null.
static func _effect(bus: int, cls: String) -> AudioEffect:
	for j in AudioServer.get_bus_effect_count(bus):
		var e := AudioServer.get_bus_effect(bus, j)
		if e != null and e.is_class(cls):
			return e
	return null


## The volume settings (0..1) onto the buses. Called by Game.apply_settings.
static func apply_settings() -> void:
	_make_buses()
	for pair in [["Music", "music_vol"], ["SFX", "sfx_vol"]]:
		var i := AudioServer.get_bus_index(pair[0])
		var v := float(Settings.val(pair[1]))
		AudioServer.set_bus_mute(i, v <= 0.001)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))


## A menu click: "move" (focus moved, a setting stepped), "accept" or "back".
static func ui(kind: String) -> void:
	if current != null:
		current.play("ui_" + kind, 0.0, 1.0, true)


## Starts a sound: db on top of its mix, pitch, and whether it's game-wide (else the caller already attenuated it).
## Picks one of its variants (not the one it played last) and spreads the pitch and volume a little (SOUNDS pv, dv).
func play(name: String, db: float = 0.0, pitch: float = 1.0, _global: bool = true) -> void:
	var set: Array = _streams.get(name, [])
	if set.is_empty():
		return
	var vi := 0
	if set.size() > 1:
		vi = randi() % set.size()
		if vi == int(_last_var.get(name, -1)):
			vi = (vi + 1 + randi() % (set.size() - 1)) % set.size()
	_last_var[name] = vi
	var s: AudioStream = set[vi]
	var spec: Dictionary = SOUNDS[name]
	if name == "ui_move":
		for i in VOICES:   # a button press moves the focus too: that move is part of the press's click
			if _voice_name[i] in ["ui_accept", "ui_back"] and _voices[i].playing and _clock - _voice_t[i] < 0.06:
				return
	var same := []
	var free := -1
	var oldest := 0
	for i in VOICES:
		var on := _voices[i].playing
		if on and _voice_name[i] == name:
			same.append(i)
		if not on and free < 0:
			free = i
		if _voice_t[i] < _voice_t[oldest]:
			oldest = i
	var slot := free
	if same.size() >= int(spec.max):
		slot = same[0]
		for i in same:
			if _voice_t[i] < _voice_t[slot]:
				slot = i
	elif slot < 0:
		slot = oldest
	var p := _voices[slot]
	p.stop()
	p.stream = s
	p.bus = &"SFX" if name in GLOBAL else &"World"
	var dv := float(spec.get("dv", 0.0))
	var pv := float(spec.get("pv", 0.0))
	p.volume_db = float(spec.db) + db + randf_range(-dv, dv)
	p.pitch_scale = clampf(pitch * _rate * (1.0 + randf_range(-pv, pv)), 0.4, 2.0)
	if not _silent:
		p.play()
	_voice_name[slot] = name
	_voice_t[slot] = _clock
	if _replaying:
		var r: Array = replay_plays.get(name, [0, 9.0])
		replay_plays[name] = [int(r[0]) + 1, minf(float(r[1]), p.pitch_scale)]
	else:
		plays[name] = int(plays.get(name, 0)) + 1


## A sound made at pos: quieter the further it is from the nearest listener.
func play_at(name: String, pos: Vector3, db: float = 0.0, pitch: float = 1.0) -> void:
	play(name, db + (0.0 if _replaying else distance_db(pos)), pitch, false)


## A replay starts (a whoosh into a hit, like a broadcast's) or ends (skipped or played out: a quick whoosh back).
func replay(on: bool) -> void:
	if on:
		play("banner", -4.0, 0.9)
	else:
		play("dash", -8.0, 1.15)


## A match event the replay just reached, playing at `speed` (1 normal, Replay.SLOW the slowest): its sounds again,
## pitched down as far as REPLAY_PITCH in the slow motion. Not the ones that belong to the moment rather than the
## play (whistles, the buzzer, overtime).
func replay_event(e: Dictionary, speed: float) -> void:
	if String(e.get("type", "")) in REPLAY_SKIP:
		return
	_rate = lerpf(REPLAY_PITCH, 1.0, clampf(inverse_lerp(Replay.SLOW, 1.0, speed), 0.0, 1.0))
	_replaying = true
	event(e)
	_replaying = false
	_rate = 1.0


## dB down for a sound at pos (0 near the nearest listener, -FAR_DB far away).
func distance_db(pos: Vector3) -> float:
	var best := INF
	for p in listeners():
		best = minf(best, (p as Vector3).distance_to(pos))
	if best == INF:
		return 0.0
	return -FAR_DB * clampf((best - NEAR) / (FAR - NEAR), 0.0, 1.0)


## Whether a person on `team` plays on this PC (a robot with a camera here): who hears that team's play calls.
func team_here(team: int) -> bool:
	if game == null or game.m == null:
		return false
	for p in game.players:
		if (game.m as Match).athletes[int(p.id)].team == team:
			return true
	return false


## Where the sound is heard from: every robot with a camera (people's own), else the ball.
func listeners() -> Array:
	var out := []
	if game == null or game.m == null:
		return out
	var m: Match = game.m
	for p in game.players:
		out.append(m.athletes[int(p.id)].pos)
	if out.is_empty():
		out.append(m.ball.pos)
	return out


func _process(dt: float) -> void:
	_clock += dt
	while not _later.is_empty() and float(_later[0][0]) <= _clock:
		var it: Array = _later.pop_front()
		play(it[1])
	if _tick_at >= 0.0 and _clock - _tick_at > 0.15:
		_stop_hums()   # paused, or the match is over or gone
	var wi := AudioServer.get_bus_index("World")
	if wi >= 0:
		var to := DUCK_DB if _clock < _duck_until else 0.0
		var now := AudioServer.get_bus_volume_db(wi)
		AudioServer.set_bus_volume_db(wi, move_toward(now, to, (DUCK_IN if to < now else DUCK_OUT) * dt))
	if game != null and music != null:
		var mode := "menu"
		var i := int(game.mode)
		if i >= 0 and i < PlayLog.MODES.size():
			mode = PlayLog.MODES[i]
		music.volume_db = move_toward(music.volume_db, float(MUSIC_DB.get(mode, -6.0)), 12.0 * dt)


## Dips the World bus (robots, ball) for DUCK_SECS: a score's horn and crowd get the room.
func duck() -> void:
	_duck_until = _clock + DUCK_SECS


## Whether a duck is on right now.
func ducking() -> bool:
	return _clock < _duck_until


func _after(secs: float, name: String) -> void:
	_later.append([_clock + secs, name])
	_later.sort_custom(func(a, b): return a[0] < b[0])


# --- sim events ---

## One sim event (Game._play_tick hands over every one).
func event(e: Dictionary) -> void:
	if game == null or game.m == null:
		return
	var m: Match = game.m
	var who: Athlete = null
	if e.has("who") and int(e.who) >= 0 and int(e.who) < m.athletes.size():
		who = m.athletes[int(e.who)]
	match String(e.type):
		"kickoff":
			if not e.get("tipoff", false):   # the opening tip-off whistles at the drop instead
				play("whistle")
		"tipoff_count":
			play("ui_move", 0.0, 1.0 if int(e.get("n", 1)) > 1 else 1.2)   # 3, 2 ... 1 a touch higher
		"tipoff_drop":
			play("whistle")
		"goal":
			duck()
			play("swish")
			play("dunk" if e.get("kind", "") == "dunk" else "goal")
			# an alley-oop: the dunker caught a pass in the air and dunked it before coming down
			var oop: bool = e.get("kind", "") == "dunk" and _sim_t - float(_oops.get(int(e.get("by", -1)), -99.0)) < OOP_SECS
			if _noted(e, "sfx_oop", func() -> bool: return oop, false):
				play("oop")
			if not _replaying:
				_oops.clear()
				_air_catch.clear()
		"over":
			play("buzzer")
			_after(1.1, "banner")
		"overtime":
			play("banner")
		"pass", "shot", "dunk_start":
			if who != null:
				# louder and a touch higher the harder it's thrown (the ball has just left the hand)
				var f := clampf((m.ball.vel.length() - 8.0) / 22.0, 0.0, 1.0)
				var nm := "shot" if e.type == "shot" else "throw"
				play_at(nm, who.pos, lerpf(-7.0, 0.0, f), lerpf(0.92, 1.12, f) * randf_range(0.97, 1.03))
				_jumped[who.id] = true   # a dunk leaves the ground on purpose
				# a defender close enough to widen the shot (Match.contest): his hand in the shooter's face, louder and
				# lower the more he widens it (a bigger robot, a Sentinel in his paint)
				if e.type == "shot":
					var k := float(_noted(e, "sfx_contest", func() -> float: return m.contest(who), 1.0))
					if k >= CONTEST_MIN:
						var c := clampf((k - CONTEST_MIN) / (CONTEST_FULL - CONTEST_MIN), 0.0, 1.0)
						play_at("contest", who.pos, lerpf(-7.0, 0.0, c), lerpf(1.06, 0.94, c) * randf_range(0.97, 1.03))
				if e.type == "dunk_start" and not _replaying and _air_catch.has(who.id):
					_oops[who.id] = _sim_t
		"catch":
			if who != null:
				play_at("catch", who.pos, 0.0, randf_range(0.95, 1.05))
				if not _replaying and not who.grounded:
					_air_catch[who.id] = true
		"intercept", "steal":
			# a turnover: snatched out of the air or out of a carrier's hands
			if who != null:
				play_at("steal", who.pos, 0.0, randf_range(0.95, 1.05))
				if e.get("stuffed", false):
					play_at("stuff", who.pos, -2.0, 1.05)
		"block":
			if who != null:
				play_at("catch", who.pos, -3.0, 0.9)
				play_at("stuff", who.pos, -3.0, 1.1)
		"pickup", "give":
			if who != null:
				play_at("pickup", who.pos, 0.0, randf_range(0.95, 1.08))
		"tackle":
			if who != null:
				match String(e.get("move", "")):
					"swipe":
						play_at("swipe", who.pos, 0.0, randf_range(0.95, 1.1))
					"shoulder", "block":
						play_at("lunge", who.pos, -2.0, randf_range(0.97, 1.05) * _pitch(who))
					_:
						play_at("lunge", who.pos, 0.0, randf_range(0.97, 1.03) * _pitch(who))
		"whiff":
			if who != null:
				play_at("whiff", who.pos, 0.0, randf_range(0.95, 1.05))
				# it reached the carrier but not the ball (on the far side, or tucked by a bigger robot): he kept it
				if int(e.get("on", -1)) >= 0:
					var kept: Athlete = m.athletes[int(e.on)]
					play_at("hold", kept.pos, -3.0, randf_range(0.97, 1.03) * _pitch(kept))
		"hit":
			var on: Athlete = m.athletes[int(e.on)]
			if bool(e.get("hard", false)):
				if e.get("stuffed", false):
					play_at("stuff", on.pos, 0.0, randf_range(0.97, 1.03))   # STUFFED: the dunk swatted
				elif not bool(e.get("slam", false)):
					play_at("tackle", on.pos, 0.0, randf_range(0.92, 1.05) * _pitch(on))
				play_at("blowup", on.pos, 0.0, randf_range(0.94, 1.06))
			else:
				play_at("bump", on.pos, -1.0, randf_range(0.9, 1.05) * _pitch(on))
				# knocked aside (or a Sentinel in his paint leaning into it) and still holding the ball
				if _noted(e, "sfx_held", func() -> bool: return on.has_ball, false):
					play_at("hold", on.pos, -1.0, randf_range(0.97, 1.03) * _pitch(on))
		"bump", "strip":
			var on2: Athlete = m.athletes[int(e.on)]
			play_at("bump", on2.pos, 0.0, randf_range(0.95, 1.05) * _pitch(on2))
			if e.type == "strip":
				# the ball knocked loose; STUFFED if it was on its way into a dunk
				play_at("stuff" if e.get("stuffed", false) else "strip", on2.pos, -1.0, randf_range(0.96, 1.04))
			elif e.get("ball", false):
				play_at("hold", on2.pos, -1.0, randf_range(0.97, 1.03) * _pitch(on2))   # a shoulder on a carrier who kept it
		"clash":
			play_at("bump", m.athletes[int(e.a)].pos, -5.0, 0.9)
		"lead_block":
			# a lead block takes hold: the two robots meet, lower and duller than a hit
			var on3: Athlete = m.athletes[int(e.on)]
			play_at("bump", on3.pos, -2.0, randf_range(0.82, 0.9) * _pitch(on3))
		"pick_burst":
			if who != null:
				play_at("boost", who.pos, -3.0, 1.08)   # the interceptor's burst
		"shockwave":
			play_at("shockwave", e.get("pos", who.pos if who != null else Vector3.ZERO))
		"spin", "dash", "truck":
			if who != null:
				play_at(String(e.type), who.pos)
		"ability":
			if who != null:
				var ab := String(e.get("ability", ""))
				if ab in ["boost", "jet", "slam"]:
					play_at(ab, who.pos)
				if ab == "jet":
					_jumped[who.id] = true
		"jump":
			if who != null:
				play_at("jump", who.pos, 0.0, _pitch(who))
				_jumped[who.id] = true
		"fake":
			if who != null:
				play_at("fake", who.pos)
		"call":
			if who != null:
				play_at("call", who.pos, 0.0, _pitch(who))
		"play_call", "kick_call":
			# A set play called (or lined up for a kickoff, a formation: the same chirp) (1-4 / the d-pad, Match.CALLS): its chirp is the team's, so it plays only where a person
			# on the caller's team plays on this PC (online: on every PC with one, from the host's event; never from the
			# press itself, so never twice), at full volume wherever the caller is, like the word on their crosshairs
			# (Game._show_call).
			var nm := "call_" + String(e.get("call", ""))
			if who != null and SOUNDS.has(nm) and team_here(who.team):
				play(nm, 0.0, 1.0, false)
		"def_call":
			# A defence called with the same keys without the ball (Match.DEF_CALLS): its key's chirp, the team's only.
			var nm := "call_" + String(e.get("key", ""))
			if who != null and SOUNDS.has(nm) and team_here(who.team):
				play(nm, 0.0, 1.0, false)
		"chute_open":
			# The inbound chute (the whistle is the "kickoff"'s): the hatch hisses open and the ball lifts out.
			var hatch: Variant = e.get("at", null)
			if hatch is Vector3:
				play_at("jet", hatch, -4.0, 0.72)
		"inbound":
			if who != null:
				play_at("boost", who.pos, -2.0, 1.3)   # picked up out of the chute: the shield goes up
		"shielded":
			# A hit that came off an invincible robot: a dull clonk, the carrier holding on.
			var on4: Variant = m.athletes[int(e.on)] if int(e.get("on", -1)) >= 0 and int(e.on) < m.athletes.size() else null
			if on4 != null:
				play_at("hold", (on4 as Athlete).pos, -3.0, 0.8)
		"inv_end":
			if who != null and e.get("why", "") == "time":
				play_at("whiff", who.pos, -8.0, 1.35)   # the shield gone: open season
		"jump_ball":
			# Robots of both teams going up for the same pass: the clank of bodies meeting, where it was.
			var at: Variant = e.get("pos", null)
			if at is Vector3:
				play_at("bump", at, -3.0, randf_range(0.97, 1.03))


## What this event noted under `key` the first time it was heard; else live() (what the match shows right now), noted
## in the event for the replay's copy and the clients. A replay never looks at the match: `none` if it wasn't noted.
func _noted(e: Dictionary, key: String, live: Callable, none: Variant) -> Variant:
	if not e.has(key):
		if _replaying:
			return none
		e[key] = live.call()
	return e[key]


# --- read off the sim every tick ---

## After every match tick (Game._play_tick, once its events went through event()).
func tick(dt: float) -> void:
	if game == null or game.m == null:
		return
	var m: Match = game.m
	_tick_at = _clock
	_sim_t += dt
	if m != _m:
		_new_match(m)
	_own.clear()
	for p in game.players:
		_own[int(p.id)] = true
	for a in m.athletes:
		_robot(a, dt)
	_jumped.clear()
	_ball(m, dt)
	_charge(m)


func _new_match(m: Match) -> void:
	_m = m
	var n := m.athletes.size()
	_hist = []
	_skid_t = []
	_was_ground = []
	_air = []
	_fall = []
	_was_state = []
	_stride = []
	for i in n:
		_hist.append([])
		_skid_t.append(_sim_t - 10.0)
		_was_ground.append(true)
		_air.append(0.0)
		_fall.append(0.0)
		_was_state.append(Athlete.State.RUN)
		_stride.append(0.0)
	_ball_free = false
	_air_catch.clear()
	_oops.clear()
	_stop_hums()
	play("banner")


func _robot(a: Athlete, dt: float) -> void:
	var i := a.id
	var flat := Vector3(a.vel.x, 0, a.vel.z)
	var hist: Array = _hist[i]
	# skid: a hard cut or stop on the ground at speed, in an ordinary run (the moves have their own sounds)
	if a.grounded and a.state == Athlete.State.RUN:
		hist.append(flat)
		if hist.size() > SKID_WIN:
			hist.pop_front()
		if hist.size() == SKID_WIN and _sim_t - float(_skid_t[i]) > SKID_GAP and _sim_t - _skid_all > SKID_ALL:
			var old: Vector3 = hist[0]
			var top := 0.0
			for v in hist:
				top = maxf(top, (v as Vector3).length())
			var fast := SKID_FAST * Athlete.pace
			var cut := old.length() >= fast and flat.length() > 2.5 * Athlete.pace and old.angle_to(flat) >= SKID_ANGLE
			var stop := old.length() >= fast + 2.0 * Athlete.pace and flat.length() < 1.5
			if (cut or stop) and distance_db(a.pos) > SKID_NEAR:
				_skid_t[i] = _sim_t
				_skid_all = _sim_t
				var f := clampf((top - fast) / (5.0 * Athlete.pace), 0.0, 1.0)
				play_at("skrrt", a.pos, lerpf(-5.0, 0.0, f), _pitch(a))
				hist.clear()
	else:
		hist.clear()
	# take-off from the lip (not a jump), and landings
	if _was_ground[i] and not a.grounded and not _jumped.has(i) and a.vel.length() > 5.0 \
			and Arena.hole_dist(a.pos) < Arena.HOLE_IN + 1.5:
		play_at("launch", a.pos, 0.0, _pitch(a))
	if not a.grounded:
		_air[i] = float(_air[i]) + dt
		_fall[i] = maxf(float(_fall[i]), -a.vel.y)
	elif not _was_ground[i]:
		_air_catch.erase(i)   # down without dunking it: no alley-oop
		var fall := float(_fall[i])
		var drop := maxf(DROP_V, Athlete.JUMP_V * a.jump_mult * DROP_JUMP)
		if (fall >= drop or float(_air[i]) >= DROP_AIR) and not a.is_down():
			play_at("land", a.pos, lerpf(-5.0, 0.0, clampf((fall - drop) / 6.0, 0.0, 1.0)), _pitch(a))
		_air[i] = 0.0
		_fall[i] = 0.0
		_stride[i] = 0.0
	_was_ground[i] = a.grounded
	# flying back together after being blown apart
	if a.state == Athlete.State.GETUP and _was_state[i] != Athlete.State.GETUP:
		play_at("reassemble", a.pos, 0.0, randf_range(0.95, 1.05))
	_was_state[i] = a.state
	# footsteps: only a person's own robot, only while it sprints, one per stride, quiet
	if _own.has(i) and a.grounded and (a.state == Athlete.State.RUN or a.state == Athlete.State.TRUCK) \
			and a.intent.sprint and flat.length() > STEP_SPRINT * Athlete.pace:
		_stride[i] = float(_stride[i]) + (float(CADENCE.get(a.role, 1.7)) + 0.05 * flat.length()) * dt
		if float(_stride[i]) >= 1.0:
			_stride[i] = 0.0
			play("step", 0.0 if a.role == "crusher" else -2.0, _pitch(a), false)
	else:
		_stride[i] = 0.6   # the first stride of a sprint comes quickly


func _ball(m: Match, dt: float) -> void:
	var b := m.ball
	var free := b.holder == null
	var in_hole := Arena.hole_dist(b.pos) < Arena.HOLE_R and b.pos.y < Arena.HOLE_Y - 0.3
	if free and _ball_free and not in_hole and b.pos.distance_to(_ball_p) < 3.0:
		var hit := b.vel - (_ball_v + Vector3.DOWN * Ball.GRAVITY * dt)
		var dv := hit.length()
		if dv > BOUNCE_DV and _sim_t - _ball_t > 0.05:
			_ball_t = _sim_t
			var nm := "ball_floor"
			var hd := Arena.hole_dist(b.pos)
			if absf(b.pos.x) > Arena.HALF_WID - 0.6 or absf(b.pos.z) > Arena.BACK_Z - 0.6:
				nm = "ball_glass"
			elif absf(hd - Arena.HOLE_R) < 0.6 and absf(b.pos.y - Arena.HOLE_Y) < 0.8:
				nm = "rim"
			elif Arena.ground_normal(b.pos.x, b.pos.z).y < 0.97:
				nm = "ball_ramp"
			var f := clampf((dv - BOUNCE_DV) / 16.0, 0.0, 1.0)
			play_at(nm, b.pos, lerpf(-16.0, 0.0, f), lerpf(0.94, 1.06, f) * randf_range(0.96, 1.04))
	_ball_free = free
	_ball_v = b.vel
	_ball_p = b.pos


## A person's throw being held: a hum that rises with the power meter and falls back with it.
func _charge(m: Match) -> void:
	var s: AudioStream = _first("charge")
	for p in game.players:
		var a: Athlete = m.athletes[int(p.id)]
		var on := s != null and a.has_ball and a.charge >= 0.0 and m.aiming(a)
		var h: AudioStreamPlayer = _hums.get(a.id)
		if not on:
			if h != null and _hum_on.has(a.id):
				h.stop()
				_hum_on.erase(a.id)
			continue
		if h == null:
			h = AudioStreamPlayer.new()
			h.bus = &"World"
			h.stream = s
			add_child(h)
			_hums[a.id] = h
		var pw := Match.throw_power(a)
		h.pitch_scale = lerpf(0.7, 1.6, pw)
		h.volume_db = float(SOUNDS.charge.db) + lerpf(-6.0, 0.0, pw) + distance_db(a.pos)
		if not _hum_on.has(a.id):
			_hum_on[a.id] = true
			if not _silent:
				h.play()
			plays["charge"] = int(plays.get("charge", 0)) + 1


## Whether this robot's charge hum is running.
func hum_on(id: int) -> bool:
	return _hum_on.has(id)


func _stop_hums() -> void:
	for id in _hums:
		(_hums[id] as AudioStreamPlayer).stop()
	_hum_on.clear()


## Heavier robots sound lower.
static func _pitch(a: Athlete) -> float:
	return float(PITCH.get(a.role, 1.0))
