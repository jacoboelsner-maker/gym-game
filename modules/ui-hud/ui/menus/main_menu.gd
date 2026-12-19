## Main menu: Host / Join / Settings / Quit. Loud, wobbly, bouncy.
extends Control

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const UiFx = preload("res://modules/ui-hud/ui/theme/ui_fx.gd")
const Backdrop = preload("res://modules/ui-hud/ui/theme/backdrop.gd")
const SettingsMenu = preload("res://game/settings/settings_screen.gd")   # the full settings + FlatBurrito Custom Keybinds screen

## Working title from the design doc draft. Change in one place.
const GAME_TITLE := "IRON DISTRICT"
const TAGLINES := [
	"Never skip leg day. Your friends will.",
	"Now with 40% more spotters!",
	"The bar is heavy. So is the friendship.",
	"Ego lifting is a lifestyle.",
	"Mirror sold separately.",
	"Hydrate or die-drate.",
]

var _name_edit: LineEdit
var _join_popup: Control
var _buttons: VBoxContainer


func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(Backdrop.new())

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_theme_constant_override("separation", 18)
	add_child(root)

	var title := UiTheme.title_label(GAME_TITLE, 110, UiTheme.YELLOW)
	title.name = "Title"
	root.add_child(title)
	var tag := UiTheme.title_label(TAGLINES.pick_random(), 28, UiTheme.CREAM)
	tag.name = "Tagline"
	root.add_child(tag)

	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var nl := Label.new()
	nl.text = "YOUR NAME"
	name_row.add_child(nl)
	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.placeholder_text = "Big Dave"
	_name_edit.text = UiBus.local_name if UiBus.local_name != "You" else ""
	_name_edit.max_length = 16
	_name_edit.custom_minimum_size.x = 300
	name_row.add_child(_name_edit)
	root.add_child(name_row)

	var center := CenterContainer.new()
	root.add_child(center)
	_buttons = VBoxContainer.new()
	_buttons.name = "Buttons"
	_buttons.add_theme_constant_override("separation", 14)
	center.add_child(_buttons)
	_add_button("HostButton", "HOST A GYM", UiTheme.YELLOW, _on_host)
	_add_button("JoinButton", "JOIN THE CREW", UiTheme.CYAN, _on_join)
	_add_button("SoloButton", "BACK TO SOLO", Color("ffb3e6"), _on_solo)
	_add_button("SettingsButton", "SETTINGS", UiTheme.LIME, _on_settings)
	_add_button("QuitButton", "GO HOME (QUIT)", Color("ff9aa8"), func(): get_tree().quit())

	var ver := Label.new()
	ver.text = "prototype build"
	ver.add_theme_font_size_override("font_size", 16)
	ver.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.position = Vector2(-330, -36)
	add_child(ver)

	await get_tree().process_frame
	if not is_inside_tree():   # menu already left (e.g. a button pressed in its first frame)
		return
	UiFx.idle_wobble(title, 2.0, 2.4)
	var i := 0
	for b in _buttons.get_children():
		UiFx.pop_in(b, 0.08 * i)
		i += 1
	_buttons.get_child(0).grab_focus()


func _add_button(node_name: String, text: String, color: Color, cb: Callable) -> void:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(420, 72)
	b.add_theme_stylebox_override("normal", UiTheme.box(color))
	b.add_theme_stylebox_override("hover", UiTheme.box(color.lightened(0.25)))
	b.pressed.connect(cb)
	UiFx.juice_button(b)
	_buttons.add_child(b)


func _player_name() -> String:
	var n := _name_edit.text.strip_edges()
	return n if n != "" else _name_edit.placeholder_text


func _on_host() -> void:
	UiBus.local_name = _player_name()
	UiBus.is_host = true
	UiBus.lobby_code = _make_code()
	UiBus.host_requested.emit({"name": UiBus.local_name, "max_players": 4})
	UiBus.go_to("lobby")


func _on_solo() -> void:
	UiBus.local_name = _player_name()
	UiBus.is_host = true
	UiBus.go_to("game")


func _on_join() -> void:
	if _join_popup != null:
		return
	_join_popup = _make_join_popup()
	add_child(_join_popup)


func _on_settings() -> void:
	var s := SettingsMenu.new()
	s.closed.connect(func(): _buttons.get_node("SettingsButton").grab_focus())
	add_child(s)


func _make_join_popup() -> Control:
	var overlay := Control.new()
	overlay.name = "JoinPopup"
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(UiTheme.INK, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(cc)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CYAN.darkened(0.35), UiTheme.INK, 6, 24, 10, 24))
	cc.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	p.add_child(v)
	v.add_child(UiTheme.title_label("JOIN A GYM", 48, UiTheme.CYAN))
	var hint := Label.new()
	hint.text = "Type the address on your friend's locker room screen\n(like 192.168.1.20). Same computer? Type LOCAL."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	var code := LineEdit.new()
	code.name = "CodeEdit"
	code.placeholder_text = "LOCAL"
	code.max_length = 21
	code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	code.custom_minimum_size = Vector2(520, 70)
	code.add_theme_font_size_override("font_size", 44)
	code.text_changed.connect(func(t):
		var col := code.caret_column
		code.text = t.to_upper()
		code.caret_column = col)
	v.add_child(code)
	var err := Label.new()
	err.name = "Error"
	err.add_theme_color_override("font_color", UiTheme.YELLOW)
	err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(err)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	var cancel := Button.new()
	cancel.text = "NAH"
	cancel.add_theme_stylebox_override("normal", UiTheme.box(Color("ff9aa8")))
	var go := Button.new()
	go.name = "GoButton"
	go.text = "LET'S GO!"
	h.add_child(cancel)
	h.add_child(go)
	for b in [cancel, go]:
		UiFx.juice_button(b)
	var close := func():
		overlay.queue_free()
		_join_popup = null
		_buttons.get_node("JoinButton").grab_focus()
	cancel.pressed.connect(close)
	var submit := func(_t = ""):
		var c := code.text.strip_edges().to_upper()
		if c.length() < 4:
			err.text = "That code is too short, bro."
			UiFx.shake(p, 14.0)
			return
		UiBus.local_name = _player_name()
		UiBus.is_host = false
		UiBus.lobby_code = c
		UiBus.join_requested.emit(c)
		UiBus.go_to("lobby")
	go.pressed.connect(submit)
	code.text_submitted.connect(submit)
	code.grab_focus.call_deferred()
	UiFx.pop_in.call_deferred(p)
	return overlay


func _make_code() -> String:
	var letters := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	var s := ""
	for i in 6:
		s += letters[randi() % letters.length()]
	return s


func _unhandled_input(event: InputEvent) -> void:
	if _join_popup != null and event.is_action_pressed("ui_cancel"):
		_join_popup.queue_free()
		_join_popup = null
		get_viewport().set_input_as_handled()
