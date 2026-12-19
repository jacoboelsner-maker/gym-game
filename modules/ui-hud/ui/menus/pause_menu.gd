## Pause overlay. In co-op the world keeps running (friends are still lifting),
## so this does NOT pause the SceneTree; it only frees the mouse and blocks input.
extends Control

signal resumed
signal left_game

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const UiFx = preload("res://modules/ui-hud/ui/theme/ui_fx.gd")
const SettingsMenu = preload("res://game/settings/settings_screen.gd")   # the full settings + FlatBurrito Custom Keybinds screen

var _panel: PanelContainer
var _box: VBoxContainer
var _settings: Control


func _ready() -> void:
	theme = UiTheme.get_theme()
	name = "PauseMenu"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.INK, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(cc)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PINK, UiTheme.INK, 6, 26, 10, 26))
	cc.add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 14)
	_panel.add_child(_box)
	_box.add_child(UiTheme.title_label("WATER BREAK", 56, UiTheme.YELLOW))
	var sub := UiTheme.title_label("(your friends are still lifting)", 20, UiTheme.CREAM)
	_box.add_child(sub)
	_add("ResumeButton", "BACK TO IT", UiTheme.LIME, resume)
	_add("SettingsButton", "SETTINGS", UiTheme.CYAN, _open_settings)
	_add("InviteButton", "INVITE A FRIEND", UiTheme.YELLOW, func():
		_box.get_node("InviteButton").text = "INVITE SENT!  (fake)")
	_add("LeaveButton", "LEAVE GYM", Color("ff9aa8"), func():
		UiBus.leave_requested.emit()
		left_game.emit()
		UiBus.go_to("main_menu"))
	visible = false


func _add(node_name: String, text: String, color: Color, cb: Callable) -> void:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(380, 66)
	b.add_theme_stylebox_override("normal", UiTheme.box(color))
	b.add_theme_stylebox_override("hover", UiTheme.box(color.lightened(0.25)))
	b.pressed.connect(cb)
	UiFx.juice_button(b)
	_box.add_child(b)


func open() -> void:
	if visible:
		return
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	UiFx.pop_in(_panel)
	_box.get_node("ResumeButton").grab_focus()
	UiBus.ui_sound.emit("click")


func resume() -> void:
	if _settings != null:
		return
	visible = false
	resumed.emit()
	UiBus.ui_sound.emit("back")


func toggle() -> void:
	if visible:
		resume()
	else:
		open()


func _open_settings() -> void:
	_settings = SettingsMenu.new()
	_settings.closed.connect(func():
		_settings = null
		_box.get_node("SettingsButton").grab_focus())
	add_child(_settings)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_pause"):
		get_viewport().set_input_as_handled()
		toggle()
