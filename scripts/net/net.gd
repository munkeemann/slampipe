class_name Net
extends Node
## Online play. One PC hosts: it runs the real match and the bots, exactly as in couch play. Others join over the
## internet or the home network (ENet, UDP, port 7777 unless Settings says otherwise) and play their robots from their
## own PCs; each end's couch can split the screen as usual.
##
## The host (Game, with this node as its child "Net"):
##   - takes joins on its join screen: a joining PC's devices press join / team / spot / robot / leave like local
##     ones ("net<peer>:kb1", "net<peer>:pad0", ...; Start is the host's), and every change goes out as LOBBY (who is
##     on which card and the robot they picked: a client works out the bots' robots from it as the host does);
##   - at Start sends START (the seed, who plays which card, both teams' line-ups, its shot power and pass speed: the
##     host's settings rule, a keyframe of the whole match);
##   - every tick puts each remote person's latest Intent into their robot before Match.step: move, sprint, throw
##     held, the camera's aim ray, their own control modes (directional passing and tackles, and their numbers), and
##     the one-tick presses (jump, melee, ability, pass, a set play's call) as counters, so a lost packet loses no
##     press (the call's kind rides along: the last one pressed). A robot whose
##     PC goes quiet keeps its last intent for SILENT_HOLD, then a bot plays it until its intents come back; a PC that
##     leaves hands its robots to bots for good;
##   - after every step sends a snapshot (scripts/net/snap.gd: the state as it changed, unreliable) and that step's
##     events (reliable), and STATUS when it stops stepping (paused, a replay, the final score) or starts again.
## A client:
##   - keeps a mirror Match it never steps. Each tick it writes the next host tick into it from its snapshot buffer,
##     a few ticks behind the newest (the jitter buffer: DELAY_START ticks, more after a stall), and hands Game that
##     tick's events, so the robot views, cameras, HUD, sounds and its own goal replays work as on the host;
##   - reads its own devices and cameras into its robots' intents (aim included) and sends them every tick.
## Both ends must run the same build: HELLO carries PROTO and the commit (PlayLog.git_head), and the host refuses a
## mismatch with a message saying which version each has. If the host leaves, clients go back to the menu and say so.
## Not here: prediction, lag compensation, NAT punch-through, relays (see README, Playing online).

# 1: the first online play. 2: START carries both teams' line-ups and the host's shot power and pass speed, LOBBY the
# robots people picked. 3: INTENT has a fifth press counter, a set play's call, and the last call's kind in flag bits
# 3-5 (Match.CALLS index + 1). 4: INTENT carries each person's own try-out modes (Settings' Developer page): flag bits
# 6-7 directional passing and tackles, and three bytes after the aim, their hoop wedge, pass cone and contact arc in
# whole degrees (Intent.dir_pass ...). 5: the pace (12 Dec: faster robots, the ramp; START carries the host's).
# 6: START also carries the host's kickoff rules (kickoff, kick_time, kick_onside: the Developer page's KICKOFF
# tab, the match's for everyone), and the ball's kickoff state rides in every snapshot. 7: START also carries the
# host's contact rules ("rules": Match.rules(), the Developer page's CONTACT tab: sacks, lead blocks and the pick-six
# burst with their numbers), the match's for everyone. 8: INTENT has one more byte after the mode bytes, more modes
# (bit 0: Defensive calls, Intent.def_calls, each person's own), and START's "rules" carries the host's jump-ball rule
# too (Match.JUMP_RULES: the Developer page's DEFENCE tab).
# 9: START carries the host's restart after a score ("restart":
# Match.restart_rules(): inbound / kickoff / classic, the inbound chute's numbers and the kickoff's, the Developer page's
# RESTART tab) in place of the kickoff's three, and the ball's chute and each robot's invincibility ride in snapshots.
const PROTO := 9
const DEFAULT_PORT := 7777
const MAX_PEERS := 5
const CONNECT_SECS := 8.0        # a client gives up connecting after this long
const SILENT_HOLD := 0.5         # s: a remote robot keeps its last intent this long after its PC goes quiet, then a bot
const FIRST_GRACE := 3.0         # s: before a PC's first intent arrives its robot stands still this long
const PEER_TIMEOUT := [32, 4000, 8000]   # ENet: a peer that stops answering is dropped after 4 to 8 s
const DELAY_START := 4           # ticks a client draws behind the newest snapshot (66 ms)...
const DELAY_MIN := 3
const DELAY_MAX := 18            # ...growing by one after every stall, back down after a calm while
const CALM_TICKS := 600
const CATCH_UP := 5              # ticks further behind than wanted before a client skips one to catch up
const JUMP := 90                 # ticks behind: jump straight to the newest
const KEEP := 150                # ticks of snapshots a client keeps
const RECENT_MAX := 5
const CFG := "user://online.cfg"

enum Role { OFF, HOST, CLIENT }
const MODE_LOBBY := 0            # Game.Mode.LOBBY and PAUSE (game.gd's enum, in its order)
const MODE_PAUSE := 2
const MODE_MATCH := 1
enum Msg { HELLO = 1, WELCOME, REFUSE, LOBBY, PRESS, START, SNAP, EVENTS, INTENT, STATUS, BYE }
## What a joining PC's devices may press on the host's join screen (Game._lobby_input does them; Start is the host's).
const LOBBY_PRESSES := ["join", "left", "right", "up", "down", "back", "cancel", "pick_prev", "pick_next"]

var game: Node                   # scripts/game.gd
var role := Role.OFF
var port := DEFAULT_PORT
var address := ""                # client: who it joined
var status := ""                 # the join screen's status line
var status_bad := false
var my_id := 0
var build := {}                  # this build: PlayLog.git_head() (or --net-build= for tests)
var host_build := {}             # client: the host's
var verbose := false             # print what happens (command-line host / join, tools)
var test := false                # --net-test: the host's bots shoot straight (goals come sooner), the client runs a
								 # scripted move, both print the robots every POS_EVERY ticks
const POS_EVERY := 10
const TICK := 1.0 / 60.0         # the sim's tick (physics_ticks_per_second)

var _peer: ENetMultiplayerPeer
var _connecting := -1.0          # client: seconds spent connecting (-1: not connecting)
var _match_n := 0                # which match (both ends count: START carries it)
var _snap := NetSnap.new()

# host
var _peers := {}                 # peer id -> {ok, build, kick: msec or -1}
var _presses := {}               # remote device -> Array of press batches (the lobby; one batch a tick)
var _remote := {}                # athlete id -> {peer, dev, person, got, has, seq, move, sprint, shoot, away,
								 #   pass_dir, aim, from, cnt, pend, bot, botted, gone}
var _tick := 0                   # ticks stepped this match
var _stepped := false            # stepped since the last begin_tick
var _hold := true
var _paused := false
var _last_lobby := ""

# client
var _known: Array = []           # the latest snapshot, decoded (NetSnap.grab's shape)
var _buf := {}                   # host tick -> state
var _events := {}                # host tick -> events
var _late: Array[Dictionary] = []  # events that came after their tick was drawn
var _early: Array = []           # snapshots that came before their START
var _latest := -1
var _rt := -1                    # the host tick drawn now
var _first := 0
var _delay := DELAY_START
var _calm := 0
var _cnt := {}                   # athlete id -> press counters [jump, melee, ability, pass, call]
var _call_k := {}                # client: athlete id -> the last call pressed (Match.CALLS index + 1)
var _seq := 0
var host_hold := false           # the host isn't stepping (paused, replay, final score)
var host_paused := false
var host_replays := true         # the host shows replays (its setting decides for everyone)
var advanced := false            # the last client_advance drew a new tick
var stalls := 0                  # (tools) ticks a client had nothing new to draw while the host was playing
var skips := 0                   # (tools) ticks a client skipped to catch up
var _test_move := {}             # client --net-test: {id, from, to, calls}
var _leave_at := -1.0
var _leave_goal := false         # --leave-after=goal: leave LEAVE_GOAL s after the first goal (its replay over)
const LEAVE_GOAL := 12.0
const LEAVE_CALL_WAIT := 15.0    # --net-test client: up to this much longer, for its test call (_test_call_wait)
var _pending := []               # client: packets that came in with the host's disconnect (see _stash)
const BYE_GAP := 100             # ms between a goodbye leaving and the connection closing (so it lands first)
var _held := {}                  # client: athlete id -> ticks this PC has held throw (for its wind-up, see _own_charge)
var _rematch_at := -1.0          # --net-rematch-at=SECONDS (a test host): a rematch that far into the first match
var _goal_at := -1.0             # --net-goal-at=SECONDS (a test host): drop the ball into a hole then, until one counts
const ALONE_QUIT := 6.0          # --net-test host: quit this long after the last online PC left
var _fakes_sent := false
var _pick := ""                  # --net-pick=ROLE (a test client): its first --humans bot picks this robot, then the rest join
var _pick_step := 0
var bytes_sent := 0              # (tools) payload bytes and packets this PC sent, and snapshots
var packets_sent := 0
var snap_bytes := 0
var snaps := 0
var events_in := {}              # (tools) client: events handed to Game, by type
static var fake_ips: Array = []      # tools: stand-in addresses for the host's line (tools/ui_shot.gd)
static var fake_recent: Array = []   # tools: stand-in recent hosts
var _filling := true             # client: waiting for the buffer to fill (the start, after a stall)
var _t := 0.0


func _ready() -> void:
	build = PlayLog.git_head()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--net-build="):
			build = {"commit": a.substr(12), "build": ""}
		elif a == "--net-test":
			test = true
		elif a.begins_with("--net-rematch-at="):
			_rematch_at = float(a.substr(17))
		elif a.begins_with("--net-goal-at="):
			_goal_at = float(a.substr(14))
		elif a == "--leave-after=goal":
			_leave_goal = true
		elif a.begins_with("--net-pick="):
			_pick = a.substr(11)
		elif a.begins_with("--leave-after="):
			_leave_at = float(a.substr(14))


func _exit_tree() -> void:
	stop("The host closed the game.")


func is_host() -> bool:
	return role == Role.HOST


func is_client() -> bool:
	return role == Role.CLIENT


func online() -> bool:
	return role != Role.OFF


func _log(s: String) -> void:
	if verbose:
		print("net: %s %s" % ["H" if role == Role.HOST else ("C" if role == Role.CLIENT else "-"), s])


# --- starting and stopping ---

## Hosts on this port. "" when it's up, else what went wrong (for the person).
func host(p: int) -> String:
	stop()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(p, MAX_PEERS)
	if err != OK:
		return "Couldn't host on port %d (%s). Another program may be using it: pick another port in Settings." % [p,
				error_string(err)]
	_peer = peer
	peer.peer_connected.connect(_on_connected)
	peer.peer_disconnected.connect(_on_disconnected)
	role = Role.HOST
	port = p
	my_id = 1
	_peers.clear()
	_presses.clear()
	_remote.clear()
	_last_lobby = ""
	_hold = true
	_log("hosting on port %d, build %s" % [p, build_text(build)])
	return ""


## Starts joining a host. addr may be "name", "1.2.3.4" or "1.2.3.4:7777" (its port wins). "" when it's trying (the
## status line follows it), else what went wrong.
func join(addr: String, p: int) -> String:
	stop()
	var a := addr.strip_edges().replace(" ", "")
	if a.count(":") == 1:
		var pp := a.get_slice(":", 1)
		if pp.is_valid_int():
			p = int(pp)
		a = a.get_slice(":", 0)
	if a == "":
		return "Type the host's address first."
	if p <= 0 or p > 65535:
		return "The port has to be a number from 1 to 65535."
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(a, p)
	if err != OK:
		return "Couldn't find %s (%s). Check the address." % [a, error_string(err)]
	_peer = peer
	peer.peer_disconnected.connect(_stash)
	role = Role.CLIENT
	address = a
	port = p
	_connecting = 0.0
	_match_n = 0
	_clear_mirror()
	host_hold = false
	host_paused = false
	_set_status("Connecting to %s, port %d ..." % [a, p], false)
	_log("joining %s:%d, build %s" % [a, p, build_text(build)])
	return ""


## Leaves online play (both ends; nothing when off). A host tells its clients why first.
func stop(why: String = "The host left the game.") -> void:
	if _peer == null:
		role = Role.OFF
		return
	if _peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		var said := false
		if role == Role.HOST and not _peers.is_empty():
			_broadcast(Msg.BYE, {"why": why})
			said = true
		elif role == Role.CLIENT and _connecting < 0.0:
			_send(1, Msg.BYE, {})
			said = true
		if said:
			# Out now, and a moment before the disconnect follows it (else the other end may get both at once and
			# ENet drops the goodbye with the connection).
			(_peer as ENetMultiplayerPeer).host.flush()
			OS.delay_msec(BYE_GAP)
		_peer.close()
	_log("stopped")
	_peer = null
	role = Role.OFF
	my_id = 0
	_connecting = -1.0
	_peers.clear()
	_presses.clear()
	_remote.clear()
	_clear_mirror()


func _clear_mirror() -> void:
	_known = []
	_buf.clear()
	_events.clear()
	_late.clear()
	_early.clear()
	_latest = -1
	_rt = -1
	_cnt.clear()
	_call_k.clear()
	_held.clear()
	_pending.clear()


func _set_status(s: String, bad: bool) -> void:
	status = s
	status_bad = bad


# --- every tick ---

## First thing every physics tick (Game.step_tick): the network's news.
func begin_tick(dt: float) -> void:
	_t += dt
	if _peer == null:
		return
	_peer.poll()
	if _peer == null:
		return
	# Packets first: a host's goodbye (why it went) comes just before its disconnect.
	var got := _pending
	_pending = []
	if _peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		while _peer.get_available_packet_count() > 0:
			got.append([_peer.get_packet_peer(), _peer.get_packet()])
	for g in got:
		if _peer == null:
			return
		_on_packet(g[0], g[1])
	if _peer == null:
		return
	if role == Role.CLIENT:
		var st := _peer.get_connection_status()
		if _connecting >= 0.0:
			if st == MultiplayerPeer.CONNECTION_CONNECTED:
				_connecting = -1.0
				_set_status("Connected. Checking that both games are the same version ...", false)
				_send(1, Msg.HELLO, {"proto": PROTO, "build": build})
				_log("connected, hello sent")
			elif st == MultiplayerPeer.CONNECTION_DISCONNECTED or _connecting > CONNECT_SECS:
				_fail("No answer from %s, port %d. Check the address, that the host picked Host and is on the join " \
						% [address, port] + "screen, and Tailscale or the port forwarding (see the README).")
				return
			else:
				_connecting += dt
		elif st == MultiplayerPeer.CONNECTION_DISCONNECTED:
			_lost("The connection to the host dropped.")
			return
		if _leave_at > 0.0 and _t >= _leave_at and not _test_call_wait():
			_leave_at = -1.0
			_log("leaving (--leave-after)" + summary())
			if test and game._quit_after > 0.0:
				game._quit_after = minf(game._quit_after, game._t + 2.0)   # a test run: nothing more to see here
			game.enter_menu()
			return
	if role == Role.HOST:
		if _rematch_at > 0.0 and game.mode == MODE_MATCH and game.m != null and game.m.time >= _rematch_at:
			_rematch_at = -1.0
			_log("test: rematch")
			game._start_match()   # as the final score's Rematch does
		_host_status()
		var now := Time.get_ticks_msec()
		for id in _peers.keys():
			var kick: int = _peers[id].kick
			if kick >= 0 and now >= kick and _peer != null:
				_peers[id].kick = -1
				_peer.disconnect_peer(id)


## Client: the host's connection went. ENet drops what's still queued when it closes, so keep it for begin_tick.
func _stash(_id: int) -> void:
	while _peer != null and _peer.get_available_packet_count() > 0:
		_pending.append([_peer.get_packet_peer(), _peer.get_packet()])


func _fail(why: String) -> void:
	_log("failed: " + why)
	stop()
	_set_status(why, true)
	if game != null:
		game.net_failed(why)


func _lost(why: String) -> void:
	_log("lost: " + why)
	stop()
	if game != null:
		game.net_lost(why)


# --- messages ---

func _send(to: int, type: int, d: Dictionary) -> void:
	_send_raw(to, _pack(type, d), true)


func _pack(type: int, d: Dictionary) -> PackedByteArray:
	var b := PackedByteArray([type])
	b.append_array(var_to_bytes(d))
	return b


func _send_raw(to: int, bytes: PackedByteArray, reliable: bool) -> void:
	if _peer == null:
		return
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable \
			else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	_peer.transfer_channel = 0   # ENet keeps reliable and unreliable packets on channels of their own
	_peer.set_target_peer(to)
	_peer.put_packet(bytes)
	bytes_sent += bytes.size()
	packets_sent += 1


## Host: to every client that passed the version check.
func _broadcast(type: int, d: Dictionary) -> void:
	var bytes := _pack(type, d)
	for id in _peers:
		if _peers[id].ok:
			_send_raw(id, bytes, true)


func _broadcast_raw(bytes: PackedByteArray, reliable: bool) -> void:
	for id in _peers:
		if _peers[id].ok:
			_send_raw(id, bytes, reliable)


func _on_packet(from: int, pkt: PackedByteArray) -> void:
	if pkt.is_empty():
		return
	var type := pkt[0]
	if type == Msg.SNAP:
		if role == Role.CLIENT and from == 1:
			_on_snap(pkt)
		return
	if type == Msg.INTENT:
		if role == Role.HOST and _peers.has(from) and _peers[from].ok:
			_on_intent(from, pkt)
		return
	var d: Variant = bytes_to_var(pkt.slice(1))
	if not (d is Dictionary):
		return
	if role == Role.HOST:
		match type:
			Msg.HELLO:
				_on_hello(from, d)
			Msg.PRESS:
				if _peers.has(from) and _peers[from].ok:
					var dev := "net%d:%s" % [from, String(d.get("dev", ""))]
					var p := []
					for x in d.get("p", []):
						if String(x) in LOBBY_PRESSES:
							p.append(String(x))
					if not _presses.has(dev):
						_presses[dev] = []
					(_presses[dev] as Array).append(p)
			Msg.BYE:
				_on_disconnected(from)
				_peer.disconnect_peer(from)
	elif role == Role.CLIENT and from == 1:
		match type:
			Msg.WELCOME:
				my_id = int(d.get("id", _peer.get_unique_id()))
				host_build = d.get("build", {})
				_set_status("Connected.", false)
				remember(address, port)
				_log("welcome, id %d" % my_id)
			Msg.REFUSE:
				_fail(String(d.get("why", "The host refused.")))
			Msg.LOBBY:
				_log("lobby: %d joined" % (d.get("joined", []) as Array).size())
				game.net_lobby(d)
				if game.fake_humans > 0:
					_test_join(d.get("joined", []))
			Msg.START:
				_on_start(d)
			Msg.EVENTS:
				if int(d.get("n", -1)) == _match_n:
					var k := int(d.get("k", 0))
					var evs: Array = d.get("ev", [])
					if k <= _rt:
						for e in evs:
							_late.append(e)
					else:
						if not _events.has(k):
							_events[k] = []
						(_events[k] as Array).append_array(evs)
			Msg.STATUS:
				host_hold = bool(d.get("hold", false))
				host_paused = bool(d.get("paused", false))
			Msg.BYE:
				_lost(String(d.get("why", "The host left the game.")))


## Tools: --humans=N bots on this PC take spots the first time the join screen shows. With --net-pick=ROLE the first
## one joins, picks that robot through the host (pick_next presses, one a tick there) and only then do the others join
## (the host may start as soon as they're all in).
func _test_join(list: Array) -> void:
	var first := {}
	var mine := 0
	for j in list:
		if String(j.device).begins_with("net%d:" % my_id):
			mine += 1
			if String(j.device) == "net%d:fake0" % my_id:
				first = j
	if _pick == "" or not (_pick in Match.LINEUP):
		if mine == 0 and not _fakes_sent:
			_fakes_sent = true
			for k in game.fake_humans:
				send_press("fake%d" % k, ["join"])
		return
	if _pick_step == 0 and mine == 0:
		_pick_step = 1
		send_press("fake0", ["join"])
	elif _pick_step == 1 and not first.is_empty():
		_pick_step = 2
		var n := posmod(Match.LINEUP.find(_pick) - Match.LINEUP.find(game.person_role(first)), Match.LINEUP.size())
		_log("test: fake0 picks %s (%d presses)" % [_pick, n])
		for i in n:
			send_press("fake0", ["pick_next"])
	if _pick_step == 2 and not first.is_empty() and game.person_role(first) == _pick:
		_pick_step = 3
		_log("test: fake0 plays %s on the host's join screen" % _pick)
		for k in range(1, game.fake_humans):
			send_press("fake%d" % k, ["join"])


## [orange's roles, teal's] as one line for the log.
static func lineup_text(lines: Array) -> String:
	return "orange %s teal %s" % [",".join(PackedStringArray(lines[0])), ",".join(PackedStringArray(lines[1]))]


# --- host: joining ---

func _on_connected(id: int) -> void:
	_peers[id] = {"ok": false, "build": {}, "kick": -1}
	var pp := _peer.get_peer(id)
	if pp != null:
		pp.set_timeout(PEER_TIMEOUT[0], PEER_TIMEOUT[1], PEER_TIMEOUT[2])
	_log("peer %d connected" % id)


func _on_hello(from: int, d: Dictionary) -> void:
	if not _peers.has(from):
		return
	var theirs: Dictionary = d.get("build", {})
	var why := ""
	if int(d.get("proto", -1)) != PROTO:
		why = "Update your game: the host's Slampipe speaks online version %d, yours %d. Both need the same release." \
				% [PROTO, int(d.get("proto", -1))]
	elif String(theirs.get("commit", "")) != "" and String(build.get("commit", "")) != "" \
			and String(theirs.commit) != String(build.commit):
		why = "Update your game: the host has %s, you have %s. Both need the same release." % [build_text(build),
				build_text(theirs)]
	if why != "":
		_send(from, Msg.REFUSE, {"why": why})
		_peers[from].kick = Time.get_ticks_msec() + 1500
		_log("refused peer %d: %s" % [from, why])
		return
	_peers[from].ok = true
	_peers[from].build = theirs
	_send(from, Msg.WELCOME, {"id": from, "build": build})
	_log("peer %d ok (build %s)" % [from, build_text(theirs)])
	if game.mode == MODE_LOBBY:
		_last_lobby = ""
		lobby_changed()
	elif game.m != null:
		# A match is on: they watch it from here (and pick a robot on the next join screen).
		_send(from, Msg.START, _start_msg(true))
	if game.mode == MODE_LOBBY:
		game.refresh_lobby()


func _on_disconnected(id: int) -> void:
	if not _peers.has(id):
		return
	var was_ok: bool = _peers[id].ok
	_peers.erase(id)
	if role != Role.HOST:
		return
	var pre := "net%d:" % id
	for j in game.joined.duplicate():
		if String(j.device).begins_with(pre):
			game.joined.erase(j)
	for dev in _presses.keys():
		if String(dev).begins_with(pre):
			_presses.erase(dev)
	var robots := []
	for aid in _remote:
		var r: Dictionary = _remote[aid]
		if r.peer == id and not r.gone:
			r.gone = true
			robots.append(aid)
	_log("peer %d left%s" % [id, (": athletes %s -> bot" % str(robots)) if not robots.is_empty() else ""])
	if test and was_ok and peer_count() == 0 and game._quit_after > 0.0:
		game._quit_after = minf(game._quit_after, game._t + ALONE_QUIT)   # a test run: see the bot take over, then stop
	if game.mode == MODE_LOBBY:
		game.refresh_lobby()
	elif not robots.is_empty() and was_ok:
		game.hud.toast("ONLINE PLAYER LEFT  -  A BOT PLAYS ON", Color(1.0, 0.85, 0.35), 2.0)


## Host: who's on the join screen changed (or it just opened): tell the clients.
func lobby_changed() -> void:
	if role != Role.HOST:
		return
	var d := {"joined": game.joined.duplicate(true), "skill": game.skill_i}
	var key := var_to_str(d)
	if key == _last_lobby:
		return
	_last_lobby = key
	_broadcast(Msg.LOBBY, d)


## Host: the join screen opened again: the next lobby_changed goes out even if nothing changed.
func lobby_entered() -> void:
	_last_lobby = ""


## Host: the remote presses for this tick (device -> Array of press names), one batch per device.
func take_presses() -> Dictionary:
	var out := {}
	for dev in _presses.keys():
		var q: Array = _presses[dev]
		if q.is_empty():
			_presses.erase(dev)
			continue
		var p: Array[String] = []
		for x in q.pop_front():
			p.append(x)
		out[dev] = p
	return out


## Client: this PC's device pressed these on the join screen (the host does them).
func send_press(dev: String, p: Array) -> void:
	if role == Role.CLIENT and _connecting < 0.0:
		_send(1, Msg.PRESS, {"dev": dev, "p": p})


## Host: how many joined PCs are connected.
func peer_count() -> int:
	var n := 0
	for id in _peers:
		if _peers[id].ok:
			n += 1
	return n


# --- devices ---

## The device this PC plays a joined spot with, or "" when another PC plays it (or nobody does here).
func local_device(dev: String) -> String:
	if role == Role.CLIENT:
		var pre := "net%d:" % my_id
		return dev.substr(pre.length()) if dev.begins_with(pre) else ""
	return "" if dev.begins_with("net") else dev


## This PC's device as the host names it.
func my_device(dev: String) -> String:
	return "net%d:%s" % [my_id, dev] if role == Role.CLIENT else dev


## What the join screen says under a person's tag.
func device_label(dev: String) -> String:
	if dev.begins_with("net"):
		var peer := int(dev.substr(3).get_slice(":", 0))
		var d := dev.get_slice(":", 1)
		var what := "bot camera" if d.begins_with("fake") else Controls.label_for(d)
		if role == Role.CLIENT and peer == my_id:
			return "You: " + what
		return "Online: " + what
	if role == Role.CLIENT:
		return "Host: " + Controls.label_for(dev)
	return Controls.label_for(dev)


# --- host: the match ---

## Host: a match is about to be set up (Game._start_match): no remote robots yet, a new match number.
func before_match() -> void:
	_remote.clear()
	if role == Role.HOST:
		_match_n += 1
		_tick = 0
		_snap.reset()


## Host: athlete a is played from another PC with this device ("net<peer>:<dev>").
func remote_player(a: Athlete, dev: String) -> void:
	if role != Role.HOST:
		return
	var peer := int(dev.substr(3).get_slice(":", 0))
	var person := not dev.get_slice(":", 1).begins_with("fake")
	a.human = person
	_remote[a.id] = {"peer": peer, "dev": dev, "person": person, "got": Time.get_ticks_msec(), "has": false,
			"seq": -1, "move": Vector3.ZERO, "sprint": false, "shoot": false, "away": false, "pass_dir": Vector3.ZERO,
			"aim": Vector3.ZERO, "from": Vector3.ZERO, "cnt": PackedByteArray([0, 0, 0, 0, 0]),
			"dir_pass": false, "dir_tackle": false, "wedge": Match.HOOP_WEDGE, "pass_cone": Match.PASS_CONE,
			"contact_arc": Match.CONTACT_ARC, "def_calls": false,
			"pend": PackedInt32Array([0, 0, 0, 0, 0]), "call": "", "bot": null, "botted": false,
			"gone": not _peers.has(peer)}


## Host: whether another PC plays athlete id.
func drives(id: int) -> bool:
	return _remote.has(id)


## The match was set up (end of Game._start_match). Host: START to every client (the seed, who plays what, a keyframe).
func match_started() -> void:
	if role != Role.HOST:
		return
	_stepped = true
	_hold = false
	_broadcast(Msg.START, _start_msg(false))
	var roster := []
	for id in _remote:
		roster.append("athlete %d <- %s (%s, %s)" % [id, _remote[id].dev, game.tags.get(id, ""), game.m.athletes[id].role])
	_log("match %d start, seed %d, shot power %.2f, pass speed %.2f, line-ups %s, pace %.2f (ramp %.2f s%s, mounds %.1f), %d people online: %s"
			% [_match_n, game.m.rng.seed, game.m.shot_power, game.m.pass_speed, lineup_text(game.m.lineups()),
			game.m.speed_scale, game.m.accel_ramp, "" if game.m.accel_curve else " off", game.m.mound_fix, _remote.size(),
			", ".join(roster)])
	_log_restart_rules()
	_log_contact_rules()
	if test:
		game.m.shot_error_scale = 0.0   # --net-test: bots shoot straight, so goals come soon


## The contact rules for the log (tools/net_check.py reads it): "sacks on, lead blocks off, pick-six burst on (sack
## stagger 1.50, block lock 1.00, pancake ratio 2.00, burst time 1.00, burst speed 1.30)".
static func rules_text(r: Dictionary) -> String:
	var flag := func(k: String) -> String: return "on" if r.get(k, false) else "off"
	return "sacks %s, lead blocks %s, pick-six burst %s (sack stagger %.2f, block lock %.2f, pancake ratio %.2f, burst time %.2f, burst speed %.2f); jump balls %s (margin %.0f, window %.2f)" % [
			flag.call("sacks"), flag.call("lead_blocks"), flag.call("pick_burst"), float(r.get("sack_stagger", 0.0)),
			float(r.get("block_lock", 0.0)), float(r.get("pancake_ratio", 0.0)), float(r.get("burst_time", 0.0)),
			float(r.get("burst_speed", 0.0)), flag.call("jump_balls"), float(r.get("jb_margin", 0.0)),
			float(r.get("jb_window", 0.0))]


func _start_msg(full_now: bool) -> Dictionary:
	var key := _snap.encode(NetSnap.grab(game.m), _tick, true)
	return {"n": _match_n, "seed": game.m.rng.seed, "roster": game.joined.duplicate(true), "lineups": game.m.lineups(),
			"skill": game.skill_i, "replays": bool(Settings.val("replays")), "shot_power": game.m.shot_power,
			"pass_speed": game.m.pass_speed, "speed_scale": game.m.speed_scale, "accel_ramp": game.m.accel_ramp,
			"accel_curve": game.m.accel_curve, "mound_fix": game.m.mound_fix, "restart": game.m.restart_rules(),
			"rules": game.m.rules(), "tick": _tick, "key": key, "late": full_now}


## The match's restart rules (the host's: START), for the log (tools/net_check.py's "restart" and "kickoff"):
## "restart inbound, invincible 1.0 s (a pass ends it: on), chute wait 3.0 s, rise 1.0 s, out 10 m; kick time 5.0,
## onside 10.0".
func _log_restart_rules() -> void:
	var m: Match = game.m
	_log("match %d restart rules: restart %s, invincible %.1f s (a pass ends it: %s), chute wait %.1f s, rise %.1f s, out %d m; kick time %.1f, onside %.1f"
			% [_match_n, m.restart, m.inv_time, "on" if m.inv_pass_ends else "off", m.chute_wait, m.chute_rise,
			roundi(m.chute_out), m.kick_time, m.kick_onside])


## The match's contact rules (the host's: START), for the log (tools/net_check.py's "rules").
func _log_contact_rules() -> void:
	_log("match %d contact rules: %s" % [_match_n, rules_text(game.m.rules())])


## Host, before Match.step: every remote robot's intent for this tick (or its bot's, while its PC is quiet).
func host_intents(dt: float) -> void:
	if role != Role.HOST:
		return
	var m: Match = game.m
	if test and _goal_at > 0.0 and m.time >= _goal_at and m.phase == Match.Phase.PLAY:
		_test_goal(m)
	var now := Time.get_ticks_msec()
	for id in _remote:
		var r: Dictionary = _remote[id]
		var a := m.athletes[id]
		var age := (now - int(r.got)) / 1000.0
		var live: bool = not r.gone and not r.away and (age <= SILENT_HOLD if r.has else age <= FIRST_GRACE)
		if live:
			if r.botted:
				r.botted = false
				a.human = r.person
				a.intent.clear()
				_log("athlete %d back to its player" % id)
			var it := a.intent
			it.move = r.move
			it.sprint = r.sprint
			it.shoot = r.shoot
			it.pass_dir = r.pass_dir
			it.aim = r.aim
			it.aim_from = r.from
			it.dir_pass = r.dir_pass
			it.dir_tackle = r.dir_tackle
			it.wedge = r.wedge
			it.pass_cone = r.pass_cone
			it.contact_arc = r.contact_arc
			it.def_calls = r.def_calls
			if test and r.dir_pass and not r.has("modes_seen"):
				r.modes_seen = true
				_log("test: athlete %d's try-out modes on the host: pass %s, tackle %s, wedge %d, cone %d, arc %d" % [
						id, r.dir_pass, r.dir_tackle, roundi(r.wedge), roundi(r.pass_cone), roundi(r.contact_arc)])
			var pend: PackedInt32Array = r.pend
			it.jump = pend[0] > 0
			it.tackle = pend[1] > 0
			it.ability = pend[2] > 0
			it.pass_ball = pend[3] > 0
			it.call = String(r.call) if pend[4] > 0 else ""
			for k in 5:
				pend[k] = maxi(pend[k] - 1, 0)
			r.pend = pend
		else:
			if not r.botted:
				r.botted = true
				a.human = false
				a.intent.clear()
				if r.bot == null:
					r.bot = Bot.new(a, m, game.bot_level(), m.rng.seed + 17 * id)
				_log("athlete %d -> bot (%s)" % [id, "left" if r.gone else ("away" if r.away else "quiet")])
			(r.bot as Bot).update(dt)


## Host, after Match.step: the snapshot and the step's events to every client.
func host_step(evs: Array[Dictionary]) -> void:
	if role != Role.HOST:
		return
	_tick += 1
	_stepped = true
	if test and _tick % POS_EVERY == 0:
		_log_pos(game.m, _tick)
	for e in evs:
		if String(e.get("type", "")) in ["goal", "over", "overtime", "play_call", "call_start", "call_end", "def_call",
				"def_end", "chute_open", "inbound"]:
			_log("event %s at host tick %d: %s" % [e.type, _tick, str(e)])
	if peer_count() == 0:
		return
	if not evs.is_empty():
		var clean := []
		for e in evs:
			var c := {}
			for k in e:
				if typeof(e[k]) != TYPE_OBJECT:
					c[k] = e[k]
			clean.append(c)
		_broadcast(Msg.EVENTS, {"n": _match_n, "k": _tick, "ev": clean})
	var head := StreamPeerBuffer.new()
	head.put_u8(Msg.SNAP)
	head.put_u8(_match_n % 256)
	head.put_u32(_tick)
	var body := _snap.encode(NetSnap.grab(game.m), _tick)
	var pkt := head.data_array
	pkt.append_array(body)
	snap_bytes += pkt.size()
	snaps += 1
	_broadcast_raw(pkt, false)


func _host_status() -> void:
	var hold := not _stepped
	_stepped = false
	var paused: bool = game.mode == MODE_PAUSE
	if hold != _hold or paused != _paused:
		_hold = hold
		_paused = paused
		_broadcast(Msg.STATUS, {"hold": hold, "paused": paused})


func _on_intent(from: int, pkt: PackedByteArray) -> void:
	var b := StreamPeerBuffer.new()
	b.data_array = pkt
	b.seek(1)
	if b.get_available_bytes() < 6:
		return
	var n := b.get_u8()
	var seq := b.get_u32()
	var count := b.get_u8()
	if n != _match_n % 256:
		return
	for i in count:
		if b.get_available_bytes() < 32:
			return
		var id := b.get_u8()
		var flags := b.get_u8()
		var cnt: PackedByteArray = b.get_data(5)[1]
		var mv := Vector3(b.get_16() / 10000.0, 0.0, b.get_16() / 10000.0)
		var pd := Vector3(b.get_16() / 10000.0, 0.0, b.get_16() / 10000.0)
		var aim := Vector3(b.get_16() / 30000.0, b.get_16() / 30000.0, b.get_16() / 30000.0)
		var from_v := NetSnap.get_v3(b)
		var modes := [b.get_u8(), b.get_u8(), b.get_u8()]   # the hoop wedge, pass cone and contact arc, degrees
		var more := b.get_u8()                               # bit 0: defensive calls
		var r: Dictionary = _remote.get(id, {})
		if r.is_empty() or r.peer != from or r.gone or seq <= int(r.seq):
			continue
		r.seq = seq
		r.got = Time.get_ticks_msec()
		r.has = true
		r.move = mv.limit_length(1.0)
		r.pass_dir = pd
		r.aim = aim.normalized() if aim.length_squared() > 0.25 else Vector3.ZERO
		r.from = from_v
		r.sprint = flags & 1 != 0
		r.shoot = flags & 2 != 0
		r.away = flags & 4 != 0
		var ck := (flags >> 3) & 7
		if ck >= 1 and ck <= Match.CALLS.size():
			r.call = Match.CALLS[ck - 1]
		r.dir_pass = flags & 64 != 0
		r.dir_tackle = flags & 128 != 0
		r.wedge = float(modes[0])
		r.pass_cone = float(modes[1])
		r.contact_arc = float(modes[2])
		r.def_calls = more & 1 != 0
		var last: PackedByteArray = r.cnt
		var pend: PackedInt32Array = r.pend
		for k in 5:
			var d := (cnt[k] - last[k]) & 255
			if d > 0 and d < 128:
				pend[k] = mini(pend[k] + d, 3)
		r.cnt = cnt
		r.pend = pend


# --- client: the mirror ---

func _on_start(d: Dictionary) -> void:
	var early := _early   # (snapshots of this match that beat the START here: after the keyframe)
	_early = []
	_clear_mirror()
	_match_n = int(d.get("n", 0))
	host_replays = bool(d.get("replays", true))
	var key: PackedByteArray = d.get("key", PackedByteArray())
	var b := StreamPeerBuffer.new()
	b.data_array = key
	var known := []
	if not NetSnap.decode(b, known):
		_log("bad keyframe")
		return
	_known = known
	_first = int(d.get("tick", 0))
	_latest = _first
	_buf[_first] = _known.duplicate(true)
	game.net_start(d)
	NetSnap.apply(game.m, _buf[_first], true)
	_rt = _first
	_delay = DELAY_START
	_calm = 0
	_seq = 0
	_filling = true
	var mine := []
	for p in game.players:
		mine.append(p.id)
	_log("match %d start at tick %d, my athletes %s, shot power %.2f, pass speed %.2f, line-ups %s, pace %.2f (ramp %.2f s%s, mounds %.1f)"
			% [_match_n, _first, str(mine), game.m.shot_power, game.m.pass_speed, lineup_text(game.m.lineups()),
			game.m.speed_scale, game.m.accel_ramp, "" if game.m.accel_curve else " off", game.m.mound_fix])
	_log_restart_rules()
	_log_contact_rules()
	if test and not mine.is_empty():
		_test_move = {"id": mine[0], "from": -1, "to": -1, "calls": 0, "defs": 0}
	for pkt in early:
		if (pkt as PackedByteArray)[1] == _match_n % 256:
			_on_snap(pkt)


func _on_snap(pkt: PackedByteArray) -> void:
	var b := StreamPeerBuffer.new()
	b.data_array = pkt
	b.seek(1)
	var n := b.get_u8()
	var k := b.get_u32()
	if _known.is_empty() or n != _match_n % 256:
		if _early.size() < 120:
			_early.append(pkt)
		return
	if k <= _latest:
		return
	if not NetSnap.decode(b, _known):
		return
	_buf[k] = _known.duplicate(true)
	_latest = k


## Client, each tick of a match: draws the next host tick into the mirror (game.m) and returns the events that came
## with it (and any that came late). advanced says whether a new tick was drawn (false: waiting for the host).
func client_advance() -> Array[Dictionary]:
	var out := _advance()
	_own_charge()
	return out


## A client's own robots' wind-up as the host will have it when this PC's release gets there: the ticks this PC has
## held throw (the host counts exactly those), not the host's charge from a round trip ago. The power bar, and the
## --humans bots deciding when to let go, then match the throw the host makes.
func _own_charge() -> void:
	if role != Role.CLIENT or game.m == null:
		return
	for id in _held:
		var h: int = _held[id]
		var a: Athlete = game.m.athletes[id]
		if h <= 1 or not a.has_ball or a.state != Athlete.State.RUN or not game.m.aiming(a):
			continue
		var c := (h - 1) * TICK   # the host's charge starts at 0 on the press's tick
		if c < a.fake_time() - 0.0001:
			a.charge = c


func _advance() -> Array[Dictionary]:
	advanced = false
	var out: Array[Dictionary] = []
	for e in _late:
		out.append(e)
	_late.clear()
	if role != Role.CLIENT or _latest < 0 or _rt < 0 or game.m == null:
		return out
	var ahead := _latest - _rt
	if ahead <= 0:
		if not host_hold and not _filling:
			# Nothing new while the host plays: a stall. Draw further behind from now on.
			stalls += 1
			_calm = 0
			_delay = mini(_delay + 1, DELAY_MAX)
			_filling = true
		return out
	if _filling and not host_hold and ahead < _delay:
		return out   # the start, or after a stall: let DELAY ticks come in first
	_filling = false
	var next := _rt + 1
	if ahead - _delay >= JUMP:
		next = _latest - _delay
		skips += 1
	elif ahead - _delay >= CATCH_UP:
		next += 1   # too far behind: skip a tick
		skips += 1
	_calm += 1
	if _calm >= CALM_TICKS:
		_calm = 0
		_delay = maxi(_delay - 1, DELAY_MIN)
	for k in range(_rt + 1, next + 1):
		if _events.has(k):
			for e in _events[k]:
				out.append(e)
			_events.erase(k)
	for e in out:
		var ty := String(e.get("type", ""))
		events_in[ty] = int(events_in.get(ty, 0)) + 1
		if ty in ["goal", "over", "overtime", "chute_open", "inbound"]:
			_log("event %s at host tick %d: %s" % [ty, next, str(e)])
		if ty == "goal" and _leave_goal:
			_leave_goal = false
			_leave_at = _t + LEAVE_GOAL
	NetSnap.apply(game.m, _state_at(next))
	_rt = next
	advanced = true
	for k in _buf.keys():
		if k < _rt - KEEP:
			_buf.erase(k)
	if test and _rt % POS_EVERY == 0 and _buf.has(_rt):
		_log_pos(game.m, _rt)
	return out


## The state at host tick k: its snapshot, or one blended between the ones either side (a lost packet).
func _state_at(k: int) -> Array:
	if _buf.has(k):
		return _buf[k]
	var lo := k - 1
	while lo > k - KEEP and not _buf.has(lo):
		lo -= 1
	var hi := k + 1
	while hi <= _latest and not _buf.has(hi):
		hi += 1
	if not _buf.has(lo):
		return _buf[hi] if _buf.has(hi) else _known
	if not _buf.has(hi):
		return _buf[lo]
	return NetSnap.blend(_buf[lo], _buf[hi], float(k - lo) / float(hi - lo))


## Client: whether the host has played on past the tick drawn now (its replay or pause is over).
func host_moved_on() -> bool:
	return role == Role.CLIENT and _latest > _rt


## Client, each tick: this PC's people's intents (and its --humans bots') to the host. away: in the pause menu (a bot
## plays them meanwhile).
func send_intents(away: bool) -> void:
	if role != Role.CLIENT or _connecting >= 0.0 or game.m == null or _match_n == 0 or game.players.is_empty():
		return
	_seq += 1
	var b := StreamPeerBuffer.new()
	b.put_u8(Msg.INTENT)
	b.put_u8(_match_n % 256)
	b.put_u32(_seq)
	b.put_u8(game.players.size())
	for p in game.players:
		var id: int = p.id
		var it: Intent = game.m.athletes[id].intent
		_test_input(id, it)
		var c: PackedByteArray = _cnt.get(id, PackedByteArray([0, 0, 0, 0, 0]))
		if not away:
			if it.jump:
				c[0] = (c[0] + 1) & 255
			if it.tackle:
				c[1] = (c[1] + 1) & 255
			if it.ability:
				c[2] = (c[2] + 1) & 255
			if it.pass_ball:
				c[3] = (c[3] + 1) & 255
			if it.call in Match.CALLS:
				c[4] = (c[4] + 1) & 255
				_call_k[id] = Match.CALLS.find(it.call) + 1
		_cnt[id] = c
		var flags := (1 if it.sprint else 0) | (2 if it.shoot else 0) | (4 if away else 0) \
				| (int(_call_k.get(id, 0)) << 3) | (64 if it.dir_pass else 0) | (128 if it.dir_tackle else 0)
		var a: Athlete = game.m.athletes[id]
		if it.shoot and not away and (int(_held.get(id, 0)) > 0 or a.has_ball):
			_held[id] = int(_held.get(id, 0)) + 1   # (pressed without the ball it starts no wind-up)
		else:
			_held[id] = 0
		b.put_u8(id)
		b.put_u8(flags)
		b.put_data(c)
		var mv := it.move.limit_length(1.0)
		b.put_16(roundi(mv.x * 10000.0))
		b.put_16(roundi(mv.z * 10000.0))
		var pd := it.pass_dir.limit_length(3.0)
		b.put_16(roundi(pd.x * 10000.0))
		b.put_16(roundi(pd.z * 10000.0))
		var aim := it.aim.limit_length(1.0)
		b.put_16(roundi(aim.x * 30000.0))
		b.put_16(roundi(aim.y * 30000.0))
		b.put_16(roundi(aim.z * 30000.0))
		NetSnap.put_v3(b, it.aim_from)
		for deg in [it.wedge, it.pass_cone, it.contact_arc]:
			b.put_u8(clampi(roundi(deg), 0, 180))
		b.put_u8(1 if it.def_calls else 0)
	_send_raw(1, b.data_array, false)


## --net-test: for 1.5 s from 0.2 s after the first tip-off drops, the client's first robot sprints back toward its own
## end (no bot would: they all go for the ball), so the host's log shows the client's input moving it; meanwhile it
## sends the try-out modes on with numbers no setting starts at, so the host's log shows them arrive. Then, from 1 s
## after that, it calls SPREAD while its team has the ball here (half a second apart, three times at most), so the
## host's log shows a call from another PC counted ("event play_call") and its bots running it ("event call_start");
## and once BLITZ (the same key as LOB, 1 / d-pad up) while the other team has it, a defence ("event def_call").
func _test_input(id: int, it: Intent) -> void:
	if _test_move.is_empty() or int(_test_move.id) != id:
		return
	var m: Match = game.m
	if int(_test_move.from) < 0:
		if m.phase == Match.Phase.PLAY:
			_test_move.from = _rt + 12
			_test_move.to = _rt + 102
			_log("test: athlete %d sprints to its own end (z %+d), host ticks %d to %d" % [id,
					-Match.attack_side(m.athletes[id].team), _test_move.from, _test_move.to])
		return
	if _rt >= int(_test_move.from) and _rt <= int(_test_move.to):
		it.move = Vector3(0, 0, -Match.attack_side(m.athletes[id].team))
		it.sprint = true
		it.shoot = false
		it.jump = false
		it.tackle = false
		it.ability = false
		it.pass_ball = false
		it.dir_pass = true
		it.dir_tackle = true
		it.wedge = 23.0
		it.pass_cone = 37.0
		it.contact_arc = 61.0
		return
	if int(_test_move.defs) > 0:
		it.def_calls = true   # (from its defence on: the host reads the mode with the press, packet by packet)
	if _rt >= int(_test_move.to) + 60 and int(_test_move.defs) < 1 and m.phase == Match.Phase.PLAY \
			and m.ball.holder != null and m.ball.holder.team != m.athletes[id].team:
		it.call = "lob"
		it.def_calls = true
		_test_move.defs = 1
		_test_move.def_t = _t
		_log("test: athlete %d calls BLITZ (defence) at host tick %d" % [id, _rt])
		return
	if _rt >= int(_test_move.get("next", int(_test_move.to) + 60)) and int(_test_move.calls) < 3 \
			and m.phase == Match.Phase.PLAY and m.ball.holder != null and m.ball.holder.team == m.athletes[id].team:
		it.call = "spread"
		_test_move.calls = int(_test_move.calls) + 1
		_test_move.next = _rt + 30
		_test_move.call_t = _t
		_log("test: athlete %d calls SPREAD at host tick %d" % [id, _rt])


## --net-test: a client that hasn't made its test calls yet (its team hasn't had the ball in play since, or the other
## team hasn't) stays up to LEAVE_CALL_WAIT s past its leave time for them: after a goal against it, its team gets the
## ball back (it receives the kickoff). And a second after each first call, so it reaches the host before it goes.
func _test_call_wait() -> bool:
	return test and not _test_move.is_empty() and _t < _leave_at + LEAVE_CALL_WAIT \
			and (int(_test_move.get("calls", 0)) == 0 or int(_test_move.get("defs", 0)) == 0
			or _t < float(_test_move.get("call_t", -99.0)) + 1.0 or _t < float(_test_move.get("def_t", -99.0)) + 1.0)


## --net-goal-at: the ball dropped into orange's target hole from just above it, as a shot by orange's first robot
## (like tools/replay_check.gd's practice drop), so a test run has a goal at a known time. Again 4 s later if a robot
## got in the way.
func _test_goal(m: Match) -> void:
	if m.score[0] + m.score[1] > 0:
		_goal_at = -1.0
		return
	_goal_at = m.time + 4.0
	var h: Athlete = m.ball.holder
	if h != null:
		h.has_ball = false
		m.ball.holder = null
	var hole := Arena.hole_center(Match.attack_side(0))
	m.ball.pos = hole + Vector3(0.2, 2.5, 0.0)
	m.ball.prev_pos = m.ball.pos
	m.ball.vel = Vector3(0, -6.0, 0)
	m.ball.kind = "shot"
	m.ball.thrower = m.athletes[0]
	_log("test: ball dropped into orange's target hole at host tick %d" % (_tick + 1))


func _log_pos(m: Match, k: int) -> void:
	var parts := []
	for a in m.athletes:
		parts.append("%.3f,%.3f,%.3f" % [a.pos.x, a.pos.y, a.pos.z])
	_log("pos t=%d ph=%d s=%d-%d a=%s b=%.3f,%.3f,%.3f" % [k, int(m.phase), m.score[0], m.score[1], ";".join(parts),
			m.ball.pos.x, m.ball.pos.y, m.ball.pos.z])


## For the smoke line: what online play is doing ("" when off).
func summary() -> String:
	if role == Role.HOST:
		return "; online host: %d PCs, %d snapshots of %.0f bytes on average, %d bytes in %d packets sent" % [
				peer_count(), snaps, snap_bytes / maxf(snaps, 1.0), bytes_sent, packets_sent]
	if role == Role.CLIENT:
		var heard := []
		for k in ["whistle", "swish", "goal", "dunk", "throw", "catch", "buzzer", "call_lob", "call_screen", "call_spread",
				"call_long"]:
			heard.append("%s %d" % [k, int(game.audio.plays.get(k, 0))])
		return "; online client: host tick %d drawn (newest %d), delay %d, stalls %d, skips %d, %d bytes in %d packets sent, events %s, sounds %s" \
				% [_rt, _latest, _delay, stalls, skips, bytes_sent, packets_sent, str(events_in), ", ".join(heard)]
	return ""


# --- addresses ---

## This PC's addresses another PC can reach it on: [{ip, kind ("tailscale", "home", "other"), name}], Tailscale
## first. Leaves out loopback, link-local, IPv6 and virtual adapters (WSL, Hyper-V, VirtualBox, VMware, Docker).
static func local_ips() -> Array:
	var out := []
	for iface in IP.get_local_interfaces():
		var name := String(iface.get("friendly", iface.get("name", "")))
		var low := name.to_lower()
		var virtual := false
		for bad in ["vethernet", "virtualbox", "vbox", "vmware", "hyper-v", "wsl", "loopback", "docker"]:
			if bad in low:
				virtual = true
		for ip in iface.get("addresses", []):
			var s := String(ip)
			if ":" in s or s.begins_with("127.") or s.begins_with("169.254.") or not s.is_valid_ip_address():
				continue
			var kind := ip_kind(s)
			if virtual and kind != "tailscale":
				continue
			out.append({"ip": s, "kind": kind, "name": name})
	var order := {"tailscale": 0, "home": 1, "other": 2}
	out.sort_custom(func(x, y): return order[x.kind] < order[y.kind])
	return out


static func ip_kind(ip: String) -> String:
	var o := ip.split(".")
	if o.size() != 4:
		return "other"
	var a := int(o[0])
	var b := int(o[1])
	if a == 100 and b >= 64 and b <= 127:
		return "tailscale"
	if a == 10 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31):
		return "home"
	return "other"


## The host's line on its join screen: where to reach it.
static func address_line(p: int, ips: Array = []) -> String:
	if ips.is_empty():
		ips = fake_ips if not fake_ips.is_empty() else local_ips()
	var parts := []
	for e in ips:
		if parts.size() >= 3:
			break
		var what := "Tailscale" if e.kind == "tailscale" else ("Home network" if e.kind == "home" else "Address")
		parts.append("%s %s" % [what, e.ip])
	if parts.is_empty():
		parts.append("no network address found")
	return "   ".join(parts) + "   Port %d" % p


static func build_text(b: Dictionary) -> String:
	var c := String(b.get("commit", ""))
	if c == "":
		return "an unknown version"
	var s := c.substr(0, 7)
	var d := String(b.get("build", ""))
	return s + (" (%s)" % d if d != "" else "")


# --- recent hosts (user://online.cfg; never under the headless display) ---

static func recent() -> Array:
	if not fake_recent.is_empty():
		return fake_recent.duplicate()
	if Settings.headless():
		return []
	var cf := ConfigFile.new()
	if cf.load(CFG) != OK:
		return []
	var out := []
	for x in cf.get_value("join", "recent", []):
		out.append(String(x))
	return out


static func remember(addr: String, p: int) -> void:
	if Settings.headless() or addr == "":
		return
	var item := addr if p == DEFAULT_PORT else "%s:%d" % [addr, p]
	var list := recent()
	list.erase(item)
	list.push_front(item)
	while list.size() > RECENT_MAX:
		list.pop_back()
	var cf := ConfigFile.new()
	cf.load(CFG)
	cf.set_value("join", "recent", list)
	cf.save(CFG)
