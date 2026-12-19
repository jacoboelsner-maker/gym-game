class_name PolishTitleScreen
extends Control
## Main menu, shown over the live gym when the game boots: a slow camera drift
## across the garage, the logo, and Continue / New game / Change my look /
## Tutorial / Play with friends / Settings / FlatBurrito Custom Keybinds / Quit.
## Pressing Continue flies the camera down behind the player and hands over control.
## First time (no character yet) START LIFTING goes through the character creator.

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const LOOK_AT := Vector3(0, 1.4, -4.0)
const GAME_TITLE := "IRON DISTRICT"   # guess: same draft name as the garage sign

var polish: GamePolish
var cam: Camera3D
var _t := 0.0
var _menu: VBoxContainer
var _confirm: VBoxContainer
var _confirm_text: Label
var _confirm_yes: Button
var _confirm_cb := Callable()
## The very first time you play, TUTORIAL is the top (default) button.
var _first_play := false
var _logo: Label
var _leaving := false
var _settings: Control

## Set when the creator hands over to the gym, so you land straight in the game.
static var skip_once := false


func _init(p: GamePolish = null) -> void:
	polish = p
	name = "TitleScreen"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiTheme.get_theme()
	cam = Camera3D.new()
	cam.name = "TitleCamera"
	cam.fov = 55
	polish.game.add_child(cam)
	_place_cam(0.0)
	cam.current = true
	var pl := polish.player()
	if pl and "input_locked" in pl:
		pl.input_locked = true
	polish.set_game_ui_visible(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Audio.play_music(3.0)
	_build()
	_focus_first.call_deferred()


func _place_cam(t: float) -> void:
	var a := sin(t * 0.08) * 0.55
	var pos := LOOK_AT + Vector3(sin(a) * 10.5, 2.2 + sin(t * 0.13) * 0.3, cos(a) * 10.5 + 1.0)
	cam.global_transform = Transform3D(Basis.IDENTITY, pos).looking_at(LOOK_AT, Vector3.UP)


func _process(delta: float) -> void:
	_t += delta
	if not _leaving:
		_place_cam(_t)
	if _logo:
		_logo.rotation = sin(_t * 1.3) * 0.025
		_logo.scale = Vector2.ONE * (1.0 + sin(_t * 2.6) * 0.015)


func _input(event: InputEvent) -> void:
	# The settings screen on top handles its own input.
	if is_instance_valid(_settings):
		return
	var pad_ev := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if not visible or not (event is InputEventKey or pad_ev):
		return
	Pad.saw(event)   # this screen swallows the event, so tell Pad which device it was
	# Arrow keys / Tab / Enter on a focused menu button: let the buttons handle it.
	var focus := get_viewport().gui_get_focus_owner()
	var nav := false
	for a in [&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_accept", &"ui_focus_next", &"ui_focus_prev"]:
		if event.is_action(a):
			nav = true
	if nav and focus and is_ancestor_of(focus) and focus.is_visible_in_tree():
		return
	if event.is_pressed() and not event.is_echo():
		var start: bool = (event is InputEventKey and event.keycode in [KEY_ENTER, KEY_KP_ENTER]) \
			or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START)
		if event.is_action_pressed(&"ui_cancel") and _confirm.visible:
			_show_confirm(false)
		elif start and not _confirm.visible:
			if _first_play:
				_tutorial_pressed()
			else:
				_start_pressed()
		elif nav:
			_focus_first()
	# Keep game keys and pad buttons (E, N, Y...) from reaching the gym while the title is up.
	get_viewport().set_input_as_handled()


func _focus_first() -> void:
	var box: Control = _confirm if _confirm.visible else _menu
	for c in box.get_children():
		if c is Button and c.is_visible_in_tree():
			c.grab_focus()
			return


func _has_save() -> bool:
	return FileAccess.file_exists(str(polish.game.get("save_path")))


func _build() -> void:
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://game/polish/title_shade.gdshader")
	shade.material = sm
	add_child(shade)

	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	var spacer := Control.new()
	spacer.custom_minimum_size.y = 40
	col.add_child(spacer)
	_logo = UiTheme.title_label(GAME_TITLE, 150, UiTheme.YELLOW)
	_logo.add_theme_constant_override("outline_size", 44)
	_logo.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	_logo.add_theme_constant_override("shadow_offset_y", 10)
	col.add_child(_logo)
	var tag := UiTheme.title_label("a cartoon gym sim. lift, eat, sleep, grow.", 32, UiTheme.CREAM)
	col.add_child(tag)
	var gap := Control.new()
	gap.custom_minimum_size.y = 30
	col.add_child(gap)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(center)
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 14)
	center.add_child(_menu)
	var day := 1
	if _has_save() and polish.sim():
		day = int(polish.sim().day)
	_first_play = GymTutorialMode.is_first_play() and not _has_save()
	if _first_play:
		_menu.add_child(_button("TUTORIAL  ·  START HERE", UiTheme.LIME, _tutorial_pressed))
	_menu.add_child(_button("CONTINUE  ·  DAY %d" % day if _has_save() else "START LIFTING", UiTheme.CYAN if _first_play else UiTheme.LIME, _start_pressed))
	if _has_save():
		_menu.add_child(_button("NEW GAME", UiTheme.CYAN, _ask.bind("Wipe all your gains and start over?", "YES, START OVER", _new_game)))
	if not _first_play:
		_menu.add_child(_button("TUTORIAL", UiTheme.CREAM, _tutorial_pressed))
	_menu.add_child(_button("CHANGE MY LOOK", UiTheme.ORANGE, _open_creator.bind(false)))
	_menu.add_child(_button("PLAY WITH FRIENDS", UiTheme.PINK, _play_with_friends))
	_menu.add_child(_button("SETTINGS", UiTheme.YELLOW, _open_settings.bind("video")))
	_menu.add_child(_button("FLATBURRITO CUSTOM KEYBINDS", UiTheme.PURPLE.lightened(0.35), _open_settings.bind("keybinds")))
	_menu.add_child(_button("QUIT", Color("ff9aa8"), func(): get_tree().quit()))

	_confirm = VBoxContainer.new()
	_confirm.add_theme_constant_override("separation", 14)
	_confirm.visible = false
	center.add_child(_confirm)
	_confirm_text = UiTheme.title_label("Wipe all your gains and start over?", 30, UiTheme.CREAM)
	_confirm.add_child(_confirm_text)
	_confirm_yes = _button("YES, START OVER", UiTheme.ORANGE, func(): _confirm_cb.call())
	_confirm.add_child(_confirm_yes)
	_confirm.add_child(_button("NO, KEEP MY GAINS", UiTheme.LIME, _show_confirm.bind(false)))

	var foot := Label.new()
	foot.text = "ENTER to start  ·  %s controls in game  ·  %s pauses" % [Keybinds.label("controls_card", "kb"), Keybinds.label("ui_pause", "kb")]
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.add_theme_font_size_override("font_size", 18)
	foot.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	col.add_child(foot)
	# Pop in.
	_logo.pivot_offset = Vector2(700, 90)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.8)


func _button(text: String, color: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(420, 64)
	b.add_theme_font_size_override("font_size", 28)
	b.add_theme_color_override("font_color", UiTheme.INK)
	b.add_theme_color_override("font_hover_color", UiTheme.INK)
	b.add_theme_color_override("font_pressed_color", UiTheme.INK)
	b.add_theme_stylebox_override("normal", UiTheme.box(color, UiTheme.INK, 5, 14, 6, 8))
	b.add_theme_stylebox_override("hover", UiTheme.box(color.lightened(0.25), UiTheme.INK, 5, 14, 6, 8))
	b.add_theme_stylebox_override("pressed", UiTheme.box(color.darkened(0.15), UiTheme.INK, 5, 14, 2, 8))
	b.add_theme_stylebox_override("focus", UiTheme.box(color.lightened(0.25), UiTheme.CREAM, 5, 14, 6, 8))
	b.pressed.connect(func():
		Audio.play(&"ui_click")
		cb.call())
	b.mouse_entered.connect(_hover.bind(b, 1.05))
	b.mouse_exited.connect(_hover.bind(b, 1.0))
	return b


func _hover(b: Button, s: float) -> void:
	b.pivot_offset = b.size / 2
	b.create_tween().tween_property(b, "scale", Vector2.ONE * s, 0.1)


func _open_settings(tab: String) -> void:
	_settings = GameSettingsScreen.new(tab)
	_settings.closed.connect(func(): _menu.get_child(0).grab_focus.call_deferred())
	add_child(_settings)


## First run (no character saved yet) makes your lifter before the first rep.
func _start_pressed() -> void:
	GymTutorialMode.mark_played()
	if not _has_save() and not FileAccess.file_exists(Looks.SAVE_PATH):
		_open_creator(true)
	else:
		start_game()


## The character creator, then back here (or straight into the gym when `play`).
func _open_creator(play: bool) -> void:
	if _leaving:
		return
	_leaving = true
	skip_once = play
	var creator_script: GDScript = load("res://game/creator/character_creator.gd")
	creator_script.next_scene = str(polish.game.scene_file_path) if polish.game.scene_file_path != "" else "res://game/gym_game.tscn"
	get_tree().change_scene_to_file("res://game/creator/character_creator.tscn")


## The yes/no box: `text` is the question, `yes` the button that runs `cb`.
func _ask(text: String, yes: String, cb: Callable) -> void:
	_confirm_text.text = text
	_confirm_yes.text = yes
	_confirm_cb = cb
	_show_confirm(true)


## TUTORIAL: a guided day 1 (game/tutorial_mode.gd), then the regular game on
## the same save. With a save already there, it needs a fresh lifter, so ask first.
func _tutorial_pressed() -> void:
	if _has_save():
		_ask("The tutorial starts a brand-new lifter on day 1.\nWipe your current gains?", "YES, WIPE AND LEARN", _tutorial_fresh)
		return
	GymTutorialMode.request(str(polish.game.get("save_path")))
	if not FileAccess.file_exists(Looks.SAVE_PATH):
		_open_creator(true)   # make your lifter first; the gym picks the tutorial up after
		return
	var guide = polish.game.get("guide")
	if guide:
		guide.begin()
	start_game()


func _tutorial_fresh() -> void:
	_wipe_saves()
	GymTutorialMode.request(str(polish.game.get("save_path")))
	_open_creator(true)


func _show_confirm(on: bool) -> void:
	_menu.visible = not on
	_confirm.visible = on
	_focus_first.call_deferred()


## Co-op: host or join from the ui-hud main menu (game/coop/coop_session.gd).
func _play_with_friends() -> void:
	CoopSession.get_or_create(get_tree())
	UiBus.go_to.call_deferred("main_menu")


func start_game() -> void:
	if _leaving:
		return
	_leaving = true
	polish.prompt_bar.show_help(false)
	var pl := polish.player()
	var to: Camera3D = pl.camera if pl and "camera" in pl else null
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "modulate:a", 0.0, 0.5)
	if to:
		tw.tween_property(cam, "global_transform", to.global_transform, 1.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(cam, "fov", to.fov, 1.1)
	await tw.finished
	if to:
		to.current = true
	cam.queue_free()
	visible = false
	polish.set_game_ui_visible(true)
	if pl and "input_locked" in pl:
		pl.input_locked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	queue_free()
	polish.title = null


func _new_game() -> void:
	GymTutorialMode.mark_played()
	_wipe_saves()
	# A fresh start: make (or tweak) your lifter, then straight into day 1.
	_leaving = false
	_open_creator(true)


func _wipe_saves() -> void:
	for key in ["save_path", "shop_save_path"]:
		var p := str(polish.game.get(key))
		if p != "" and FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
