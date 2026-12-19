extends Node
## Screenshots of the gas tank: the bench prompt with a cooked chest and low
## energy, and the junk-set / fumes lines after a set.
## Run: xvfb-run -a godot --path . --rendering-driver opengl3 res://tests/gas_shots.tscn -- <out_dir>

func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/gas_shots"
	DirAccess.make_dir_recursive_absolute(out)
	for f in ["user://gas_shots_save.json", "user://gas_shots_shop.json", "user://gas_shots_save_loop.json", "user://gas_shots_save_events.json", "user://gas_shots_save_swolelord.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://gas_shots_save.json"
	game.shop_save_path = "user://gas_shots_shop.json"
	get_tree().root.add_child(game)
	await _frames(60)
	var bench: Node3D
	for n in get_tree().get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") == "bench":
			bench = n
	game.player.global_position = bench.global_position + Vector3(0, 0.1, 0)
	await _frames(30)
	await _shot(out + "/gas_1_fresh_bench.png")
	# Hammer the chest, drain the tank, then do one more set the normal way.
	game.sim.muscles["chest"]["fatigue"] = 85.0
	game.sim.energy = 14.0
	var s: Dictionary = game.sim.auto_set("bench", 20.0, 6, 0.9)
	UiBus.feed_message.emit("Bench Press: %d reps, form %s" % [s["reps"], s["grade"]], Color("7cff4f"))
	for line in GasTank.after_set(game.sim, s):
		UiBus.feed_message.emit(line.text, line.color)
	game.sim.muscles["chest"]["fatigue"] = 85.0
	await _frames(40)
	await _shot(out + "/gas_2_cooked_on_fumes.png")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(path)
	print("saved ", path)
