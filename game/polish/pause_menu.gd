class_name PolishPauseMenu
extends Control
## Esc pause menu: resume, controls, volume sliders, back to title, quit.
## Saves progress before leaving. Volumes go through the Audio autoload and persist.

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const SLIDERS := [["Master", "VOLUME"], ["Music", "MUSIC"], ["SFX", "SOUND FX"], ["Voice", "GRUNTS"]]

var polish: GamePolish
var _was_mouse := Input.MOUSE_MODE_CAPTURED


func _init(p: GamePolish = null) -> void:
	polish = p
	name = "PauseMenu"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiTheme.get_theme()
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.12, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiTheme.box(Color(0.12, 0.08, 0.25, 0.97), UiTheme.INK, 5, 18, 8, 28))
	center.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)
	v.add_child(UiTheme.title_label("PAUSED", 64, UiTheme.YELLOW))
	v.add_child(_button("RESUME", UiTheme.LIME, close))
	v.add_child(_button("CONTROLS", UiTheme.YELLOW, func(): polish.prompt_bar.show_help(not polish.prompt_bar.help.visible)))
	for s in SLIDERS:
		v.add_child(_slider(s[0], s[1]))
	if CoopNet.is_online():
		CoopVoice.add_pause_rows(self, v)   # voice chat: friends volume, mic mode, mute
		v.add_child(_button("SAVE & LEAVE THE GYM", UiTheme.CYAN, _leave_coop))
	elif polish.get_tree().current_scene == polish.game:
		v.add_child(_button("SAVE & BACK TO TITLE", UiTheme.CYAN, _to_title))
	v.add_child(_button("SAVE & QUIT", Color("ff9aa8"), _quit))


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE):
		return
	if visible:
		close()
		get_viewport().set_input_as_handled()
		return
	var sim := polish.sim()
	if polish.is_busy() or (sim and sim.is_set_active()):
		return
	open()
	get_viewport().set_input_as_handled()


func open() -> void:
	visible = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# In co-op the world keeps running: friends are still lifting.
	get_tree().paused = not CoopNet.is_online()
	Audio.duck_music(-8.0, 0.6)


func close() -> void:
	visible = false
	get_tree().paused = false
	polish.prompt_bar.show_help(false)
	Input.mouse_mode = _was_mouse
	Audio.save_settings()


func _save() -> void:
	var g := polish.game
	if polish.sim() and not polish.sim().is_set_active():
		polish.sim().save_to_file(str(g.get("save_path")))
	if g.get("shop_save_path") != null:
		Shop.save_game(str(g.get("shop_save_path")))
	Audio.save_settings()


func _to_title() -> void:
	_save()
	get_tree().paused = false
	get_tree().reload_current_scene()


func _leave_coop() -> void:
	_save()
	get_tree().paused = false
	CoopNet.leave()
	UiBus.go_to("main_menu")


func _quit() -> void:
	_save()
	get_tree().quit()


func _button(text: String, color: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(440, 56)
	b.add_theme_font_size_override("font_size", 24)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, UiTheme.INK)
	b.add_theme_stylebox_override("normal", UiTheme.box(color, UiTheme.INK, 4, 12, 5, 6))
	b.add_theme_stylebox_override("hover", UiTheme.box(color.lightened(0.25), UiTheme.INK, 4, 12, 5, 6))
	b.add_theme_stylebox_override("pressed", UiTheme.box(color.darkened(0.15), UiTheme.INK, 4, 12, 2, 6))
	b.add_theme_stylebox_override("focus", UiTheme.box(color.lightened(0.25), UiTheme.CREAM, 4, 12, 5, 6))
	b.pressed.connect(func():
		Audio.play(&"ui_click")
		cb.call())
	return b


func _slider(bus: String, label: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 150
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", UiTheme.CREAM)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.custom_minimum_size = Vector2(270, 32)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value = Audio.get_bus_volume(bus)
	s.value_changed.connect(func(v):
		Audio.set_bus_volume(bus, v)
		if bus != "Music":
			Audio.play(&"ui_click"))
	row.add_child(s)
	return row
