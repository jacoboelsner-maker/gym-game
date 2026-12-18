extends SceneTree
## Renders a few screenshots of the playable gym.
## Run: xvfb-run godot --path . --rendering-driver opengl3 -s res://tests/screenshots.gd -- <out_dir>

func _initialize() -> void:
	var out := "/tmp/gym_shots"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://screenshot_save.json"
	root.add_child(game)
	await _frames(40)
	await _shot(out + "/1_spawn.png")
	var bench: Node3D
	for n in get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") == "bench":
			bench = n
	game.player.global_position = bench.global_position + Vector3(0, 0.1, 0)
	await _frames(5)
	game._interact()
	game.player.set_camera_yaw(bench.global_rotation.y + 2.4)
	game.mg.press()
	await _frames(40)
	await _shot(out + "/2_bench_set.png")
	game._end_set()
	var pose: Node3D = get_first_node_in_group("pose_spot")
	game.player.global_position = pose.global_position + Vector3(0, 0.1, 0)
	await _frames(5)
	game._interact()
	game.player.set_camera_yaw(game.player.body.rotation.y + PI)
	game.player.body.play_pose("double_biceps")
	await _frames(60)
	await _shot(out + "/3_mirror.png")
	game.player.unlock()
	game._posing = false
	game.player.global_position = Vector3(0, 0.2, -1.0)
	game.player.set_camera_yaw(0.0)
	game.player.toggle_blender_character()
	await _frames(40)
	await _shot(out + "/4_blender_character.png")
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("saved ", path)
