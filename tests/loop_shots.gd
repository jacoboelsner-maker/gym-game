extends Node
## Screenshots of the trimmed daily loop: a clean day-1 HUD, then goals ticked and paid.
## Run: xvfb-run godot --path . --rendering-driver opengl3 res://tests/loop_shots.tscn -- <out_dir>

func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/loop_shots"
	DirAccess.make_dir_recursive_absolute(out)
	for f in ["user://loop_shots_save.json", "user://loop_shots_shop.json", "user://loop_shots_save_loop.json", "user://loop_shots_save_events.json", "user://loop_shots_save_swolelord.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://loop_shots_save.json"
	game.shop_save_path = "user://loop_shots_shop.json"
	get_tree().root.add_child(game)
	await _frames(60)
	await _shot(out + "/loop_1_day_start.png")
	# Stand at the fridge so the prompt shows the trimmed food list.
	var fridge: Node3D = get_tree().get_first_node_in_group("food_spot")
	game.player.global_position = fridge.global_position + Vector3(0, 0.1, 0)
	for i in 3:
		game._bump_goal("sets")
	for i in 3:
		game._bump_goal("eat")
	await _frames(60)
	await _shot(out + "/loop_2_goals_paid.png")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("saved ", path)
