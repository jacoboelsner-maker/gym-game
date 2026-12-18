extends Node
## Screenshots of the mirror routine and the nightly Swolelord vote only (faster than screenshots.tscn).
## Run: xvfb-run godot --path . --rendering-driver opengl3 res://tests/swolelord_screenshots.tscn -- <out_dir>

func _ready() -> void:
	await get_tree().process_frame
	var out := "/tmp/gym_shots"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://swole_shot_save.json"
	game.shop_save_path = "user://swole_shot_shop.json"
	get_tree().root.add_child(game)
	await _frames(10)
	game.player.body.apply_preset("gym_bro", true)
	var pose: Node3D = get_tree().get_first_node_in_group("pose_spot")
	game.player.global_position = pose.global_position + Vector3(0, 0.1, 0)
	await _frames(5)
	game._interact()
	game.mirror.song_time = 4.0
	game.mirror.press(0)
	await _frames(20)
	await _shot(out + "/3_mirror.png")
	game.mirror.close()
	UiBus.day_done_requested.emit(true)
	var pd = game.posedown
	pd._set_state("showcase")
	await _frames(30)
	await _shot(out + "/7_posedown_showcase.png")
	pd._set_state("vote")
	await _frames(30)
	await _shot(out + "/8_posedown_vote.png")
	pd._confirm_pick()
	pd.vote.cast_ai_votes(true)
	pd._set_state("reveal")
	for i in 3:
		pd._t = 99.0
		pd.step(0.01)
	await _frames(30)
	await _shot(out + "/9_posedown_reveal.png")
	pd._skip()
	await _frames(60)
	await _shot(out + "/10_swolelord_crown.png")
	pd._set_state("results")
	await _frames(20)
	await _shot(out + "/11_swolelord_results.png")
	pd.close()
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("saved ", path)
