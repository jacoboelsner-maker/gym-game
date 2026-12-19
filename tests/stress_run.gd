extends Node
## Plays the real gym with graphics for a while like a chaotic human: walks,
## jumps, throws stuff, lifts, eats, opens menus, sleeps through days. Logs
## frame time, node/object counts and every error, so slowdowns and leaks show.
## Run: xvfb-run godot --path . --rendering-driver opengl3 res://tests/stress_run.tscn -- --seconds=120

var game
var t := 0.0
var _log_t := 0.0
var _act_t := 0.0
var _rng := RandomNumberGenerator.new()
var _frames := 0
var _worst := 0.0
var _seconds := 90.0
var _held: Array = []


func _ready() -> void:
	_rng.seed = 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seconds="):
			_seconds = float(a.split("=")[1])
	await get_tree().process_frame
	game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://stress_save.json"
	game.shop_save_path = "user://stress_shop.json"
	for p in [game.save_path, game.shop_save_path, "user://stress_save_events.json", "user://stress_save_swolelord.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().root.add_child(game)
	print("STRESS start")


func _process(delta: float) -> void:
	if game == null or not is_instance_valid(game):
		return
	t += delta
	_frames += 1
	_worst = maxf(_worst, delta)
	_log_t += delta
	if _log_t >= 2.0:
		print("PERF t=%5.1f fps=%5.1f worst_ms=%6.1f proc_ms=%5.2f phys_ms=%5.2f nodes=%d objs=%d draws=%d prims=%d bodies=%d mem_mb=%.1f day=%d" % [
			t, _frames / _log_t, _worst * 1000.0,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			Performance.get_monitor(Performance.OBJECT_COUNT),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			int(game.sim.day) if game.sim else -1])
		_log_t = 0.0
		_frames = 0
		_worst = 0.0
	_act_t -= delta
	if _act_t <= 0.0:
		_act_t = _rng.randf_range(0.2, 1.2)
		_act()
	if t > _seconds:
		print("STRESS done")
		get_tree().quit()


func _press(action: String, hold := 0.1) -> void:
	Input.action_press(action)
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().create_timer(hold).timeout
	Input.action_release(action)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


func _act() -> void:
	for a in _held:
		Input.action_release(a)
	_held.clear()
	if game.sim.is_set_active():
		# Mash like a human for a moment, sometimes rack.
		for i in 6:
			_press("lift_push", 0.04)
			await get_tree().create_timer(0.09).timeout
		if _rng.randf() < 0.15:
			_press("lift_rack")
		return
	if game.shop_ui:
		_press("ui_cancel")
		return
	if game.mirror:
		for i in 3:
			_press("solo_pose_%d" % _rng.randi_range(0, 3), 0.3)
		if _rng.randf() < 0.2:
			_press("posing_back")
		return
	if game.posedown:
		_press("vote_skip")
		_press("vote_next")
		_press("vote_confirm")
		return
	var r := _rng.randf()
	if r < 0.45:
		var dirs := ["move_forward", "move_back", "move_left", "move_right"]
		var d: String = dirs[_rng.randi_range(0, 3)]
		Input.action_press(d)
		_held.append(d)
		if _rng.randf() < 0.3:
			_press("jump")
	elif r < 0.6:
		# Teleport next to a random station / fridge / mirror and use it.
		var pts := get_tree().get_nodes_in_group("station_use_point")
		if not pts.is_empty():
			var p: Node3D = pts[_rng.randi_range(0, pts.size() - 1)]
			game.player.global_position = p.global_position + Vector3(0, 0.1, 0)
			await get_tree().create_timer(0.15).timeout
			_press("interact")
	elif r < 0.7:
		_press("interact")
		await get_tree().create_timer(0.3).timeout
		_press("throw")
	elif r < 0.75:
		_press("flop")
	elif r < 0.8:
		_press("open_shop")
	elif r < 0.85:
		_press("chaos_up")
	elif r < 0.88:
		game._start_mirror_session()
	elif r < 0.92:
		# Skip time: done for today -> sleep / posedown / new day.
		_press("end_day")
	elif r < 0.95:
		_press("ui_pause")
		await get_tree().create_timer(0.3).timeout
		_press("ui_pause")
	else:
		_press("weight_up")
