class_name CrossHair
extends Control
## One person's overlay on their own view (full screen, or their split-screen cell): a plain crosshair in the middle,
## and (when the screen is split) their tag in the corner and a thin border. Shots and passes go exactly where the
## crosshair points; on purpose it never says whether a shot is lined up or who a pass will reach (skill, not help).

const WHITE := Color(0.95, 0.97, 1.0)
const SHADOW := Color(0, 0, 0, 0.7)

var cam: Camera3D
var athlete_id := -1
var team := 0
var color := WHITE
var split := false             # one of several cells: draw the border and the tag
var power := -1.0              # 0..1 while the person holds a throw, else -1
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
		draw_rect(Rect2(r.position, Vector2(w * power, h)), color)


## Called every frame with the person's athlete: shows the throw's power while it's held.
func set_power(p: float) -> void:
	if not is_equal_approx(p, power):
		power = p
		queue_redraw()


## For tools: what is drawn now.
func debug_state() -> Dictionary:
	return {"color": color, "tag": _tag.text, "tag_visible": _tag.visible}
