extends Node
## Headless check of the guided tutorial (game/tutorial_mode.gd): TUTORIAL is the
## title's default only on first play, each step locks the rest of the gym,
## and after the first night it's the regular game on the same save.
## Run: godot --headless --path . res://tests/tutorial_mode_test.tscn

const SAVE := "user://tutorial_test_save.json"
var fails := 0
var _backup = null   # the player's real tutorial progress, put back at the end


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	if FileAccess.file_exists(GymTutorialMode.PROGRESS_PATH):
		_backup = FileAccess.get_file_as_string(GymTutorialMode.PROGRESS_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GymTutorialMode.PROGRESS_PATH))
	for f in [SAVE, "user://tutorial_test_shop.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
		for suffix in ["_loop", "_theme", "_swolelord", "_mates", "_events"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f.get_basename() + suffix + ".json"))

	# --- first play: TUTORIAL is the default; afterwards it isn't.
	check(GymTutorialMode.is_first_play(), "fresh install counts as first play")
	var game = await _load_game()
	var polish: GamePolish = null
	for c in game.get_children():
		if c is GamePolish:
			polish = c
	var title := PolishTitleScreen.new(polish)
	polish.top_layer.add_child(title)
	await get_tree().process_frame
	check(title._menu.get_child(0).text.begins_with("TUTORIAL"), "first play: TUTORIAL is the top button (%s)" % title._menu.get_child(0).text)
	await get_tree().process_frame
	check(get_viewport().gui_get_focus_owner() == title._menu.get_child(0), "first play: TUTORIAL has the focus")
	title.queue_free()
	polish.title = null
	GymTutorialMode.mark_played()
	check(not GymTutorialMode.is_first_play(), "after starting once, it's not first play")
	title = PolishTitleScreen.new(polish)
	polish.top_layer.add_child(title)
	await get_tree().process_frame
	var labels := title._menu.get_children().map(func(b): return b.text)
	check(not str(labels[0]).begins_with("TUTORIAL") and labels.has("TUTORIAL"), "later: START/CONTINUE is the default, TUTORIAL still in the menu (%s)" % [labels])
	title.queue_free()
	polish.title = null
	await get_tree().process_frame

	# --- tutorial requested: the next gym load runs the guided day.
	GymTutorialMode.request(SAVE)
	game.queue_free()
	await get_tree().process_frame
	game = await _load_game()
	var guide: GymTutorialMode = game.guide
	var player: Node3D = game.player
	check(guide.active and guide.step == 0, "guided tutorial starts at step 1")
	check(not game.tutorial.active, "loose first-day tips step aside")
	check(guide._card != null and guide._card.visible, "tutorial card is up")

	# Locked: N, the shop, and the wrong spot.
	game._on_day_done(true)
	check(not game.sim.done_for_day, "N is locked during the tutorial")
	game._unhandled_input(_action_event("open_shop"))
	check(game.shop_ui == null, "shop is locked until its step")
	var fridge: Node3D = get_tree().get_first_node_in_group("food_spot")
	await _stand_at(player, fridge)
	var kcal: float = game.sim.kcal_today
	game._interact()
	check(game.sim.kcal_today == kcal, "can't eat before the lesson gets there")
	check(str(game.hud._prompt.text).begins_with("[TUTORIAL]"), "prompt points you elsewhere (%s)" % game.hud._prompt.text)

	# Step 1: walk.
	for i in 30:
		player.global_position += Vector3(0.2, 0, 0)
		await get_tree().process_frame
	check(guide.step == 1, "walking ticks off step 1")
	check(guide._arrow.visible, "arrow points at the bench")

	# Step 2: wrong station is locked, bench works.
	var bench: Node3D
	var squat: Node3D
	for n in get_tree().get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") == "bench":
			bench = n
		elif n.get_meta("station", "") == "squat":
			squat = n
	if squat:
		await _stand_at(player, squat)
		game._interact()
		check(not game.sim.is_set_active(), "squat rack is locked while the lesson says bench")
	await _stand_at(player, bench)
	game._interact()
	check(game.sim.is_set_active() and guide.step == 2, "bench set starts, on to DO A REP")

	# Racking before a rep sends you back to the bench.
	game._end_set()
	check(guide.step == 1, "racking with zero reps goes back to the bench step")
	game._interact()
	check(guide.step == 2, "bench again")
	_play_rep(game)
	check(guide.step == 3, "a rep ticks off DO A REP")
	game._next_rep_in = -1.0
	game._end_set()
	check(guide.step == 4, "racking ticks off RACK THE BAR")

	# Step 5: eat.
	await _stand_at(player, fridge)
	game._interact()
	check(guide.step == 5, "eating ticks off EAT")

	# Step 6: pose.
	var pose_spot: Node3D = get_tree().get_first_node_in_group("pose_spot")
	await _stand_at(player, pose_spot)
	game._interact()
	var solo = game.mirror
	check(solo != null, "mirror opens on the POSE step")
	if solo:
		solo.auto_play = true
		var guard := 0
		while solo.state == "play" and guard < 4000:
			guard += 1
			solo.step(1.0 / 60.0)
		solo.close()
	check(guide.step == 6, "posing ticks off POSE")

	# Step 7: shop. N still locked.
	game._on_day_done(true)
	check(not game.sim.done_for_day, "N still locked on the shop step")
	game._unhandled_input(_action_event("open_shop"))
	check(game.shop_ui != null, "shop opens on its step")
	await get_tree().process_frame
	game._close_shop()
	await get_tree().process_frame
	await get_tree().process_frame
	check(guide.step == 7, "closing the shop ticks off GO SHOPPING")

	# Step 8: everything unlocked; N ends the day and the tutorial.
	var squat_ok := true
	if squat:
		await _stand_at(player, squat)
		game._interact()
		squat_ok = game.sim.is_set_active()
		game._end_set()
	check(squat_ok, "last step: every station is unlocked")
	check(GymTutorialMode.load_progress().get("step", -1) == 7, "progress is saved")
	game._on_day_done(true)
	await get_tree().process_frame
	check(game.sim.day == 2, "N flips the day")
	check(not bool(GymTutorialMode.load_progress().get("active", true)), "tutorial marked finished")
	var t0 := Time.get_ticks_msec()
	while not guide._shown_done and Time.get_ticks_msec() - t0 < 6000:
		await get_tree().process_frame
	check(guide._shown_done, "TUTORIAL COMPLETE card shows after the vote")

	# Reload: same save, regular game, no guide.
	game.queue_free()
	await get_tree().process_frame
	game = await _load_game()
	check(not game.guide.active and game.sim.day == 2, "next load is the regular game on the same save (day %d)" % game.sim.day)
	game._unhandled_input(_action_event("open_shop"))
	check(game.shop_ui != null, "shop open any time after the tutorial")
	game._close_shop()

	# A tutorial asked for another save doesn't hijack this one.
	GymTutorialMode.request("user://other_save.json")
	game.queue_free()
	await get_tree().process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	game = await _load_game()
	check(not game.guide.active, "tutorial is tied to the save it was picked for")
	# Skip (pause menu > SKIP TUTORIAL) unlocks everything.
	GymTutorialMode.request(SAVE)
	game.queue_free()
	await get_tree().process_frame
	game = await _load_game()
	check(game.guide.active, "tutorial resumes on its own save")
	game.guide.skip()
	game._unhandled_input(_action_event("open_shop"))
	check(not game.guide.active and game.shop_ui != null, "skipping unlocks everything")
	game._close_shop()

	_finish()


func _finish() -> void:
	if _backup != null:
		var f := FileAccess.open(GymTutorialMode.PROGRESS_PATH, FileAccess.WRITE)
		f.store_string(_backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GymTutorialMode.PROGRESS_PATH))
	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)


func _load_game() -> Node:
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = SAVE
	game.shop_save_path = "user://tutorial_test_shop.json"
	get_tree().root.add_child(game)
	for i in 10:
		await get_tree().process_frame
	return game


func _stand_at(player: Node3D, n: Node3D) -> void:
	player.global_position = n.global_position + Vector3(0, 0.1, 0)
	for i in 5:
		await get_tree().process_frame


func _play_rep(game) -> void:
	var mg: TapLift = game.mg
	var guard := 0
	while mg.phase == GSRepMinigame.Phase.BRACE and guard < 200:
		guard += 1
		mg.update(0.016)
	guard = 0
	while mg.phase == GSRepMinigame.Phase.LIFT and guard < 2000:
		guard += 1
		if guard % 6 == 0:
			game._unhandled_input(_key_event(KEY_SPACE, true))
			game._unhandled_input(_key_event(KEY_SPACE, false))
		mg.update(0.016)
	while mg._phase_t < TapLift.LOCKOUT_PAUSE:
		mg.update(0.016)
	game._unhandled_input(_key_event(KEY_SPACE, true))
	guard = 0
	while mg.phase != GSRepMinigame.Phase.IDLE and guard < 2000 and mg.lower_time < GSRepMinigame.LOWER_TARGET_SEC + 0.1:
		guard += 1
		mg.update(0.016)
	game._unhandled_input(_key_event(KEY_SPACE, false))
	for i in 5:
		mg.update(0.016)


func _key_event(k: int, pressed: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = pressed
	return ev


func _action_event(a: String) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = true
	return ev
