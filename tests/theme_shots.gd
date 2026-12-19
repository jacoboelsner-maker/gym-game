extends Node
## Screenshots of tonight's theme: the board note + banner in the morning, and the
## posedown stat cards with the theme star.
## Run: xvfb-run -a godot --path . --rendering-driver opengl3 res://tests/theme_shots.tscn -- <out_dir>

func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/theme_shots"
	DirAccess.make_dir_recursive_absolute(out)
	for f in ["save", "shop", "save_loop", "save_events", "save_swolelord", "save_theme"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://theme_shots_%s.json" % f))
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://theme_shots_save.json"
	game.shop_save_path = "user://theme_shots_shop.json"
	get_tree().root.add_child(game)
	await _frames(60)
	game.tutorial.visible = false
	# Do two sets that fit today's theme (whatever day 1's theme is).
	var lift := "squat"
	var t: Dictionary = game.night_theme.theme
	if t.get("kind", "") == "lift":
		lift = t["lifts"][0]
	for i in 2:
		var s: Dictionary = game.sim.auto_set(lift, 20.0, 5, 0.9)
		if game.night_theme.on_set(s):
			game._theme_stepped()
	await _frames(40)
	await _shot(out + "/theme_1_board.png")
	# Finish it and go to the posedown.
	while not game.night_theme.done():
		game.night_theme._step()
	game.player.body.apply_preset("gym_bro", true)
	UiBus.day_done_requested.emit(true)
	await _frames(5)
	var pd = game.posedown
	pd._set_state("vote")
	await _frames(40)
	await _shot(out + "/theme_2_posedown_cards.png")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("saved ", path)
