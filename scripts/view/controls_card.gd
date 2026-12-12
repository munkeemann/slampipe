class_name ControlsCard
extends PanelContainer
## The controls at a glance: what each button does, grouped by purpose (move, ball, melee, ability), with a keycap
## for the keyboard + mouse and one for the gamepad on every row, and two short tips. The words are UiText.CONTROLS
## (the GAME column: CONTROLS_FOOT, and the set plays under it, CONTROLS_PLAYS).
## Shown from the pause menu and the front menu (Menus), and over the match at the first kickoff and on F1 (Hud).

const W_WHAT := 100
const W_KEY := 106
const W_PAD := 124

var foot: Label    # a line at the bottom ("F1 closes"), for whoever shows the card


## compact: the card over play (no title, the tips on one small line): low enough to leave the crosshair clear.
func _init(compact: bool = false) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UiTheme.vbox(8 if compact else 12)
	add_child(v)
	foot = UiTheme.label("", "Small")
	foot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	foot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not compact:
		var head := UiTheme.hbox(16)
		head.add_child(UiTheme.label("CONTROLS", "H2"))
		head.add_child(foot)
		v.add_child(head)
		v.add_child(UiTheme.rule())
	var cols := UiTheme.hbox(28)
	v.add_child(cols)
	# Four columns: MOVE | BALL | MELEE and ABILITY | the few general keys.
	var groups: Array = UiText.CONTROLS
	var col_of := [0, 1, 2, 2]
	var boxes: Array[VBoxContainer] = []
	for i in 4:
		var c := UiTheme.vbox(6)
		c.custom_minimum_size.x = (W_WHAT + W_KEY + W_PAD + 16) if i < 3 else 0
		cols.add_child(c)
		boxes.append(c)
	for gi in groups.size():
		var g: Dictionary = groups[gi]
		var c := boxes[col_of[mini(gi, col_of.size() - 1)]]
		if c.get_child_count() > 0:
			c.add_child(_gap(6))
		c.add_child(_group_head(g.title, c.get_child_count() == 0))
		for r in g.rows:
			c.add_child(_row(r[0], r[1], r[2], r[3]))
	boxes[3].add_child(_group_head("GAME", false))
	for r in UiText.CONTROLS_FOOT:
		boxes[3].add_child(_row(r[0], r[1], r[2], "", 86, 100))
	var pl: Array = UiText.CONTROLS_PLAYS
	boxes[3].add_child(_row(pl[0], pl[1], pl[2], pl[4] if compact else pl[3], 86, 100))
	v.add_child(UiTheme.rule())
	if compact:
		var tips := UiTheme.hbox(28)
		for tip in UiText.TIPS:
			tips.add_child(UiTheme.label(tip, "Small"))
		tips.add_child(foot)
		v.add_child(tips)
	else:
		for tip in UiText.TIPS:
			v.add_child(UiTheme.label(tip, "Dim"))


func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _cell(w: int, child: Control = null) -> Control:
	var c := HBoxContainer.new()
	c.custom_minimum_size.x = w
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if child != null:
		c.add_child(child)
	return c


## The group's name; the first one in a column also names the two device columns.
func _group_head(title: String, devices: bool) -> Control:
	var h := UiTheme.hbox(8)
	h.add_child(_cell(W_WHAT, UiTheme.label(title, "Head")))
	if devices:
		h.add_child(_cell(W_KEY, UiTheme.label("Keyboard", "Small")))
		h.add_child(_cell(W_PAD, UiTheme.label("Gamepad", "Small")))
	return h


func _row(what: String, key: String, pad: String, note: String, w_key: int = W_KEY, w_pad: int = W_PAD) -> Control:
	var h := UiTheme.hbox(8)
	if key == "" and pad == "":
		# What the button above does where: "Pass   aim at a teammate".
		h.add_child(_cell(W_WHAT, UiTheme.label(what, "Small", UiTheme.TEXT)))
		h.add_child(UiTheme.label(note, "Small"))
		return h
	h.add_child(_cell(W_WHAT, UiTheme.label(what)))
	h.add_child(_cell(w_key, UiTheme.keycaps(key) if key != "" else null))
	if pad != "" or w_pad == W_PAD:
		h.add_child(_cell(w_pad, UiTheme.keycaps(pad, true) if pad != "" else null))
	if note == "":
		return h
	var v := UiTheme.vbox(2)
	v.add_child(h)
	v.add_child(UiTheme.label(note, "Small"))
	return v
