## Settings overlay. Instance it on top of anything; emits `closed` when done.
## Built in code so new options are a one-liner (see _build).
extends Control

signal closed

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const UiFx = preload("res://modules/ui-hud/ui/theme/ui_fx.gd")

var _list: VBoxContainer
var _panel: PanelContainer


func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.INK, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(720, 560)
	_panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PURPLE, UiTheme.INK, 6, 26, 10, 22))
	center.add_child(_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_panel.add_child(v)
	v.add_child(UiTheme.title_label("SETTINGS", 54, UiTheme.YELLOW))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 10)
	scroll.add_child(_list)
	_build()

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	v.add_child(buttons)
	var reset := Button.new()
	reset.name = "ResetButton"
	reset.text = "RESET"
	reset.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.CYAN))
	reset.pressed.connect(func():
		Settings.reset_to_defaults()
		for c in _list.get_children():
			c.queue_free()
		_build())
	buttons.add_child(reset)
	var back := Button.new()
	back.name = "BackButton"
	back.text = "DONE!"
	back.pressed.connect(close)
	buttons.add_child(back)
	for b in [reset, back]:
		UiFx.juice_button(b)
	back.grab_focus.call_deferred()
	UiFx.pop_in.call_deferred(_panel)


func _build() -> void:
	_section("AUDIO")
	_slider("Master", "master_volume", 0, 1, 0.05, true)
	_slider("Music", "music_volume", 0, 1, 0.05, true)
	_slider("Sound FX", "sfx_volume", 0, 1, 0.05, true)
	_section("VIDEO")
	_toggle("Fullscreen", "fullscreen")
	_toggle("VSync", "vsync")
	_slider("UI size", "ui_scale", 0.75, 1.5, 0.05, true)
	_section("FEEL")
	_slider("Screen shake", "screen_shake", 0, 1.5, 0.1, true)
	_slider("Mouse sensitivity", "mouse_sensitivity", 0.2, 3.0, 0.1, false)
	_toggle("Invert Y", "invert_y")
	_toggle("PR! popups", "pr_popups")
	_section("ACCESSIBILITY")
	_toggle("Reduce flashing", "reduce_flashing")


func _section(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", UiTheme.LIME)
	_list.add_child(l)


func _row(label_text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size.x = 260
	h.add_child(l)
	_list.add_child(h)
	return h


func _slider(label_text: String, key: String, lo: float, hi: float, step: float, percent: bool) -> void:
	var h := _row(label_text)
	h.name = "Row_" + key
	var s := HSlider.new()
	s.name = "Slider"
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = Settings.get_value(key)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	var val := Label.new()
	val.custom_minimum_size.x = 90
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(val)
	var fmt := func(x: float) -> String:
		return ("%d%%" % roundi(x * 100)) if percent else ("%.1fx" % x)
	val.text = fmt.call(s.value)
	s.value_changed.connect(func(x):
		val.text = fmt.call(x)
		Settings.set_value(key, x))


func _toggle(label_text: String, key: String) -> void:
	var h := _row(label_text)
	h.name = "Row_" + key
	var t := CheckButton.new()
	t.name = "Toggle"
	t.custom_minimum_size.x = 130
	t.button_pressed = Settings.get_value(key)
	t.text = "ON" if t.button_pressed else "OFF"
	t.toggled.connect(func(on):
		t.text = "ON" if on else "OFF"
		UiBus.ui_sound.emit("click")
		Settings.set_value(key, on))
	h.add_child(t)


func close() -> void:
	Settings.save()
	UiBus.ui_sound.emit("back")
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_pause"):
		get_viewport().set_input_as_handled()
		close()
