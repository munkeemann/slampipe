class_name CrossHair
extends Control
## One person's overlay on their own view (full screen, or their split-screen cell): a plain crosshair in the middle,
## and (when the screen is split) their tag in the corner and a thin border. Shots and passes go exactly where the
## crosshair points; on purpose it never says whether a shot is lined up or who a pass will reach (skill, not help).
## Under it, two plain bars: the throw's power while a throw is held (it fills to full, then empties again in another
## colour: let go, or hold to the bottom for a fake), and below that the sprint's stamina while it isn't full. The stamina bar's length is the role's tank (Athlete.ROLES[role].stamina: the light's is longer);
## it goes grey while the robot is winded.

const WHITE := Color(0.95, 0.97, 1.0)
const SHADOW := Color(0, 0, 0, 0.7)
const STAMINA_W := 60.0        # stamina bar length (canvas px at scale 1) for a 1.0 tank
const STAMINA_H := 4.0
const STAMINA_Y := 47.0        # below the power bar (34..40)
const STAMINA_FILL := Color(0.95, 0.97, 1.0, 0.75)
const STAMINA_WINDED := Color(0.48, 0.5, 0.53, 0.6)
const STAMINA_BACK := Color(0, 0, 0, 0.45)
const POWER_DOWN := Color(1.0, 0.5, 0.32)   # the power bar on its way back down (RobotView.POWER_DOWN over the head)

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


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag = Label.new()
	_tag.add_theme_constant_override("outline_size", 8)
	_tag.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tag.position = Vector2(14, 8)
	add_child(_tag)


func setup(p_cam: Camera3D, a: Athlete, tag: String, p_split: bool) -> void:
	cam = p_cam
	athlete_id = a.id
	team = a.team
	split = p_split
	_tag.text = "%s  %s" % [tag, a.role.to_upper()]
	_tag.add_theme_color_override("font_color", Hud.team_color(team))
	_tag.visible = split
	_resize_tag()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_resize_tag()
		queue_redraw()


func _resize_tag() -> void:
	_tag.add_theme_font_size_override("font_size", int(26 * _scale()))


func _scale() -> float:
	return clampf(minf(size.x / 1600.0, size.y / 900.0) * 1.6, 0.7, 1.2)


func _draw() -> void:
	var k := _scale()
	var c := size * 0.5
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


## Called every frame with the person's athlete: shows the throw's power while it's held, and whether it's falling.
func set_power(p: float, p_falling: bool = false) -> void:
	if not is_equal_approx(p, power) or p_falling != falling:
		power = p
		falling = p_falling
		queue_redraw()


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
	return Rect2(size * 0.5 + Vector2(-w * 0.5, STAMINA_Y * k), Vector2(w, STAMINA_H * k))


## For tools: the stamina bar now. rect: the whole bar (canvas units, in this overlay); fill: how much is lit.
func stamina_state() -> Dictionary:
	return {"visible": _stamina_shown(), "rect": _stamina_rect(), "length": _stamina_rect().size.x, "fill": stamina,
		"color": STAMINA_WINDED if winded else STAMINA_FILL, "winded": winded, "tank": tank}


## For tools: what is drawn now.
func debug_state() -> Dictionary:
	return {"color": color, "tag": _tag.text, "tag_visible": _tag.visible}
