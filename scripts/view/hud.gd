class_name Hud
extends CanvasLayer
## Everything drawn flat on screen, once over the whole window (above the split-screen views and their crosshairs):
## the join screen, score and clock, banners for goals and big moments, a card per person with stamina and ability
## readiness, the controls sheet, pause and the final score.

const ORANGE := Color(1.0, 0.48, 0.1)
const TEAL := Color(0.1, 0.78, 0.78)
const ROLE_TEXT := {
	"crusher": "CRUSHER  heavy: slow, hard to knock down  -  MELEE: TACKLE everyone round you / with the ball: TRUCK through  -  SLAM: ground pound",
	"dasher": "DASHER  medium: the longest throw  -  MELEE: SHOULDER the ball loose / with the ball: DASH  -  BOOST: rocket burst of speed",
	"hopper": "HOPPER  light: fastest, easy to knock down  -  MELEE: STEAL the ball / with the ball: SPIN to the other hand  -  JET: mid-air thrust",
}
const HELP := """MOVE  WASD / left stick      AIM  mouse / right stick      JUMP  Space / A      SPRINT  Shift / LT or L3
THROW  Q / RT  (aim at a teammate: pass, at the hole: shot; in the air over the hole: dunk; without the ball: call for it)      MELEE  E / X or RB  (your robot's own move; with the ball: its run move)
ABILITY  F / LB or Y      PAUSE  Esc / Start      F1 hides this
Crosshair on something: the ball goes exactly there.  On open air: hold for power, the crosshair is the launch angle.  In = 2, dunk = 3.
Power fills, then empties: let go any time; hold to the bottom to fake (you keep it).  Running and jumping add to a throw.
Heavy's tackle: sprint into someone's side to blow them apart.  Shoulder / steal: come at the ball's side, aim at the ball.
The ball rides in the hand on the side you run toward (it changes over after a second): keep your body between it and them."""
const SANDBOX_HELP := """SANDBOX   BALL BACK  R / Back      ROBOT  1 heavy  2 medium  3 light / d-pad left right      SPOT  T / d-pad up
OPPONENTS (none, dummies, bots)  B / d-pad down      GUIDES (arc while Q is held, reach line, trail)  G / pad B      LEAVE  Esc / Start, then Backspace / Back
The reach line is standing still: a run-up at the hole reaches further (the arc shows it)."""

var _match_ui: Control
var _orange: Label
var _teal: Label
var _clock: Label
var _banner: Label
var _banner_t := 0.0
var _toast: Label
var _toast_t := 0.0
var _cards: HBoxContainer
var _card_nodes := {}
var _help: Label
var _lobby: Control
var _lobby_rows: Array[Label] = []
var _lobby_info: Label
var _pause: Control
var _end: Control
var _end_label: Label


static func team_color(team: int) -> Color:
	return ORANGE if team == 0 else TEAL


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_match(root)
	_build_lobby(root)
	_pause = _overlay(root, "PAUSED\n\nStart / Esc: resume      Back / Backspace: back to the join screen")
	var end_box := _overlay(root, "")
	_end = end_box
	_end_label = end_box.get_child(0).get_child(0)
	_help = _label(HELP, 18, Color(0.9, 0.95, 1.0))
	_help.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_help.position = Vector2(-680, -250)
	_help.size = Vector2(1360, 140)
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_help)
	_build_sandbox(_match_ui)
	show_mode("lobby")


func _label(text: String, size: int, color: Color = Color.WHITE, outline: int = 8) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _overlay(root: Control, text: String) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var l := _label(text, 40)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(l)
	root.add_child(dim)
	return dim


func _build_match(root: Control) -> void:
	_match_ui = Control.new()
	_match_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_match_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_match_ui)
	var top := HBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.position = Vector2(-330, 14)
	top.size = Vector2(660, 70)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 28)
	_match_ui.add_child(top)
	_orange = _label("ORANGE  0", 44, ORANGE)
	_clock = _label("3:00", 44)
	_teal = _label("0  TEAL", 44, TEAL)
	top.add_child(_orange)
	top.add_child(_clock)
	top.add_child(_teal)
	_banner = _label("", 84)
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.position = Vector2(-600, -170)
	_banner.size = Vector2(1200, 110)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_ui.add_child(_banner)
	_toast = _label("", 40)
	_toast.set_anchors_preset(Control.PRESET_CENTER)
	_toast.position = Vector2(-400, -60)
	_toast.size = Vector2(800, 60)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_ui.add_child(_toast)
	_cards = HBoxContainer.new()
	_cards.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_cards.position = Vector2(-600, -96)
	_cards.size = Vector2(1200, 84)
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards.add_theme_constant_override("separation", 18)
	_match_ui.add_child(_cards)


func _build_lobby(root: Control) -> void:
	_lobby = ColorRect.new()
	(_lobby as ColorRect).color = Color(0.02, 0.03, 0.07, 0.72)
	_lobby.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lobby.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_lobby)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	_lobby.add_child(v)
	var title := _label("SLAMPIPE", 110, Color(1.0, 0.85, 0.35), 14)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var sub := _label("3v3 robot ramp-ball  -  throw it in for 2, launch off the ramp and dunk for 3", 26, Color(0.8, 0.85, 0.95))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var cols := HBoxContainer.new()
	cols.alignment = BoxContainer.ALIGNMENT_CENTER
	cols.add_theme_constant_override("separation", 60)
	v.add_child(cols)
	for team in 2:
		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(620, 0)
		col.add_theme_constant_override("separation", 10)
		cols.add_child(col)
		var head := _label("ORANGE" if team == 0 else "TEAL", 48, team_color(team))
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(head)
		for slot in 3:
			var row := _label("", 26)
			col.add_child(row)
			_lobby_rows.append(row)
	_lobby_info = _label("", 24, Color(0.85, 0.9, 1.0))
	_lobby_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_lobby_info)


## mode: "lobby", "match", "pause", "over"
func show_mode(mode: String) -> void:
	_lobby.visible = mode == "lobby"
	_match_ui.visible = mode != "lobby"
	_pause.visible = mode == "pause"
	_end.visible = mode == "over"
	_help.visible = mode == "lobby" or _help_on
	if mode == "lobby":
		_help.visible = true
	_sb.visible = sandbox_on and mode != "lobby"


var _help_on := true


func toggle_help() -> void:
	_help_on = not _help_on
	_help.visible = _help_on or _lobby.visible


func set_help(on: bool) -> void:
	_help_on = on
	_help.visible = on or _lobby.visible


## rows: six dictionaries in team-then-slot order {role, tag, device}; tag "" for a bot.
func update_lobby(rows: Array, info: String) -> void:
	for i in rows.size():
		var r: Dictionary = rows[i]
		var who := "bot" if r.tag == "" else "%s  (%s)" % [r.tag, r.device]
		_lobby_rows[i].text = "%s\n      %s" % [ROLE_TEXT[r.role], who]
		_lobby_rows[i].add_theme_color_override("font_color", Color.WHITE if r.tag != "" else Color(0.6, 0.65, 0.75))
	_lobby_info.text = info


func setup_cards(m: Match, tags: Dictionary) -> void:
	for c in _cards.get_children():
		c.queue_free()
	_card_nodes.clear()
	for a in m.athletes:
		if not tags.has(a.id):
			continue
		var box := VBoxContainer.new()
		box.custom_minimum_size = Vector2(190, 0)
		var name_l := _label("%s %s" % [tags[a.id], a.role.to_upper()], 22, team_color(a.team))
		box.add_child(name_l)
		var stam := ProgressBar.new()
		stam.show_percentage = false
		stam.custom_minimum_size = Vector2(180, 10)
		stam.max_value = 1.0
		stam.modulate = Color(0.6, 1.0, 0.6)
		box.add_child(stam)
		var abil := _label("", 18)
		box.add_child(abil)
		_cards.add_child(box)
		_card_nodes[a.id] = [stam, abil]


func update_match(m: Match) -> void:
	_orange.text = "ORANGE  %d" % m.score[0]
	_teal.text = "%d  TEAL" % m.score[1]
	if sandbox_on:
		_clock.text = "SANDBOX"
	elif m.overtime:
		_clock.text = "OVERTIME"
	else:
		var t := ceili(m.clock)
		_clock.text = "%d:%02d" % [t / 60, t % 60]
	for id in _card_nodes:
		var a: Athlete = m.athletes[id]
		var nodes: Array = _card_nodes[id]
		(nodes[0] as ProgressBar).value = a.stamina
		var ab := nodes[1] as Label
		if a.ability_cd <= 0.0:
			ab.text = "%s ready" % a.ability.to_upper()
			ab.add_theme_color_override("font_color", Color(1.0, 0.9, 0.4))
		else:
			ab.text = "%s %.0fs" % [a.ability.to_upper(), ceilf(a.ability_cd)]
			ab.add_theme_color_override("font_color", Color(0.6, 0.6, 0.65))


func banner(text: String, color: Color, secs: float = 2.0) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner_t = secs


func toast(text: String, color: Color = Color.WHITE, secs: float = 0.9) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	_toast_t = secs


func show_end(text: String, color: Color) -> void:
	_end_label.text = text
	_end_label.add_theme_color_override("font_color", color)


func _process(dt: float) -> void:
	_banner_t -= dt
	_toast_t -= dt
	_banner.modulate.a = clampf(_banner_t * 2.0, 0.0, 1.0)
	_toast.modulate.a = clampf(_toast_t * 3.0, 0.0, 1.0)
	_sb_word_t -= dt
	_sb_word_box.modulate.a = clampf(_sb_word_t * 1.5, 0.0, 1.0)


# --- sandbox (scripts/sandbox.gd) ---
# A panel top left (what's set up, the tally), a word under the crosshair after each throw, and the sandbox keys under
# the controls sheet (F1 hides both).

var sandbox_on := false
var _sb: Label
var _sb_word_box: VBoxContainer
var _sb_word: Label
var _sb_detail: Label
var _sb_word_t := 0.0


func _build_sandbox(parent: Control) -> void:
	_sb = _label("", 24, Color(0.92, 0.95, 1.0))
	_sb.position = Vector2(24, 18)
	_sb.size = Vector2(560, 150)
	_sb.visible = false
	parent.add_child(_sb)
	_sb_word_box = VBoxContainer.new()
	_sb_word_box.set_anchors_preset(Control.PRESET_CENTER)
	_sb_word_box.position = Vector2(-450, 70)
	_sb_word_box.size = Vector2(900, 110)
	_sb_word_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sb_word_box.add_theme_constant_override("separation", 0)
	_sb_word_box.modulate.a = 0.0
	parent.add_child(_sb_word_box)
	_sb_word = _label("", 54)
	_sb_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sb_word_box.add_child(_sb_word)
	_sb_detail = _label("", 24, Color(0.92, 0.95, 1.0), 6)
	_sb_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sb_word_box.add_child(_sb_detail)


## Sandbox on or off: the panel, the clock slot ("SANDBOX") and the extra help lines.
func show_sandbox(on: bool) -> void:
	sandbox_on = on
	_sb.visible = on and not _lobby.visible
	_sb_word_t = 0.0
	_sb_word_box.modulate.a = 0.0
	_help.text = HELP + ("\n" + SANDBOX_HELP if on else "")
	_help.position.y = -250.0 - (56.0 if on else 0.0)
	_help.size.y = 140.0 + (56.0 if on else 0.0)


func update_sandbox(text: String) -> void:
	_sb.text = text


## How the last throw went: a big word (IN, SHORT, ...) and a line under it, fading after secs.
func sandbox_word(word: String, detail: String, color: Color, secs: float = 2.6) -> void:
	_sb_word.text = word
	_sb_word.add_theme_color_override("font_color", color)
	_sb_detail.text = detail
	_sb_word_t = secs


## For tools: the panel's text, the word and its line, and whether they show.
func sandbox_state() -> Dictionary:
	return {"panel": _sb.text, "panel_visible": _sb.visible, "word": _sb_word.text, "detail": _sb_detail.text,
			"word_t": _sb_word_t, "clock": _clock.text, "help": _help.text}
