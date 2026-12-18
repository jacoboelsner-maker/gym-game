## Demo: one cartoon body, a gym mirror, and sliders for every stat.
## Command-line extras (after "--"):
##   --shot=res://modules/body-morph/shot.png  save a screenshot after ~2.5 s and quit
##   --preset=bodybuilder   start with a preset
##   --pose=double_biceps   start in a pose
##   --cam=mirror           start with the camera behind the character
##   --rep=curl             loop reps of an exercise
extends Node3D

const Mirror := preload("res://modules/body-morph/demo/mirror.gd")

var body: CartoonBody
var cam: Camera3D
var sliders := {}
var _auto_train := false
var _auto_ex := "curl"
var _cam_mode := "front"
var _shot_path := ""
var _loop_rep := ""
var _day_label: Label
var _reps := 0


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_build_world()
	body = CartoonBody.new()
	body.name = "CartoonBody"
	add_child(body)
	if args.has("preset"):
		body.apply_preset(args.preset, true)
	if args.has("pose"):
		body.play_pose(args.pose)
	if args.has("oil"):
		body.oil = float(args.oil)
	_build_ui()
	if args.get("cam", "") == "mirror":
		_toggle_mirror_view()
	_set_camera()
	if args.has("rep"):
		_loop_rep = args.rep
	if args.has("shot"):
		_shot_path = args.shot
		_take_shot_later(float(args.get("delay", "2.5")))


func _take_shot_later(sec: float) -> void:
	await get_tree().create_timer(sec).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(_shot_path)
	print("saved ", _shot_path)
	get_tree().quit()


func _process(_delta: float) -> void:
	if (_auto_train or _loop_rep != "") and not body.is_busy():
		var ex := _loop_rep if _loop_rep != "" else _auto_ex
		body.do_rep(ex, 0.015 if _auto_train else 0.0)
		_reps += 1
		if _auto_train and _reps % 8 == 0:
			var order := ["curl", "squat", "press"]
			_auto_ex = order[(order.find(_auto_ex) + 1) % order.size()]
	for n in sliders:
		var s: HSlider = sliders[n]
		if not s.has_focus() and absf(s.value - body.get_stat(n)) > 0.001:
			s.set_value_no_signal(body.get_stat(n))
	if _day_label:
		_day_label.text = "Reps: %d   Pump: %d%%" % [_reps, int(body.pump * 100)]


# ------------------------------------------------------------ world

func _toon_mat(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CartoonBody.TOON_SHADER
	m.set_shader_parameter("albedo", c)
	m.set_shader_parameter("rim_amount", 0.0)
	return m


func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.75, 0.95)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.58, 0.75)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.light_energy = 0.8
	sun.light_color = Color(1.0, 0.96, 0.9)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 12.0
	add_child(sun)
	# Gym ceiling light near the mirror, so a body facing the mirror is not in shadow.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, 200, 0)
	fill.light_energy = 0.55
	fill.light_color = Color(1.0, 0.9, 0.85)
	add_child(fill)

	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(14, 14)
	floor_mi.mesh = pm
	floor_mi.material_override = _toon_mat(Color(0.6, 0.47, 0.36))
	add_child(floor_mi)
	# rubber gym mat
	var mat_mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.6, 0.02, 2.6)
	mat_mi.mesh = bm
	mat_mi.position = Vector3(0, 0.01, 0)
	mat_mi.material_override = _toon_mat(Color(0.18, 0.18, 0.22))
	add_child(mat_mi)

	var wall := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(14, 4, 0.2)
	wall.mesh = wm
	wall.position = Vector3(0, 2, -2.1)
	wall.material_override = _toon_mat(Color(0.62, 0.72, 0.78))
	add_child(wall)

	var mirror := Mirror.new()
	mirror.size = Vector2(2.6, 2.1)
	mirror.position = Vector3(0, 1.2, -1.98)
	add_child(mirror)

	cam = Camera3D.new()
	cam.fov = 40
	add_child(cam)
	cam.make_current()


func _set_camera() -> void:
	if _cam_mode == "front":
		cam.position = Vector3(1.5, 1.35, 3.9)
		cam.look_at(Vector3(0.2, 1.0, 0))
	else:
		cam.position = Vector3(1.3, 1.6, 2.5)
		cam.look_at(Vector3(-0.45, 1.15, -1.9))


func _toggle_mirror_view() -> void:
	_cam_mode = "mirror" if _cam_mode == "front" else "front"
	body.face_yaw(180.0 if _cam_mode == "mirror" else 0.0)
	_set_camera()


# ------------------------------------------------------------ UI

func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	return b


func _flow(parent: Control) -> HFlowContainer:
	var f := HFlowContainer.new()
	parent.add_child(f)
	return f


func _heading(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	parent.add_child(l)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.position = Vector2(12, 12)
	panel.custom_minimum_size = Vector2(380, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.12, 0.85)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)

	var title := Label.new()
	title.text = "BODY MORPH LAB"
	title.add_theme_font_size_override("font_size", 24)
	v.add_child(title)
	_day_label = Label.new()
	v.add_child(_day_label)

	_heading(v, "Body presets")
	var pf := _flow(v)
	for p in CartoonBodyStats.PRESETS:
		_button(pf, p.capitalize(), func(): body.apply_preset(p))
	_button(pf, "Random", func():
		var d := {}
		for n in CartoonBodyStats.NAMES:
			d[n] = randf()
		body.apply_stats_dict(d))

	_heading(v, "Stats (0 = none, 1 = cartoon max)")
	var grid := GridContainer.new()
	grid.columns = 2
	v.add_child(grid)
	for n in CartoonBodyStats.NAMES:
		var l := Label.new()
		l.text = n.capitalize()
		l.custom_minimum_size = Vector2(90, 0)
		grid.add_child(l)
		var s := HSlider.new()
		s.min_value = 0
		s.max_value = 1
		s.step = 0.01
		s.custom_minimum_size = Vector2(250, 22)
		s.value = body.get_stat(n)
		s.value_changed.connect(func(val): body.set_stat(n, val, true))
		grid.add_child(s)
		sliders[n] = s
	var ol := Label.new()
	ol.text = "Body oil"
	grid.add_child(ol)
	var os := HSlider.new()
	os.min_value = 0
	os.max_value = 1
	os.step = 0.01
	os.value = body.oil
	os.custom_minimum_size = Vector2(250, 22)
	os.value_changed.connect(func(val): body.oil = val)
	grid.add_child(os)

	_heading(v, "Mirror poses")
	var mf := _flow(v)
	_button(mf, "Relax", func(): body.play_pose("relaxed"))
	for p in body.pose_names():
		_button(mf, p.capitalize(), func(): body.play_pose(p))
	_button(mf, "Turn to mirror", _toggle_mirror_view)

	_heading(v, "Workout")
	var wf := _flow(v)
	for ex in CartoonBodyPoses.EXERCISES:
		_button(wf, "1 %s rep" % ex, func(): body.do_rep(ex, 0.02))
	_button(wf, "Pump!", func(): body.add_pump(1.0))
	var at := CheckButton.new()
	at.text = "Auto-train (watch it grow)"
	at.focus_mode = Control.FOCUS_NONE
	at.toggled.connect(func(on):
		_auto_train = on
		if on:
			body.play_pose("relaxed"))
	v.add_child(at)
