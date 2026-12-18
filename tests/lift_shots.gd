extends Node
## Screenshots of the controller-style rep: keyboard bench grind, Xbox curl, Xbox bench mash.
## Run: xvfb-run godot --path . --rendering-driver opengl3 res://tests/lift_shots.tscn -- <out_dir>

var game


func _ready() -> void:
	await get_tree().process_frame
	var out := "/tmp/lift_shots"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://lift_shots_save.json"
	game.shop_save_path = "user://lift_shots_shop.json"
	get_tree().root.add_child(game)
	await _frames(40)
	# 1. Keyboard: heavy bench, stuck at the sticking point.
	await _set_at("bench", 2.4)
	await _grind(0.92, 0.56, 0.4, 7)
	await _shot(out + "/lift_1_keyboard_grind.png")
	game._end_set()
	# 2. Xbox: curls, alternate LB / RB.
	Pad._set_pad(true)
	await _set_at("dumbbell", 2.2)
	await _grind(0.3, 0.35, 0.8, 3)
	await _shot(out + "/lift_2_pad_curl.png")
	game._end_set()
	# 3. Xbox: mashing A on the bench.
	await _set_at("bench", 2.4)
	await _grind(0.5, 0.3, 0.7, 4)
	await _shot(out + "/lift_3_pad_bench.png")
	get_tree().quit()


func _set_at(station: String, cam: float) -> void:
	for n in get_tree().get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") == station:
			game.player.global_position = n.global_position + Vector3(0, 0.1, 0)
			await _frames(5)
			game._interact()
			game.player.set_camera_yaw(n.global_rotation.y + cam)
			return


## Hold the bar near `bar` with steady taps so the meter shows a mid-rep moment.
func _grind(d: float, bar: float, stamina: float, every: int) -> void:
	var mg: TapLift = game.mg
	mg.start(d, 3.0)
	await _frames(40)
	for i in 50:
		mg.bar = bar
		mg.stamina = stamina
		if i % every == 0:
			if mg.style == TapLift.Style.ALTERNATE:
				mg.press_side(i / every % 2)
			else:
				mg.press()
		await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("saved ", path)
