class_name UiTheme
extends RefCounted
## The one look of everything flat on screen: a single Theme (make()) that Hud and Menus put on their root Control,
## and the few colours and builders the screens share. Dark navy panels, white lines, orange and teal for the teams,
## a cyan glow on whatever has focus.

const NAVY := Color(0.035, 0.06, 0.12)
const NAVY_LIGHT := Color(0.08, 0.13, 0.23)
const LINE := Color(0.86, 0.92, 1.0)
const TEXT := Color(0.94, 0.97, 1.0)
const DIM := Color(0.62, 0.7, 0.82)
const CYAN := Color(0.35, 0.9, 1.0)
const ORANGE := Color(1.0, 0.48, 0.1)
const TEAL := Color(0.1, 0.78, 0.78)
const GOLD := Color(1.0, 0.85, 0.35)
const SHADE := Color(0.01, 0.02, 0.05, 0.6)   # the dim over the arena behind a menu

# Font sizes (canvas units: the project stretches 1600 x 900 to the window).
const F_TITLE := 120
const F_H1 := 46
const F_H2 := 30
const F_BODY := 22
const F_SMALL := 18
const F_BUTTON := 26
const F_SCORE := 40
const F_BANNER := 72
const F_TOAST := 34

static var _theme: Theme


static func team(t: int) -> Color:
	return ORANGE if t == 0 else TEAL


static func box(fill: Color, border: Color, width: int = 2, radius: int = 6, pad: int = 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s


static func _glow() -> StyleBoxFlat:
	var s := box(Color(0, 0, 0, 0), CYAN, 3, 6, 12)
	s.draw_center = false
	s.shadow_color = Color(CYAN, 0.45)
	s.shadow_size = 10
	s.set_expand_margin_all(2)
	return s


## The Theme. Built once; every screen shares it.
static func make() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font_size = F_BODY
	# Labels
	t.set_color("font_color", "Label", TEXT)
	t.set_font_size("font_size", "Label", F_BODY)
	for v in [["Title", F_TITLE, TEXT], ["H1", F_H1, TEXT], ["H2", F_H2, TEXT], ["Dim", F_BODY, DIM],
			["Small", F_SMALL, DIM], ["Cap", F_SMALL, TEXT], ["Head", F_SMALL, CYAN]]:
		t.set_type_variation(v[0], "Label")
		t.set_font_size("font_size", v[0], v[1])
		t.set_color("font_color", v[0], v[2])
	t.set_constant("outline_size", "Title", 10)
	t.set_color("font_outline_color", "Title", Color(CYAN, 0.35))
	# Words drawn straight over the match (score, banners, toasts, tags): a dark outline instead of a panel.
	t.set_type_variation("Over", "Label")
	t.set_font_size("font_size", "Over", F_BODY)
	t.set_color("font_color", "Over", TEXT)
	t.set_constant("outline_size", "Over", 8)
	t.set_color("font_outline_color", "Over", Color(0, 0, 0, 0.85))
	# Panels
	t.set_stylebox("panel", "PanelContainer", box(Color(NAVY, 0.94), Color(LINE, 0.85), 2, 8, 22))
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", box(Color(NAVY_LIGHT, 0.9), Color(LINE, 0.35), 2, 6, 14))
	t.set_type_variation("HudPanel", "PanelContainer")
	t.set_stylebox("panel", "HudPanel", box(Color(NAVY, 0.78), Color(LINE, 0.55), 2, 6, 10))
	t.set_type_variation("Keycap", "PanelContainer")
	var cap := box(Color(NAVY_LIGHT, 1.0), Color(LINE, 0.9), 2, 5, 3)
	cap.content_margin_left = 9
	cap.content_margin_right = 9
	cap.border_width_bottom = 4
	t.set_stylebox("panel", "Keycap", cap)
	t.set_type_variation("Padcap", "PanelContainer")
	var pcap := box(Color(NAVY_LIGHT, 1.0), Color(CYAN, 0.9), 2, 14, 3)
	pcap.content_margin_left = 10
	pcap.content_margin_right = 10
	t.set_stylebox("panel", "Padcap", pcap)
	# Buttons
	t.set_font_size("font_size", "Button", F_BUTTON)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", NAVY)
	t.set_color("font_hover_pressed_color", "Button", NAVY)
	t.set_color("font_disabled_color", "Button", Color(DIM, 0.6))
	t.set_stylebox("normal", "Button", box(Color(NAVY_LIGHT, 0.92), Color(LINE, 0.45)))
	t.set_stylebox("hover", "Button", box(Color(0.12, 0.2, 0.34, 0.96), Color(LINE, 0.9)))
	t.set_stylebox("pressed", "Button", box(CYAN, Color.WHITE))
	t.set_stylebox("disabled", "Button", box(Color(NAVY, 0.6), Color(LINE, 0.15)))
	t.set_stylebox("focus", "Button", _glow())
	# A small button (prompts you can click, the arrows of a setting).
	t.set_type_variation("Chip", "Button")
	t.set_font_size("font_size", "Chip", F_SMALL)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var b := (t.get_stylebox(st, "Button") as StyleBoxFlat).duplicate() as StyleBoxFlat
		b.set_content_margin_all(6)
		b.content_margin_left = 12
		b.content_margin_right = 12
		t.set_stylebox(st, "Chip", b)
	# A text box (the join screen's address and port).
	t.set_font_size("font_size", "LineEdit", F_BUTTON)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(DIM, 0.55))
	t.set_color("caret_color", "LineEdit", CYAN)
	t.set_color("selection_color", "LineEdit", Color(CYAN, 0.35))
	t.set_stylebox("normal", "LineEdit", box(Color(0.02, 0.035, 0.07, 0.96), Color(LINE, 0.45), 2, 6, 12))
	t.set_stylebox("focus", "LineEdit", _glow())
	# Bars
	t.set_stylebox("background", "ProgressBar", box(Color(0, 0, 0, 0.5), Color(LINE, 0.25), 1, 3, 0))
	t.set_stylebox("fill", "ProgressBar", box(CYAN, CYAN, 0, 3, 0))
	t.set_constant("separation", "VBoxContainer", 10)
	t.set_constant("separation", "HBoxContainer", 10)
	_theme = t
	return t


# --- builders ---

static func label(text: String, variation: String = "", color: Variant = null) -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	if color != null:
		l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A label drawn straight over the match (outlined), at this size.
static func over(text: String, size: int, color: Color = TEXT) -> Label:
	var l := label(text, "Over", color)
	l.add_theme_font_size_override("font_size", size)
	return l


## One key or button: a small box with its name. pad: a gamepad button (round, cyan line).
static func keycap(text: String, pad: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "Padcap" if pad else "Keycap"
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := label(text, "Cap")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	return p


## "A|B" -> the two caps with a small "or" between; "" -> nothing.
static func keycaps(keys: String, pad: bool = false) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 5)
	var parts := keys.split("|", false)
	for i in parts.size():
		if i > 0 and pad:
			h.add_child(label("or", "Small"))
		h.add_child(keycap(parts[i], pad))
	return h


## A prompt: caps for the keyboard and the gamepad, then what they do ("[Space] [A]  Join").
static func prompt(what: String, key: String, pad_btn: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 6)
	if key != "":
		h.add_child(keycaps(key))
	if pad_btn != "":
		h.add_child(keycaps(pad_btn, true))
	h.add_child(label(what, "Small", TEXT))
	return h


static func hbox(sep: int = 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", sep)
	return h


static func vbox(sep: int = 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", sep)
	return v


static func rule(color: Color = Color(LINE, 0.3)) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0, 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
