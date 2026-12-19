extends Node
## Checks (and optionally photographs) the cartoon body's walk / run / jump /
## idle / carry animation from body_motion.gd.
## Test:   godot --headless --path . res://tests/body_motion_test.tscn
## Shots:  xvfb-run godot --path . --rendering-driver opengl3 res://tests/body_motion_test.tscn -- <out_dir>
## Shots write one contact sheet per row (walk, run, jump, idle/carry, looks).

var fails := 0
var out := ""
var mover: Node3D
var body: CartoonBody
var cam: Camera3D
var _vy := 0.0
var _speed := 0.0
var _jumping := false
var _turn := 0.0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	get_tree().create_timer(90.0).timeout.connect(func():
		print("FAIL  timed out"); get_tree().quit(1))
	_build_world()
	await _frames(5)

	# --- standing still: no stride, feet planted, idle breathing moves the chest
	await _secs(1.0)
	check(body.motion.gait < 0.05, "standing still = no walk (gait %.2f)" % body.motion.gait)
	var c0: Vector3 = body._springs["chest"].cur
	await _secs(0.7)
	check(body._springs["chest"].cur.distance_to(c0) > 0.001, "idle breathing moves the chest")

	# --- walk: feet alternate, hips bob, arms swing opposite the legs
	_speed = 1.8
	await _secs(1.2)
	check(body.motion.gait > 0.9, "walking blends in (gait %.2f)" % body.motion.gait)
	check(body.motion.run < 0.2, "walking is not running (run %.2f)" % body.motion.run)
	var fz_l := []
	var arm_l := []
	var hips_y := []
	for i in 40:
		await _frames(1)
		fz_l.append(body.motion.foot["l"].z)
		arm_l.append(body._springs["shoulder_l"].cur.x)
		hips_y.append(body._hips.position.y)
	check(fz_l.max() > 0.08 and fz_l.min() < -0.08, "left foot steps forward and back (%.2f..%.2f)" % [fz_l.min(), fz_l.max()])
	check(hips_y.max() - hips_y.min() > 0.01, "hips bob while walking")
	# arm swings opposite the same-side leg: correlation should be positive
	# (foot forward = +z, arm back = +x rotation).
	var corr := 0.0
	for i in fz_l.size():
		corr += fz_l[i] * arm_l[i]
	check(corr > 0.0, "arms swing opposite the legs")
	if out != "":
		await _sheet("walk", 6, 0.09, Vector3(3.2, 1.1, 0), true)

	# --- run: bigger stride, more lean
	_speed = 6.0
	await _secs(1.2)
	check(body.motion.run > 0.8, "fast = running (run %.2f)" % body.motion.run)
	check(body._springs["spine"].cur.x > 0.08, "leans forward when running")
	var steps := [0]
	body.motion.footstep.connect(func(_s): steps[0] += 1)
	await _secs(1.0)
	check(steps[0] >= 3, "footstep events fire (%d in 1s)" % steps[0])
	if out != "":
		await _sheet("run", 6, 0.06, Vector3(3.2, 1.1, 0), true)

	# --- turn: lean into the corner
	_turn = 2.5
	await _secs(0.6)
	check(absf(body.motion.lean.z) > 0.08, "leans into turns (%.2f)" % body.motion.lean.z)
	_turn = 0.0
	_speed = 0.0
	await _secs(1.5)

	# --- jump: knees up in the air, squash on landing
	var frames := []
	_jump()
	await _secs(0.25)
	check(body.motion.air > 0.8, "in the air after a jump (%.2f)" % body.motion.air)
	check(body.motion.foot["l"].y > 0.15, "knees come up in the air")
	if out != "":
		frames.append(await _grab(Vector3(3.2, 1.1, 0)))
	await _secs(0.4)
	if out != "":
		frames.append(await _grab(Vector3(3.2, 1.1, 0)))
	var min_sq := 1.0
	while _jumping:
		await _frames(1)
	for i in 12:
		await _frames(1)
		min_sq = minf(min_sq, body._squash)
		if i == 3 and out != "":
			frames.append(await _grab(Vector3(3.2, 1.1, 0)))
	check(min_sq < -0.05, "squashes on landing (%.2f)" % min_sq)
	await _secs(0.6)

	# --- carry
	body.carrying = true
	_speed = 2.0
	await _secs(1.0)
	check(body._springs["shoulder_l"].cur.x < -0.8, "arms reach forward when carrying")
	if out != "":
		frames.append(await _grab(Vector3(3.2, 1.1, 0)))
		_save_sheet("jump_carry", frames)
	body.carrying = false
	_speed = 0.0
	await _secs(1.0)

	# --- posing turns the arm swing off
	body.play_pose("double_biceps")
	_speed = 2.0
	await _secs(1.0)
	var sh: Vector3 = body._springs["shoulder_l"].cur
	check(sh.z > deg_to_rad(70), "pose still wins over the walk arm swing")
	body.play_pose("relaxed")
	_speed = 0.0
	await _secs(1.0)

	# --- teleport (snap to a station) is not a sprint
	mover.position += Vector3(0, 0, 30)
	await _frames(2)
	check(body.motion.speed < 2.0, "teleports don't trigger a run (%.2f)" % body.motion.speed)

	# --- lifts: set position holds, a rep comes back to it
	body.do_rep("squat")
	await _secs(0.5)
	check(body.current_lift() == "squat" and body._barbell != null and body._barbell.visible, "squat set: barbell in hands")
	await _secs(1.6)
	check(not body.is_busy(), "rep finishes")
	body.begin_set("bench")
	await _secs(0.8)
	check(body._body_rot.x < -80.0, "bench: lies down (%.0f deg)" % body._body_rot.x)
	body.play_pose("relaxed")
	await _secs(1.0)
	check(absf(body._body_rot.x) < 5.0 and not body._barbell.visible, "gets back up and puts the bar away")
	if out != "":
		var imgs := []
		for lift in ["squat", "curl", "press"]:
			body.begin_set(lift)
			await _secs(0.6)
			imgs.append(await _grab(Vector3(2.2, 1.2, 2.2)))
			body.do_rep(lift)
			await _secs(float(CartoonBodyPoses.LIFTS[lift]["go"]) + 0.05)
			imgs.append(await _grab(Vector3(2.2, 1.2, 2.2)))
			await _secs(1.2)
		body.play_pose("relaxed")
		_save_sheet("lifts", imgs)
		await _looks_sheet()
	print("body_motion_test: %d failed" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func _physics_process(delta: float) -> void:
	if mover == null:
		return
	mover.rotation.y += _turn * delta
	var fwd := mover.global_basis.z
	mover.position += fwd * _speed * delta
	if _jumping:
		_vy -= 9.8 * delta
		mover.position.y += _vy * delta
		if mover.position.y <= 0.0:
			mover.position.y = 0.0
			_jumping = false
			body.grounded = 1


func _jump() -> void:
	_jumping = true
	_vy = 5.0
	body.grounded = 0


func _build_world() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.75, 0.95)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.78, 0.9)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(35), 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.1
	add_child(sun)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.3, 0.4, 0.6)
	floor_mi.material_override = fm
	add_child(floor_mi)
	mover = Node3D.new()
	add_child(mover)
	body = CartoonBody.new()
	mover.add_child(body)
	body.stats = CartoonBodyStats.from_preset("gym_bro")
	body.grounded = 1
	cam = Camera3D.new()
	cam.fov = 40
	add_child(cam)
	cam.current = true


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _secs(s: float) -> void:
	await get_tree().create_timer(s).timeout


## Side-on camera following the body. offset is in the mover's frame.
func _aim(offset: Vector3) -> void:
	var target := mover.global_position + Vector3(0, 0.95, 0)
	cam.global_position = mover.global_transform * offset
	cam.look_at(target, Vector3.UP)


func _grab(offset: Vector3) -> Image:
	_aim(offset)
	await RenderingServer.frame_post_draw
	_aim(offset)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	img = img.get_region(Rect2i(w / 2 - h * 3 / 8, 0, h * 3 / 4, h))
	img.resize(300, 400)
	return img


func _sheet(sheet_name: String, n: int, gap: float, offset: Vector3, side := false) -> void:
	var imgs := []
	for i in n:
		imgs.append(await _grab(offset))
		await _secs(gap)
	_save_sheet(sheet_name, imgs)


func _save_sheet(sheet_name: String, imgs: Array) -> void:
	var sheet := Image.create(300 * imgs.size(), 400, false, Image.FORMAT_RGBA8)
	for i in imgs.size():
		var im: Image = imgs[i]
		im.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(im, Rect2i(0, 0, 300, 400), Vector2i(i * 300, 0))
	sheet.save_png(out + "/" + sheet_name + ".png")
	print("wrote ", out + "/" + sheet_name + ".png")


## Front three-quarter view of each body preset, standing in idle.
func _looks_sheet() -> void:
	var imgs := []
	for preset in CartoonBodyStats.PRESETS.keys():
		body.apply_preset(preset, true)
		await _secs(0.6)
		imgs.append(await _grab(Vector3(1.3, 1.25, 2.6)))
	_save_sheet("looks", imgs)
