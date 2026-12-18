extends Node
## Screenshots of the main menu, settings pages and FlatBurrito Custom Keybinds.
## Run: xvfb-run godot --path . --rendering-driver opengl3 res://tests/settings_shots.tscn -- <out_dir>

func _ready() -> void:
	await get_tree().process_frame
	var out := "/tmp/settings_shots"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	Keybinds.path = "user://settings_shots_keybinds.cfg"
	Keybinds.reset_all()
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://settings_shots_save.json"
	game.shop_save_path = "user://settings_shots_shop.json"
	get_tree().root.add_child(game)
	await _frames(30)
	var polish: GamePolish = game.get_node("Polish")
	var title := PolishTitleScreen.new(polish)
	polish.top_layer.add_child(title)
	polish.title = title
	await _frames(90)
	await _shot(out + "/1_main_menu.png")
	for t in [["video", "2_settings_video"], ["audio", "3_settings_audio"], ["gameplay", "4_settings_gameplay"], ["access", "5_settings_accessibility"]]:
		var s := GameSettingsScreen.new(t[0])
		title.add_child(s)
		await _frames(8)
		await _shot(out + "/" + t[1] + ".png")
		s.queue_free()
	var kb := GameSettingsScreen.new("keybinds")
	title.add_child(kb)
	await _frames(8)
	await _shot(out + "/6_flatburrito_keyboard.png")
	# A clash so the warning colours show up.
	Keybinds.add_bind("interact", "key:%d" % KEY_B)
	kb._set_kind("pad")
	await _frames(8)
	await _shot(out + "/7_flatburrito_controller.png")
	kb._set_kind("kb")
	await _frames(4)
	var row: Control = kb._list.find_child("Row_interact", true, false)
	kb._scroll.scroll_vertical = int(row.position.y) - 200
	await _shot(out + "/8_flatburrito_conflict.png")
	kb._start_listen("jump", "kb", 0)
	await _frames(8)
	await _shot(out + "/9_press_a_key.png")
	kb._cancel_listen()
	kb.queue_free()
	title.queue_free()
	polish.title = null
	polish.set_game_ui_visible(true)
	polish.pause_menu.open()
	await _frames(10)
	await _shot(out + "/10_pause_menu.png")
	Keybinds.reset_all()
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("saved ", path)
