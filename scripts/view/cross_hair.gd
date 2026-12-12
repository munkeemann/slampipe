class_name CrossHair
extends Control
## One person's overlay on their own view (full screen, or their split-screen cell): a plain crosshair in the middle,
## and (when the screen is split) their tag in the corner and a thin border. Shots and passes go exactly where the
## crosshair points; on purpose it never says whether a shot is lined up or who a pass will reach (skill, not help).
## Under it, two plain bars: the throw's power while a throw is held (it fills to full, then empties again in another
## colour: let go, or hold to the bottom for a fake), and below that the sprint's stamina while it isn't full. The stamina bar's length is the role's tank (Athlete.ROLES[role].stamina: the light's is longer);
## it goes grey while the robot is winded.
## Holding the ball with the crosshair on open air, a small ring above the crosshair marks the way a held throw
## leaves (Match.LOFT higher: aim the crosshair lower than the arc you want, and the camera stays up).
## Winding up a directional pass (Settings' Developer page: Match.dir_pass_way), a short arrow on the floor from the
## robot's feet shows the way the ball will go: the one help a pass gets, since there the stick aims it, not the
## crosshair.
## Their ability's name with a thin cooldown bar sits in a corner: under the tag (top left) when the screen is split,
## bottom left on a full screen. Ready is gold; cooling down is grey with the seconds left.
## A set play called on their team (1-4 / the d-pad) shows as a word for a moment: LOB, SCREEN, SPREAD or GO LONG,
## with the caller's tag in front when a teammate called it (Game, the "play_call" event). It sits just right of the
## crosshair, level with it: clear of the bars, the controls card and Hud's banner and toast (which keep off it).

const WHITE := Color(0.95, 0.97, 1.0)
const SHADOW := Color(0, 0, 0, 0.7)
const STAMINA_W := 60.0        # stamina bar length (canvas px at scale 1) for a 1.0 tank
const STAMINA_H := 4.0
const STAMINA_Y := 47.0        # below the power bar (34..40)
const STAMINA_FILL := Color(0.95, 0.97, 1.0, 0.75)
const STAMINA_WINDED := Color(0.48, 0.5, 0.53, 0.6)
const STAMINA_BACK := Color(0, 0, 0, 0.45)
const ABIL_READY := Color(1.0, 0.85, 0.35)
const ABIL_WAIT := Color(0.62, 0.66, 0.72)
const POWER_DOWN := Color(1.0, 0.5, 0.32)   # the power bar on its way back down (RobotView.POWER_DOWN over the head)
const CALL_SIDE := 40.0        # the called play's word: its left edge this far right of the crosshair (canvas px at
const CALL_W := 300.0          # scale 1), in a box this wide, level with the crosshair
const CALL_FADE := 0.35        # s: it fades out over its last this-long
const ARROW_FROM := 0.9        # m from the robot's feet along the floor: where the directional pass's arrow starts ...
const ARROW_TO := 3.4          # ... and where its head is

var cam: Camera3D
var athlete_id := -1
var team := 0
var color := WHITE
var split := false             # one of several cells: draw the border and the tag
var power := -1.0              # 0..1 while the person holds a throw, else -1
var falling := false           # the power is past full, on its way back down
var stamina := 1.0             # 0..1 of the robot's sprint tank
var tank := 1.0                # the role's tank (Athlete.ROLES[role].stamina): sets the bar's length
var winded := false
var _tag: Label
var _abil: Label               # the ability's name (and seconds left while it cools down)
var _call: Label               # the set play just called on this person's team (show_call)
var _call_t := 0.0             # s it stays up
var _abil_cd := 0.0
var _abil_total := 1.0
var _role := ""
var _tag_name := ""
var reticle := 0.0             # where the crosshair is: this fraction of the way from the middle up to the top (PlayerCam)
var loft_at := Vector2(-1, -1)  # the held throw's way out on this overlay (Match.LOFT over the crosshair); off: < 0
var pass_arrow := PackedVector2Array()   # a directional pass's arrow on this overlay: [tail, head]; off: empty
var _top_inset := 0.0          # the tag starts this far down (SplitScreen: the score panel is over this cell's corner)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag = Label.new()
	_tag.add_theme_constant_override("outline_size", 8)
	_tag.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag.position = Vector2(14, 8)
	add_child(_tag)
	_abil = Label.new()
	_abil.add_theme_constant_override("outline_size", 6)
	_abil.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_abil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_abil)
	_call = Label.new()
	_call.name = "Call"
	_call.add_theme_constant_override("outline_size", 8)
	_call.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_call.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_call.visible = false
	add_child(_call)


func setup(p_cam: Camera3D, a: Athlete, tag: String, p_split: bool) -> void:
	cam = p_cam
	athlete_id = a.id
	team = a.team
	split = p_split
	_tag_name = tag
	_role = a.role
	_tag.text = "%s  %s" % [tag, UiText.robot(a.role).name]
	_tag.add_theme_color_override("font_color", Hud.team_color(team))
	_tag.visible = split
	_resize_tag()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_resize_tag()
		queue_redraw()


func _resize_tag() -> void:
	var k := _scale()
	_tag.add_theme_font_size_override("font_size", int(26 * k))
	_tag.position = Vector2(14, 8 + _top_inset)
	_abil.add_theme_font_size_override("font_size", int(_abil_font()))
	_abil.position = _abil_at()
	_place_call()


## Where the ability's name goes: under the tag when split, bottom left on a full screen.
func _abil_at() -> Vector2:
	var k := _scale()
	if split:
		return Vector2(14, 8 + _top_inset + 34.0 * k)
	return Vector2(22, size.y - 62.0 * k)


func _abil_bar() -> Rect2:
	var k := _scale()
	return Rect2(_abil_at() + Vector2(0, _abil_font() * 1.5 + 2.0), Vector2(84.0 * k, 4.0 * k))


## The ability name's font size: with the cell, but never too small to read.
func _abil_font() -> float:
	return maxf(20.0 * _scale(), 16.0)


## SplitScreen: push the tag down by this much (0: the cell's own corner).
func set_top_inset(px: float) -> void:
	if not is_equal_approx(px, _top_inset):
		_top_inset = px
		_resize_tag()
		queue_redraw()


## Called every frame with the person's athlete: its role (the sandbox can change it), its ability, the cooldown
## left and the whole cooldown.
func set_ability(role: String, ability: String, cd: float, total: float) -> void:
	if role != _role:
		_role = role
		_tag.text = "%s  %s" % [_tag_name, role.to_upper()]
	var secs := ceili(maxf(cd, 0.0))
	var text := ability.to_upper() if cd <= 0.0 else "%s  %d" % [ability.to_upper(), secs]
	if text != _abil.text:
		_abil.text = text
		_abil.add_theme_color_override("font_color", ABIL_READY if cd <= 0.0 else ABIL_WAIT)
	if absf(cd - _abil_cd) > 0.02 or not is_equal_approx(total, _abil_total):
		_abil_cd = maxf(cd, 0.0)
		_abil_total = maxf(total, 0.01)
		queue_redraw()


func _scale() -> float:
	return clampf(minf(size.x / 1600.0, size.y / 900.0) * 1.6, 0.7, 1.2)


## Where the crosshair is drawn: up the middle, `reticle` of the way to the top (aiming up, PlayerCam.reticle_frac).
func center() -> Vector2:
	return size * 0.5 - Vector2(0.0, size.y * 0.5 * reticle)


## The crosshair's marks and the power bar under it (and a called play's word while it's up), in the parent canvas's
## coordinates (Hud keeps its big text off it).
func marks_rect() -> Rect2:
	var k := _scale()
	var r := Rect2(position + center() - Vector2(22.0, 22.0) * k, Vector2(44.0, 66.0) * k)
	if _call.visible:
		r = r.merge(Rect2(position + _call.position, _call.size))
	return r


## A set play called on this person's team: `text` under the bars, in col, for secs (then it fades).
func show_call(text: String, col: Color, secs: float) -> void:
	_call.text = text
	_call.add_theme_color_override("font_color", col)
	_call_t = secs
	_call.visible = true
	_call.modulate.a = 1.0
	_place_call()


## Called every frame (SplitScreen.update): the called play's word counts down and fades.
func tick_call(dt: float) -> void:
	if _call_t <= 0.0:
		return
	_call_t -= dt
	_call.modulate.a = clampf(_call_t / CALL_FADE, 0.0, 1.0)
	if _call_t <= 0.0:
		_call.visible = false


func _place_call() -> void:
	if _call == null:
		return
	var k := _scale()
	_call.add_theme_font_size_override("font_size", int(maxf(28.0 * k, 20.0)))
	_call.size = Vector2(CALL_W * k, 0.0)
	_call.position = center() + Vector2(CALL_SIDE * k, -_call.size.y * 0.5)


## Called every frame: where the crosshair sits (PlayerCam.reticle_frac).
func set_reticle(frac: float) -> void:
	if not is_equal_approx(frac, reticle):
		reticle = frac
		_place_call()
		queue_redraw()


func _draw() -> void:
	var k := _scale()
	var c := center()
	if split:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.9), false, 3.0)
	# Four ticks round a dot, with a dark outline so it reads on the bright floor.
	var gap := 7.0 * k
	var tick := 11.0 * k
	for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + dir * gap, c + dir * (gap + tick), SHADOW, 5.0 * k)
	draw_circle(c, 3.6 * k, SHADOW)
	for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + dir * gap, c + dir * (gap + tick), color, 2.4 * k)
	draw_circle(c, 2.0 * k, color)
	# Where a held throw would leave: a small ring above the crosshair.
	if loft_at.x >= 0.0:
		draw_arc(loft_at, 6.0 * k, 0.0, TAU, 20, SHADOW, 4.0 * k)
		draw_arc(loft_at, 6.0 * k, 0.0, TAU, 20, color, 1.8 * k)
	# A directional pass's way: an arrow from the robot (with an outline, like the crosshair).
	if pass_arrow.size() == 2:
		for pass_i in 2:
			var col := SHADOW if pass_i == 0 else color
			var wid := (6.0 if pass_i == 0 else 3.0) * k
			for seg in _arrow_lines():
				draw_line(seg[0], seg[1], col, wid)
	# The throw's power while it's held: a plain bar under the crosshair (how hard, not whether it's right).
	if power >= 0.0:
		var w := 90.0 * k
		var h := 6.0 * k
		var r := Rect2(c + Vector2(-w * 0.5, 34.0 * k), Vector2(w, h))
		draw_rect(r.grow(2.0 * k), SHADOW)
		draw_rect(Rect2(r.position, Vector2(w * power, h)), POWER_DOWN if falling else color)
	# Stamina while it isn't full: thin, see-through, grey while winded.
	if _stamina_shown():
		var r := _stamina_rect()
		draw_rect(r.grow(1.5 * k), STAMINA_BACK)
		draw_rect(Rect2(r.position, Vector2(r.size.x * stamina, r.size.y)), STAMINA_WINDED if winded else STAMINA_FILL)
	# The ability: a thin bar under its name, filling as it comes back.
	if _abil.text != "":
		var r := _abil_bar()
		var ready := _abil_cd <= 0.0
		draw_rect(r.grow(1.5 * k), STAMINA_BACK)
		draw_rect(Rect2(r.position, Vector2(r.size.x * (1.0 - clampf(_abil_cd / _abil_total, 0.0, 1.0)), r.size.y)),
				ABIL_READY if ready else ABIL_WAIT)


## Called every frame with the person's athlete: shows the throw's power while it's held, and whether it's falling.
func set_power(p: float, p_falling: bool = false) -> void:
	if not is_equal_approx(p, power) or p_falling != falling:
		power = p
		falling = p_falling
		queue_redraw()


## Called every frame: where the held throw would leave on this overlay (Vector2(-1, -1): no mark).
func set_loft(at: Vector2) -> void:
	if not at.is_equal_approx(loft_at):
		loft_at = at
		queue_redraw()


## Called every frame: the directional pass's arrow, [tail, head] on this overlay (empty: none).
func set_pass_arrow(pts: PackedVector2Array) -> void:
	if pts.size() != pass_arrow.size() or (pts.size() == 2 and not (pts[0].is_equal_approx(pass_arrow[0])
			and pts[1].is_equal_approx(pass_arrow[1]))):
		pass_arrow = pts
		queue_redraw()


## The arrow's three strokes: the shaft and the two sides of its head (empty without an arrow).
func _arrow_lines() -> Array:
	if pass_arrow.size() != 2 or pass_arrow[0].distance_to(pass_arrow[1]) < 1.0:
		return []
	var t := pass_arrow[0]
	var h := pass_arrow[1]
	var back := (t - h).normalized() * minf(18.0 * _scale(), t.distance_to(h) * 0.5)
	return [[t, h], [h, h + back.rotated(0.5)], [h, h + back.rotated(-0.5)]]


## For tools: the power bar now (-1: hidden).
func power_state() -> Dictionary:
	return {"power": power, "falling": falling, "color": POWER_DOWN if falling else color}


## Called every frame with the person's athlete: its stamina (0..1), its role's tank and whether it's winded.
func set_stamina(p_stamina: float, p_tank: float, p_winded: bool) -> void:
	p_stamina = clampf(p_stamina, 0.0, 1.0)
	p_tank = clampf(p_tank, 0.5, 2.5)
	if absf(p_stamina - stamina) > 0.001 or not is_equal_approx(p_tank, tank) or p_winded != winded:
		stamina = p_stamina
		tank = p_tank
		winded = p_winded
		queue_redraw()


## How long a role's stamina tank is (1.0 unless the role says).
static func tank_of(role: String) -> float:
	var d: Dictionary = Athlete.ROLES.get(role, {})
	return float(d.get("stamina", 1.0))


func _stamina_shown() -> bool:
	return stamina < 0.995 or winded


## The whole stamina bar (full length), centred under the crosshair.
func _stamina_rect() -> Rect2:
	var k := _scale()
	var w := STAMINA_W * tank * k
	return Rect2(center() + Vector2(-w * 0.5, STAMINA_Y * k), Vector2(w, STAMINA_H * k))


## For tools: the stamina bar now. rect: the whole bar (canvas units, in this overlay); fill: how much is lit.
func stamina_state() -> Dictionary:
	return {"visible": _stamina_shown(), "rect": _stamina_rect(), "length": _stamina_rect().size.x, "fill": stamina,
		"color": STAMINA_WINDED if winded else STAMINA_FILL, "winded": winded, "tank": tank}


## For tools: what is drawn now.
func debug_state() -> Dictionary:
	return {"color": color, "tag": _tag.text, "tag_visible": _tag.visible, "tag_rect": Rect2(_tag.position, _tag.size),
			"ability": _abil.text, "ability_ready": _abil_cd <= 0.0, "ability_rect": Rect2(_abil.position, _abil.size),
			"ability_bar": _abil_bar(), "top_inset": _top_inset, "call": _call.text if _call.visible else "",
			"call_rect": Rect2(_call.position, _call.size)}


## For tools/ui_shot.gd: everything _draw paints, as plain shapes in this overlay's own coordinates.
func mock_shapes() -> Array:
	var k := _scale()
	var c := center()
	var out := []
	if split:
		out.append({"rect": Rect2(Vector2.ZERO, size), "color": Color(0, 0, 0, 0.9), "outline": 3.0})
	var gap := 7.0 * k
	var tick := 11.0 * k
	for dir in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		out.append({"line": [c + dir * gap, c + dir * (gap + tick)], "color": color, "width": 2.4 * k})
	if loft_at.x >= 0.0:
		out.append({"rect": Rect2(loft_at - Vector2(6, 6) * k, Vector2(12, 12) * k), "color": color, "outline": 1.8 * k})
	for seg in _arrow_lines():
		out.append({"line": [seg[0], seg[1]], "color": color, "width": 3.0 * k})
	if power >= 0.0:
		var w := 90.0 * k
		var r := Rect2(c + Vector2(-w * 0.5, 34.0 * k), Vector2(w, 6.0 * k))
		out.append({"rect": r.grow(2.0 * k), "color": SHADOW})
		out.append({"rect": Rect2(r.position, Vector2(w * power, r.size.y)), "color": POWER_DOWN if falling else color})
	if _stamina_shown():
		var r := _stamina_rect()
		out.append({"rect": r.grow(1.5 * k), "color": STAMINA_BACK})
		out.append({"rect": Rect2(r.position, Vector2(r.size.x * stamina, r.size.y)), "color": STAMINA_WINDED if winded else STAMINA_FILL})
	if _abil.text != "":
		var r := _abil_bar()
		out.append({"rect": r.grow(1.5 * k), "color": STAMINA_BACK})
		out.append({"rect": Rect2(r.position, Vector2(r.size.x * (1.0 - clampf(_abil_cd / _abil_total, 0.0, 1.0)), r.size.y)),
				"color": ABIL_READY if _abil_cd <= 0.0 else ABIL_WAIT})
	return out
