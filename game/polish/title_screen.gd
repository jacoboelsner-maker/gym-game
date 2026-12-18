class_name PolishTitleScreen
extends Control
## Start screen shown over the live gym: a slow camera drift across the garage,
## the logo, and Continue / New game / Controls / Quit. Pressing Continue flies
## the camera down behind the player and hands over control.

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const LOOK_AT := Vector3(0, 1.4, -4.0)
const GAME_TITLE := "IRON DISTRICT"   # guess: same draft name as the garage sign

var polish: GamePolish
var cam: Camera3D
var _t := 0.0
var _menu: VBoxContainer
var _confirm: VBoxContainer
var _logo: Label
var _leaving := false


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
	# Keep game keys (E, N, R...) from reaching the gym while the title is up.
	if visible and event is InputEventKey:
		if event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not _confirm.visible:
			_start_pressed()
		get_viewport().set_input_as_handled()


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
	_menu.add_child(_button("CONTINUE  ·  DAY %d" % day if _has_save() else "START LIFTING", UiTheme.LIME, _start_pressed))
	if _has_save():
		_menu.add_child(_button("NEW GAME", UiTheme.CYAN, _show_confirm.bind(true)))
	_menu.add_child(_button("DRESS UP", UiTheme.PINK, Looks.open_creator))
	_menu.add_child(_button("CONTROLS", UiTheme.YELLOW, func(): polish.prompt_bar.show_help(not polish.prompt_bar.help.visible)))
	_menu.add_child(_button("QUIT", Color("ff9aa8"), func(): get_tree().quit()))

	_confirm = VBoxContainer.new()
	_confirm.add_theme_constant_override("separation", 14)
	_confirm.visible = false
	center.add_child(_confirm)
	_confirm.add_child(UiTheme.title_label("Wipe all your gains and start over?", 30, UiTheme.CREAM))
	_confirm.add_child(_button("YES, START OVER", UiTheme.ORANGE, _new_game))
	_confirm.add_child(_button("NO, KEEP MY GAINS", UiTheme.LIME, _show_confirm.bind(false)))

	var foot := Label.new()
	foot.text = "ENTER to start  ·  F1 controls in game  ·  ESC pauses"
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


func _show_confirm(on: bool) -> void:
	_menu.visible = not on
	_confirm.visible = on


## Player pressed start. First time ever: make your guy in the creator first.
func _start_pressed() -> void:
	if not Looks.has_saved_look and not _leaving:
		_leaving = true
		Looks.open_creator()
		return
	start_game()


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
	for key in ["save_path", "shop_save_path"]:
		var p := str(polish.game.get(key))
		if p != "" and FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	Looks.open_creator()   # new game: pick a new look and starting body
