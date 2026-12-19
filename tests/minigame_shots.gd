extends Node
## Screenshots of the clearer minigames: how-to card, mash, hold to lower,
## "another rep or finish?", curls on a pad, and the flex-off how-to card.
## Run: xvfb-run -a godot --path . --rendering-driver opengl3 res://tests/minigame_shots.tscn -- <out_dir>

var game


func _ready() -> void:
	await get_tree().process_frame
	var out := "/tmp/minigame_shots"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var seen_backup := ""
	if FileAccess.file_exists(HowToCard.SEEN_PATH):
		seen_backup = FileAccess.get_file_as_string(HowToCard.SEEN_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(HowToCard.SEEN_PATH))
	HowToCard.enabled = true
	game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://minigame_shots_save.json"
	game.shop_save_path = "user://minigame_shots_shop.json"
	for p in [game.save_path, game.shop_save_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().root.add_child(game)
	await _frames(40)
	var tut = game.get("tutorial")
	if tut:
		tut.visible = false
	Pad._set_pad(true)
	var mg: TapLift = game.mg
	# 1. Deadlift how-to card (Xbox buttons).
	await _set_at("deadlift", 2.3)
	await _frames(20)
	await _shot(out + "/1_deadlift_howto_pad.png")
	game._howto.dismiss()
	game._howto = null
	# 2. Mashing up, stuck at the sticking point.
	mg.start(0.9, 3.0)
	await _frames(40)
	for i in 40:
		mg.bar = 0.55
		mg.stamina = 0.5
		if i % 4 == 0:
			mg.press()
			mg.release()
		await get_tree().process_frame
	await _shot(out + "/2_deadlift_mash_stuck.png")
	# 3. Hold to lower.
	mg.bar = 1.0
	mg._enter(GSRepMinigame.Phase.LOWER)
	mg.press()
	var guard := 0
	while mg.bar > 0.55 and guard < 300:
		guard += 1
		await get_tree().process_frame
	await _shot(out + "/3_deadlift_hold_to_lower.png")
	await _frames(80)
	# 4. Between reps: another rep or finish?
	game._next_rep_in = 0.01
	await _frames(10)
	await _shot(out + "/4_another_rep_or_finish.png")
	game._end_set()
	# 5. Keyboard: curls card.
	Pad._set_pad(false)
	await _frames(5)
	await _set_at("dumbbell", 2.2)
	await _frames(20)
	await _shot(out + "/5_curl_howto_keyboard.png")
	game._end_set()
	# 6. Mirror flex-off card.
	Pad._set_pad(true)
	game._target = {}
	var mirror_spot: Node3D
	for n in get_tree().get_nodes_in_group("pose_spot"):
		mirror_spot = n
	if mirror_spot == null:
		for n in get_tree().get_nodes_in_group("mirror"):
			mirror_spot = n
	if mirror_spot:
		game._target = {kind = "pose", node = mirror_spot}
		game._start_mirror_session()
		await _frames(40)
		await _shot(out + "/6_flex_howto_pad.png")
	else:
		print("no mirror spot found")
	HowToCard.enabled = false
	if seen_backup != "":
		var f := FileAccess.open(HowToCard.SEEN_PATH, FileAccess.WRITE)
		f.store_string(seen_backup)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(HowToCard.SEEN_PATH))
	get_tree().quit()


func _set_at(station: String, cam: float) -> void:
	for n in get_tree().get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") == station:
			game.player.global_position = n.global_position + Vector3(0, 0.1, 0)
			await _frames(5)
			game._interact()
			game.player.set_camera_yaw(n.global_rotation.y + cam)
			return


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("saved ", path)
