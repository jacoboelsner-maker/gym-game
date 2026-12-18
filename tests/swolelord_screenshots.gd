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
	var m = game.mirror
	m.press(0)
	m.flex.power = 0.85
	m.set_process(false)
	m.step(0.05)
	await _frames(3)
	await _shot(out + "/3_mirror.png")
	m.release(0)
	m.press(1)
	m.flex.power = 1.13
	m.step(0.02)
	m.set_process(true)
	await _frames(12)
	await _shot(out + "/3b_overflex.png")
	m.flex.stun = 0.0
	m.flex.update(30.0 - m.flex.time - 21.0)
	m.flex._next_hype = 0.0
	m.flex.update(0.01)
	for i in 14:
		m.press(m.flex.hype_lane)
	await _frames(15)
	await _shot(out + "/3c_hype.png")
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
