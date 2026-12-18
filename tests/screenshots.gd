extends Node
## Renders a few screenshots of the playable gym.
## Run: xvfb-run godot --path . --rendering-driver opengl3 res://tests/screenshots.tscn -- <out_dir>

func _ready() -> void:
	await get_tree().process_frame
	var out := "/tmp/gym_shots"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://screenshot_save.json"
	game.shop_save_path = "user://screenshot_shop.json"
	get_tree().root.add_child(game)
	await _frames(40)
	await _shot(out + "/1_spawn.png")
	var bench: Node3D
	for n in get_tree().get_nodes_in_group("station_use_point"):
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
	var pose: Node3D = get_tree().get_first_node_in_group("pose_spot")
	game.player.global_position = pose.global_position + Vector3(0, 0.1, 0)
	await _frames(5)
	game._interact()
	await _frames(200)
	await _shot(out + "/3_mirror.png")
	game._mirror_layer.get_child(0).finished.emit({})
	game.player.global_position = Vector3(0, 0.2, -1.0)
	game.player.set_camera_yaw(0.0)
	game.player.toggle_blender_character()
	await _frames(40)
	await _shot(out + "/4_blender_character.png")
	game.player.toggle_blender_character()
	# Let the NPCs settle into the gym, then a wide view with the chaos.
	Engine.time_scale = 8.0
	await _frames(120)
	Engine.time_scale = 1.0
	game.player.global_position = Vector3(0.5, 0.2, -0.5)
	game.player.set_camera_yaw(PI)
	game.player._pitch = -0.45
	game.player._apply_cam()
	game.player.ragdoll(Vector3(0, 4, -3), &"flop")
	await _frames(25)
	await _shot(out + "/5_npcs_chaos.png")
	game.player.recover()
	game._open_shop()
	await _frames(20)
	await _shot(out + "/6_shop.png")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("saved ", path)
