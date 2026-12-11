class_name Menus
extends CanvasLayer
## Every screen that isn't the match itself, over the arena: the front menu, practice setup, the join screen,
## settings, how to play, the controls card, the pause menu and the final score. One look (UiTheme), and all of it
## works with the mouse, the keyboard (arrows or WASD, Enter / Space) and any gamepad (stick or d-pad, A): whatever
## has focus glows cyan.
##
## Game owns what happens: a button here calls press(id), which calls back into Game. Esc / B / Back come in from
## Game's own device reading (back()), so a press never counts twice. The join screen is the exception: there every
## device does its own thing (join, pick a team and a robot), so nothing has focus and Game reads the devices; its
## buttons are for the mouse.
##
## For tools: show_screen(name), press(id), state().

const AUDIO := preload("res://scripts/audio.gd")   # Audio.ui: the clicks
const SCREENS := ["front", "practice", "lobby", "settings", "howto", "controls", "pause", "over"]
const SETTING_ROWS := [["display", "Display"], ["fov", "Field of view"], ["mouse_sens", "Mouse sensitivity"],
		["pad_sens", "Gamepad look sensitivity"], ["invert_y", "Invert look up / down"], ["hints", "Help hints"],
		["bot_skill", "Bot skill"], ["replays", "Replays"], ["music_vol", "Music volume"], ["sfx_vol", "Effects volume"]]

var game: Node                 # scripts/game.gd
var screen := ""               # the one showing ("": none, the match is on)
var last_dev := "kb1"          # the device that last pressed something here: it plays practice
var practice := {"role": "dasher", "foes": 0, "spot": 0}

var _root: Control
var _screens := {}             # name -> Control
var _first := {}               # name -> the Control that gets focus when the screen opens
var _buttons := {}             # id -> Button
var _from := "front"           # where settings / controls / how to play go back to
var _front_text: Label
var _robot_cards := {}         # role -> {button, name, tag}
var _practice_rows := {}       # "foes" / "spot" -> UiOption
var _practice_text := {}       # "foes" / "spot" -> Label under it
var _practice_dev: Label
var _setting_rows := {}        # key -> UiOption
var _slots: Array[Dictionary] = []   # join screen, team-then-slot order: {panel, who, dev}
var _skill_chips: Array[Button] = []
var _lobby_hint: Label
var _over_title: Label
var _over_score: Label


func _ready() -> void:
	layer = 2
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiTheme.make()
	add_child(_root)
	_build_front()
	_build_practice()
	_build_lobby()
	_build_settings()
	_build_howto()
	_build_controls()
	_build_pause()
	_build_over()
	for k in _screens:
		(_screens[k] as Control).visible = false


# --- showing ---

func show_screen(name: String) -> void:
	if name in ["settings", "controls", "howto"] and not (screen in ["settings", "controls", "howto"]):
		_from = screen if screen != "" else "pause"
	screen = name
	for k in _screens:
		(_screens[k] as Control).visible = k == name
	if name == "settings":
		_refresh_settings()
	elif name == "practice":
		_refresh_practice()
	var f: Control = _first.get(name)
	if f != null and f.is_inside_tree():
		f.grab_focus()
	elif _root.is_inside_tree():
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null:
			owner.release_focus()


## Esc / B / Back. Returns false when this screen has nowhere to go back to (Game decides).
func back() -> bool:
	if screen in ["settings", "controls", "howto", "practice"]:
		AUDIO.ui("back")
	match screen:
		"settings", "controls", "howto":
			_log("back")
			show_screen(_from)
			return true
		"practice":
			_log("back")
			show_screen("front")
			return true
	return false


## A button, by its id (the buttons call this; tools can too).
func press(id: String) -> void:
	game.swallow()
	AUDIO.ui("back" if id in ["back", "lobby_back", "leave", "over_menu"] else "accept")
	_log(id)
	match id:
		"play":
			game.enter_lobby()
		"practice":
			show_screen("practice")
		"watch":
			game.watch_bots()
		"howto", "settings", "controls":
			show_screen(id)
		"quit":
			game.quit_game()
		"back":
			back()
		"practice_start":
			game.start_practice(last_dev, practice.role, practice.foes, practice.spot)
		"settings_reset":
			Settings.reset()
			game.apply_settings()
			Settings.apply_display()
			_refresh_settings()
		"resume":
			game.resume()
		"leave", "over_menu":
			game.enter_menu()
		"rematch":
			game.rematch()
		"over_teams", "lobby":
			game.enter_lobby()
		"lobby_start":
			game.lobby_start(last_dev)
		"lobby_back":
			game.enter_menu()
		_:
			if id.begins_with("robot_"):
				practice.role = id.substr(6)
				_refresh_practice()
			elif id.begins_with("skill_"):
				game.set_skill(int(id.substr(6)))


func state() -> Dictionary:
	var focus := ""
	if _root.is_inside_tree():
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null:
			focus = String(owner.get_meta("id", owner.name))
	var slots := []
	for s in _slots:
		slots.append({"who": (s.who as Label).text, "dev": (s.dev as Label).text})
	return {"screen": screen, "focus": focus, "practice": practice.duplicate(), "from": _from, "slots": slots,
			"over": _over_title.text, "device": _practice_dev.text}


func _log(pick: String) -> void:
	if game != null and game.get("play_log") != null:
		game.play_log.ui({"do": "menu", "screen": screen, "pick": pick, "dev": last_dev})


## Who is using the menus: the last device that pressed something (it's the one that plays practice).
func _input(e: InputEvent) -> void:
	if screen == "":
		return
	var dev := ""
	if e is InputEventJoypadButton and e.pressed:
		dev = "pad%d" % e.device
	elif e is InputEventJoypadMotion and absf((e as InputEventJoypadMotion).axis_value) > 0.6:
		dev = "pad%d" % e.device
	elif (e is InputEventKey or e is InputEventMouseButton) and e.is_pressed():
		dev = "kb1"
	if dev != "" and dev != last_dev:
		last_dev = dev
		_practice_dev.text = _dev_line()
	# Nothing in focus (a click on empty space dropped it): the first move or accept picks the screen's first button.
	var first: Control = _first.get(screen)
	if first != null and get_viewport().gui_get_focus_owner() == null:
		for action in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]:
			if e.is_action_pressed(action):
				first.grab_focus()
				get_viewport().set_input_as_handled()
				return


func _dev_line() -> String:
	var other := "press A on a gamepad to use it" if last_dev == "kb1" else "press a key to use the keyboard"
	return "You play with:  %s   (%s)" % [Controls.label_for(last_dev), other]


# --- building blocks ---

## A full-screen layer: a dim over the arena and a centred column for the content.
func _screen(name: String, dim: float = 0.6) -> VBoxContainer:
	var s := ColorRect.new()
	s.color = Color(UiTheme.SHADE, dim)
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(s)
	_screens[name] = s
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.add_child(c)
	var v := UiTheme.vbox(14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	c.add_child(v)
	return v


## id names the button (state().focus, tools); action is what press() gets (the id unless given).
func _button(id: String, text: String, width: int = 380, focusable: bool = true, action: String = "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 58)
	b.set_meta("id", id)
	b.pressed.connect(press.bind(action if action != "" else id))
	if focusable:
		b.mouse_entered.connect(b.grab_focus)
	else:
		b.focus_mode = Control.FOCUS_NONE
	_buttons[id] = b
	return b


func _chip(id: String, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = "Chip"
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("id", id)
	b.pressed.connect(press.bind(id))
	_buttons[id] = b
	return b


## A line that wraps at this width.
func _para(text: String, width: int) -> Label:
	var l := UiTheme.label(text)
	l.custom_minimum_size.x = width
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _centered(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return c


func _title(text: String, variation: String = "H1") -> Label:
	var l := UiTheme.label(text, variation)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## The prompts along the bottom edge of a screen.
func _footer(name: String, prompts: Array) -> void:
	var h := UiTheme.hbox(26)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	h.offset_top = -58
	h.offset_bottom = -22
	for p in prompts:
		h.add_child(UiTheme.prompt(p[0], p[1], p[2]))
	(_screens[name] as Control).add_child(h)


func _panel(inner: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.add_child(inner)
	return p


# --- front menu ---

func _build_front() -> void:
	var v := _screen("front", 0.5)
	v.add_child(_title("SLAMPIPE", "Title"))
	var sub := _title("3v3 robot ramp-ball", "H2")
	sub.add_theme_color_override("font_color", UiTheme.GOLD)
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size.y = 18
	v.add_child(gap)
	var col := UiTheme.vbox(10)
	col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(col)
	for it in [["play", "PLAY"], ["practice", "PRACTICE"], ["watch", "WATCH BOTS"], ["howto", "HOW TO PLAY"],
			["settings", "SETTINGS"], ["quit", "QUIT"]]:
		var b := _button(it[0], it[1])
		b.focus_entered.connect(_front_focus.bind(it[0]))
		col.add_child(b)
	_front_text = _title(UiText.MENU_TEXT.play, "Dim")
	v.add_child(_front_text)
	_first["front"] = _buttons["play"]
	_footer("front", [["Move", "W S", "D-pad"], ["Select", "Enter", "A"], ["Controls", "F1", ""], ["Full screen", "F11", ""]])


func _front_focus(id: String) -> void:
	_front_text.text = UiText.MENU_TEXT.get(id, "")


# --- practice setup ---

func _build_practice() -> void:
	var v := _screen("practice")
	v.add_child(_title("PRACTICE"))
	v.add_child(_title("Pick your robot. You can switch in practice too.", "Dim"))
	var cards := UiTheme.hbox(18)
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(cards)
	for i in UiText.ROLE_ORDER.size():
		cards.add_child(_robot_card(UiText.ROLE_ORDER[i], i + 1))
	var opts := UiTheme.vbox(8)
	opts.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(opts)
	for it in [["foes", "Opponents"], ["spot", "Starting spot"]]:
		var row := UiTheme.hbox(18)
		var o := UiOption.new(it[1], it[0], 560)
		o.set_meta("id", it[0])
		o.stepped.connect(_practice_step.bind(it[0]))
		row.add_child(o)
		var t := UiTheme.label("", "Dim")
		t.custom_minimum_size.x = 420
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(t)
		opts.add_child(row)
		_practice_rows[it[0]] = o
		_practice_text[it[0]] = t
	_practice_dev = _title(_dev_line(), "Small")
	v.add_child(_practice_dev)
	var btns := UiTheme.hbox(18)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_child(_button("practice_start", "START PRACTICE", 380))
	var back_b := _button("back", "BACK", 220)
	btns.add_child(back_b)
	v.add_child(btns)
	_first["practice"] = _buttons["practice_start"]
	_footer("practice", [["Move", "W A S D", "D-pad"], ["Pick / change", "Enter", "A"], ["Back", "Esc", "B"]])


func _robot_card(role: String, number: int) -> Button:
	var r := UiText.robot(role)
	var b := _button("robot_" + role, "", 400)
	b.custom_minimum_size = Vector2(400, 324)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 18)
	b.add_child(m)
	var v := UiTheme.vbox(6)
	m.add_child(v)
	var head := UiTheme.hbox(10)
	var name_l := UiTheme.label(r.name, "H2")
	head.add_child(name_l)
	var weight := UiTheme.label(r.weight, "Dim")
	weight.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	weight.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(weight)
	var tag := UiTheme.label("PICKED", "Head", UiTheme.ORANGE)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(tag)
	v.add_child(head)
	v.add_child(UiTheme.rule())
	for g in r.good:
		v.add_child(UiTheme.label(g))
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(fill)
	var melee := "%s With the ball: %s" % [r.melee, String(r.melee_ball).to_lower()]
	for pair in [[r.ability, r.ability_text, UiTheme.GOLD], ["MELEE", melee, UiTheme.CYAN]]:
		var line := UiTheme.hbox(10)
		var k := UiTheme.label(pair[0], "Head", pair[2])
		k.custom_minimum_size.x = 64
		line.add_child(k)
		var t := UiTheme.label(pair[1], "Small")
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(t)
		v.add_child(line)
	_robot_cards[role] = {"button": b, "name": name_l, "tag": tag, "number": number}
	return b


func _refresh_practice() -> void:
	for role in _robot_cards:
		var c: Dictionary = _robot_cards[role]
		var on: bool = role == practice.role
		(c.tag as Label).visible = on
		(c.name as Label).add_theme_color_override("font_color", UiTheme.ORANGE if on else UiTheme.TEXT)
		var b := c.button as Button
		if on:
			b.add_theme_stylebox_override("normal", UiTheme.box(Color(0.16, 0.12, 0.1, 0.95), UiTheme.ORANGE, 3))
			b.add_theme_stylebox_override("hover", UiTheme.box(Color(0.2, 0.15, 0.12, 0.96), UiTheme.ORANGE, 3))
		else:
			b.remove_theme_stylebox_override("normal")
			b.remove_theme_stylebox_override("hover")
	var spots := Sandbox.spots()
	var spot_name: String = spots[practice.spot].name if practice.spot < spots.size() else "free"
	(_practice_rows.foes as UiOption).show_value(UiText.FOE_NAMES[practice.foes])
	(_practice_text.foes as Label).text = UiText.FOE_TEXT[practice.foes]
	(_practice_rows.spot as UiOption).show_value(spot_name.capitalize() if spot_name == "free" else spot_name)
	(_practice_text.spot as Label).text = "The ball comes to you where you stand." if practice.spot >= spots.size() \
			else "You and the ball start there."
	_practice_dev.text = _dev_line()


func _practice_step(dir: int, what: String) -> void:
	game.swallow()
	var n: int = UiText.FOE_NAMES.size() if what == "foes" else Sandbox.spots().size() + 1
	practice[what] = posmod(int(practice[what]) + dir, n)
	_refresh_practice()


# --- join screen ---

func _build_lobby() -> void:
	var v := _screen("lobby")
	v.add_child(_title("JOIN THE MATCH"))
	_lobby_hint = _title("", "Dim")
	v.add_child(_lobby_hint)
	var cols := UiTheme.hbox(40)
	cols.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(cols)
	for team in 2:
		var col := UiTheme.vbox(10)
		cols.add_child(col)
		var head := _title("ORANGE" if team == 0 else "TEAL", "H2")
		head.add_theme_color_override("font_color", UiTheme.team(team))
		col.add_child(head)
		for slot in 3:
			col.add_child(_slot_card(UiText.ROLE_ORDER[slot]))
	var skill := UiTheme.hbox(10)
	skill.alignment = BoxContainer.ALIGNMENT_CENTER
	var sl := UiTheme.label("Bot skill")
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	skill.add_child(sl)
	for i in 3:
		var chip := _chip("skill_%d" % i, ["Easy", "Normal", "Hard"][i])
		chip.custom_minimum_size.x = 96
		skill.add_child(chip)
		_skill_chips.append(chip)
	skill.add_child(UiTheme.keycaps("F3"))
	skill.add_child(UiTheme.keycaps("X", true))
	v.add_child(skill)
	var btns := UiTheme.hbox(18)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_child(_button("lobby_start", "START", 300, false))
	btns.add_child(_button("watch_lobby", "WATCH BOTS", 240, false, "watch"))
	btns.add_child(_button("lobby_back", "BACK", 200, false))
	v.add_child(btns)
	_footer("lobby", [["Join", "Space", "A"], ["Team", "A D", "L stick"], ["Robot", "W S", "L stick"],
			["Start", "Enter", "Start"], ["Leave / back", "Esc", "B"], ["Watch bots", "F2", ""], ["Practice", "P", "Y"]])


func _slot_card(role: String) -> PanelContainer:
	var r := UiText.robot(role)
	var p := PanelContainer.new()
	p.theme_type_variation = "Card"
	p.custom_minimum_size = Vector2(720, 92)
	var h := UiTheme.hbox(16)
	p.add_child(h)
	var left := UiTheme.vbox(0)
	left.custom_minimum_size.x = 164
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	left.add_child(UiTheme.label(r.name, "H2"))
	left.add_child(UiTheme.label("%s  -  %s" % [r.weight, r.ability], "Small"))
	h.add_child(left)
	var line := UiTheme.label(r.line, "Small")
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(line)
	var right := UiTheme.vbox(0)
	right.custom_minimum_size.x = 170
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	var who := UiTheme.label("BOT", "H2")
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(who)
	var dev := UiTheme.label("", "Small")
	dev.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(dev)
	h.add_child(right)
	_slots.append({"panel": p, "who": who, "dev": dev})
	return p


## rows: six dictionaries in team-then-slot order {role, tag, device}; tag "" for a bot.
func update_lobby(rows: Array, skill_i: int, pads: int) -> void:
	var people := 0
	for i in mini(rows.size(), _slots.size()):
		var r: Dictionary = rows[i]
		var s: Dictionary = _slots[i]
		var team := i / 3
		var on: bool = r.tag != ""
		people += int(on)
		(s.who as Label).text = r.tag if on else "BOT"
		(s.who as Label).add_theme_color_override("font_color", UiTheme.team(team) if on else Color(UiTheme.DIM, 0.6))
		(s.dev as Label).text = r.device if on else ""
		var p := s.panel as PanelContainer
		if on:
			var c := UiTheme.team(team)
			p.add_theme_stylebox_override("panel", UiTheme.box(Color(c.r * 0.16, c.g * 0.16, c.b * 0.16 + 0.04, 0.95), c, 3, 6, 14))
		else:
			p.remove_theme_stylebox_override("panel")
	for i in _skill_chips.size():
		_skill_chips[i].button_pressed = false
		if i == skill_i:
			_skill_chips[i].add_theme_stylebox_override("normal", UiTheme.box(UiTheme.CYAN, Color.WHITE, 2, 6, 6))
			_skill_chips[i].add_theme_color_override("font_color", UiTheme.NAVY)
		else:
			_skill_chips[i].remove_theme_stylebox_override("normal")
			_skill_chips[i].remove_theme_color_override("font_color")
	var pad_text := "no gamepad connected" if pads == 0 else ("1 gamepad connected" if pads == 1 else "%d gamepads connected" % pads)
	if people == 0:
		_lobby_hint.text = "Press Space (keyboard + mouse) or A (gamepad) to join.   Bots fill the empty spots.   (%s)" % pad_text
	else:
		_lobby_hint.text = "%d playing.   Bots fill the empty spots.   (%s)" % [people, pad_text]


# --- settings ---

func _build_settings() -> void:
	var v := _screen("settings", 0.7)
	var inner := UiTheme.vbox(6)
	inner.add_child(_title("SETTINGS"))
	for it in SETTING_ROWS:
		var o := UiOption.new(it[1], it[0], 700)
		o.custom_minimum_size.y = 48   # ten rows and the buttons fit over the footer on a 16:9 screen
		o.set_meta("id", "set_" + it[0])
		o.stepped.connect(_setting_step.bind(it[0]))
		inner.add_child(o)
		_setting_rows[it[0]] = o
	inner.add_child(_title("Saved as you change them.   F11 or Alt+Enter switches full screen at any time.", "Small"))
	var btns := UiTheme.hbox(18)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_child(_button("settings_reset", "DEFAULTS", 240))
	var b := _button("settings_back", "BACK", 240, true, "back")
	btns.add_child(b)
	inner.add_child(btns)
	v.add_child(_panel(inner))
	_first["settings"] = _setting_rows["display"]
	_footer("settings", [["Move", "W S", "D-pad"], ["Change", "A D", "D-pad"], ["Back", "Esc", "B"]])


func _refresh_settings() -> void:
	for k in _setting_rows:
		(_setting_rows[k] as UiOption).show_value(Settings.text_of(k), Settings.fraction(k))


func _setting_step(dir: int, key: String) -> void:
	game.swallow()
	AUDIO.ui("move")
	if Settings.change(key, Settings.stepped(key, dir)):
		game.setting_changed(key)
	_refresh_settings()


# --- how to play, controls ---

func _build_howto() -> void:
	var v := _screen("howto", 0.7)
	var inner := UiTheme.vbox(14)
	inner.add_child(_title("HOW TO PLAY"))
	var cols := UiTheme.hbox(40)
	inner.add_child(cols)
	var left := UiTheme.vbox(14)
	var right := UiTheme.vbox(14)
	cols.add_child(left)
	cols.add_child(right)
	var parts: Array = UiText.HOW_TO
	for i in parts.size():
		var box := UiTheme.vbox(3)
		box.add_child(UiTheme.label(String(parts[i][0]).to_upper(), "Head"))
		for line in parts[i][1]:
			box.add_child(_para(line, 650))
		(left if i < 3 else right).add_child(box)
	var robots := UiTheme.vbox(3)
	robots.add_child(UiTheme.label("ROBOTS", "Head"))
	for role in UiText.ROLE_ORDER:
		var r := UiText.robot(role)
		robots.add_child(_para("%s (%s): %s" % [String(r.name).capitalize(), String(r.weight).to_lower(), r.line], 650))
	right.add_child(robots)
	var btns := UiTheme.hbox(18)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	var c := _button("howto_controls", "CONTROLS", 260, true, "controls")
	btns.add_child(c)
	var b := _button("howto_back", "BACK", 240, true, "back")
	btns.add_child(b)
	inner.add_child(btns)
	v.add_child(_panel(inner))
	_first["howto"] = b
	_footer("howto", [["Back", "Esc", "B"]])


func _build_controls() -> void:
	var v := _screen("controls", 0.7)
	var card := ControlsCard.new()
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(card)
	var b := _button("controls_back", "BACK", 240, true, "back")
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(b)
	_first["controls"] = b
	_footer("controls", [["Back", "Esc", "B"]])


# --- pause, final score ---

func _build_pause() -> void:
	var v := _screen("pause", 0.55)
	var inner := UiTheme.vbox(10)
	inner.add_child(_title("PAUSED"))
	for it in [["resume", "RESUME"], ["controls_p", "CONTROLS"], ["settings_p", "SETTINGS"], ["leave", "LEAVE TO MENU"]]:
		inner.add_child(_button(it[0], it[1], 360, true, String(it[0]).trim_suffix("_p")))
	v.add_child(_panel(inner))
	_first["pause"] = _buttons["resume"]
	_footer("pause", [["Resume", "Esc", "Start"], ["Select", "Enter", "A"], ["Leave to menu", "Backspace", "Back"]])


func _build_over() -> void:
	var v := _screen("over", 0.55)
	var inner := UiTheme.vbox(10)
	_over_title = _title("", "H1")
	inner.add_child(_over_title)
	_over_score = _title("", "Title")
	_over_score.add_theme_font_size_override("font_size", 84)
	inner.add_child(_over_score)
	for it in [["rematch", "REMATCH"], ["over_teams", "CHANGE TEAMS"], ["over_menu", "MAIN MENU"]]:
		inner.add_child(_centered(_button(it[0], it[1], 360)))
	v.add_child(_panel(inner))
	_first["over"] = _buttons["rematch"]
	_footer("over", [["Rematch", "Enter", "Start"], ["Change teams", "Esc", "Back"]])


func show_end(title: String, score: String, color: Color) -> void:
	_over_title.text = title
	_over_title.add_theme_color_override("font_color", color)
	_over_score.text = score
