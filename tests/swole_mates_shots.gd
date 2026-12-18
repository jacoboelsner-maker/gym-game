extends Node
## Screenshots of the AI swole mates in the gym.
## Run: xvfb-run godot --path . --rendering-driver opengl3 res://tests/swole_mates_shots.tscn -- <out_dir>

func _ready() -> void:
	await get_tree().process_frame
	var out := "/tmp/mates_shots"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://mates_shot_save.json"
	game.shop_save_path = "user://mates_shot_shop.json"
	for p in [game.save_path, game.shop_save_path, "user://mates_shot_save_mates.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().root.add_child(game)
	game.tutorial.visible = false
	check(mates != null and mates.mates.is_empty(), "no swole mates by default (empty gym)")
	mates.set_count(3)
	Engine.time_scale = 6.0
	await _frames(250)
	Engine.time_scale = 1.0
	await _until_lifting(game, 300)
	game.player.global_position = Vector3(0.0, 0.2, 1.5)
	game.player.set_camera_yaw(PI)
	game.player._pitch = -0.35
	game.player._apply_cam()
	await _frames(30)
	await _shot(out + "/1_swole_mates_training.png")
	# Close-up on whoever is lifting.
	for m in game.mates.mates:
		if m.state == SwoleMate.State.LIFT:
			var back: Vector3 = m.global_basis.z
			game.player.global_position = m.global_position + back.rotated(Vector3.UP, 0.9) * 2.6 + Vector3(0, 0.1, 0)
			var d: Vector3 = m.global_position - game.player.global_position
			game.player.set_camera_yaw(atan2(d.x, d.z))
			game.player._pitch = -0.2
			game.player._apply_cam()
			break
	await _frames(30)
	await _shot(out + "/2_swole_mate_lifting.png")
	get_tree().quit()


func _until_lifting(game, n: int) -> void:
	for i in n:
		if game.mates.mates.filter(func(m): return m.state == SwoleMate.State.LIFT).size() >= 2:
			return
		await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("saved ", path)
