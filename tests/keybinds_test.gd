extends Node
## FlatBurrito Custom Keybinds + settings: rebinding, several binds per action,
## conflicts, steal, save/load, reset, controller rebinds driving a real set,
## the settings screen's "press a key" flow, and the gameplay/accessibility settings.
## Run: godot --headless --path . res://tests/keybinds_test.tscn

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func key(k: int, pressed := true) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = pressed
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame


func pad(button: int, pressed := true) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = 0
	ev.button_index = button
	ev.pressed = pressed
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame


func k(code: int) -> String:
	return "key:%d" % code


func _ready() -> void:
	await get_tree().process_frame
	Keybinds.path = "user://keybinds_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Keybinds.path))
	Keybinds.reset_all()

	# ---- defaults
	check(Keybinds.get_binds("interact", "kb") == [k(KEY_E)], "interact defaults to E")
	check(Keybinds.get_binds("interact", "pad") == ["joy:%d" % JOY_BUTTON_X], "interact defaults to pad X")
	check(Keybinds.all_conflicts().is_empty(), "default binds have no conflicts (%s)" % str(Keybinds.all_conflicts()))
	check(Keybinds.conflicts("lift_push", k(KEY_SPACE)).is_empty(), "SPACE on jump and mash is fine (different screens)")
	check(Keybinds.code_name(k(KEY_SPACE)) == "SPACE" and Keybinds.code_name("mouse:1") == "LMB" and Keybinds.code_name("axis:5:+") == "RT", "bind names read nicely")
	check(InputMap.action_get_events(&"move_forward").any(func(e): return e is InputEventJoypadMotion), "left stick walks")
	check(InputMap.has_action(&"vote_skip") and InputMap.has_action(&"solo_pose_3"), "posing and vote actions exist")
	check(InputMap.has_action(&"p3_pose_3") and not InputMap.action_get_events(&"p3_pose_3").is_empty(), "couch pose-off keys still exist")

	# ---- rebind + multi-bind
	Keybinds.set_bind("interact", "kb", 0, k(KEY_G))
	var g := InputEventKey.new()
	g.physical_keycode = KEY_G
	g.pressed = true
	var e := InputEventKey.new()
	e.physical_keycode = KEY_E
	e.pressed = true
	check(g.is_action_pressed(&"interact") and not e.is_action_pressed(&"interact"), "interact moved from E to G")
	check(Keybinds.translate("[E] BENCH  [UP/DOWN] weight") == "[G] BENCH  [UP/DOWN] weight", "prompts show the new key")
	check(Keybinds.add_bind("interact", k(KEY_K)) and Keybinds.add_bind("interact", k(KEY_Y)), "add a 2nd and 3rd bind")
	check(not Keybinds.add_bind("interact", k(KEY_U)), "a 4th bind is refused (max %d)" % Keybinds.MAX_BINDS)
	Keybinds.remove_bind("interact", "kb", 2)
	check(Keybinds.get_binds("interact", "kb") == [k(KEY_G), k(KEY_K)], "remove a bind")

	# ---- conflicts + steal
	Keybinds.add_bind("interact", k(KEY_B))
	check(Keybinds.conflicts("interact", k(KEY_B)) == ["open_shop"], "B on interact conflicts with shop")
	check(Keybinds.all_conflicts().size() == 1, "conflict list shows it (%s)" % str(Keybinds.all_conflicts()))
	Keybinds.steal("interact", k(KEY_B))
	check(Keybinds.get_binds("open_shop", "kb").is_empty() and Keybinds.all_conflicts().is_empty(), "MOVE IT HERE takes B off the shop")

	# ---- save / load
	Keybinds.save_binds()
	Keybinds.binds["interact"]["kb"] = [k(KEY_Z)]
	Keybinds.load_binds()
	check(Keybinds.get_binds("interact", "kb") == [k(KEY_G), k(KEY_K), k(KEY_B)], "binds load back from disk")
	check(Keybinds.get_binds("open_shop", "kb").is_empty(), "an emptied bind stays empty after loading")

	# ---- reset
	Keybinds.reset_action("open_shop")
	check(Keybinds.is_default("open_shop") and not Keybinds.is_default("interact"), "reset one action")
	Keybinds.reset_all()
	check(Keybinds.is_default("interact") and e.is_action_pressed(&"interact"), "reset everything")

	# ---- settings values reach the game
	Settings.set_value("mash_difficulty", "chill")
	check(is_equal_approx(TapLift.mash_scale, 1.4), "mash difficulty sets tap power")
	Settings.set_value("mash_difficulty", "normal")
	Settings.set_value("fps_cap", 60)
	check(Engine.max_fps == 60, "FPS cap applies")
	Settings.set_value("fps_cap", 0)
	Settings.set_value("render_scale", 0.75)
	check(is_equal_approx(get_tree().root.scaling_3d_scale, 0.75), "render scale applies")
	Settings.set_value("render_scale", 1.0)
	Settings.set_value("hold_to_mash", true)
	var tl := TapLift.new()
	tl.style = TapLift.Style.MASH
	tl.start(0.3, 1.0)
	for i in 60:
		tl.update(1.0 / 60.0)
	tl.press()
	for i in 60:
		tl.update(1.0 / 60.0)
	check(tl.taps >= 6, "hold to mash taps for you (%d taps in 1 s)" % tl.taps)
	Settings.set_value("hold_to_mash", false)

	# ---- the settings screen
	var scr := GameSettingsScreen.new("keybinds")
	get_tree().root.add_child(scr)
	await get_tree().process_frame
	var title: Label = scr.find_child("KeybindsTitle", true, false)
	check(title != null and title.text == "FLATBURRITO CUSTOM KEYBINDS", "keybinds page is called FLATBURRITO CUSTOM KEYBINDS")
	check(scr.find_child("Bind_jump_0", true, false) != null, "bind buttons are listed")
	scr._start_listen("jump", "kb", 0)
	await get_tree().create_timer(GameSettingsScreen.LISTEN_GUARD + 0.05).timeout
	await key(KEY_H)
	await key(KEY_H, false)
	check(Keybinds.get_binds("jump", "kb")[0] == k(KEY_H), "press-a-key rebinds jump to H")
	scr._start_listen("interact", "kb", 0)
	await get_tree().create_timer(GameSettingsScreen.LISTEN_GUARD + 0.05).timeout
	await key(KEY_R)
	await key(KEY_R, false)
	check(scr._overlay.visible and scr._overlay_buttons.get_child_count() == 3, "a clashing key asks what to do")
	(scr._overlay_buttons.get_child(0) as Button).pressed.emit()
	await get_tree().process_frame
	check(Keybinds.get_binds("interact", "kb")[0] == k(KEY_R) and Keybinds.get_binds("flop", "kb").is_empty(), "MOVE IT HERE moves R from flop to interact")
	scr._set_kind("pad")
	scr._start_listen("interact", "pad", 0)
	await get_tree().create_timer(GameSettingsScreen.LISTEN_GUARD + 0.05).timeout
	await pad(JOY_BUTTON_RIGHT_STICK)
	await pad(JOY_BUTTON_RIGHT_STICK, false)
	check(Keybinds.get_binds("interact", "pad")[0] == "joy:%d" % JOY_BUTTON_RIGHT_STICK, "controller rebinds with a button press")
	for t in GameSettingsScreen.TABS:
		scr._show_tab(t[0])
		await get_tree().process_frame
		check(scr._list.get_child_count() > 1, "%s page builds" % t[1])
	scr.close()
	Keybinds.reset_all()

	# ---- a rebound controller really plays: X -> RB starts a bench set
	Keybinds.set_bind("interact", "pad", 0, "joy:%d" % JOY_BUTTON_RIGHT_SHOULDER)
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://keybinds_test_save.json"
	game.shop_save_path = "user://keybinds_test_shop.json"
	for p in [game.save_path, game.shop_save_path, "user://keybinds_test_save_events.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().root.add_child(game)
	for i in 30:
		await get_tree().process_frame
	var bench: Node3D
	for n in get_tree().get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") == "bench":
			bench = n
	game.player.global_position = bench.global_position + Vector3(0, 0.1, 0)
	for i in 5:
		await get_tree().process_frame
	await pad(JOY_BUTTON_X)
	await pad(JOY_BUTTON_X, false)
	check(not game.sim.is_set_active(), "old button X no longer starts a set")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	await pad(JOY_BUTTON_RIGHT_SHOULDER, false)
	check(game.sim.is_set_active(), "rebound RB starts the bench set")
	check(Pad.translate("[E] BENCH") == "[RB] BENCH", "pad prompt shows RB")
	await pad(JOY_BUTTON_B)
	await pad(JOY_BUTTON_B, false)
	check(not game.sim.is_set_active(), "B racks the bar")

	Keybinds.reset_all()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Keybinds.path))
	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)
