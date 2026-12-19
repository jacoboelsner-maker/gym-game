extends Node
## Glitch hunt: boots the gym the way the real game does (title screen and all),
## then plays it with real key presses and takes a screenshot at every step.
## A watcher logs anything odd each physics frame (falling through the floor,
## camera inside the head, props flung out of the garage, NaNs).
## Run: xvfb-run -a godot --path . --rendering-driver opengl3 res://tests/glitch_tour.tscn -- <out_dir>

var out := "/tmp/glitch_tour"
var game: Node3D
var n := 0
var notes: Array[String] = []
var _seen := {}


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and not args[0].begins_with("--"):
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	for f in ["user://save_local.json", "user://shop_local.json", "user://save_local_loop.json", "user://save_local_events.json", "user://save_local_swolelord.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	process_mode = Node.PROCESS_MODE_ALWAYS
	game = load("res://game/gym_game.tscn").instantiate()
	get_tree().root.add_child.call_deferred(game)
	await get_tree().process_frame
	await get_tree().process_frame
	# Embedded scenes skip the title screen; put it up like the real boot does.
	var pol0 = game.get_node("Polish")
	pol0.title = PolishTitleScreen.new(pol0)
	pol0.top_layer.add_child(pol0.title)
	await _wait(1.5)
	await _shot("title")
	var pol = game.get_node("Polish")
	if pol.title:
		pol.title.start_game()
	await _wait(1.8)
	await _shot("game_start")
	var p: GymPlayer = game.player

	# --- moving around
	_hold(&"move_forward", true)
	await _wait(1.0)
	await _shot("walking_forward")
	_hold(&"move_left", true)
	await _wait(0.6)
	await _shot("walking_diag")
	_hold(&"move_forward", false)
	_hold(&"move_left", false)
	await _wait(0.4)
	await _shot("stopped")
	_tap(KEY_SPACE)
	await _wait(0.25)
	await _shot("jump_air")
	await _wait(1.0)
	_look(1.2, 0.0)
	await _wait(0.3)
	await _shot("look_turned")
	_look(0.0, 0.5)
	await _wait(0.3)
	await _shot("look_down")
	_look(0.0, -1.2)
	await _wait(0.3)
	await _shot("look_up")
	_look(-1.2, 0.7)

	# --- every station: walk to it, press E, mash space a while, then rack
	for st in ["squat", "bench", "deadlift", "dumbbell", "pullup"]:
		var use := _station(st)
		if use == null:
			_note("no use point for station " + st)
			continue
		p.global_position = use.global_position + use.global_basis.z * 0.0 + Vector3(0, 0.1, 0)
		await _wait(0.4)
		await _shot("at_%s_prompt" % st)
		_tap(KEY_E)
		await _wait(0.3)
		if not game.sim.is_set_active():
			_note("pressing E at %s did not start a set (target=%s)" % [st, str(game._target.get("station", "none"))])
			continue
		await _shot("set_%s_start" % st)
		for i in 14:
			_tap(KEY_SPACE)
			_tap(KEY_Q if i % 2 == 0 else KEY_E)
			await _wait(0.12)
		await _shot("set_%s_mid" % st)
		await _wait(1.0)
		_tap(KEY_R)
		await _wait(0.5)
		await _shot("set_%s_racked" % st)
		if game.sim.is_set_active():
			_note("R did not rack the %s set" % st)
		if p.input_locked:
			_note("player still locked after racking %s" % st)
		# walk away to see that you can move after a set
		var before := p.global_position
		_hold(&"move_back", true)
		await _wait(0.6)
		_hold(&"move_back", false)
		if p.global_position.distance_to(before) < 0.3:
			_note("could not walk away after %s set (moved %.2f m)" % [st, p.global_position.distance_to(before)])
		if p.is_ragdoll:
			await _wait(3.0)

	# --- props: pick up the nearest one, throw it
	var prop: ChaosProp = null
	var best := 999.0
	for q in get_tree().get_nodes_in_group("chaos_props"):
		var d: float = (q as Node3D).global_position.distance_to(p.global_position)
		if d < best:
			best = d
			prop = q
	if prop:
		p.global_position = prop.global_position + Vector3(0.6, 0.3, 0.6)
		await _wait(0.4)
		await _shot("near_prop_%s" % prop.name)
		_tap(KEY_E)
		await _wait(0.4)
		await _shot("holding_prop")
		if p.held == null:
			_note("E next to %s did not pick it up (target=%s)" % [prop.name, game._target.get("kind", "none")])
		_click()
		await _wait(0.1)
		_click()
		await _wait(0.6)
		await _shot("threw_prop")
	else:
		_note("no chaos_prop in the gym")

	# --- flop
	_tap(KEY_R)
	await _wait(0.6)
	await _shot("flop")
	await _wait(3.5)
	await _shot("after_flop")
	if p.is_ragdoll:
		_note("still ragdolled 4 s after a flop")

	# --- fridge
	var fridge: Node3D = get_tree().get_first_node_in_group("food_spot")
	p.global_position = fridge.global_position + Vector3(0, 0.1, 0)
	await _wait(0.4)
	await _shot("fridge_prompt")
	_tap(KEY_DOWN)
	_tap(KEY_E)
	await _wait(0.6)
	await _shot("ate")

	# --- mirror
	var pose: Node3D = get_tree().get_first_node_in_group("pose_spot")
	p.global_position = pose.global_position + Vector3(0, 0.1, 0)
	await _wait(0.4)
	await _shot("mirror_prompt")
	_tap(KEY_E)
	await _wait(1.0)
	await _shot("mirror_open")
	_tap(KEY_ENTER)
	for i in 40:
		_tap([KEY_D, KEY_F, KEY_J, KEY_K][i % 4])
		await _wait(0.15)
	await _shot("mirror_mid")
	await _wait(6.0)
	await _shot("mirror_late")
	if game.mirror:
		_tap(KEY_ESCAPE)
		await _wait(0.6)
	await _shot("mirror_closed")
	if game.mirror:
		_note("mirror still open after Esc")

	# --- pause and shop
	_tap(KEY_ESCAPE)
	await _wait(0.5)
	await _shot("pause")
	_tap(KEY_ESCAPE)
	await _wait(0.5)
	await _shot("unpaused")
	if get_tree().paused:
		_note("still paused after a second Esc")
		get_tree().paused = false
	_tap(KEY_B)
	await _wait(0.5)
	await _shot("shop")
	_tap(KEY_B)
	await _wait(0.4)
	await _shot("shop_closed")

	# --- end the day: sleep, posedown, vote
	_tap(KEY_N)
	for i in 14:
		await _wait(1.0)
		await _shot("night_%02d" % i)
		if game.posedown:
			_tap(KEY_ENTER)
	for i in 10:
		if game.posedown == null:
			break
		_tap(KEY_D)
		_tap(KEY_ENTER)
		await _wait(1.0)
		await _shot("vote_%02d" % i)
	await _wait(2.0)
	await _shot("day2")
	if game.sim.day < 2:
		_note("day did not flip after N (day=%d)" % game.sim.day)
	_hold(&"move_forward", true)
	await _wait(0.8)
	_hold(&"move_forward", false)
	await _shot("day2_walk")

	print("---- GLITCH NOTES (%d) ----" % notes.size())
	for s in notes:
		print("NOTE ", s)
	get_tree().quit()


func _physics_process(_d: float) -> void:
	if game == null or not is_instance_valid(game) or game.get("player") == null:
		return
	var p: GymPlayer = game.player
	var pos := p.global_position
	if not pos.is_finite():
		_note_once("nan", "player position is NaN")
	if pos.y < -0.5:
		_note_once("fell", "player fell below the floor (y=%.2f)" % pos.y)
	if pos.y > 4.0 and not p.is_ragdoll:
		_note_once("high", "player high in the air (y=%.2f)" % pos.y)
	var cam := get_viewport().get_camera_3d()
	if cam == p.camera:
		var cd := cam.global_position.distance_to(p.get_focus_point())
		if cd < 0.7:
			_note_once("camclose%d" % int(Time.get_ticks_msec() / 2000), "camera only %.2f m from the head" % cd)
	for q in get_tree().get_nodes_in_group("chaos_props"):
		var qp: Vector3 = (q as Node3D).global_position
		if not qp.is_finite() or qp.y < -1.0 or absf(qp.x) > 30 or absf(qp.z) > 30:
			_note_once("prop" + str(q.get_instance_id()), "prop %s escaped to %s" % [q.name, str(qp)])
		if q is RigidBody3D and (q as RigidBody3D).linear_velocity.length() > 25.0:
			_note_once("fast" + str(q.get_instance_id()), "prop %s moving %.0f m/s" % [q.name, (q as RigidBody3D).linear_velocity.length()])


func _note_once(key: String, s: String) -> void:
	if _seen.has(key):
		return
	_seen[key] = true
	_note(s)


func _note(s: String) -> void:
	var t := "[shot %d] %s" % [n, s]
	notes.append(t)
	print("NOTE ", t)


func _station(st: String) -> Node3D:
	for u in get_tree().get_nodes_in_group("station_use_point"):
		if u.get_meta("station", "") == st:
			return u
	return null


func _hold(action: StringName, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _tap(key: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = key
		e.keycode = key
		e.pressed = down
		Input.parse_input_event(e)
		await get_tree().process_frame
		await get_tree().process_frame


func _click() -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = Vector2(640, 360)
		Input.parse_input_event(e)
		await get_tree().process_frame


func _look(dx: float, dy: float) -> void:
	var e := InputEventMouseMotion.new()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	e.relative = Vector2(dx, dy) / (GymPlayer.MOUSE_SENS * float(Settings.get_value("mouse_sensitivity")))
	Input.parse_input_event(e)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _shot(label: String) -> void:
	n += 1
	await RenderingServer.frame_post_draw
	var path := "%s/%02d_%s.png" % [out, n, label]
	get_tree().root.get_texture().get_image().save_png(path)
	print("shot ", path)
