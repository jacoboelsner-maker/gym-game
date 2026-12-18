extends Node3D
## The character creator: make your lifter look as dumb as possible, then lift.
## Opened from the title screen (DRESS UP, first START LIFTING, NEW GAME).
## Saves the look through the Looks autoload, which also syncs it in co-op.
##
## Screenshot/test hooks: pass `-- --look-shot=<path> --look-seed=<n>`.

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const UiFx = preload("res://modules/ui-hud/ui/theme/ui_fx.gd")

## Where "LET'S LIFT!" goes. The lobby flow can change this before opening the creator.
static var next_scene := "res://game/gym_game.tscn"

const ROWS := [
	["BODY", ""],
	["Starting body", "build"],
	["HEAD", ""],
	["Head shape", "head"], ["Hair", "hair"], ["Hair colour", "#hair_color"],
	["FACE", ""],
	["Facial hair", "stache"], ["Eyebrows", "brows"], ["Eyes", "eyes"], ["Nose", "nose"],
	["SKIN", ""],
	["Skin tone", "#skin"], ["Tan lines", "tan"], ["Tattoos", "*tattoos"],
	["DRIP", ""],
	["Top", "top"], ["Top colour", "#top_color"], ["Shorts colour", "#shorts_color"],
	["Accessories", "*acc"], ["Gear colour", "#gear_color"],
	["VOICE", ""],
	["Grunt voice", "voice"],
]

var look: Dictionary
var body: CartoonBody
var camera: Camera3D
var _value_labels := {}     # key -> Label
var _toggles := {}          # "key/id" -> Button
var _swatches := {}         # key -> Array[Button]
var _title: Label
var _name_edit: LineEdit
var _spin := 0.0
var _spin_vel := 0.0
var _dragging := false
var _pose_cd := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	look = Looks.local_look.duplicate(true)
	_build_world()
	_build_ui()
	_refresh(false)
	if Audio.has_method("play_music"):
		Audio.play_music()
	var args := _cmd_args()
	if args.has("look-seed"):
		_rng.seed = int(args["look-seed"])
		_randomize(args.get("look-chaos", "") == "1")
	if args.has("look-all"):
		look.tattoos = CharacterLook.TATTOOS.map(func(e): return e[0])
		look.acc = ["chain", "sweatbands", "belt", "socks", "propeller"]
		look.top = "none"
		_refresh(false)
	if args.has("look-shot"):
		_take_shot(args["look-shot"])


func _process(delta: float) -> void:
	if not _dragging:
		_spin_vel = lerpf(_spin_vel, 0.0, minf(1.0, delta * 3.0))
		_spin += _spin_vel * delta
		# Drift back to facing the camera.
		if absf(_spin_vel) < 0.2:
			_spin = lerp_angle(_spin, 0.0, minf(1.0, delta * 1.5))
	body.rotation.y = _spin
	if _pose_cd > 0.0:
		_pose_cd -= delta
		if _pose_cd <= 0.0:
			body.play_pose("relaxed")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		_spin += event.relative.x * 0.01
		_spin_vel = event.relative.x * 0.6


# ------------------------------------------------------------------ world

func _build_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("2a1757")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.7, 0.9)
	e.ambient_light_energy = 0.3
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-35), deg_to_rad(-30), 0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	add_child(sun)
	var spot := OmniLight3D.new()
	spot.position = Vector3(1.6, 2.2, 1.5)
	spot.light_color = Color(1.0, 0.45, 0.8)
	spot.light_energy = 0.7
	spot.omni_range = 5.0
	add_child(spot)

	var stage := CylinderMesh.new()
	stage.top_radius = 0.9
	stage.bottom_radius = 0.95
	stage.height = 0.12
	var stage_mi := MeshInstance3D.new()
	stage_mi.mesh = stage
	stage_mi.position.y = -0.06
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color("ffd23f")
	stage_mi.material_override = sm
	add_child(stage_mi)
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	floor_mi.mesh = plane
	floor_mi.position.y = -0.12
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("3b2373")
	floor_mi.material_override = fm
	add_child(floor_mi)

	body = CartoonBody.new()
	body.name = "Body"
	body.stats = CartoonBodyStats.from_preset(Looks.build_preset(look.build))
	add_child(body)

	camera = Camera3D.new()
	camera.fov = 40
	camera.position = Vector3(-0.62, 1.1, 3.7)
	add_child(camera)
	camera.look_at(Vector3(-0.62, 0.98, 0))
	camera.current = true


# ------------------------------------------------------------------ UI

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.theme = UiTheme.get_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CREAM, UiTheme.INK, 5, 22, 8, 18))
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 28
	panel.offset_top = 28
	panel.offset_right = 28 + 720
	panel.offset_bottom = -28
	root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)

	var head := UiTheme.title_label("MAKE YOURSELF A MESS", 46, UiTheme.PINK)
	col.add_child(head)
	var name_row := HBoxContainer.new()
	var nl := _label("NAME", 24, UiTheme.INK)
	nl.custom_minimum_size.x = 120
	name_row.add_child(nl)
	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.placeholder_text = "Big Dave"
	_name_edit.max_length = 16
	_name_edit.text = UiBus.local_name if UiBus.local_name != "You" else ""
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_name_edit)
	col.add_child(name_row)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)
	for r in ROWS:
		var key: String = r[1]
		if key == "":
			var sec := _label(r[0], 30, UiTheme.PURPLE)
			rows.add_child(sec)
		elif key.begins_with("#"):
			rows.add_child(_color_row(r[0], key.substr(1)))
		elif key.begins_with("*"):
			rows.add_child(_label(r[0], 22, UiTheme.INK))
			rows.add_child(_multi_row(key.substr(1)))
		else:
			rows.add_child(_cycle_row(r[0], key))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	col.add_child(buttons)
	buttons.add_child(_big_button("RandomButton", "RANDOMIZE", UiTheme.YELLOW, func(): _randomize(false)))
	buttons.add_child(_big_button("ChaosButton", "FULL CHAOS", UiTheme.PINK, func(): _randomize(true)))
	var go := _big_button("DoneButton", "LET'S LIFT!", UiTheme.LIME, _done)
	buttons.add_child(go)

	_title = UiTheme.title_label("", 34, UiTheme.YELLOW)
	_title.name = "LookTitle"
	_title.anchor_left = 0.0
	_title.anchor_right = 1.0
	_title.offset_left = 760
	_title.offset_right = -70
	_title.offset_top = 40
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_title)
	var hint := _label("drag to spin  -  every pick is saved and shows up in co-op", 20, UiTheme.CREAM)
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = 760
	hint.offset_top = -60
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(hint)

	await get_tree().process_frame
	UiFx.idle_wobble(_title, 2.0, 2.6)
	go.grab_focus()


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if color == UiTheme.INK:
		l.add_theme_constant_override("outline_size", 0)
	return l


func _small_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(54, 46)
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.CYAN, UiTheme.INK, 3, 10, 3, 4))
	b.add_theme_stylebox_override("hover", UiTheme.box(UiTheme.CYAN.lightened(0.3), UiTheme.INK, 3, 10, 3, 4))
	b.add_theme_stylebox_override("pressed", UiTheme.box(UiTheme.YELLOW, UiTheme.INK, 3, 10, 3, 4))
	b.add_theme_color_override("font_color", UiTheme.INK)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _big_button(nm: String, text: String, color: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.name = nm
	b.text = text
	b.custom_minimum_size = Vector2(0, 66)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_stylebox_override("normal", UiTheme.box(color, UiTheme.INK, 4, 14, 5, 8))
	b.add_theme_stylebox_override("hover", UiTheme.box(color.lightened(0.25), UiTheme.INK, 4, 14, 5, 8))
	b.add_theme_stylebox_override("pressed", UiTheme.box(color.darkened(0.15), UiTheme.INK, 4, 14, 5, 8))
	b.add_theme_stylebox_override("focus", UiTheme.box(color.lightened(0.15), UiTheme.INK, 6, 14, 5, 8))
	b.add_theme_color_override("font_color", UiTheme.INK)
	b.add_theme_color_override("font_hover_color", UiTheme.INK)
	b.add_theme_color_override("font_focus_color", UiTheme.INK)
	b.pressed.connect(cb)
	UiFx.juice_button(b)
	return b


func _cycle_row(text: String, key: String) -> Control:
	var row := HBoxContainer.new()
	row.name = "Row_" + key
	var l := _label(text, 22, UiTheme.INK)
	l.custom_minimum_size.x = 200
	row.add_child(l)
	row.add_child(_small_button("<", func(): _cycle(key, -1)))
	var v := _label("", 22, UiTheme.INK)
	v.custom_minimum_size.x = 330
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.clip_text = true
	row.add_child(v)
	_value_labels[key] = v
	row.add_child(_small_button(">", func(): _cycle(key, 1)))
	if key == "voice":
		row.add_child(_small_button("TEST", func(): Looks.grunt_for(look, _rng.randf() < 0.4)))
	return row


func _color_row(text: String, key: String) -> Control:
	var row := HBoxContainer.new()
	row.name = "Row_" + key
	var l := _label(text, 22, UiTheme.INK)
	l.custom_minimum_size.x = 200
	row.add_child(l)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	row.add_child(flow)
	var list: Array = []
	var pal: Array = CharacterLook.COLORS[key]
	for i in pal.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(36, 36)
		b.focus_mode = Control.FOCUS_NONE
		if key == "skin":
			b.tooltip_text = CharacterLook.SKIN_NAMES[i]
		var idx := i
		b.pressed.connect(func(): _set_value(key, idx))
		flow.add_child(b)
		list.append(b)
	_swatches[key] = list
	return row


func _multi_row(key: String) -> Control:
	var grid := GridContainer.new()
	grid.name = "Row_" + key
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for e in CharacterLook.MULTI[key]:
		var b := Button.new()
		b.toggle_mode = true
		b.text = e[1]
		b.custom_minimum_size = Vector2(325, 42)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 18)
		b.add_theme_stylebox_override("normal", UiTheme.box(Color(1, 1, 1), UiTheme.INK, 3, 10, 2, 6))
		b.add_theme_stylebox_override("hover", UiTheme.box(Color(0.9, 0.95, 1), UiTheme.INK, 3, 10, 2, 6))
		b.add_theme_stylebox_override("pressed", UiTheme.box(UiTheme.LIME, UiTheme.INK, 3, 10, 2, 6))
		b.add_theme_stylebox_override("hover_pressed", UiTheme.box(UiTheme.LIME.lightened(0.2), UiTheme.INK, 3, 10, 2, 6))
		b.add_theme_color_override("font_color", UiTheme.INK)
		b.add_theme_color_override("font_pressed_color", UiTheme.INK)
		b.add_theme_color_override("font_hover_color", UiTheme.INK)
		b.add_theme_color_override("font_hover_pressed_color", UiTheme.INK)
		var id: String = e[0]
		b.toggled.connect(func(on): _toggle(key, id, on))
		grid.add_child(b)
		_toggles[key + "/" + id] = b
	return grid


# ------------------------------------------------------------------ changes

func _cycle(key: String, step: int) -> void:
	var opts: Array = CharacterLook.SINGLE[key]
	var i := 0
	for j in opts.size():
		if opts[j][0] == look[key]:
			i = j
	look[key] = opts[posmod(i + step, opts.size())][0]
	_changed(key)


func _set_value(key: String, value: Variant) -> void:
	look[key] = value
	_changed(key)


func _toggle(key: String, id: String, on: bool) -> void:
	var list: Array = look[key]
	if on and not list.has(id):
		list.append(id)
	elif not on:
		list.erase(id)
	_changed(key)


func _changed(key: String) -> void:
	Audio.play(&"ui_click")
	_refresh(true)
	if key == "voice":
		Looks.grunt_for(look, false)
	elif key == "build":
		body.play_pose("most_muscular")
		_pose_cd = 1.4
	elif _pose_cd <= 0.0 and _rng.randf() < 0.35:
		var showcase: Array = body.pose_names()
		body.play_pose(showcase[_rng.randi() % showcase.size()])
		_pose_cd = 1.2
	body.kick_jiggle(Vector3(0, -0.8, 0.3))


func _randomize(chaos: bool) -> void:
	look = CharacterLook.random_look(_rng, chaos)
	_refresh(true)
	Audio.play(&"jump_boing")
	body.play_pose("victory" if chaos else "double_biceps")
	_pose_cd = 1.3
	body.kick_jiggle(Vector3(0, 1.4, 0))
	if _title:
		UiFx.shake(_title, 12.0, 0.3)


func _refresh(animate: bool) -> void:
	look = CharacterLook.sanitize(look)
	LookDresser.dress(body, look)
	body.apply_preset(Looks.build_preset(look.build), not animate)
	for key in _value_labels:
		_value_labels[key].text = CharacterLook.display_name(key, look[key])
	for key in _swatches:
		var list: Array = _swatches[key]
		for i in list.size():
			var c := CharacterLook.color_of(key, i)
			var sel: bool = int(look[key]) == i
			var box := UiTheme.box(c, UiTheme.PINK if sel else UiTheme.INK, 5 if sel else 2, 18, 0, 0)
			list[i].add_theme_stylebox_override("normal", box)
			list[i].add_theme_stylebox_override("hover", box)
			list[i].add_theme_stylebox_override("pressed", box)
	for k in _toggles:
		var parts: PackedStringArray = k.split("/")
		_toggles[k].set_pressed_no_signal((look[parts[0]] as Array).has(parts[1]))
	if _title:
		_title.text = CharacterLook.title_for(look)


func _done() -> void:
	var n := _name_edit.text.strip_edges()
	if n != "":
		UiBus.local_name = n
	Looks.set_local_look(look)
	Audio.play(&"crowd_cheer")
	Looks.skip_title_once = true
	get_tree().change_scene_to_file(next_scene)


# ------------------------------------------------------------------ test hooks

func _cmd_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1]
	return out


func _take_shot(path: String) -> void:
	_pose_cd = 0.0
	for i in 90:
		await get_tree().process_frame
	var spin := float(_cmd_args().get("look-spin", "0"))
	_spin = spin
	_spin_vel = 0.0
	set_process(false)
	body.rotation.y = spin
	if _cmd_args().get("look-pose", "") != "":
		body.play_pose(_cmd_args()["look-pose"])
		for i in 60:
			await get_tree().process_frame
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
	get_tree().quit()
