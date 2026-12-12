extends SceneTree
## Headless layout dumps of every screen, for tools/ui_shot.py to draw as flat mock-ups (headless Godot can't render
## pixels). Builds the real Game at each window size, steers it to each screen, and writes one JSON per screen and
## size: every visible Control in draw order with its rectangle (canvas units), text, font size, colours, panel
## style, focus and the file a picture shows, plus what the crosshair overlays paint. It also checks each layout itself
## and prints what it finds: text, pictures or panels off the screen, text wider or taller than its box, text boxes
## and pictures that overlap, and text that sticks out of the panel it sits in.
##
##   Godot_console.exe --headless --path . --script res://tools/ui_shot.gd -- <out_dir> [--size=1600x900,1280x720]
##                                                                              [--only=front,lobby]
##   python tools/ui_shot.py <out_dir>          (draws <out_dir>/*.json to PNGs beside them)
## Ends with "ui_shot: N layouts, M problems". "rules" is every page of the rules (rules_1, rules_2, ...:
## RulesText.PAGES); --only=rules_3 is one of them. "developer" is the Developer page on its first tab, and
## developer_2, developer_3, ... its other tabs (a tab per Menus.DEV_ROWS group).

const GAME := preload("res://scripts/game.gd")
const DT := 1.0 / 60.0
const SIZES := [Vector2i(1600, 900), Vector2i(1280, 720), Vector2i(2560, 1440), Vector2i(1280, 800)]
const SCENES := ["front", "practice", "lobby", "lobby_picks", "settings", "developer", "howto", "rules", "controls",
		"pause", "pause_controls", "over", "hud1", "hud1_card", "hud1_pass", "hud2", "hud4", "hud6", "replay", "practice_hud",
		"practice_hud_pad", "join", "join_error", "host_lobby", "client_lobby", "client_pause", "client_over", "host_over",
		"notice", "drill_oop", "drill_oop_pad", "drill_block_pad", "drill_pause", "front_update", "update", "update_progress",
		"update_failed", "update_done_deck", "join_update"]
const NET_PORT := 7799   # host_lobby really hosts (on this port, closed again straight after)

var _out := ""
var _problems := 0
var _layouts := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var sizes: Array = SIZES.duplicate()
	var only: Array = SCENES.duplicate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--size="):
			sizes = []
			for s in arg.substr(7).split(","):
				sizes.append(Vector2i(int(s.get_slice("x", 0)), int(s.get_slice("x", 1))))
		elif arg.begins_with("--only="):
			only = Array(arg.substr(7).split(","))
		elif not arg.begins_with("--"):
			_out = arg.replace("\\", "/")
	if _out == "":
		print("ui_shot: give an output folder")
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(_out)
	# The window stretches like the project does (a --script run doesn't always pick that up).
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_size = Vector2i(1600, 900)
	var scenes := []
	for scene in only:
		if scene == "rules":
			for i in RulesText.PAGES.size():
				scenes.append("rules_%d" % (i + 1))
		elif scene == "developer":
			var groups := []
			for row in Menus.DEV_ROWS:
				if not groups.has(row[0]):
					groups.append(row[0])
			scenes.append("developer")
			for i in range(1, groups.size()):
				scenes.append("developer_%d" % (i + 1))
		else:
			scenes.append(scene)
	only = scenes
	for size in sizes:
		for scene in only:
			await _shoot(scene, size)
	print("ui_shot: %d layouts, %d problems" % [_layouts, _problems])
	quit(1 if _problems > 0 else 0)


func _run(game, secs: float) -> void:
	for i in int(secs * 60.0):
		game.step_tick(DT)
		game.step_frame(DT)


## Builds the game, steers it to `scene`, dumps it.
func _shoot(scene: String, size: Vector2i) -> void:
	root.size = size
	await process_frame
	var game = GAME.new()
	var n := 0
	if scene in ["hud2", "hud4", "hud6"]:
		n = int(scene.substr(3))
		game.fake_humans = n
	elif scene == "replay":
		n = 4
		game.fake_humans = n
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	var hud: Hud = game.hud
	var menus: Menus = game.menus
	# Online screens: stand-in addresses and recent hosts (the real ones differ from PC to PC).
	Net.fake_ips = [{"ip": "100.101.102.103", "kind": "tailscale", "name": "Tailscale"},
			{"ip": "192.168.100.200", "kind": "home", "name": "Wi-Fi"}]
	Net.fake_recent = ["100.101.102.103", "192.168.100.200:7780", "brothers-pc"]
	match scene:
		"front":
			pass
		"practice":
			menus.press("practice")
			menus.press("robot_hopper")
		"lobby":
			menus.press("play")
			game._join("kb1")
			game._join("pad0")
			game._join("pad1")
			game.joined[2].slot = 0
			game._refresh_lobby()
		"lobby_picks":
			# Robots picked: orange is three people on lights (no heavy: its note shows), teal's two people picked
			# mediums and its bot plays the heavy.
			menus.press("play")
			game.joined = [{"device": "kb1", "team": 0, "slot": 0, "tag": "P1", "role": "hopper"},
					{"device": "pad0", "team": 0, "slot": 1, "tag": "P2", "role": "hopper"},
					{"device": "pad1", "team": 0, "slot": 2, "tag": "P3"},
					{"device": "pad2", "team": 1, "slot": 0, "tag": "P4", "role": "dasher"},
					{"device": "pad3", "team": 1, "slot": 2, "tag": "P5", "role": "dasher"}]
			game._refresh_lobby()
		"settings", "howto", "controls":
			menus.press(scene)
		"developer":
			menus.press("settings")
			menus.press("developer")
		_ when scene.begins_with("developer_"):
			menus.press("settings")
			menus.press("developer")
			menus.show_dev_tab(int(scene.substr(10)) - 1, true)   # (its first row in focus: its line under the rows)
		_ when scene.begins_with("rules_"):
			menus.press("rules")
			menus.show_rules_page(int(scene.substr(6)) - 1)
		"join":
			menus.press("join")
		"join_error":
			menus.press("join")
			game.net.status = "No answer from 100.101.102.103, port 7777. Check the address, that the host picked Host " \
					+ "and is on the join screen, and Tailscale or the port forwarding (see the README)."
			game.net.status_bad = true
			game.step_frame(DT)
		"notice":
			menus.notice("DISCONNECTED", "The host left the game.")
		"front_update":
			_fake_update(game, "available")
		"update":
			_fake_update(game, "available")
			menus.press("update")
		"update_progress":
			_fake_update(game, "available")
			menus.press("update")
			game.updater.downloaded = 31400000
			game.updater.total = 53233884
			game.updater._set_state("downloading")
		"update_failed":
			_fake_update(game, "available")
			menus.press("update")
			game.updater.message = "Slampipe isn't allowed to write in its folder (C:\\Program Files (x86)\\Games\\Slampipe)." \
					+ " Move the Slampipe folder somewhere of yours (like Documents or the Desktop) and update from there."
			game.updater._set_state("failed")
		"update_done_deck":
			_fake_update(game, "available", "linux")
			menus.press("update")
			game.updater.message = "Updated. Quit, then start Slampipe again from Steam to play the new build."
			game.updater._set_state("done")
		"join_update":
			_fake_update(game, "available")
			menus.press("join")
			game.net_failed("Update your game: the host has 0e2e0e2 (2026-12-13), you have 90a5b1f (2026-12-12). Both "
					+ "need the same release.")
		"host_lobby", "host_over":
			game.host_game(NET_PORT)
			game._join("kb1")
			game.joined.append({"device": "net5:kb1", "team": 1, "slot": 0, "tag": "P2"})
			game.joined.append({"device": "net5:pad0", "team": 1, "slot": 2, "tag": "P3"})
			game._refresh_lobby()
			if scene == "host_over":
				game._start_match()
				_run(game, 1.0)
				game.m.score = [7, 5]
				game.m.clock = 0.01
				_run(game, 0.2)
		"client_lobby", "client_pause", "client_over":
			_fake_client(game)
			var roster := [{"device": "kb1", "team": 0, "slot": 1, "tag": "P1"},
					{"device": "net5:kb1", "team": 1, "slot": 0, "tag": "P2", "role": "hopper"},
					{"device": "net6:pad0", "team": 1, "slot": 2, "tag": "P3"}]
			game.net_lobby({"joined": roster, "skill": 2})
			if scene != "client_lobby":
				game.net_start({"seed": 3, "roster": roster, "skill": 2})
				hud.hide_card()
				if scene == "client_pause":
					game.pause()
				else:
					game.m.score = [5, 7]
					game._show_over()
		"pause", "pause_controls", "over", "hud1", "hud1_card":
			game._join("kb1")
			game._start_match()
			_run(game, 2.0)
			if scene != "hud1_card":
				hud.hide_card()
			if scene.begins_with("pause"):
				game.pause()
				if scene == "pause_controls":
					menus.press("controls")
			elif scene == "over":
				game.m.score = [7, 5]
				game.m.clock = 0.01
				_run(game, 0.2)
			else:
				_busy_hud(game)
		"hud1_pass":
			# Winding up a directional pass (Settings' Developer page) with the stick 45 degrees left: its arrow on the
			# floor from the robot, and the power bar.
			game._join("kb1")
			game._start_match()
			_run(game, 2.0)
			hud.hide_card()
			var a: Athlete = game.m.athletes[game.players[0].id]
			var pc: PlayerCam = game.split.cams[a.id]
			game.m.give_ball(a)
			a.charge = 0.4
			a.throw_pass = true
			a.intent.dir_pass = true
			var axes := pc.ground_axes()
			a.intent.move = Controls.stick_move(Vector2(-0.71, -0.71), axes[0], axes[1])
			for i in 3:
				game.step_frame(DT)
		"hud2", "hud4", "hud6":
			for k in n:
				game._join("fake%d" % k)
			game._start_match()
			_run(game, 2.0)
			_busy_hud(game)
		"replay":
			# A goal's replay over a 4-way split: full screen (the split views hidden), the REPLAY tag and the skip
			# keys; the goal banner and the toast are held under it.
			for k in n:
				game._join("fake%d" % k)
			game._start_match()
			_run(game, 2.0)
			_busy_hud(game)
			game.split.visible = false
			hud.show_replay(true, "+3 ORANGE  -  DUNK BY P1", Hud.team_color(0))
		"drill_oop", "drill_oop_pad", "drill_block_pad", "drill_pause":
			# The practice drills (scripts/drill.gd): their key strips (the longest), panel and words; the pause menu
			# with the Drill and Rim defender rows.
			game.start_practice("kb1" if scene == "drill_oop" else "pad0", "dasher", 1, 0,
					3 if scene == "drill_block_pad" else 1)
			_run(game, 1.0)
			hud.hide_card()
			if scene == "drill_pause":
				game.pause()
			else:
				hud.sandbox_word("TOO EARLY", "he hadn't left the ground: lob it as he takes off", Color(1.0, 0.5, 0.35))
				hud.toast("LEVEL 3", Color(0.9, 0.95, 1.0), 5.0)
				_run(game, 0.1)
		"practice_hud", "practice_hud_pad":
			game.start_practice("kb1" if scene == "practice_hud" else "pad0", "crusher", 1, 0)
			_run(game, 1.0)
			hud.hide_card()
			hud.sandbox_word("SHORT", "2.4 m short of the hole", Color(1.0, 0.5, 0.35))
			hud.toast("DUMMIES AT MIDFIELD", Color(0.9, 0.95, 1.0), 5.0)
			_run(game, 0.1)
	await process_frame
	await process_frame
	var tag := "%s_%dx%d" % [scene, size.x, size.y]
	var view := root.get_visible_rect().size
	var nodes := []
	var layers := [game.split, game.hud, game.menus]
	for li in layers.size():
		if not (layers[li] as CanvasLayer).visible:
			continue   # a hidden layer draws nothing (the split views under a replay)
		_walk(layers[li], li, 1.0, nodes, [])
	# With a menu up, what's under it is dimmed and may be covered: only the menu's own layer is checked.
	var top := 2 if menus.screen != "" else -1
	var found := _check(nodes, view, top)
	for p in found:
		print("  %s: %s" % [tag, p])
	_problems += found.size()
	_layouts += 1
	var cells := []
	for r in game.split.cell_rects():
		cells.append(_rect(r))
	var f := FileAccess.open(_out.path_join(tag + ".json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"scene": scene, "window": [size.x, size.y], "canvas": [view.x, view.y],
			"match": game.m != null, "cells": cells, "problems": found, "nodes": nodes}, " "))
	f.close()
	print("%s  %s: canvas %dx%d, %d nodes, %d problems" % ["ok  " if found.is_empty() else "LOOK", tag, int(view.x),
			int(view.y), nodes.size(), found.size()])
	game.queue_free()
	await process_frame
	await process_frame


## A client of a host that isn't there: the role, its id and the host's address, no connection (nothing is sent).
func _fake_client(game) -> void:
	var net: Net = game.net
	net.role = Net.Role.CLIENT
	net.my_id = 5
	net.address = "100.101.102.103"
	net.port = 7777


## The updater acting as a release build behind tests/update_release.json (a stand-in game folder that isn't written
## to: nothing is downloaded), in `state`.
func _fake_update(game, state: String, system: String = "windows") -> void:
	var u: Updater = game.updater
	u.setup({"commit": "90a5b1facfb3d401188f2de8aed0e50a9c0ba4a5", "build": "2026-12-12"},
			OS.get_temp_dir().path_join("slampipe-ui-shot/Slampipe.exe" if system == "windows" else "slampipe-ui-shot/Slampipe.x86_64"),
			system)
	u.release = Updater.parse_release(FileAccess.get_file_as_string("res://tests/update_release.json"))
	Updater.apply_info(u.release, {"ok": true, "commit": "0e2e0e2e0e2e0e2e0e2e0e2e0e2e0e2e0e2e0e2e", "date": "2026-12-13",
			"files": {}})
	u._judge()
	if state != u.state:
		u._set_state(state)


## A lot on the HUD at once: a goal banner, a toast, a throw being held, some stamina gone, an ability cooling down.
func _busy_hud(game) -> void:
	var i := 0
	for id in game.split.hairs:
		var a: Athlete = game.m.athletes[id]
		a.stamina = 0.45
		if i % 2 == 0:
			a.ability_cd = 4.2
		# A set play just called: the caller's word, and a teammate's with the caller's tag.
		(game.split.hairs[id] as CrossHair).show_call("LOB" if i == 0 else "P1  GO LONG", Hud.team_color(0), 5.0)
		i += 1
	_run(game, 0.05)
	for id in game.split.hairs:
		(game.split.hairs[id] as CrossHair).set_power(0.7, false)
	game.hud.banner("DUNK!  +3 ORANGE", Hud.team_color(0), 5.0)
	game.hud.toast("PICKED OFF!", Hud.team_color(1), 5.0)


func _rect(r: Rect2) -> Array:
	return [snappedf(r.position.x, 0.1), snappedf(r.position.y, 0.1), snappedf(r.size.x, 0.1), snappedf(r.size.y, 0.1)]


func _col(c: Color) -> Array:
	return [snappedf(c.r, 0.001), snappedf(c.g, 0.001), snappedf(c.b, 0.001), snappedf(c.a, 0.001)]


func _box(sb: StyleBox) -> Dictionary:
	if not (sb is StyleBoxFlat):
		return {}
	var s := sb as StyleBoxFlat
	return {"fill": _col(s.bg_color if s.draw_center else Color(0, 0, 0, 0)), "border": _col(s.border_color),
			"width": s.border_width_top, "width_bottom": s.border_width_bottom, "radius": s.corner_radius_top_left,
			"glow": _col(s.shadow_color) if s.shadow_size > 0 else [], "glow_size": s.shadow_size}


## Depth first, in draw order. path: indices of the ancestors in `out` (for "is inside" questions).
func _walk(n: Node, layer: int, alpha: float, out: Array, path: Array) -> void:
	var my_path := path
	if n is CanvasItem:
		var ci := n as CanvasItem
		if not ci.visible:
			return
		alpha *= ci.modulate.a * ci.self_modulate.a
	if n is Control:
		var c := n as Control
		var d := {"i": out.size(), "class": c.get_class(), "name": String(c.name), "layer": layer, "alpha": snappedf(alpha, 0.01),
				"rect": _rect(c.get_global_rect()), "path": path.duplicate(), "id": String(c.get_meta("id", ""))}
		var keep := false
		if c is SubViewportContainer:
			d["view"] = true
			d["rect"] = _rect(Rect2(c.global_position, c.size * c.scale))
			keep = true
		elif c is Label:
			var l := c as Label
			if l.text != "":
				keep = true
				_text(d, l, l.text, l.get_theme_font("font"), l.get_theme_font_size("font_size"), l.get_theme_color("font_color"))
				d["halign"] = l.horizontal_alignment
				d["valign"] = l.vertical_alignment
				d["wrap"] = l.autowrap_mode != TextServer.AUTOWRAP_OFF
				d["clip"] = l.clip_text
				d["lines"] = l.get_line_count()
				d["line_h"] = l.get_line_height()
				d["outline"] = l.get_theme_constant("outline_size")
				d["outline_color"] = _col(l.get_theme_color("font_outline_color"))
		elif c is Button:
			var b := c as Button
			keep = true
			var st := "disabled" if b.disabled else ("pressed" if b.button_pressed else "normal")
			d["box"] = _box(b.get_theme_stylebox(st))
			if b.has_focus():
				d["focus"] = _box(b.get_theme_stylebox("focus"))
			if b.text != "":
				_text(d, b, b.text, b.get_theme_font("font"), b.get_theme_font_size("font_size"),
						b.get_theme_color("font_focus_color" if b.has_focus() else "font_color"))
				d["halign"] = HORIZONTAL_ALIGNMENT_CENTER
				d["valign"] = VERTICAL_ALIGNMENT_CENTER
				d["pad"] = b.get_theme_stylebox(st).get_minimum_size().x
		elif c is PanelContainer:
			keep = true
			d["box"] = _box(c.get_theme_stylebox("panel"))
		elif c is LineEdit:
			var le := c as LineEdit
			keep = true
			d["box"] = _box(le.get_theme_stylebox("normal"))
			if le.has_focus():
				d["focus"] = _box(le.get_theme_stylebox("focus"))
			var shown := le.text if le.text != "" else le.placeholder_text
			if shown != "":
				_text(d, le, shown, le.get_theme_font("font"), le.get_theme_font_size("font_size"),
						le.get_theme_color("font_color" if le.text != "" else "font_placeholder_color"))
				d["halign"] = HORIZONTAL_ALIGNMENT_LEFT
				d["valign"] = VERTICAL_ALIGNMENT_CENTER
				d["pad"] = le.get_theme_stylebox("normal").get_minimum_size().x
		elif c is ColorRect:
			keep = true
			d["box"] = {"fill": _col((c as ColorRect).color), "border": [0, 0, 0, 0], "width": 0, "radius": 0}
			d["plain"] = true
		elif c is TextureRect and (c as TextureRect).texture != null:
			# A picture (the front menu's logo): ui_shot.py draws the file its "image" meta names.
			keep = true
			d["image"] = String(c.get_meta("image", (c as TextureRect).texture.resource_path))
		elif c is ProgressBar:
			keep = true
			var pb := c as ProgressBar
			d["box"] = _box(pb.get_theme_stylebox("background"))
			d["bar"] = {"value": pb.value / maxf(pb.max_value, 0.0001), "fill": _box(pb.get_theme_stylebox("fill")).get("fill", [1, 1, 1, 1])}
		elif c is CrossHair:
			keep = true
			var shapes := []
			for s in (c as CrossHair).mock_shapes():
				var e := {"color": _col(s.color)}
				if s.has("rect"):
					var r: Rect2 = s.rect
					e["rect"] = _rect(Rect2(r.position + c.global_position, r.size))
					e["outline"] = s.get("outline", 0.0)
				else:
					var a: Vector2 = s.line[0] + c.global_position
					var b2: Vector2 = s.line[1] + c.global_position
					e["line"] = [a.x, a.y, b2.x, b2.y]
					e["width"] = s.width
				shapes.append(e)
			d["shapes"] = shapes
		if keep:
			out.append(d)
			my_path = path.duplicate()
			my_path.append(d.i)
	for ch in n.get_children():
		_walk(ch, layer, alpha, out, my_path)


func _text(d: Dictionary, c: Control, text: String, font: Font, size: int, color: Color) -> void:
	d["text"] = text
	d["font"] = size
	d["color"] = _col(color)
	var one := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	d["text_w"] = snappedf(one.x, 0.1)
	d["text_h"] = snappedf(one.y, 0.1)
	if c is Label and (c as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
		var wrapped := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, c.size.x, size)
		d["wrap_w"] = snappedf(minf(wrapped.x, c.size.x), 0.1)
		d["wrap_h"] = snappedf(wrapped.y, 0.1)


## Where the words themselves are inside a text node's rectangle.
func _ink(d: Dictionary) -> Rect2:
	var r := Rect2(d.rect[0], d.rect[1], d.rect[2], d.rect[3])
	var w: float = d.get("wrap_w", d.text_w)
	var h: float = d.get("wrap_h", d.text_h)
	var x := r.position.x
	var y := r.position.y
	match int(d.get("halign", 0)):
		HORIZONTAL_ALIGNMENT_CENTER:
			x += (r.size.x - w) * 0.5
		HORIZONTAL_ALIGNMENT_RIGHT:
			x += r.size.x - w
	match int(d.get("valign", 0)):
		VERTICAL_ALIGNMENT_CENTER:
			y += (r.size.y - h) * 0.5
		VERTICAL_ALIGNMENT_BOTTOM:
			y += r.size.y - h
	return Rect2(x, y, w, h)


## The layout's problems, as lines. top >= 0: only that layer is looked at (a menu covers the rest).
func _check(nodes: Array, view: Vector2, top: int) -> Array:
	var out := []
	var screen := Rect2(Vector2.ZERO, view).grow(1.0)
	var texts := []
	for d in nodes:
		if d.alpha < 0.05 or (top >= 0 and d.layer != top) or d.has("view") or d.has("shapes"):
			continue
		var r := Rect2(d.rect[0], d.rect[1], d.rect[2], d.rect[3])
		var what := "%s '%s'" % [d["class"], String(d.get("text", d.name)).left(40)]
		if d.has("text"):
			var ink := _ink(d)
			if not screen.encloses(ink):
				out.append("off screen: %s at %s" % [what, ink])
			if not d.get("clip", false):
				var pad: float = d.get("pad", 0.0)
				if ink.size.x + pad > r.size.x + 1.5:
					out.append("text wider than its box: %s needs %.0f, has %.0f" % [what, ink.size.x + pad, r.size.x])
				if ink.size.y > r.size.y + 1.5:
					out.append("text taller than its box: %s needs %.0f, has %.0f" % [what, ink.size.y, r.size.y])
			elif d.text_w > r.size.x + 1.5:
				out.append("text cut off: %s needs %.0f, has %.0f" % [what, d.text_w, r.size.x])
			# Inside the panel or button it belongs to.
			for k in range(d.path.size() - 1, -1, -1):
				var p: Dictionary = nodes[d.path[k]]
				if p.has("box") and not p.get("plain", false):
					var pr := Rect2(p.rect[0], p.rect[1], p.rect[2], p.rect[3]).grow(1.0)
					if not pr.encloses(ink):
						out.append("sticks out of its panel: %s %s, panel %s" % [what, ink, pr])
					break
			texts.append([d, ink.grow(-1.5)])
		elif d.has("image"):
			# A picture: on the screen and clear of words, panels and buttons, like a line of text.
			if not screen.encloses(r):
				out.append("off screen: %s at %s" % [what, r])
			texts.append([d, r.grow(-1.5)])
		elif d.has("box") and not d.get("plain", false) and not screen.encloses(r):
			out.append("off screen: %s at %s" % [what, r])
	# Words on top of other words.
	for i in texts.size():
		for j in range(i + 1, texts.size()):
			var a: Dictionary = texts[i][0]
			var b: Dictionary = texts[j][0]
			if (texts[i][1] as Rect2).intersects(texts[j][1]):
				out.append("overlap: '%s' and '%s' (%s / %s)" % [String(a.get("text", "picture")).left(30), String(b.get("text", "picture")).left(30), texts[i][1], texts[j][1]])
	# Words over a crosshair or its bars (not its own name tag and ability, which sit in the corner).
	for d in nodes:
		if not d.has("shapes") or d.alpha < 0.05 or top >= 0:
			continue
		for s in d.shapes:
			var sr := Rect2()
			if s.has("rect"):
				if s.get("outline", 0.0) > 0.0:
					continue
				sr = Rect2(s.rect[0], s.rect[1], s.rect[2], s.rect[3])
			else:
				sr = Rect2(Vector2(s.line[0], s.line[1]), Vector2.ZERO).expand(Vector2(s.line[2], s.line[3])).grow(1.0)
			for t in texts:
				if (t[1] as Rect2).intersects(sr) and (t[0] as Dictionary).alpha > 0.05:
					out.append("overlap: text '%s' and a crosshair mark (%s / %s)" % [String(t[0].get("text", "picture")).left(30), t[1], sr])
	# Panels and buttons across each other (one inside the other is fine).
	var boxes := []
	for d in nodes:
		if d.alpha < 0.05 or (top >= 0 and d.layer != top) or not d.has("box") or d.get("plain", false) or d["class"] == "ProgressBar":
			continue
		boxes.append(d)
	for t in texts:
		var d: Dictionary = t[0]
		for bx in boxes:
			if bx.i in d.path or bx.i == d.i:
				continue
			var rb := Rect2(bx.rect[0], bx.rect[1], bx.rect[2], bx.rect[3])
			if (t[1] as Rect2).intersects(rb):
				out.append("overlap: text '%s' and %s '%s' (%s / %s)" % [String(d.get("text", "picture")).left(30), bx["class"], bx.get("text", bx.name), t[1], rb])
	for i in boxes.size():
		for j in range(i + 1, boxes.size()):
			var a: Dictionary = boxes[i]
			var b: Dictionary = boxes[j]
			if a.i in b.path or b.i in a.path:
				continue
			var ra := Rect2(a.rect[0], a.rect[1], a.rect[2], a.rect[3]).grow(-1.0)
			var rb := Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3]).grow(-1.0)
			if ra.intersects(rb):
				out.append("overlap: %s '%s' and %s '%s' (%s / %s)" % [a["class"], a.get("text", a.name), b["class"], b.get("text", b.name), ra, rb])
	return out
