class_name NetSnap
extends RefCounted
## The match as bytes, for online play (scripts/net/net.gd): what the host sends its clients every tick, and how a
## client writes it back into its mirror Match.
##
## A snapshot holds 14 objects in this order: the match (score, clock, phase...), the ball (with who holds it, threw
## it and is meant to catch it, as athlete ids), the six athletes and their six intents. Like the replay's tape
## (scripts/view/replay.gd), an athlete, intent or ball is every plain script variable it has, read by name, so a
## variable added to athlete.gd later is sent by itself. Both ends run the same build (Net checks), so both have the
## same lists in the same order.
##
## Each object is a bit mask (which values follow) and the values. The host only sends a value when it changed in one
## of the last REPEAT snapshots (one or two lost packets lose nothing), and every value at least once every ROT
## snapshots anyway (a longer gap heals in ROT ticks). encode(full = true) sends everything (the keyframe in START).
## Vectors go as three 16-bit numbers (1 mm up to 32 m, 4 mm up to 130 m), floats as 32-bit, ints as 32-bit, strings
## as UTF-8. prev_pos isn't sent: the client keeps its own (the last position it drew).

const ROT := 30
const REPEAT := 3
const MATCH_FIELDS := ["score0", "score1", "clock", "overtime", "phase", "phase_t", "time", "restart_team", "poss0",
		"poss1"]
const MATCH_TYPES := [TYPE_INT, TYPE_INT, TYPE_FLOAT, TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_FLOAT, TYPE_INT, TYPE_FLOAT,
		TYPE_FLOAT]
const BALL_LINKS := ["holder", "thrower", "pass_target"]
const SKIP := ["prev_pos"]
const ATHLETES := 6
const OBJECTS := 2 + 2 * ATHLETES

enum Kind { MATCH, BALL, ATHLETE, INTENT }

static var _names := {}      # Kind -> Array[StringName] (the ball's without BALL_LINKS)
static var _types := {}      # Kind -> PackedInt32Array (the ball's with BALL_LINKS' ints on the end)

var _last: Array = []        # host: per object, the values as last seen
var _chg: Array = []         # host: per object, the snapshot number each value last changed in
var bytes_out := 0           # host: snapshot bytes encoded so far (tools)
var snaps_out := 0


static func _setup() -> void:
	if not _names.is_empty():
		return
	_names[Kind.MATCH] = []
	_types[Kind.MATCH] = PackedInt32Array(MATCH_TYPES)
	for pair in [[Kind.BALL, Ball.new()], [Kind.ATHLETE, Athlete.new()], [Kind.INTENT, Intent.new()]]:
		var names: Array[StringName] = []
		var types := PackedInt32Array()
		for p in (pair[1] as Object).get_property_list():
			if (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) and int(p.type) in Replay.COPY_TYPES and not (p.name in SKIP):
				names.append(StringName(p.name))
				types.append(int(p.type))
		if pair[0] == Kind.BALL:
			for l in BALL_LINKS:
				types.append(TYPE_INT)
		_names[pair[0]] = names
		_types[pair[0]] = types


static func kind_of(oi: int) -> int:
	if oi == 0:
		return Kind.MATCH
	if oi == 1:
		return Kind.BALL
	return Kind.ATHLETE if oi < 2 + ATHLETES else Kind.INTENT


## The names sent for each kind of object (tools).
static func fields() -> Dictionary:
	_setup()
	return {"match": MATCH_FIELDS.duplicate(), "ball": (_names[Kind.BALL] as Array).duplicate() + BALL_LINKS,
			"athlete": (_names[Kind.ATHLETE] as Array).duplicate(), "intent": (_names[Kind.INTENT] as Array).duplicate()}


# --- the state as values ---

static func _id(a: Athlete) -> int:
	return a.id if a != null else -1


## Every value a snapshot can carry, read off the match: 14 arrays.
static func grab(m: Match) -> Array:
	_setup()
	var out := []
	out.append([m.score[0], m.score[1], m.clock, m.overtime, int(m.phase), m.phase_t, m.time, m.restart_team,
			m.possession[0], m.possession[1]])
	var b := _read(m.ball, _names[Kind.BALL])
	b.append(_id(m.ball.holder))
	b.append(_id(m.ball.thrower))
	b.append(_id(m.ball.pass_target))
	out.append(b)
	for a in m.athletes:
		out.append(_read(a, _names[Kind.ATHLETE]))
	for a in m.athletes:
		out.append(_read(a.intent, _names[Kind.INTENT]))
	return out


static func _read(o: Object, names: Array) -> Array:
	var out := []
	out.resize(names.size())
	for i in names.size():
		out[i] = o.get(names[i])
	return out


static func _write(o: Object, names: Array, vals: Array) -> void:
	for i in names.size():
		o.set(names[i], vals[i])


## Writes a state (grab()'s shape) into a mirror match. The athletes' and the ball's prev_pos become where they were
## (the views draw from prev_pos to pos), unless fresh: then both are the new position (no slide in from the old one).
static func apply(m: Match, st: Array, fresh: bool = false) -> void:
	_setup()
	var mv: Array = st[0]
	m.score[0] = mv[0]
	m.score[1] = mv[1]
	m.clock = mv[2]
	m.overtime = mv[3]
	m.phase = mv[4]
	m.phase_t = mv[5]
	m.time = mv[6]
	m.restart_team = mv[7]
	m.possession[0] = mv[8]
	m.possession[1] = mv[9]
	var bn: Array = _names[Kind.BALL]
	var bv: Array = st[1]
	var was := m.ball.pos
	_write(m.ball, bn, bv)
	m.ball.prev_pos = m.ball.pos if fresh else was
	var n := bn.size()
	m.ball.holder = _athlete(m, bv[n])
	m.ball.thrower = _athlete(m, bv[n + 1])
	m.ball.pass_target = _athlete(m, bv[n + 2])
	for i in mini(ATHLETES, m.athletes.size()):
		var a := m.athletes[i]
		var was_a := a.pos
		_write(a, _names[Kind.ATHLETE], st[2 + i])
		a.prev_pos = a.pos if fresh else was_a
		_write(a.intent, _names[Kind.INTENT], st[2 + ATHLETES + i])


static func _athlete(m: Match, id: int) -> Athlete:
	return m.athletes[id] if id >= 0 and id < m.athletes.size() else null


## The state f of the way from a to b: numbers and vectors in between, everything else a's.
static func blend(a: Array, b: Array, f: float) -> Array:
	var out := a.duplicate(true)
	for oi in out.size():
		var t: PackedInt32Array = _types[kind_of(oi)]
		var o: Array = out[oi]
		var bv: Array = b[oi]
		for j in o.size():
			match t[j]:
				TYPE_FLOAT:
					o[j] = lerpf(o[j], bv[j], f)
				TYPE_VECTOR3:
					o[j] = (o[j] as Vector3).lerp(bv[j], f)
	return out


# --- bytes ---

## Host: the snapshot body for this state. seq counts snapshots (the match's tick); full sends every value.
func encode(st: Array, seq: int, full: bool = false) -> PackedByteArray:
	_setup()
	var buf := StreamPeerBuffer.new()
	for oi in st.size():
		var vals: Array = st[oi]
		var t: PackedInt32Array = _types[kind_of(oi)]
		if _last.size() <= oi:
			_last.append(vals.duplicate())
			var c := PackedInt32Array()
			c.resize(vals.size())
			c.fill(seq - REPEAT)
			_chg.append(c)
		var last: Array = _last[oi]
		var chg: PackedInt32Array = _chg[oi]
		var mask := PackedByteArray()
		mask.resize((vals.size() + 7) >> 3)
		var send := PackedInt32Array()
		for j in vals.size():
			if vals[j] != last[j]:
				chg[j] = seq
				last[j] = vals[j]
			if full or seq - chg[j] < REPEAT or (j + seq + oi * 7) % ROT == 0:
				mask[j >> 3] |= 1 << (j & 7)
				send.append(j)
		_chg[oi] = chg
		buf.put_data(mask)
		for j in send:
			put_value(buf, t[j], vals[j])
	bytes_out += buf.data_array.size()
	snaps_out += 1
	return buf.data_array


## Host: forget what was sent (a new match: its first snapshot is a keyframe).
func reset() -> void:
	_last.clear()
	_chg.clear()


## Client: reads a snapshot body into known (14 arrays, updated in place). A keyframe (into an empty known) fills it.
## False when the bytes don't fit (a different build: never applied).
static func decode(buf: StreamPeerBuffer, known: Array) -> bool:
	_setup()
	var fresh := known.is_empty()
	for oi in OBJECTS:
		var t: PackedInt32Array = _types[kind_of(oi)]
		var n := t.size()
		if fresh:
			var arr := []
			arr.resize(n)
			known.append(arr)
		var o: Array = known[oi]
		var mlen := (n + 7) >> 3
		if buf.get_available_bytes() < mlen:
			return false
		var mask: PackedByteArray = buf.get_data(mlen)[1]
		for j in n:
			if mask[j >> 3] & (1 << (j & 7)):
				o[j] = get_value(buf, t[j])
	return buf.get_position() <= buf.get_size()


static func put_value(b: StreamPeerBuffer, t: int, v: Variant) -> void:
	match t:
		TYPE_BOOL:
			b.put_u8(1 if v else 0)
		TYPE_INT:
			b.put_32(int(v))
		TYPE_FLOAT:
			b.put_float(float(v))
		TYPE_VECTOR3:
			put_v3(b, v)
		TYPE_STRING, TYPE_STRING_NAME:
			var u := String(v).to_utf8_buffer()
			if u.size() > 255:
				u = u.slice(0, 255)
			b.put_u8(u.size())
			b.put_data(u)
		_:
			var bytes := var_to_bytes(v)
			b.put_u16(bytes.size())
			b.put_data(bytes)


static func get_value(b: StreamPeerBuffer, t: int) -> Variant:
	match t:
		TYPE_BOOL:
			return b.get_u8() != 0
		TYPE_INT:
			return b.get_32()
		TYPE_FLOAT:
			return b.get_float()
		TYPE_VECTOR3:
			return get_v3(b)
		TYPE_STRING:
			return b.get_utf8_string(b.get_u8())
		TYPE_STRING_NAME:
			return StringName(b.get_utf8_string(b.get_u8()))
	var n := b.get_u16()
	return bytes_to_var(b.get_data(n)[1])


## A vector in 7 bytes (13 past 130 m).
static func put_v3(b: StreamPeerBuffer, v: Vector3) -> void:
	var big := maxf(absf(v.x), maxf(absf(v.y), absf(v.z)))
	var s := 0.0
	if big <= 32.0:
		b.put_u8(0)
		s = 1000.0
	elif big <= 130.0:
		b.put_u8(1)
		s = 250.0
	else:
		b.put_u8(2)
		b.put_float(v.x)
		b.put_float(v.y)
		b.put_float(v.z)
		return
	b.put_16(roundi(v.x * s))
	b.put_16(roundi(v.y * s))
	b.put_16(roundi(v.z * s))


static func get_v3(b: StreamPeerBuffer) -> Vector3:
	var tag := b.get_u8()
	if tag == 2:
		return Vector3(b.get_float(), b.get_float(), b.get_float())
	var s := 1000.0 if tag == 0 else 250.0
	return Vector3(b.get_16() / s, b.get_16() / s, b.get_16() / s)
