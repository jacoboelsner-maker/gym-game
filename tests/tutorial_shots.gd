extends Node
## Screenshots of the guided tutorial: first-play title menu, a step card with the
## arrow, a locked spot, and the goodbye card.
## Run: xvfb-run -a godot --path . --rendering-driver opengl3 res://tests/tutorial_shots.tscn -- <out_dir>

const SAVE := "user://tutorial_shots_save.json"


func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/tutorial_shots"
	DirAccess.make_dir_recursive_absolute(out)
	var backup = FileAccess.get_file_as_string(GymTutorialMode.PROGRESS_PATH) if FileAccess.file_exists(GymTutorialMode.PROGRESS_PATH) else null
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GymTutorialMode.PROGRESS_PATH))
	for f in [SAVE, "user://tutorial_shots_shop.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
		for suffix in ["_loop", "_theme", "_swolelord", "_mates", "_events"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f.get_basename() + suffix + ".json"))
	var game = _load_game()
	await _frames(40)
	var polish: GamePolish = null
	for c in game.get_children():
		if c is GamePolish:
			polish = c
	var title := PolishTitleScreen.new(polish)
	polish.top_layer.add_child(title)
	polish.title = title
	await _frames(90)
	await _shot(out + "/tutorial_1_title_first_play.png")
	title.queue_free()
	polish.title = null
	polish.set_game_ui_visible(true)
	game.player.input_locked = false
	game.player.camera.current = true
	game.guide.begin()
	await _frames(40)
	await _shot(out + "/tutorial_2_step_walk.png")
	game.guide._go(1)
	await _frames(40)
	await _shot(out + "/tutorial_3_step_bench_arrow.png")
	var fridge: Node3D = get_tree().get_first_node_in_group("food_spot")
	game.player.global_position = fridge.global_position + Vector3(0, 0.1, 0)
	await _frames(10)
	game._interact()
	await _frames(30)
	await _shot(out + "/tutorial_4_fridge_locked.png")
	game.guide._go(7)
	game.guide._begin_finish()
	var t0 := Time.get_ticks_msec()
	while not game.guide._shown_done and Time.get_ticks_msec() - t0 < 5000:
		await get_tree().process_frame
	await _frames(40)
	await _shot(out + "/tutorial_5_done.png")
	if backup != null:
		var fw := FileAccess.open(GymTutorialMode.PROGRESS_PATH, FileAccess.WRITE)
		fw.store_string(backup)
		fw.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GymTutorialMode.PROGRESS_PATH))
	get_tree().quit()


func _load_game() -> Node:
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = SAVE
	game.shop_save_path = "user://tutorial_shots_shop.json"
	get_tree().root.add_child(game)
	return game


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("saved ", path)
