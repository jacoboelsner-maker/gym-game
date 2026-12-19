extends Node
## Screenshots of ranks and the Big Show: the board's NEXT RANK note, a rank-up,
## and the day-7 BIG SHOW posedown.
## Run: xvfb-run -a godot --path . --rendering-driver opengl3 res://tests/rank_shots.tscn -- <out_dir>

func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/rank_shots"
	DirAccess.make_dir_recursive_absolute(out)
	for f in ["save", "shop", "save_loop", "save_events", "save_swolelord", "save_theme"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://rank_shots_%s.json" % f))
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://rank_shots_save.json"
	game.shop_save_path = "user://rank_shots_shop.json"
	get_tree().root.add_child(game)
	await _frames(60)
	game.tutorial.visible = false
	# Pretend some weeks of training: grow the big 3 past Noodle.
	for id in ["squat", "bench", "deadlift"]:
		game.sim.lifts[id]["neural"] = 0.75
	game._check_rank()
	await _frames(40)
	await _shot(out + "/rank_1_rank_up.png")
	# Day 7 night: the Big Show.
	game.sim.day = 7
	game.player.body.apply_preset("gym_bro", true)
	UiBus.day_done_requested.emit(true)
	await _frames(5)
	game.posedown._set_state("showcase")
	await _frames(40)
	await _shot(out + "/rank_2_big_show.png")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("saved ", path)
