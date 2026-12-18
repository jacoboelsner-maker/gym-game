extends Node
## Screenshots of the polish layer: title, prompts, juice, sunset/night, sleep, pause.
## Run: xvfb-run godot --path . --rendering-driver opengl3 res://tests/polish_shots.tscn -- <out_dir>

var game
var polish: GamePolish
var out := "/tmp/polish_shots"


func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://polish_shots_save.json"
	game.shop_save_path = "user://polish_shots_shop.json"
	for p in [game.save_path, game.shop_save_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().root.add_child(game)
	polish = game.get_node("Polish")
	# Title screen (normally only when the game boots straight into the gym).
	polish.title = PolishTitleScreen.new(polish)
	polish.top_layer.add_child(polish.title)
	await _frames(90)
	await _shot("p1_title.png")
	polish.title.start_game()
	await _wait(1.4)
	await _shot("p2_spawn_controls.png")
	polish.prompt_bar.show_help(false)
	# Walk up to the bench: key-cap prompt.
	var bench: Node3D
	for n in get_tree().get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") == "bench":
			bench = n
	game.player.global_position = bench.global_position + Vector3(0, 0.1, 0.0)
	game.player.set_camera_yaw(bench.global_rotation.y + 2.4)
	await _frames(20)
	await _shot("p3_prompt.png")
	# A set: perfect reps, floating text, sweat, strain vignette.
	game._interact()
	game.player.body.add_pump(0.5)
	for rep in 3:
		await _frames(8)
		await _good_rep()
	game.mg.press()
	await _frames(3)
	await _shot("p4_rep_juice.png")
	game._end_set()
	# PR celebration.
	game.sim.personal_record.emit("bench", "weight", 120.0)
	await _frames(5)
	await _shot("p5_pr.png")
	await _wait(1.5)
	# Evening light.
	game.player.global_position = Vector3(0, 0.2, 4.0)
	game.player.set_camera_yaw(PI)
	game.sim.hour = 19.2
	await _wait(3.0)
	await _shot("p6_sunset.png")
	game.sim.hour = 22.5
	await _wait(4.0)
	await _shot("p7_night.png")
	# Sleep sequence.
	UiBus.day_done_requested.emit(true)
	await _wait(2.2)
	await _shot("p8_sleep_report.png")
	polish.sleep_seq._skip = true
	await _wait(1.0)
	await _shot("p9_new_day.png")
	await _wait(2.5)
	# Pause menu.
	polish.pause_menu.open()
	await _frames(10)
	await _shot("p10_pause.png")
	polish.pause_menu.close()
	get_tree().quit()


func _good_rep() -> void:
	var mg: GSRepMinigame = game.mg
	mg.press()
	while mg.brace_meter < GSRepMinigame.BRACE_TARGET:
		mg.update(0.016)
	mg.release()
	while mg.marker_pos() < GSRepMinigame.LIFT_ZONE_CENTER:
		mg.update(0.016)
	mg.press()
	mg.release()
	mg.press()
	while mg.lower_time < GSRepMinigame.LOWER_TARGET_SEC:
		mg.update(0.016)
	mg.release()
	game._next_rep_in = -1.0
	if game.sim.is_set_active():
		game._begin_rep()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + name)
	print("saved ", name)
