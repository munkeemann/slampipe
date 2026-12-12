class_name Menus
extends CanvasLayer
## Every screen that isn't the match itself, over the arena: the front menu, practice setup, the join screen,
## settings, how to play, the rules, the controls card, the pause menu and the final score. One look (UiTheme), and
## all of it works with the mouse, the keyboard (arrows or WASD, Enter / Space) and any gamepad (stick or d-pad, A):
## whatever has focus glows cyan.
##
## Game owns what happens: a button here calls press(id), which calls back into Game. Esc / B / Back come in from
## Game's own device reading (back()), so a press never counts twice. The join screen is the exception: there every
## device does its own thing (join, pick a team, a spot and a robot), so nothing has focus and Game reads the devices;
## its buttons are for the mouse. Its cards show the robot each spot plays, the people's picks and the bots' (Game's
## lineups()), and a team of three people with no heavy gets a note by its name.
##
## The rules (RULES on the front menu, next to How to play): pages (RulesText) stepped with left / right (arrows, A D,
## d-pad, stick) or the shoulder buttons; Enter / A on NEXT reads on and the last page's DONE goes back.
##
## Online play (scripts/net/net.gd): Host and Join on the front menu; the join screen ("join": address, port, a
## keypad for gamepads, recent hosts, the connection's status); the join screen, pause menu and final score say who
## hosts and leave out what only the host decides (update_online); "notice" says why online play ended.
##
## Settings has a DEVELOPER page ("developer", DEV_ROWS): try-out switches and numbers to play with, each a Settings key
## in its "developer" section, a tab per group (SPEED, PASSING, ...; LB / RB, Q / E or a click), with RESET TO DEFAULTS
## for just those. DEFENCE, the last tab: defensive calls and jump balls.
##
## Updating (scripts/updater.gd, a release build only): the front menu's top-right corner says which build this is
## with CHECK FOR UPDATES, or "Update available" and the release's title with UPDATE and the download's size (up from
## PLAY reaches it). Its button, and the join screen's UPDATE after "Update your game", open "update": the release, its
## notes' first lines and the size, DOWNLOAD AND INSTALL or NOT NOW; then the download's bar with CANCEL, and what came
## of it (QUIT on the Steam Deck; Windows restarts by itself; TRY AGAIN and why, when it failed).
##
## For tools: show_screen(name), press(id), state().

const AUDIO := preload("res://scripts/audio.gd")   # Audio.ui: the clicks
const SCREENS := ["front", "practice", "lobby", "settings", "developer", "howto", "rules", "controls", "pause", "over",
		"join", "notice", "update"]
const SIDE_SCREENS := ["settings", "developer", "controls", "howto", "rules"]   # back goes to where they were opened from
# The settings screen: every setting's row [key, name], in the order the focus walks them (down the left column, then
# the right), and how they sit: two columns of groups under a heading each (too many rows for one column on 16:9).
const SETTING_ROWS := [["display", "Display"], ["fov", "Field of view"], ["mouse_sens", "Mouse sensitivity"],
		["pad_sens", "Gamepad look sensitivity"], ["invert_y", "Invert look up / down"], ["hints", "Help hints"],
		["bot_skill", "Bot skill"], ["shot_power", "Shot power"], ["pass_speed", "Pass speed"], ["replays", "Replays"],
		["music_vol", "Music volume"], ["sfx_vol", "Effects volume"], ["net_port", "Online port (host and join)"]]
const SETTING_COLUMNS := [
	[["SCREEN AND CONTROLS", ["display", "fov", "mouse_sens", "pad_sens", "invert_y", "hints"]]],
	[["GAME", ["bot_skill", "shot_power", "pass_speed", "replays"]], ["SOUND AND ONLINE", ["music_vol", "sfx_vol", "net_port"]]],
]
# The Developer page (Settings > DEVELOPER): one row per try-out, [group, Settings key, name], in the order the focus
# walks them; each group is a tab (the page shows one at a time, so it never runs off the screen as rows are added). Each key lives in Settings.SPEC's "developer"
# section with its default, range, step, how it reads (fmt) and a line of help (shown under the rows for the row in
# focus). A new row: its SPEC entry and a line here.
const DEV_ROWS := [
	["SPEED", "speed_scale", "Robot speed"],
	["SPEED", "accel_ramp", "Time to top speed"],
	["SPEED", "accel_curve", "Acceleration ramp"],
	["SPEED", "mound_fix", "Mound feel kept"],
	["PASSING", "dir_pass", "Directional passing"],
	["PASSING", "hoop_wedge", "Hoop wedge (stays a shot)"],
	["PASSING", "pass_cone", "Teammate cone"],
	["TACKLES", "dir_tackle", "Directional tackles"],
	["TACKLES", "contact_arc", "Contact arc"],
	["RESTART", "restart", "Restart after a score"],
	["RESTART", "inv_time", "Inbound: invincible time"],
	["RESTART", "inv_pass_ends", "Inbound: a pass ends it"],
	["RESTART", "chute_wait", "Inbound: chute wait"],
	["RESTART", "chute_rise", "Inbound: chute rise time"],
	["RESTART", "chute_out", "Inbound: chute from the hole"],
	["RESTART", "kick_time", "Kickoff: time to kick"],
	["RESTART", "kick_onside", "Kickoff: onside distance"],
	["CONTACT", "sacks", "Sacks"],
	["CONTACT", "sack_stagger", "Sack stagger"],
	["CONTACT", "lead_blocks", "Lead blocks"],
	["CONTACT", "block_lock", "Block lock time"],
	["CONTACT", "pancake_ratio", "Pancake size ratio"],
	["CONTACT", "pick_burst", "Pick-six burst"],
	["CONTACT", "burst_time", "Burst time"],
	["CONTACT", "burst_speed", "Burst speed"],
	["DEFENCE", "def_calls", "Defensive calls"],
	["DEFENCE", "jump_balls", "Jump balls"],
	["DEFENCE", "jb_margin", "Jump ball tip margin"],
	["DEFENCE", "jb_window", "Jump ball timing"],
]
const KEYPAD := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", ".", "DEL"]
const LOGO := "res://assets/logo/logo.png"   # the game's logo, the front menu's title (tools/use_logo.py)
const LOGO_H := 200.0                         # its height there, in canvas units: the seven rows still fit at 16:9

var game: Node                 # scripts/game.gd
var screen := ""               # the one showing ("": none, the match is on)
var last_dev := "kb1"          # the device that last pressed something here: it plays practice
var practice := {"role": "dasher", "foes": 0, "spot": 0, "drill": 0}   # drill: Drill.PICKS index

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
var _setting_rows := {}        # key -> UiOption (the Developer page's too)
var _dev_about: Label          # the Developer page: the row in focus, what it does and its range
var dev_tab := 0               # the Developer page's tab showing (from 0), one per DEV_ROWS group
var _dev_pages: Array[Control] = []
var _dev_tabs: Array[Button] = []
var _dev_rows: Array = []      # per tab, its rows (UiOption) in the order the focus walks them
var _slots: Array[Dictionary] = []   # join screen, team-then-slot order: {panel, name, sub, line, who, dev, role}
var _team_notes: Array[Label] = []   # join screen, per team: "No <heavy>: nobody owns the paint" (three people, no heavy)
var _skill_chips: Array[Button] = []
var _lobby_hint: Label
var _over_title: Label
var _over_score: Label
var _footers := {}             # screen name -> its prompts along the bottom
var _online := {"role": ""}    # update_online's last
var _lobby_online: Label
var _lobby_online_sub: Label
var _over_note: Label
var _pause_note: Label
var _addr: LineEdit
var _port: LineEdit
var _type_into: LineEdit       # the box the keypad types into (the last one in focus)
var _recent_row: HBoxContainer
var _join_status: Label
var _notice_title: Label
var _notice_text: Label
var _corner: PanelContainer    # the front menu's top right: this build, or the update waiting
var _corner_head: Label
var _corner_line: Label
var _upd_name: Label           # the update screen: the release's title
var _upd_sub: Label            #   this build -> the new one
var _upd_notes: Label          #   the release notes' first lines
var _upd_notes_box: PanelContainer
var _upd_text: Label           #   the size, what's happening, or why it failed
var _upd_bar: ProgressBar
var _upd_from := "front"       # where its Back goes: "front" or "join"
var _upd_shown := ""           # the updater state it last laid out (the focus moves when it changes)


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
	_build_developer()
	_build_howto()
	_build_rules()
	_build_controls()
	_build_pause()
	_build_over()
	_build_join()
	_build_notice()
	_build_update()
	for k in _screens:
		(_screens[k] as Control).visible = false


# --- showing ---

func show_screen(name: String) -> void:
	if name in SIDE_SCREENS and not (screen in SIDE_SCREENS):
		_from = screen if screen != "" else "pause"
	if name == "rules" and screen != "rules":
		show_rules_page(0)   # the rules open on their first page
	screen = name
	for k in _screens:
		(_screens[k] as Control).visible = k == name
	if name == "settings" or name == "developer":
		_refresh_settings()
	elif name == "practice":
		_refresh_practice()
	elif name == "pause":
		_refresh_pause_drill()
	elif name == "join":
		_refresh_join()
	var f: Control = _first.get(name)
	if f != null and f.is_inside_tree():
		f.grab_focus()
		if f is LineEdit and f.has_method("edit"):
			f.call("edit")   # type straight away
	elif _root.is_inside_tree():
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null:
			owner.release_focus()


## Esc / B / Back. Returns false when this screen has nowhere to go back to (Game decides).
func back() -> bool:
	if screen in SIDE_SCREENS or screen == "practice":
		AUDIO.ui("back")
	match screen:
		"developer":
			_log("back")
			show_screen("settings")
			return true
		"settings", "controls", "howto", "rules":
			_log("back")
			show_screen(_from)
			return true
		"practice":
			_log("back")
			show_screen("front")
			return true
		"join":
			AUDIO.ui("back")
			_log("back")
			game.net.stop()   # stop trying to connect
			show_screen("front")
			return true
		"notice":
			AUDIO.ui("back")
			show_screen("front")
			return true
		"update":
			var u: Updater = game.updater
			if u.state == "installing" or (u.state == "done" and u.platform == "windows"):
				return true   # a second or two: it can't stop half way (and Windows restarts by itself)
			AUDIO.ui("back")
			_log("back")
			if u.state == "downloading":
				u.cancel()
			show_screen(_upd_from)
			return true
	return false


## A button, by its id (the buttons call this; tools can too).
func press(id: String) -> void:
	game.swallow()
	AUDIO.ui("back" if id in ["back", "lobby_back", "leave", "over_menu", "join_back", "update_back", "update_cancel"]
			else "accept")
	_log(id)
	match id:
		"update":
			game.open_update("front")
		"join_update":
			game.open_update("join")
		"update_go":
			game.updater.install()
		"update_retry":
			if game.updater.state == "error":
				game.updater.check()
			else:
				game.updater.install()
		"update_cancel":
			game.updater.cancel()
		"update_quit":
			game.quit_game()
		"update_back":
			back()
		"play":
			game.enter_lobby()
		"practice":
			show_screen("practice")
		"watch":
			game.watch_bots()
		"howto", "settings", "controls", "rules", "developer":
			show_screen(id)
		"rules_next":
			if rules_page >= RulesText.PAGES.size() - 1:
				back()   # DONE on the last page
			else:
				show_rules_page(rules_page + 1)
		"rules_prev":
			show_rules_page(rules_page - 1)
		"quit":
			game.quit_game()
		"back":
			back()
		"practice_start":
			game.start_practice(last_dev, practice.role, practice.foes, practice.spot, int(practice.drill))
		"settings_reset":
			Settings.reset()
			game.apply_settings()
			Settings.apply_display()
			_refresh_settings()
		"dev_reset":
			Settings.reset_section("developer")
			game.apply_settings()
			_refresh_settings()
			_dev_focus("")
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
		"host":
			game.host_game()
		"join":
			show_screen("join")
		"join_connect":
			game.join_game(_addr.text, int(_port.text) if _port.text.strip_edges().is_valid_int() else -1)
			_refresh_join()
		"join_back":
			back()
		"notice_ok":
			show_screen("front")
		_:
			if id.begins_with("robot_"):
				practice.role = id.substr(6)
				_refresh_practice()
			elif id.begins_with("skill_"):
				if not game.net.is_client():
					game.set_skill(int(id.substr(6)))
			elif id.begins_with("rules_tab_"):
				show_rules_page(int(id.substr(10)))
			elif id.begins_with("dev_tab_"):
				show_dev_tab(int(id.substr(8)), true)
			elif id.begins_with("key_"):
				_keypad(id.substr(4))
			elif id.begins_with("recent_"):
				var list := Net.recent()
				var i := int(id.substr(7))
				if i < list.size():
					var item := String(list[i])
					_addr.text = item.get_slice(":", 0)
					_port.text = item.get_slice(":", 1) if item.count(":") == 1 else str(Settings.val("net_port"))
					game.join_game(_addr.text, int(_port.text))
					_refresh_join()


func state() -> Dictionary:
	var focus := ""
	if _root.is_inside_tree():
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null:
			focus = String(owner.get_meta("id", owner.name))
	var slots := []
	for s in _slots:
		slots.append({"who": (s.who as Label).text, "dev": (s.dev as Label).text, "role": s.role,
				"name": (s.name as Label).text})
	var notes := []
	for n in _team_notes:
		notes.append(n.text if n.visible else "")
	return {"screen": screen, "focus": focus, "practice": practice.duplicate(), "from": _from, "slots": slots,
			"team_notes": notes, "hint": _lobby_hint.text,
			"over": _over_title.text, "device": _practice_dev.text, "online": _online.duplicate(),
			"join_status": _join_status.text, "notice": _notice_text.text, "rules_page": rules_page,
			"dev_tab": dev_tab, "update": {"state": game.updater.state if game != null else "",
			"corner": _corner.visible, "corner_head": _corner_head.text, "corner_line": _corner_line.text,
			"corner_button": (_buttons["update"] as Button).text, "name": _upd_name.text, "sub": _upd_sub.text,
			"notes": _upd_notes.text if _upd_notes_box.visible else "", "text": _upd_text.text,
			"bar": _upd_bar.value if _upd_bar.visible else -1.0, "buttons": _update_buttons(),
			"join_update": (_buttons["join_update"] as Button).visible}}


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
	if screen == "rules" and _rules_input(e):
		get_viewport().set_input_as_handled()
		return
	if screen == "developer" and _dev_input(e):
		get_viewport().set_input_as_handled()
		return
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


## The prompts along the bottom edge of a screen (again: they replace the last ones).
func _footer(name: String, prompts: Array) -> void:
	if _footers.has(name):
		(_screens[name] as Control).remove_child(_footers[name])
		(_footers[name] as Node).queue_free()
	var h := UiTheme.hbox(26)
	_footers[name] = h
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
	v.add_child(_logo())
	var sub := _title("3v3 robot ramp-ball", "H2")
	sub.add_theme_color_override("font_color", UiTheme.GOLD)
	v.add_child(sub)
	# Seven rows over the footer on a 16:9 screen: Host and Join share one, How to play and Rules another.
	var col := UiTheme.vbox(6)
	col.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(col)
	for it in [["play", "PLAY"], ["practice", "PRACTICE"], ["watch", "WATCH BOTS"], ["online", ""],
			["help", ""], ["settings", "SETTINGS"], ["quit", "QUIT"]]:
		if it[0] in ["online", "help"]:
			# Online play, and the two help screens: two buttons side by side (How to play needs more room than Rules).
			var pair: Array = [["host", "HOST", 185], ["join", "JOIN", 185]] if it[0] == "online" \
					else [["howto", "HOW TO PLAY", 215], ["rules", "RULES", 155]]
			var row := UiTheme.hbox(10)
			for o in pair:
				var ob := _button(o[0], o[1], o[2])
				ob.focus_entered.connect(_front_focus.bind(o[0]))
				row.add_child(ob)
			# Left / right between the two (the nearest control to the right of the left one is the wide button above).
			var lb: Button = _buttons[pair[0][0]]
			var rb: Button = _buttons[pair[1][0]]
			lb.focus_neighbor_right = lb.get_path_to(rb)
			lb.focus_neighbor_left = lb.get_path_to(lb)
			rb.focus_neighbor_left = rb.get_path_to(lb)
			rb.focus_neighbor_right = rb.get_path_to(rb)
			col.add_child(row)
			continue
		var b := _button(it[0], it[1])
		b.focus_entered.connect(_front_focus.bind(it[0]))
		col.add_child(b)
	_front_text = _title(UiText.MENU_TEXT.play, "Dim")
	v.add_child(_front_text)
	_first["front"] = _buttons["play"]
	_footer("front", [["Move", "W S", "D-pad"], ["Select", "Enter", "A"], ["Controls", "F1", ""], ["Full screen", "F11", ""]])
	_build_corner()


func _front_focus(id: String) -> void:
	if id == "update":
		var u: Updater = game.updater
		_front_text.text = "Download the new build and start it. Your settings stay as they are." \
				if u.state in ["available", "failed", "downloading", "installing", "done"] \
				else "Ask GitHub whether there's a newer build of the game."
		return
	_front_text.text = UiText.MENU_TEXT.get(id, "")


## The front menu's top right corner (a release build only): which build this is and CHECK FOR UPDATES, or the update
## waiting and UPDATE with its size. Up (or right) from PLAY reaches its button; down or left goes back.
func _build_corner() -> void:
	_corner = PanelContainer.new()
	_corner.theme_type_variation = "HudPanel"
	_corner.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_corner.offset_left = -28
	_corner.offset_right = -28
	_corner.offset_top = 24
	var v := UiTheme.vbox(6)
	_corner_head = UiTheme.label("", "Head")
	v.add_child(_corner_head)
	_corner_line = UiTheme.label("")
	_corner_line.custom_minimum_size.x = 380
	_corner_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_corner_line)
	var b := _button("update", "CHECK FOR UPDATES", 380)
	b.custom_minimum_size.y = 50
	b.focus_entered.connect(_front_focus.bind("update"))
	v.add_child(b)
	_corner.add_child(v)
	(_screens["front"] as Control).add_child(_corner)
	var play: Button = _buttons["play"]
	b.focus_neighbor_bottom = b.get_path_to(play)
	b.focus_neighbor_left = b.get_path_to(play)
	b.focus_neighbor_top = b.get_path_to(b)
	b.focus_neighbor_right = b.get_path_to(b)
	_corner.visible = false


## The front menu's title: the game's logo (LOGO, which tools/use_logo.py writes), or the word if it's missing.
func _logo() -> Control:
	var img: Image = null
	if ResourceLoader.exists(LOGO):
		var tex := load(LOGO) as Texture2D
		if tex != null:
			img = tex.get_image()
	elif FileAccess.file_exists(LOGO):   # not imported yet (a fresh checkout run without the editor)
		img = Image.load_from_file(ProjectSettings.globalize_path(LOGO))
	if img == null or img.is_empty():
		return _title("SLAMPIPE", "Title")
	if img.is_compressed():
		img.decompress()
	img.generate_mipmaps()   # drawn at about half its size: mipmaps keep the edges smooth
	var r := TextureRect.new()
	r.texture = ImageTexture.create_from_image(img)
	r.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(LOGO_H * img.get_width() / img.get_height(), LOGO_H)
	r.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_meta("image", LOGO)   # tools/ui_shot.py draws it in its mock-ups
	return r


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
	_build_practice_drill(opts)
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
	_refresh_practice_drill()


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
	_lobby_online = _title("", "Head")
	_lobby_online.add_theme_font_size_override("font_size", UiTheme.F_BODY)
	_lobby_online.add_theme_color_override("font_color", UiTheme.GOLD)
	_lobby_online.visible = false
	v.add_child(_lobby_online)
	_lobby_online_sub = _title("", "Small")
	_lobby_online_sub.visible = false
	v.add_child(_lobby_online_sub)
	var cols := UiTheme.hbox(40)
	cols.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(cols)
	for team in 2:
		var col := UiTheme.vbox(10)
		cols.add_child(col)
		# The team's name, and beside it a note when its three people play no heavy (allowed, just worth knowing).
		var head_row := UiTheme.hbox(18)
		head_row.alignment = BoxContainer.ALIGNMENT_CENTER
		var head := UiTheme.label("ORANGE" if team == 0 else "TEAL", "H2", UiTheme.team(team))
		head_row.add_child(head)
		var note := UiTheme.label("", "Small", UiTheme.GOLD)
		note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		note.visible = false
		head_row.add_child(note)
		_team_notes.append(note)
		col.add_child(head_row)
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
	btns.add_child(_button("lobby_back", "BACK", 260, false))
	v.add_child(btns)
	_lobby_footer()


func _lobby_footer() -> void:
	var pick := [["Join", "Space", "A"], ["Team / spot", "W A S D", "L stick"], ["Robot", "Q E", "LB RB"]]
	match String(_online.role):
		"host":
			_footer("lobby", pick + [["Start", "Enter", "Start"], ["Leave / back", "Esc", "B"], ["Watch bots", "F2", ""]])
		"client":
			_footer("lobby", pick + [["Leave / back", "Esc", "B"]])
		_:
			_footer("lobby", pick + [["Start", "Enter", "Start"], ["Leave / back", "Esc", "B"], ["Watch bots", "F2", ""],
					["Practice", "P", "Y"]])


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
	var nm := UiTheme.label(r.name, "H2")
	left.add_child(nm)
	var sub := UiTheme.label("%s  -  %s" % [r.weight, r.ability], "Small")
	left.add_child(sub)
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
	_slots.append({"panel": p, "name": nm, "sub": sub, "line": line, "who": who, "dev": dev, "role": role})
	return p


## rows: six dictionaries in team-then-slot order {role, tag, device, here}: the robot that card plays (a person's
## pick or a bot's fill), tag "" for a bot, here: a person on this PC.
func update_lobby(rows: Array, skill_i: int, pads: int) -> void:
	var people := 0
	var here := 0
	var team_people := [0, 0]
	var team_heavy := [false, false]
	for i in mini(rows.size(), _slots.size()):
		var r: Dictionary = rows[i]
		var s: Dictionary = _slots[i]
		var team := i / 3
		var on: bool = r.tag != ""
		people += int(on)
		here += int(on and bool(r.get("here", false)))
		team_people[team] += int(on)
		var role := String(r.get("role", s.role))
		team_heavy[team] = team_heavy[team] or role == "crusher"
		if role != s.role:
			var rb := UiText.robot(role)
			s.role = role
			(s.name as Label).text = rb.name
			(s.sub as Label).text = "%s  -  %s" % [rb.weight, rb.ability]
			(s.line as Label).text = rb.line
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
	var heavy := String(UiText.robot("crusher").name).capitalize()
	for t in _team_notes.size():
		_team_notes[t].visible = team_people[t] == 3 and not team_heavy[t]
		_team_notes[t].text = "No %s: nobody owns the paint" % heavy
	var pad_text := "no gamepad connected" if pads == 0 else ("1 gamepad connected" if pads == 1 else "%d gamepads connected" % pads)
	var join := "Press Space (keyboard + mouse) or A (gamepad) to join."
	var pick := "Q / E or LB / RB changes your robot."
	if _online.role == "client":
		_lobby_hint.text = "%s   The host starts.   (%s)" % [pick if here > 0 else join, pad_text]
	elif people == 0:
		_lobby_hint.text = "%s   Bots fill the empty spots.   (%s)" % [join, pad_text]
	else:
		var bots := ("   Bots fill the rest and make sure of a %s." % heavy) if people < 6 else ""
		_lobby_hint.text = "%d playing.   %s%s   (%s)" % [people, pick, bots, pad_text]


# --- settings ---

func _build_settings() -> void:
	var v := _screen("settings", 0.7)
	var inner := UiTheme.vbox(6)
	inner.add_child(_title("SETTINGS"))
	var names := {}
	for it in SETTING_ROWS:
		names[it[0]] = it[1]
	var cols := UiTheme.hbox(30)
	cols.alignment = BoxContainer.ALIGNMENT_CENTER
	inner.add_child(cols)
	for column in SETTING_COLUMNS:
		var col := UiTheme.vbox(6)
		cols.add_child(col)
		for group in column:
			var head := MarginContainer.new()
			head.add_theme_constant_override("margin_left", 18)
			head.add_theme_constant_override("margin_top", 4)
			head.add_child(UiTheme.label(group[0], "Head"))
			col.add_child(head)
			for key in group[1]:
				var o := UiOption.new(names[key], key, 620)
				o.custom_minimum_size.y = 44
				o.set_meta("id", "set_" + key)
				o.stepped.connect(_setting_step.bind(key))
				col.add_child(o)
				_setting_rows[key] = o
				if key == "pass_speed":
					var note := UiTheme.label("100% = each robot's own arm. Online, the host's settings count.", "Small")
					note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					col.add_child(note)
	inner.add_child(_title("Saved as you change them.   F11 or Alt+Enter switches full screen at any time.", "Small"))
	var btns := UiTheme.hbox(18)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_child(_button("settings_reset", "DEFAULTS", 240))
	btns.add_child(_button("settings_dev", "DEVELOPER", 260, true, "developer"))
	var b := _button("settings_back", "BACK", 240, true, "back")
	btns.add_child(b)
	inner.add_child(btns)
	v.add_child(_panel(inner))
	# Up / down walk the rows in reading order: down the left column, on to the top of the right one, then the buttons
	# (left / right step a setting, so they can't move between the columns).
	var order: Array[Control] = []
	for it in SETTING_ROWS:
		order.append(_setting_rows[it[0]])
	for i in order.size():
		if i + 1 < order.size():
			order[i].focus_neighbor_bottom = order[i].get_path_to(order[i + 1])
			order[i + 1].focus_neighbor_top = order[i + 1].get_path_to(order[i])
	order[-1].focus_neighbor_bottom = order[-1].get_path_to(_buttons["settings_reset"])
	for id in ["settings_reset", "settings_dev", "settings_back"]:
		var bt: Button = _buttons[id]
		bt.focus_neighbor_top = bt.get_path_to(order[-1])
	_first["settings"] = _setting_rows["display"]
	_footer("settings", [["Move", "W S", "D-pad"], ["Change", "A D", "D-pad"], ["Back", "Esc", "B"]])


func _refresh_settings() -> void:
	for k in _setting_rows:
		(_setting_rows[k] as UiOption).show_value(Settings.text_of(k), Settings.fraction(k))


# --- the Developer page ---

## Settings > DEVELOPER: a tab per DEV_ROWS group along the top, that group's rows, a line about the row in focus,
## RESET TO DEFAULTS and BACK. Up / down walk the tab's rows and on to the buttons; left / right (A D, the d-pad, the
## stick) change a number or flip a switch, and accept (Enter, Space, A) flips a switch or steps a number on; LB / RB
## (Q / E on the keyboard) or a click on a tab change the tab.
func _build_developer() -> void:
	var v := _screen("developer", 0.7)
	var inner := UiTheme.vbox(8)
	var tabs := UiTheme.hbox(8)
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	var head := UiTheme.label("DEVELOPER", "Head")
	head.add_theme_font_size_override("font_size", UiTheme.F_BUTTON)
	head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tabs.add_child(head)
	var gap := Control.new()
	gap.custom_minimum_size.x = 6
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs.add_child(gap)
	inner.add_child(tabs)
	inner.add_child(_title("Try-outs and numbers to play with. The defaults are the game as it plays now. Online, the"
			+ " host's SPEED, RESTART, CONTACT and DEFENCE count for everyone.", "Small"))
	var holder := UiTheme.vbox(0)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	inner.add_child(holder)
	var groups: Array[String] = []
	for row in DEV_ROWS:
		if not groups.has(String(row[0])):
			groups.append(String(row[0]))
	var most := 0
	for g in groups.size():
		var chip := _chip("dev_tab_%d" % g, groups[g])
		tabs.add_child(chip)
		_dev_tabs.append(chip)
		var page := UiTheme.vbox(6)
		holder.add_child(page)
		_dev_pages.append(page)
		var rows: Array[Control] = []
		for row in DEV_ROWS:
			if String(row[0]) != groups[g]:
				continue
			var key := String(row[1])
			var o := UiOption.new(row[2], key, 720)
			o.custom_minimum_size.y = 44
			o.set_meta("id", "set_" + key)
			o.stepped.connect(_setting_step.bind(key))
			o.focus_entered.connect(_dev_focus.bind(key))
			page.add_child(o)
			_setting_rows[key] = o
			rows.append(o)
		_dev_rows.append(rows)
		most = maxi(most, rows.size())
	holder.custom_minimum_size.y = most * 50 - 6   # as tall as the longest tab, so the page keeps its size
	_dev_about = _para("", 760)
	_dev_about.theme_type_variation = "Small"
	_dev_about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dev_about.custom_minimum_size.y = 52   # two lines, so the page doesn't jump as the focus moves
	_dev_about.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	inner.add_child(_dev_about)
	var btns := UiTheme.hbox(18)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_child(_button("dev_reset", "RESET TO DEFAULTS", 340))
	btns.add_child(_button("dev_back", "BACK", 240, true, "back"))
	inner.add_child(btns)
	v.add_child(_panel(inner))
	for rows: Array[Control] in _dev_rows:
		for i in rows.size() - 1:
			rows[i].focus_neighbor_bottom = rows[i].get_path_to(rows[i + 1])
			rows[i + 1].focus_neighbor_top = rows[i + 1].get_path_to(rows[i])
		rows[-1].focus_neighbor_bottom = rows[-1].get_path_to(_buttons["dev_reset"])
	for id in ["dev_reset", "dev_back"]:
		(_buttons[id] as Button).focus_entered.connect(_dev_focus.bind(""))
	_footer("developer", [["Move", "W S", "D-pad"], ["Change", "A D", "D-pad"], ["Tab", "Q E", "LB RB"],
			["Back", "Esc", "B"]])
	show_dev_tab(0)


## Show tab i of the Developer page (wraps round). With focus, its first row takes the focus.
func show_dev_tab(i: int, focus := false) -> void:
	var n := _dev_pages.size()
	if n == 0:
		return
	dev_tab = posmod(i, n)
	var on := UiTheme.box(UiTheme.CYAN, Color.WHITE, 2, 6, 6)
	on.content_margin_left = 12
	on.content_margin_right = 12
	for k in n:
		_dev_pages[k].visible = k == dev_tab
		var t := _dev_tabs[k]
		for st in ["normal", "hover"]:
			if k == dev_tab:
				t.add_theme_stylebox_override(st, on)
			else:
				t.remove_theme_stylebox_override(st)
		for c in ["font_color", "font_hover_color"]:
			if k == dev_tab:
				t.add_theme_color_override(c, UiTheme.NAVY)
			else:
				t.remove_theme_color_override(c)
	var rows: Array[Control] = _dev_rows[dev_tab]
	_first["developer"] = rows[0]
	for id in ["dev_reset", "dev_back"]:
		var bt: Button = _buttons[id]
		bt.focus_neighbor_top = bt.get_path_to(rows[-1])
	if focus:
		rows[0].grab_focus()


## LB / RB, Q / E: the Developer page's tabs.
func _dev_input(e: InputEvent) -> bool:
	var d := 0
	if e is InputEventJoypadButton and e.pressed:
		match (e as InputEventJoypadButton).button_index:
			JOY_BUTTON_LEFT_SHOULDER:
				d = -1
			JOY_BUTTON_RIGHT_SHOULDER:
				d = 1
	elif e is InputEventKey and e.pressed and not e.echo:
		match (e as InputEventKey).physical_keycode:
			KEY_Q, KEY_PAGEUP:
				d = -1
			KEY_E, KEY_PAGEDOWN:
				d = 1
	if d == 0:
		return false
	AUDIO.ui("move")
	var on_button := get_viewport().gui_get_focus_owner() in [_buttons["dev_reset"], _buttons["dev_back"]]
	show_dev_tab(dev_tab + d, not on_button)
	if on_button:
		_dev_focus("")
	return true


## The Developer page's line under the rows: what the row in focus does and its range ("": the buttons' line).
func _dev_focus(key: String) -> void:
	if _dev_about == null:
		return
	_dev_about.text = Settings.about(key) if key != "" \
			else "Reset to defaults puts just these back. Saved as you change them, like the other settings."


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
	btns.add_child(_button("howto_rules", "RULES", 220, true, "rules"))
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
	_build_pause_drill(inner)
	_pause_note = _para("", 360)
	_pause_note.theme_type_variation = "Small"
	_pause_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_note.visible = false
	inner.add_child(_pause_note)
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
	_over_note = _title("", "Small")
	_over_note.visible = false
	inner.add_child(_over_note)
	v.add_child(_panel(inner))
	_first["over"] = _buttons["rematch"]
	_footer("over", [["Rematch", "Enter", "Start"], ["Change teams", "Esc", "Back"]])


## Online play's lines and what only the host decides: info {role: "" / "host" / "client", line, sub} (Game).
## A client's join screen has no Start or Watch bots and its Back leaves; its final score has no Rematch or Change
## teams (the host picks) and Main menu leaves; its pause menu says the match goes on.
func update_online(info: Dictionary) -> void:
	var role := String(info.get("role", ""))
	var changed := role != String(_online.get("role", ""))
	_online = info.duplicate()
	var on := role != ""
	_lobby_online.visible = on
	_lobby_online_sub.visible = on
	_lobby_online.text = String(info.get("line", ""))
	_lobby_online_sub.text = String(info.get("sub", ""))
	var client := role == "client"
	(_buttons["lobby_start"] as Button).visible = not client
	(_buttons["watch_lobby"] as Button).visible = not client
	(_buttons["lobby_back"] as Button).text = "LEAVE" if client else ("STOP HOSTING" if role == "host" else "BACK")
	for c in _skill_chips:
		c.disabled = client
	(_buttons["rematch"] as Button).visible = not client
	(_buttons["over_teams"] as Button).visible = not client
	(_buttons["over_menu"] as Button).text = "LEAVE" if client else ("STOP HOSTING" if role == "host" else "MAIN MENU")
	_first["over"] = _buttons["over_menu"] if client else _buttons["rematch"]
	_over_note.visible = on
	_over_note.text = "Waiting for the host: rematch or change teams." if client \
			else ("Online: everyone who joined plays the rematch too." if on else "")
	(_buttons["leave"] as Button).text = "LEAVE THE GAME" if client else ("STOP HOSTING" if role == "host" else "LEAVE TO MENU")
	_pause_note.visible = on
	_pause_note.text = "Online: the match goes on while you're in here. A bot plays your robot until you resume." \
			if client else ("Online: the match is paused for everyone." if on else "")
	if changed:
		_lobby_footer()
		if client:
			_footer("over", [["Leave", "Esc", "Back"]])
		else:
			_footer("over", [["Rematch", "Enter", "Start"], ["Change teams", "Esc", "Back"]])


func show_end(title: String, score: String, color: Color) -> void:
	_over_title.text = title
	_over_title.add_theme_color_override("font_color", color)
	_over_score.text = score


# --- online: joining, notices ---

func _build_join() -> void:
	var v := _screen("join", 0.7)
	var inner := UiTheme.vbox(12)
	inner.add_child(_title("JOIN AN ONLINE GAME"))
	inner.add_child(_centered(_para("Type the address the host reads out from their join screen: over the internet "
			+ "their Tailscale address (100.x.x.x), at home the home-network one (like 192.168.1.20).", 860)))
	var row := UiTheme.hbox(14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var al := UiTheme.label("Address")
	al.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(al)
	_addr = LineEdit.new()
	_addr.custom_minimum_size = Vector2(440, 58)
	_addr.placeholder_text = "100.x.x.x or a name"
	_addr.set_meta("id", "join_addr")
	_addr.text_submitted.connect(func(_t): press("join_connect"))
	_addr.focus_entered.connect(func(): _type_into = _addr)
	row.add_child(_addr)
	var pl := UiTheme.label("Port")
	pl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pl)
	_port = LineEdit.new()
	_port.custom_minimum_size = Vector2(130, 58)
	_port.max_length = 5
	_port.set_meta("id", "join_port")
	_port.text_submitted.connect(func(_t): press("join_connect"))
	_port.focus_entered.connect(func(): _type_into = _port)
	row.add_child(_port)
	inner.add_child(row)
	_addr.focus_neighbor_right = _addr.get_path_to(_port)   # (the nearest control to the right is a key)
	_port.focus_neighbor_left = _port.get_path_to(_addr)
	_type_into = _addr
	# A keypad, for typing an address with a gamepad (or the mouse).
	var keys := UiTheme.hbox(6)
	keys.alignment = BoxContainer.ALIGNMENT_CENTER
	for k in KEYPAD:
		var b := _button("key_" + k, k, 80 if k == "DEL" else 56)
		b.custom_minimum_size.y = 50
		keys.add_child(b)
	inner.add_child(keys)
	_recent_row = UiTheme.hbox(8)
	_recent_row.alignment = BoxContainer.ALIGNMENT_CENTER
	inner.add_child(_recent_row)
	_join_status = _title("", "Dim")
	_join_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_join_status.custom_minimum_size.x = 900
	inner.add_child(_centered(_join_status))
	var btns := UiTheme.hbox(18)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	var upd := _button("join_update", "UPDATE", 240)   # after "Update your game" (a release build only)
	upd.visible = false
	btns.add_child(upd)
	btns.add_child(_button("join_connect", "CONNECT", 300))
	btns.add_child(_button("join_back", "BACK", 220))
	inner.add_child(btns)
	v.add_child(_panel(inner))
	_first["join"] = _addr
	var deck := OS.get_environment("SteamDeck") == "1"
	_footer("join", [["Move", "Tab", "D-pad"], ["Connect", "Enter", ""], ["Back", "Esc", "B"],
			["Keyboard", "", "Steam + X"] if deck else ["Type", "Keyboard", "Keypad"]])


## The join screen as it is now: the port box, recent hosts, the connection's status.
func _refresh_join() -> void:
	if _port.text.strip_edges() == "":
		_port.text = str(Settings.val("net_port"))
	for c in _recent_row.get_children():
		_recent_row.remove_child(c)
		c.queue_free()
	var list := Net.recent()
	if not list.is_empty():
		var rl := UiTheme.label("Recent", "Small")
		rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_recent_row.add_child(rl)
		for i in mini(list.size(), 4):
			var b := _button("recent_%d" % i, String(list[i]), 210)
			b.custom_minimum_size.y = 44
			b.add_theme_font_size_override("font_size", UiTheme.F_SMALL)
			_recent_row.add_child(b)
	if _addr.text == "" and not list.is_empty():
		_addr.text = String(list[0]).get_slice(":", 0)
	_show_join_status()


func _show_join_status() -> void:
	var net: Net = game.net if game != null else null
	var s := "" if net == null else net.status
	var bad := net != null and net.status_bad
	if s == "":
		s = "Over the internet both of you need Tailscale (free), or the host forwards UDP port %d: see the README." \
				% int(Settings.val("net_port"))
	_join_status.text = s
	_join_status.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45) if bad else UiTheme.DIM)
	(_buttons["join_update"] as Button).visible = _join_wants_update()


## Turned away for another build ("Update your game"), in a build that can update itself.
func _join_wants_update() -> bool:
	var net: Net = game.net if game != null else null
	return net != null and net.status_bad and net.status.begins_with("Update your game") and game.updater.enabled()


## Net turned us away (Game.net_failed): after "Update your game", the join screen's UPDATE takes the focus.
func focus_join_update() -> void:
	_show_join_status()
	var b: Button = _buttons["join_update"]
	if screen == "join" and b.visible:
		b.grab_focus()


## A keypad key: a digit or a dot into the box last in focus, or DEL.
func _keypad(k: String) -> void:
	var box := _type_into if _type_into != null else _addr
	if k == "DEL":
		box.text = box.text.left(maxi(box.text.length() - 1, 0))
	elif box == _port and not k.is_valid_int():
		return
	else:
		box.text += k
	box.caret_column = box.text.length()


func _process(_dt: float) -> void:
	if screen == "join" and _join_status != null:
		_show_join_status()
	elif screen == "update" and game != null and game.updater.state == "downloading":
		_refresh_update()   # the bar and the megabytes


func _build_notice() -> void:
	var v := _screen("notice", 0.7)
	var inner := UiTheme.vbox(14)
	_notice_title = _title("", "H1")
	inner.add_child(_notice_title)
	_notice_text = _para("", 760)
	_notice_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inner.add_child(_notice_text)
	inner.add_child(_centered(_button("notice_ok", "OK", 240)))
	v.add_child(_panel(inner))
	_first["notice"] = _buttons["notice_ok"]
	_footer("notice", [["OK", "Enter", "A"], ["Back", "Esc", "B"]])


## Says why online play ended (or couldn't start), over the front menu: OK goes back to it.
func notice(title: String, text: String) -> void:
	_notice_title.text = title
	_notice_text.text = text
	show_screen("notice")


# --- updating (scripts/updater.gd) ---

const UPDATE_BUTTONS := ["update_go", "update_retry", "update_cancel", "update_quit", "update_back"]


func _build_update() -> void:
	var v := _screen("update", 0.75)
	var inner := UiTheme.vbox(12)
	inner.add_child(_title("UPDATE SLAMPIPE"))
	_upd_name = _title("", "H2")
	_upd_name.add_theme_color_override("font_color", UiTheme.GOLD)
	_upd_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_upd_name.custom_minimum_size.x = 900
	inner.add_child(_centered(_upd_name))
	_upd_sub = _title("", "Small")
	inner.add_child(_upd_sub)
	_upd_notes = _para("", 860)
	_upd_notes.add_theme_font_size_override("font_size", UiTheme.F_SMALL)
	_upd_notes_box = PanelContainer.new()
	_upd_notes_box.theme_type_variation = "Card"
	_upd_notes_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_upd_notes_box.add_child(_upd_notes)
	inner.add_child(_upd_notes_box)
	_upd_text = _para("", 900)
	_upd_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	inner.add_child(_centered(_upd_text))
	_upd_bar = ProgressBar.new()
	_upd_bar.custom_minimum_size = Vector2(760, 24)
	_upd_bar.show_percentage = false
	_upd_bar.min_value = 0.0
	_upd_bar.max_value = 1.0
	_upd_bar.step = 0.0
	_upd_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	inner.add_child(_upd_bar)
	var btns := UiTheme.hbox(18)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	for it in [["update_go", "DOWNLOAD AND INSTALL", 400], ["update_retry", "TRY AGAIN", 260],
			["update_cancel", "CANCEL", 260], ["update_quit", "QUIT", 260], ["update_back", "NOT NOW", 260]]:
		btns.add_child(_button(it[0], it[1], it[2]))
	inner.add_child(btns)
	v.add_child(_panel(inner))
	_footer("update", [["Move", "A D", "D-pad"], ["Select", "Enter", "A"], ["Back", "Esc", "B"]])


## The update screen, from the front menu's corner ("front") or the join screen's UPDATE ("join"): Back goes there.
func open_update(from: String) -> void:
	_upd_from = from
	_upd_shown = ""
	show_screen("update")
	_refresh_update()


## The updater's state changed: the corner, and the update screen if it's showing.
func update_changed() -> void:
	_refresh_corner()
	if screen == "update":
		_refresh_update()
	elif screen == "join":
		_show_join_status()


func _refresh_corner() -> void:
	if _corner == null or game == null or game.updater == null:
		return
	var u: Updater = game.updater
	_corner.visible = u.enabled()
	var b: Button = _buttons["update"]
	var play: Button = _buttons["play"]
	play.focus_neighbor_top = play.get_path_to(b) if _corner.visible else NodePath("")
	play.focus_neighbor_right = play.get_path_to(b) if _corner.visible else NodePath("")
	if not _corner.visible:
		return
	var waiting := u.state in ["available", "failed", "downloading", "installing", "done"]
	var gold := waiting or (u.updated and u.state in ["idle", "checking", "none"])
	var style := UiTheme.box(Color(UiTheme.NAVY, 0.86), Color(UiTheme.GOLD if gold else UiTheme.LINE, 0.9 if gold else 0.5),
			2, 6, 12)
	_corner.add_theme_stylebox_override("panel", style)
	_corner_head.add_theme_color_override("font_color", UiTheme.GOLD if gold else UiTheme.CYAN)
	if waiting:
		_corner_head.text = {"downloading": "UPDATING", "installing": "UPDATING", "done": "UPDATED"}.get(u.state,
				"UPDATE AVAILABLE")
		_corner_line.text = String(u.release.get("title", ""))
		b.text = "UPDATE  (%s)" % Updater.size_text(int(u.asset().get("size", 0))) if u.state in ["available", "failed"] \
				else ("FINISH THE UPDATE" if u.state == "done" else "SHOW THE UPDATE")
	else:
		_corner_head.text = "UPDATED TO" if u.updated and u.state in ["idle", "checking", "none"] \
				else ("UP TO DATE" if u.state == "none" else "THIS BUILD")
		_corner_line.text = "Build " + build_line(u.mine)
		b.text = "CHECKING ..." if u.state == "checking" else "CHECK FOR UPDATES"
	if b.has_focus():
		_front_focus("update")


## "90a5b1f, 12 Dec 2026" for a build stamp or a release.
static func build_line(b: Dictionary) -> String:
	var c := String(b.get("commit", ""))
	var short := c.left(7) + ("+changes" if c.ends_with("+changes") else "")
	var d := day(String(b.get("build", b.get("date", ""))))
	return short + (", " + d if d != "" else "")


## "2026-12-12" -> "12 Dec 2026" ("" stays "").
static func day(iso: String) -> String:
	if iso.length() != 10:
		return iso
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var mo := clampi(iso.substr(5, 2).to_int(), 1, 12)
	return "%d %s %s" % [iso.substr(8, 2).to_int(), months[mo - 1], iso.left(4)]


## The update screen as the updater is now. The focus moves to the state's own button when the state changes.
func _refresh_update() -> void:
	var u: Updater = game.updater
	var rel: Dictionary = u.release
	var a := u.asset()
	var size := Updater.size_text(int(a.get("size", 0)))
	var have := not rel.is_empty() and String(rel.get("title", "")) != ""
	_upd_name.text = String(rel.title) if have and u.state != "checking" else ""
	_upd_name.visible = _upd_name.text != ""
	_upd_sub.text = "This build: %s" % build_line(u.mine)
	if have and String(rel.get("commit", "")) != "" and u.state != "checking":
		_upd_sub.text += "        The release: %s" % build_line(rel)
	var lines := Updater.notes(String(rel.get("notes", ""))) if have else []
	_upd_notes.text = "\n".join(lines)
	_upd_notes_box.visible = u.state in ["available", "failed", "downloading", "installing"] and not lines.is_empty()
	_upd_bar.visible = u.state in ["downloading", "installing"]
	var shown := {}   # button id -> its text
	match u.state:
		"checking":
			_upd_text.text = "Asking GitHub for the newest build ..."
			shown = {"update_back": "BACK"}
		"available":
			_upd_text.text = ((u.message + " ") if u.message != "" else "") \
					+ "Download %s and install it over this build. Your settings and play logs stay as they are." % size
			shown = {"update_go": "DOWNLOAD AND INSTALL", "update_back": "NOT NOW"}
		"downloading":
			_upd_bar.value = float(u.downloaded) / maxf(1.0, float(u.total))
			_upd_text.text = "Downloading: %s of %s" % [Updater.size_text(u.downloaded), Updater.size_text(u.total)]
			shown = {"update_cancel": "CANCEL"}
		"installing":
			_upd_bar.value = 1.0
			_upd_text.text = "Checking the download and installing it ..."
		"done":
			_upd_text.text = u.message
			if u.platform != "windows" or not u.message.ends_with("Restarting ..."):
				shown = {"update_quit": "QUIT"}
		"failed":
			_upd_text.text = "The update didn't work: %s\nYour game is as it was. You can also download the new build " \
					% u.message + "from github.com/munkeemann/slampipe/releases."
			shown = {"update_retry": "TRY AGAIN", "update_back": "BACK"}
		"error":
			_upd_text.text = "Couldn't check for updates: " + u.message
			shown = {"update_retry": "TRY AGAIN", "update_back": "BACK"}
		"none":
			_upd_text.text = "You have the newest build." + ("\nThe host needs to update: their front menu has the " \
					+ "Update button." if _upd_from == "join" else "")
			shown = {"update_back": "OK"}
		"older":
			_upd_text.text = "This build is newer than the newest release on GitHub: nothing to update."
			shown = {"update_back": "OK"}
		_:
			_upd_text.text = "The newest release doesn't say which build it is, so Slampipe can't tell whether it's " \
					+ "newer. Get it from github.com/munkeemann/slampipe/releases if you want it." \
					if u.state == "unknown" else "This copy of the game can't update itself."
			shown = {"update_back": "OK"}
	for id in UPDATE_BUTTONS:
		var b: Button = _buttons[id]
		b.visible = shown.has(id)
		if b.visible:
			b.text = shown[id]
	var main := ""
	for id in UPDATE_BUTTONS:
		if shown.has(id):
			main = id
			break
	_first["update"] = _buttons[main] if main != "" else null
	if u.state != _upd_shown and screen == "update":
		_upd_shown = u.state
		var owner := get_viewport().gui_get_focus_owner() if _root.is_inside_tree() else null
		if main != "":
			(_buttons[main] as Button).grab_focus()
		elif owner != null:
			owner.release_focus()


func _update_buttons() -> Array:
	var out := []
	for id in UPDATE_BUTTONS:
		if (_buttons[id] as Button).visible:
			out.append(id)
	return out


# --- rules ---
# The rules, a page at a time (RulesText): a tab row along the top (a click on one goes there), the page, and PREV /
# NEXT / BACK. Left / right and the shoulder buttons step the pages here (they don't move the focus); NEXT has the
# focus, so Enter / A reads on, and on the last page it says DONE and goes back.

const RULES_W := 1360          # the page's width
const RULES_H := 600           # every page is at least this tall, so the panel keeps its size from page to page
const RULES_FONT := 26         # the lines: big enough to read from the couch

var rules_page := 0            # the page showing (from 0)
var _rules_pages: Array[Control] = []
var _rules_tabs: Array[Button] = []
var _rules_count: Label


func _build_rules() -> void:
	var v := _screen("rules", 0.7)
	var inner := UiTheme.vbox(12)
	var tabs := UiTheme.hbox(8)
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	var head := UiTheme.label("RULES", "Head")
	head.add_theme_font_size_override("font_size", UiTheme.F_BUTTON)
	head.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tabs.add_child(head)
	var gap := Control.new()
	gap.custom_minimum_size.x = 6
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tabs.add_child(gap)
	for i in RulesText.PAGES.size():
		var chip := _chip("rules_tab_%d" % i, RulesText.tab(i))
		tabs.add_child(chip)
		_rules_tabs.append(chip)
	inner.add_child(tabs)
	# The pages, one shown at a time (a hidden one takes no room).
	var holder := UiTheme.vbox(0)
	holder.custom_minimum_size = Vector2(RULES_W, RULES_H)
	for p in RulesText.PAGES:
		var page := _rules_page(p)
		holder.add_child(page)
		_rules_pages.append(page)
	inner.add_child(holder)
	var btns := UiTheme.hbox(18)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_child(_button("rules_prev", "<  PREV", 200))
	_rules_count = UiTheme.label("", "Dim")
	_rules_count.custom_minimum_size.x = 90
	_rules_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rules_count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btns.add_child(_rules_count)
	btns.add_child(_button("rules_next", "NEXT  >", 200))
	var gap2 := Control.new()
	gap2.custom_minimum_size.x = 30
	gap2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btns.add_child(gap2)
	btns.add_child(_button("rules_back", "BACK", 200, true, "back"))
	inner.add_child(btns)
	v.add_child(_panel(inner))
	_first["rules"] = _buttons["rules_next"]
	_footer("rules", [["Page", "A D", "LB RB"], ["Next", "Enter", "A"], ["Back", "Esc", "B"]])
	show_rules_page(0)


## One page: its title, the gold lead line, the robots' columns or the play calls if it has them, then its lines.
func _rules_page(p: Dictionary) -> VBoxContainer:
	var page := UiTheme.vbox(8)
	page.add_child(UiTheme.label(String(p.title), "H1"))
	var lead := _para(RulesText.say(String(p.lead)), RULES_W)
	lead.add_theme_font_size_override("font_size", RULES_FONT)
	lead.add_theme_color_override("font_color", UiTheme.GOLD)
	page.add_child(lead)
	page.add_child(UiTheme.rule())
	match String(p.get("kind", "")):
		"robots":
			page.add_child(_rules_robots())
		"plays":
			page.add_child(_rules_plays())
		"defences":
			page.add_child(_rules_plays(RulesText.DEFENCES))
	for line in p.get("lines", []):
		page.add_child(_rules_line(String(line)))
	return page


## A line: a cyan dot and the words. A line starting with spaces goes on from the one before (indented, no dot).
func _rules_line(text: String) -> HBoxContainer:
	var h := UiTheme.hbox(14)
	var more := text.begins_with(" ")
	var dot_box := CenterContainer.new()
	dot_box.custom_minimum_size = Vector2(10, 36)   # the dot sits level with the first line
	dot_box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	dot_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not more:
		var dot := ColorRect.new()
		dot.color = UiTheme.CYAN
		dot.custom_minimum_size = Vector2(8, 8)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot_box.add_child(dot)
	h.add_child(dot_box)
	var indent := 0
	if more:
		indent = 28
		var pad := Control.new()
		pad.custom_minimum_size.x = indent - 14
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(pad)
	var l := _para(RulesText.say(text.strip_edges()), RULES_W - 24 - indent)
	l.add_theme_font_size_override("font_size", RULES_FONT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	return h


## THE ROBOTS: a card each, in the join screen's order: name, class and role, what it's like, then the melee button
## without the ball, with it, and the ability (its cooldown from Athlete.ROLES).
func _rules_robots() -> HBoxContainer:
	var cols := UiTheme.hbox(20)
	var w := int((RULES_W - 40) / 3.0)
	for role in UiText.ROLE_ORDER:
		var r := UiText.robot(role)
		var rr: Dictionary = RulesText.ROBOTS[role]
		var card := PanelContainer.new()
		card.theme_type_variation = "Card"
		card.custom_minimum_size.x = w
		var v := UiTheme.vbox(4)
		card.add_child(v)
		var head := UiTheme.hbox(12)
		head.add_child(UiTheme.label(String(r.name), "H2"))
		var sub := UiTheme.label("%s, %s" % [r.weight, rr.role], "Dim")
		sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(sub)
		v.add_child(head)
		v.add_child(_para(RulesText.say(String(rr.is)), w - 28))
		for part in [["MELEE:  " + String(rr.melee[0]), rr.melee[1], UiTheme.CYAN],
				["WITH THE BALL:  " + String(rr.ball[0]), rr.ball[1], UiTheme.CYAN],
				["ABILITY:  %s, every %d s" % [r.ability, RulesText.cooldown(role)], rr.ability, UiTheme.GOLD]]:
			var gap := Control.new()
			gap.custom_minimum_size.y = 6
			gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			v.add_child(gap)
			v.add_child(UiTheme.label(part[0], "Head", part[2]))
			v.add_child(_para(RulesText.say(String(part[1])), w - 28))
		cols.add_child(card)
	return cols


## CALLING PLAYS (and DEFENCE: rows RulesText.DEFENCES): a row per call: its d-pad and keyboard caps, its name, what
## happens.
func _rules_plays(rows: Array = RulesText.PLAYS) -> VBoxContainer:
	var v := UiTheme.vbox(12)
	for p in rows:
		var h := UiTheme.hbox(14)
		var caps := UiTheme.hbox(8)
		caps.custom_minimum_size.x = 140
		caps.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		caps.add_child(UiTheme.keycaps(String(p[0]), true))
		caps.add_child(UiTheme.keycaps(String(p[1])))
		h.add_child(caps)
		var name_l := UiTheme.label(String(p[2]), "H2", UiTheme.GOLD)
		name_l.custom_minimum_size.x = 170
		name_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(name_l)
		var t := _para(RulesText.say(String(p[3])), RULES_W - 140 - 170 - 28)
		t.add_theme_font_size_override("font_size", RULES_FONT)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(t)
		v.add_child(h)
	return v


## Shows page i (round from the last to the first and back), lights its tab and says which page it is.
func show_rules_page(i: int) -> void:
	var n := _rules_pages.size()
	if n == 0:
		return
	rules_page = posmod(i, n)
	var on := UiTheme.box(UiTheme.CYAN, Color.WHITE, 2, 6, 6)
	on.content_margin_left = 12   # (as wide as the other chips: the row doesn't shift)
	on.content_margin_right = 12
	for k in n:
		_rules_pages[k].visible = k == rules_page
		var t := _rules_tabs[k]
		for st in ["normal", "hover"]:
			if k == rules_page:
				t.add_theme_stylebox_override(st, on)
			else:
				t.remove_theme_stylebox_override(st)
		for c in ["font_color", "font_hover_color"]:
			if k == rules_page:
				t.add_theme_color_override(c, UiTheme.NAVY)
			else:
				t.remove_theme_color_override(c)
	_rules_count.text = "%d / %d" % [rules_page + 1, n]
	(_buttons["rules_next"] as Button).text = "DONE" if rules_page == n - 1 else "NEXT  >"


## Left / right (arrows, A D, d-pad, stick) and the shoulder buttons step the pages. True when e did.
func _rules_input(e: InputEvent) -> bool:
	var d := 0
	if e.is_action_pressed("ui_left"):
		d = -1
	elif e.is_action_pressed("ui_right"):
		d = 1
	elif e is InputEventJoypadButton and e.pressed:
		match (e as InputEventJoypadButton).button_index:
			JOY_BUTTON_LEFT_SHOULDER:
				d = -1
			JOY_BUTTON_RIGHT_SHOULDER:
				d = 1
	if d == 0:
		return false
	AUDIO.ui("move")
	show_rules_page(rules_page + d)
	return true


# --- practice drills (scripts/drill.gd): a row on practice setup, and two in the pause menu during practice ---

var _pause_drill: UiOption     # the pause menu's Drill row (practice only) ...
var _pause_rim: UiOption       # ... and the alley-oop's rim defender


func _build_practice_drill(opts: VBoxContainer) -> void:
	var row := UiTheme.hbox(18)
	var o := UiOption.new("Drill", "drill", 560)
	o.set_meta("id", "drill")
	o.stepped.connect(_practice_drill_step)
	row.add_child(o)
	var t := UiTheme.label("", "Dim")
	t.custom_minimum_size.x = 420
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(t)
	opts.add_child(row)
	_practice_rows["drill"] = o
	_practice_text["drill"] = t


func _practice_drill_step(dir: int) -> void:
	game.swallow()
	practice.drill = posmod(int(practice.drill) + dir, Drill.PICKS.size())
	_refresh_practice()


func _refresh_practice_drill() -> void:
	var i := int(practice.drill)
	(_practice_rows.drill as UiOption).show_value(UiText.DRILL_NAMES[i])
	var t: String = UiText.DRILL_TEXT[i]
	if Drill.pick_of(i).size() > 0 and Drill.pick_of(i)[0] == "oop":
		t += " Opponents on: a Sentinel at the rim."
	(_practice_text.drill as Label).text = t


func _build_pause_drill(inner: VBoxContainer) -> void:
	_pause_drill = UiOption.new("Drill", "pause_drill", 440)
	_pause_drill.set_meta("id", "pause_drill")
	_pause_drill.stepped.connect(_pause_drill_step.bind("drill"))
	inner.add_child(_pause_drill)
	_pause_rim = UiOption.new("Rim defender", "pause_rim", 440)
	_pause_rim.set_meta("id", "pause_rim")
	_pause_rim.stepped.connect(_pause_drill_step.bind("rim"))
	inner.add_child(_pause_rim)
	_pause_drill.visible = false
	_pause_rim.visible = false


## The rows show only in practice (the rim defender only in the alley-oop drill), with what's on now.
func _refresh_pause_drill() -> void:
	var sb = game.get("sandbox") if game != null else null
	_pause_drill.visible = sb != null
	_pause_rim.visible = sb != null and sb.drill != null and sb.drill.kind == "oop"
	if sb == null:
		return
	_pause_drill.show_value(String(UiText.DRILL_NAMES[sb.drill_index()]).replace("Alley-oop: ", "Oop: "))
	if _pause_rim.visible:
		_pause_rim.show_value("On" if sb.drill.rim else "Off")


func _pause_drill_step(dir: int, what: String) -> void:
	game.swallow()
	var sb = game.get("sandbox")
	if sb == null:
		return
	if what == "drill":
		sb.set_drill(posmod(sb.drill_index() + dir, Drill.PICKS.size()))
		practice.drill = sb.drill_index()
	elif sb.drill != null:
		sb.set_rim(not sb.drill.rim)
	_log("%s_%d" % [what, dir])
	_refresh_pause_drill()
