class_name Menus
extends CanvasLayer
## Main menu, pause menu and settings, built in code. Red / black / cream propaganda palette.

signal resumed
signal restart_requested

const RED := Color(0.62, 0.09, 0.07)
const RED_HI := Color(0.82, 0.16, 0.1)
const CREAM := Color(0.93, 0.87, 0.74)
const INK := Color(0.07, 0.06, 0.06, 0.92)

const DIFFS := ["easy", "normal", "hard"]
const QUALITIES := ["low", "medium", "high"]

var mode := "pause"            # "main" or "pause"
var _root: Control
var _page: Control
var _waiting_action := ""
var _waiting_button: Button


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = _make_theme()
	add_child(_root)
	if mode == "main":
		show_menu()
	else:
		visible = false


func show_menu() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_page(_build_main() if mode == "main" else _build_pause())


func hide_menu() -> void:
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible or mode != "pause" or _waiting_action != "":
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		resumed.emit()


## Key rebinding listens before anything else gets the event.
func _input(event: InputEvent) -> void:
	if _waiting_action == "":
		return
	var ok: bool = (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed)
	if not ok:
		return
	get_viewport().set_input_as_handled()
	if event is InputEventKey and event.physical_keycode == KEY_ESCAPE:
		pass   # Esc cancels
	else:
		Game.rebind(_waiting_action, event)
	_waiting_button.text = Game.binding_text(_waiting_action)
	_waiting_action = ""


# ---------------------------------------------------------------- pages

func _show_page(p: Control) -> void:
	if _page:
		_page.queue_free()
	_page = p
	_root.add_child(p)


func _panel(width: float) -> VBoxContainer:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55) if mode == "pause" else Color(0, 0, 0, 0.25)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var frame := PanelContainer.new()
	frame.custom_minimum_size.x = width
	center.add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	frame.add_child(box)
	box.set_meta("page", bg)
	return box


func _title(box: VBoxContainer, text: String, size := 44) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", RED_HI)
	box.add_child(l)


func _button(box: Container, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 44
	b.pressed.connect(func() -> void:
		Game.sfx("click")
		cb.call())
	box.add_child(b)
	return b


func _build_main() -> Control:
	var box := _panel(460)
	_title(box, "CLIMB THE BLOCK", 48)
	var sub := Label.new()
	sub.text = "Your flat is on the 7th floor. The building is walking."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	if Game.save.checkpoint > 0:
		_button(box, "Continue", func() -> void: get_tree().change_scene_to_file("res://scenes/main.tscn"))
	_button(box, "New game", func() -> void:
		Game.new_game()
		get_tree().change_scene_to_file("res://scenes/main.tscn"))
	_button(box, "Settings", func() -> void: _show_page(_build_settings()))
	_button(box, "Quit", func() -> void: get_tree().quit())
	return box.get_meta("page")


func _build_pause() -> Control:
	var box := _panel(420)
	_title(box, "PAUSED", 40)
	_button(box, "Resume", func() -> void: resumed.emit())
	_button(box, "Restart from checkpoint", func() -> void: restart_requested.emit())
	_button(box, "Settings", func() -> void: _show_page(_build_settings()))
	_button(box, "Main menu", func() -> void:
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	_button(box, "Quit", func() -> void: get_tree().quit())
	return box.get_meta("page")


# ---------------------------------------------------------------- settings

func _build_settings() -> Control:
	var box := _panel(760)
	_title(box, "SETTINGS", 36)
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(720, 430)
	box.add_child(tabs)

	var g := _tab(tabs, "Gameplay")
	_option(g, "Difficulty", ["Easy", "Normal", "Hard"], DIFFS.find(Game.settings.difficulty),
		func(i: int) -> void: Game.set_setting("difficulty", DIFFS[i]))
	_note(g, "Easy: slower block, more grip, softer windows. Hard: the opposite.")
	_check(g, "Assist: infinite grip", "assist_infinite_grip")
	_check(g, "Camera shake", "camera_shake")
	_check(g, "Controller rumble", "rumble")

	var c := _tab(tabs, "Controls")
	_slider(c, "Mouse sensitivity", "mouse_sens", 0.2, 3.0, 0.05)
	_slider(c, "Stick sensitivity", "stick_sens", 0.2, 3.0, 0.05)
	_check(c, "Invert Y", "invert_y")
	_note(c, "Click a binding, then press a key or mouse button (Esc cancels). Gamepad buttons are fixed for now.")
	for action in Game.REBINDABLE:
		var row := _row(c, action.capitalize())
		var b := Button.new()
		b.text = Game.binding_text(action)
		b.custom_minimum_size = Vector2(220, 34)
		b.pressed.connect(func() -> void:
			_waiting_action = action
			_waiting_button = b
			b.text = "Press a key...")
		row.add_child(b)
	_button(c, "Reset bindings", func() -> void:
		Game.reset_keys()
		_show_page(_build_settings()))

	var v := _tab(tabs, "Video")
	_slider(v, "Field of view", "fov", 55.0, 100.0, 1.0)
	_option(v, "Graphics quality", ["Low", "Medium", "High"], QUALITIES.find(Game.settings.quality),
		func(i: int) -> void: Game.set_setting("quality", QUALITIES[i]))
	_check(v, "Fullscreen", "fullscreen")

	var a := _tab(tabs, "Audio")
	_slider(a, "Master volume", "vol_master", 0.0, 1.0, 0.01)
	_slider(a, "Music volume", "vol_music", 0.0, 1.0, 0.01)
	_slider(a, "Effects volume", "vol_sfx", 0.0, 1.0, 0.01)

	_button(box, "Back", func() -> void: _show_page(_build_main() if mode == "main" else _build_pause()))
	return box.get_meta("page")


func _tab(tabs: TabContainer, name: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = name
	tabs.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	scroll.add_child(v)
	return v


func _row(parent: VBoxContainer, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 300
	row.add_child(l)
	parent.add_child(row)
	return row


func _note(parent: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.add_theme_font_size_override("font_size", 14)
	l.modulate = Color(1, 1, 1, 0.7)
	parent.add_child(l)


func _check(parent: VBoxContainer, text: String, key: String) -> void:
	var row := _row(parent, text)
	var cb := CheckBox.new()
	cb.button_pressed = Game.settings[key]
	cb.toggled.connect(func(on: bool) -> void: Game.set_setting(key, on))
	row.add_child(cb)


func _slider(parent: VBoxContainer, text: String, key: String, lo: float, hi: float, step: float) -> void:
	var row := _row(parent, text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = Game.settings[key]
	s.custom_minimum_size.x = 260
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var val := Label.new()
	val.custom_minimum_size.x = 60
	val.text = str(snappedf(s.value, step))
	s.value_changed.connect(func(x: float) -> void:
		val.text = str(snappedf(x, step))
		Game.set_setting(key, x))
	row.add_child(s)
	row.add_child(val)


func _option(parent: VBoxContainer, text: String, items: Array, selected: int, cb: Callable) -> void:
	var row := _row(parent, text)
	var o := OptionButton.new()
	for it in items:
		o.add_item(it)
	o.selected = maxi(0, selected)
	o.custom_minimum_size.x = 220
	o.item_selected.connect(cb)
	row.add_child(o)


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 18
	var panel := StyleBoxFlat.new()
	panel.bg_color = INK
	panel.border_color = RED
	panel.set_border_width_all(3)
	panel.set_content_margin_all(28)
	th.set_stylebox("panel", "PanelContainer", panel)
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = {"normal": RED, "hover": RED_HI, "pressed": Color(0.45, 0.05, 0.04), "focus": RED_HI}[state]
		sb.set_content_margin_all(8)
		if state == "focus":
			sb.border_color = CREAM
			sb.set_border_width_all(2)
		th.set_stylebox(state, "Button", sb)
		th.set_stylebox(state, "OptionButton", sb)
	for type in ["Label", "Button", "CheckBox", "OptionButton", "TabContainer"]:
		th.set_color("font_color", type, CREAM)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_selected_color", "TabContainer", CREAM)
	th.set_color("font_unselected_color", "TabContainer", Color(CREAM, 0.6))
	return th
