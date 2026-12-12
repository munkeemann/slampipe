class_name Hud
extends CanvasLayer
## What's drawn flat over the match, once over the whole window (above the split-screen views and their crosshairs):
## the score and clock, banners for goals and big moments, toasts, and in practice its panel, key strip and the word
## after each throw. Also the controls card when it's shown over play (the first kickoff, F1). Each person's own
## bits (crosshair, power, stamina, ability, tag) are CrossHair's, on their own view. The menus are Menus'.
## The look is UiTheme's; the words about robots and controls are UiText's.

const ORANGE := UiTheme.ORANGE
const TEAL := UiTheme.TEAL
const CARD_SECS := 9.0        # how long the controls card stays at the first kickoff
const CARD_BOTTOM := -84.0    # the card's bottom edge: above practice's key strip and the ability name

var _root: Control
var _match_ui: Control
var _score_o: Label
var _score_t: Label
var _clock: Label
var _banner: Label
var _banner_t := 0.0
const BANNER_DY := -182.0       # the banner's top and the toast's, from the middle of the screen (avoid() moves them)
const BANNER_H := 100.0
const TOAST_DY := -80.0
const TOAST_H := 52.0
const TOAST_SMALL := 0.7        # a small toast's size (toast(small))
const SCORE_CLEAR := 104.0      # the score bar's bottom, from the top of the screen
var _toast: Label
var _toast_t := 0.0
var _card: ControlsCard
var _card_t := -1.0           # > 0: the card goes by itself after this long; -1: it stays until F1
var _hints := true


static func team_color(team: int) -> Color:
	return UiTheme.team(team)


func _ready() -> void:
	layer = 1
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiTheme.make()
	add_child(_root)
	_build_match(_root)
	_build_sandbox(_match_ui)
	_build_replay(_match_ui)
	_card = ControlsCard.new(true)
	_card.theme_type_variation = "HudPanel"
	_card.foot.text = "F1 closes"
	_card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_card.visible = false
	_match_ui.add_child(_card)
	_recentre(_card, CARD_BOTTOM)
	show_mode("menu")


func _build_match(root: Control) -> void:
	_match_ui = Control.new()
	_match_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_match_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_match_ui)
	# Score and clock: one small panel at the top, each team's name and score in its colour.
	var top := PanelContainer.new()
	top.theme_type_variation = "HudPanel"
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.offset_top = 10
	_match_ui.add_child(top)
	var row := UiTheme.hbox(18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(row)
	var on := UiTheme.label("ORANGE", "", ORANGE)
	on.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(on)
	_score_o = _number("0", ORANGE, 56)
	row.add_child(_score_o)
	_clock = _number("3:00", UiTheme.TEXT, 150)
	row.add_child(_clock)
	_score_t = _number("0", TEAL, 56)
	row.add_child(_score_t)
	var tn := UiTheme.label("TEAL", "", TEAL)
	tn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tn)
	_banner = _centre_label(UiTheme.F_BANNER, BANNER_DY, BANNER_H, 1400)
	_toast = _centre_label(UiTheme.F_TOAST, TOAST_DY, TOAST_H, 900)


func _number(text: String, color: Color, width: int) -> Label:
	var l := UiTheme.label(text, "", color)
	l.add_theme_font_size_override("font_size", UiTheme.F_SCORE)
	l.custom_minimum_size.x = width
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## An outlined line of text across the middle of the screen, `dy` from the centre.
func _centre_label(font: int, dy: float, h: float, w: float) -> Label:
	var l := UiTheme.over("", font)
	l.set_anchors_preset(Control.PRESET_CENTER)
	l.offset_left = -w * 0.5
	l.offset_right = w * 0.5
	l.offset_top = dy
	l.offset_bottom = dy + h
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	_match_ui.add_child(l)
	return l


## mode: "menu", "lobby", "match", "pause", "over"
func show_mode(mode: String) -> void:
	_match_ui.visible = mode in ["match", "pause", "over"]
	_sb.visible = sandbox_on
	_strip.visible = sandbox_on and _hints


# --- the controls card over play ---

## Shows the card; secs > 0: it goes by itself after that long (the first kickoff).
func show_card(secs: float = -1.0) -> void:
	_card.visible = true
	_card.modulate.a = 1.0
	_card_t = secs
	_card.foot.text = "F1 closes"


func hide_card() -> void:
	_card.visible = false
	_card_t = -1.0


## F1.
func toggle_card() -> void:
	if _card.visible:
		hide_card()
	else:
		show_card()


func card_visible() -> bool:
	return _card.visible


## The help hints setting: practice's key strip (the controls card is F1's either way).
func set_hints(on: bool) -> void:
	_hints = on
	_strip.visible = sandbox_on and on


func update_match(m: Match) -> void:
	_score_o.text = str(m.score[0])
	_score_t.text = str(m.score[1])
	if sandbox_on:
		_clock.text = "PRACTICE"
	elif m.overtime:
		_clock.text = "OVERTIME"
	else:
		var t := ceili(m.clock)
		_clock.text = "%d:%02d" % [t / 60, t % 60]
	_clock.add_theme_font_size_override("font_size", UiTheme.F_SCORE if _clock.text.length() <= 5 else 26)


## A person's crosshair (one person, full screen: SplitScreen.single_marks) climbs the screen when they aim up, into
## where the banner and the toast sit a little above the middle. Keep them off it: the banner moves up above it while
## there's room under the score bar, else below it; the toast goes below it. Rect2(): nothing to avoid.
func avoid(marks: Rect2) -> void:
	var h := get_viewport().get_visible_rect().size.y
	var b_top := BANNER_DY
	var t_top := TOAST_DY
	if marks.has_area():
		var lo := marks.position.y - h * 0.5 - 8.0      # the marks, as offsets from the middle, with a margin
		var hi := marks.end.y - h * 0.5 + 8.0
		var below := hi
		if b_top < hi and b_top + BANNER_H > lo:
			b_top = lo - BANNER_H
			if b_top < -h * 0.5 + SCORE_CLEAR:
				b_top = below
				below += BANNER_H
		if t_top < hi and t_top + TOAST_H > lo:
			t_top = maxf(below, b_top + BANNER_H if b_top >= hi else below)
	_place(_banner, b_top, BANNER_H)
	_place(_toast, t_top, TOAST_H)


func _place(l: Label, top: float, h: float) -> void:
	if not is_equal_approx(l.offset_top, top):
		l.offset_top = top
		l.offset_bottom = top + h


func banner(text: String, color: Color, secs: float = 2.0) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner_t = secs


## small: a smaller word (TOAST_SMALL of the size), for the little ones (a lead block's BLOCK).
func toast(text: String, color: Color = Color.WHITE, secs: float = 0.9, small: bool = false) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	_toast.add_theme_font_size_override("font_size", roundi(UiTheme.F_TOAST * (TOAST_SMALL if small else 1.0)))
	_toast_t = secs


func _process(dt: float) -> void:
	if _replay_on:
		# The replay holds everything else where it was (the goal banner comes back after it).
		_replay_t += dt
		_replay_dot.modulate.a = 0.55 + 0.45 * cos(_replay_t * TAU * 0.8)
		return
	_banner_t -= dt
	_toast_t -= dt
	_banner.modulate.a = clampf(_banner_t * 2.0, 0.0, 1.0)
	_toast.modulate.a = clampf(_toast_t * 3.0, 0.0, 1.0)
	_sb_word_t -= dt
	_sb_word_box.modulate.a = clampf(_sb_word_t * 1.5, 0.0, 1.0)
	if _card.visible and _card_t > 0.0:
		_card_t -= dt
		_card.modulate.a = clampf(_card_t * 1.5, 0.0, 1.0)
		if _card_t <= 0.0:
			hide_card()


## For tools: what the match HUD says now.
func match_state() -> Dictionary:
	return {"visible": _match_ui.visible, "orange": _score_o.text, "teal": _score_t.text, "clock": _clock.text,
			"banner": _banner.text, "banner_t": _banner_t, "toast": _toast.text, "toast_t": _toast_t,
			"card": _card.visible, "card_t": _card_t}


# --- practice (scripts/sandbox.gd) ---
# A panel top left (which robot, what's set up, the tally), a word under the crosshair after each throw, and a strip
# of practice's own keys along the bottom (the help hints setting hides it).

var sandbox_on := false
var _sb: PanelContainer
var _sb_text: Label
var _sb_chips := {}            # role -> {panel, label}
var _sb_role := ""
var _sb_word_box: VBoxContainer
var _sb_word: Label
var _sb_detail: Label
var _sb_word_t := 0.0
var _strip: PanelContainer
var _strip_row: HBoxContainer
var _strip_pad := false
var _strip_keys: Array = UiText.PRACTICE_KEYS   # what the strip lists (a drill's own: sandbox_keys)


func _build_sandbox(parent: Control) -> void:
	_sb = PanelContainer.new()
	_sb.theme_type_variation = "HudPanel"
	_sb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sb.position = Vector2(16, 10)
	_sb.visible = false
	parent.add_child(_sb)
	var v := UiTheme.vbox(6)
	_sb.add_child(v)
	var chips := UiTheme.hbox(6)
	chips.add_child(UiTheme.label("PRACTICE", "Head"))
	for i in UiText.ROLE_ORDER.size():
		var role: String = UiText.ROLE_ORDER[i]
		var p := PanelContainer.new()
		p.theme_type_variation = "Keycap"
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := UiTheme.label("%d  %s" % [i + 1, UiText.robot(role).name], "Cap")
		p.add_child(l)
		chips.add_child(p)
		_sb_chips[role] = {"panel": p, "label": l}
	v.add_child(chips)
	_sb_text = UiTheme.label("")
	v.add_child(_sb_text)
	_sb_word_box = UiTheme.vbox(0)
	_sb_word_box.set_anchors_preset(Control.PRESET_CENTER)
	_sb_word_box.offset_left = -450
	_sb_word_box.offset_right = 450
	_sb_word_box.offset_top = 70
	_sb_word_box.offset_bottom = 180
	_sb_word_box.modulate.a = 0.0
	parent.add_child(_sb_word_box)
	_sb_word = UiTheme.over("", 54)
	_sb_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sb_word_box.add_child(_sb_word)
	_sb_detail = UiTheme.over("", 24, Color(0.92, 0.95, 1.0))
	_sb_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sb_word_box.add_child(_sb_detail)
	_strip = PanelContainer.new()
	_strip.theme_type_variation = "HudPanel"
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_strip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_strip.offset_bottom = -12
	_strip.visible = false
	parent.add_child(_strip)
	_strip_row = UiTheme.hbox(22)
	_strip.add_child(_strip_row)
	_fill_strip(false)


## Practice's keys for the device that's playing.
func _fill_strip(pad: bool) -> void:
	_strip_pad = pad
	for c in _strip_row.get_children():
		_strip_row.remove_child(c)
		c.queue_free()
	for k in _strip_keys:
		if String(k[2] if pad else k[1]) == "":
			continue   # (no key for this device: a pad picks drills in the pause menu)
		_strip_row.add_child(UiTheme.prompt(k[0], "" if pad else k[1], k[2] if pad else ""))
	_recentre(_strip, -12.0)


## A bottom-centre panel back to the size of what's in it (a Control never shrinks by itself).
func _recentre(p: Control, bottom: float) -> void:
	p.offset_left = 0.0
	p.offset_right = 0.0
	p.offset_top = bottom
	p.offset_bottom = bottom


## Practice on or off: the panel, the key strip and the clock slot ("PRACTICE").
func show_sandbox(on: bool) -> void:
	sandbox_on = on
	_sb.visible = on
	_strip.visible = on and _hints
	_sb_word_t = 0.0
	_sb_word_box.modulate.a = 0.0
	_sb_role = ""


## The panel's lines; role lights that robot's chip, device picks which keys the strip shows.
func update_sandbox(text: String, role: String = "", device: String = "") -> void:
	_sb_text.text = text
	if role != _sb_role:
		_sb_role = role
		for r in _sb_chips:
			var on: bool = r == role
			var c: Dictionary = _sb_chips[r]
			if on:
				(c.panel as PanelContainer).add_theme_stylebox_override("panel", _lit_chip())
				(c.label as Label).add_theme_color_override("font_color", UiTheme.NAVY)
			else:
				(c.panel as PanelContainer).remove_theme_stylebox_override("panel")
				(c.label as Label).remove_theme_color_override("font_color")
	if device != "" and device.begins_with("pad") != _strip_pad:
		_fill_strip(device.begins_with("pad"))


## The key strip's list ([what, keyboard, gamepad] each): free practice's or a drill's (UiText.DRILL_KEYS).
func sandbox_keys(keys: Array) -> void:
	if keys != _strip_keys:
		_strip_keys = keys
		_fill_strip(_strip_pad)


## The practice panel's chip for the robot you are: a keycap, lit orange.
func _lit_chip() -> StyleBoxFlat:
	var s := (_root.theme.get_stylebox("panel", "Keycap") as StyleBoxFlat).duplicate() as StyleBoxFlat
	s.bg_color = UiTheme.ORANGE
	s.border_color = Color.WHITE
	return s


## How the last throw went: a big word (IN, SHORT, ...) and a line under it, fading after secs.
func sandbox_word(word: String, detail: String, color: Color, secs: float = 2.6) -> void:
	_sb_word.text = word
	_sb_word.add_theme_color_override("font_color", color)
	_sb_detail.text = detail
	_sb_word_t = secs


## For tools: the panel's text and lit robot, the word and its line, the key strip, and whether they show.
func sandbox_state() -> Dictionary:
	var keys := []
	for c in _strip_row.get_children():
		if c.is_queued_for_deletion():
			continue
		for l in c.find_children("*", "Label", true, false):
			keys.append((l as Label).text)
	return {"panel": _sb_text.text, "panel_visible": _sb.visible and _match_ui.visible, "word": _sb_word.text,
			"detail": _sb_detail.text, "word_t": _sb_word_t, "clock": _clock.text, "role": _sb_role,
			"strip_visible": _strip.visible and _match_ui.visible, "strip": keys, "strip_pad": _strip_pad}


# --- the replay after a score (scripts/view/replay.gd) ---
# A "REPLAY" tag top left (a pulsing red light, the word, who scored and how) and the skip keys along the bottom.
# While it's up the goal banner, toasts and the controls card are hidden and their clocks held, and come back as they
# were.

const REPLAY_RED := Color(1.0, 0.22, 0.2)

var _replay_on := false
var _replay_t := 0.0
var _replay_box: PanelContainer
var _replay_dot: Panel
var _replay_cap: Label
var _replay_skip: PanelContainer
var _replay_hid := {}          # Control -> was visible


func _build_replay(parent: Control) -> void:
	_replay_box = PanelContainer.new()
	_replay_box.theme_type_variation = "HudPanel"
	_replay_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_replay_box.position = Vector2(16, 10)
	_replay_box.visible = false
	parent.add_child(_replay_box)
	var v := UiTheme.vbox(2)
	_replay_box.add_child(v)
	var row := UiTheme.hbox(10)
	_replay_dot = Panel.new()
	_replay_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_replay_dot.custom_minimum_size = Vector2(18, 18)
	_replay_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var dot := StyleBoxFlat.new()
	dot.bg_color = REPLAY_RED
	dot.set_corner_radius_all(9)
	_replay_dot.add_theme_stylebox_override("panel", dot)
	row.add_child(_replay_dot)
	var word := UiTheme.label("REPLAY", "", UiTheme.TEXT)
	word.add_theme_font_size_override("font_size", UiTheme.F_H2)
	row.add_child(word)
	v.add_child(row)
	_replay_cap = UiTheme.label("", "", UiTheme.GOLD)
	v.add_child(_replay_cap)
	_replay_skip = PanelContainer.new()
	_replay_skip.theme_type_variation = "HudPanel"
	_replay_skip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_replay_skip.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_replay_skip.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_replay_skip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_replay_skip.visible = false
	parent.add_child(_replay_skip)
	_replay_skip.add_child(UiTheme.prompt("Skip", "Space|Enter|Click", "A"))
	_recentre(_replay_skip, -12.0)


## The replay starts (caption: who scored and how, in their colour) or ends.
func show_replay(on: bool, caption: String = "", color: Color = UiTheme.GOLD) -> void:
	if on == _replay_on:
		return
	_replay_on = on
	_replay_box.visible = on
	_replay_skip.visible = on
	if on:
		_replay_t = 0.0
		_replay_cap.text = caption
		_replay_cap.add_theme_color_override("font_color", color)
		_replay_cap.visible = caption != ""
		_replay_hid.clear()
		for c: Control in [_banner, _toast, _card, _sb_word_box]:
			_replay_hid[c] = c.visible
			c.visible = false
	else:
		for c in _replay_hid:
			(c as Control).visible = _replay_hid[c]
		_replay_hid.clear()


func replay_on() -> bool:
	return _replay_on


## For tools: the replay tag now.
func replay_state() -> Dictionary:
	return {"on": _replay_on, "tag": _replay_box.visible and _match_ui.visible, "caption": _replay_cap.text,
			"skip": _replay_skip.visible and _match_ui.visible}
