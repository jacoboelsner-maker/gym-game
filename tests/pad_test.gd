extends Node
## Plays a bench set with fake Xbox controller presses: X to start, mash A, hold A,
## B to rack, Y for the shop. Checks prompts swap to Xbox buttons.
## Run: godot --headless --path . res://tests/pad_test.tscn

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func pad(button: int, pressed: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = 0
	ev.button_index = button
	ev.pressed = pressed
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame


func tap(button: int) -> void:
	await pad(button, true)
	await pad(button, false)


func _ready() -> void:
	await get_tree().process_frame
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://pad_test_save.json"
	game.shop_save_path = "user://pad_test_shop.json"
	for p in [game.save_path, game.shop_save_path, "user://pad_test_save_events.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().root.add_child(game)
	for i in 40:
		await get_tree().process_frame
	check(not Pad.using_pad, "starts on keyboard prompts")
	check(InputMap.action_get_events(&"move_forward").any(func(e): return e is InputEventJoypadMotion), "left stick walks")
	check(InputMap.action_get_events(&"ui_accept").any(func(e): return e is InputEventJoypadButton), "A clicks menu buttons")
	var bench: Node3D
	for n in get_tree().get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") == "bench":
			bench = n
	game.player.global_position = bench.global_position + Vector3(0, 0.1, 0)
	for i in 5:
		await get_tree().process_frame
	await tap(JOY_BUTTON_X)
	check(Pad.using_pad, "touching the pad switches to Xbox prompts")
	check(game.sim.is_set_active(), "X starts a bench set")
	check(Pad.translate("[E] BENCH  [UP/DOWN] weight") == "[X] BENCH  [D-PAD] weight", "prompt text becomes Xbox buttons")
	check(Pad.translate("[Q] [E] alternate", true) == "[LB] [RB] alternate", "curl prompt is LB / RB")
	var mg: TapLift = game.mg
	var guard := 0
	while mg.phase == GSRepMinigame.Phase.BRACE and guard < 100:
		guard += 1
		await get_tree().process_frame
	var start_bar := mg.bar
	for i in 6:
		await tap(JOY_BUTTON_A)
	check(mg.taps >= 6 and mg.bar > start_bar, "mashing A pushes the bar (%d taps, bar %.2f)" % [mg.taps, mg.bar])
	guard = 0
	while mg.phase == GSRepMinigame.Phase.LIFT and guard < 400:
		guard += 1
		await tap(JOY_BUTTON_A)
	check(mg.phase == GSRepMinigame.Phase.LOWER, "mash A to lockout")
	await get_tree().create_timer(TapLift.LOCKOUT_PAUSE + 0.05).timeout
	await pad(JOY_BUTTON_A, true)
	check(mg.lower_held, "holding A lowers the bar")
	await get_tree().create_timer(GSRepMinigame.LOWER_TARGET_SEC).timeout
	await pad(JOY_BUTTON_A, false)
	check(game.sim._set.get("reps", 0) >= 1, "rep counted from controller input")
	await tap(JOY_BUTTON_B)
	check(not game.sim.is_set_active(), "B racks the bar")
	await tap(JOY_BUTTON_Y)
	check(game.shop_ui != null, "Y opens the shop")
	for i in 3:
		await get_tree().process_frame
	await tap(JOY_BUTTON_DPAD_DOWN)
	var owner := get_viewport().gui_get_focus_owner()
	check(owner != null and game.shop_ui.is_ancestor_of(owner), "the shop gets a focus highlight for the pad")
	await tap(JOY_BUTTON_B)
	check(game.shop_ui == null, "B leaves the shop")
	# Typing on the keyboard flips prompts back.
	var k := InputEventKey.new()
	k.keycode = KEY_W
	k.physical_keycode = KEY_W
	k.pressed = true
	Input.parse_input_event(k)
	await get_tree().process_frame
	check(not Pad.using_pad, "keyboard press switches prompts back to keys")
	k = k.duplicate()
	k.pressed = false
	Input.parse_input_event(k)
	await get_tree().process_frame
	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)
