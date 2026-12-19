extends Node
## Fixed-camera screenshots for judging the game's look (before/after graphics work).
## Run: xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan res://tests/graphics_shots.tscn -- <out_dir> [view prefix]
## Views: character close-up, gym inside, bench "get set", sunset, night driveway.

var game
var out := "/tmp/graphics_shots"
var cam: Camera3D


func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	var only := args[1] if args.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = Vector2i(1280, 720)
	game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://graphics_shots_save.json"
	game.shop_save_path = "user://graphics_shots_shop.json"
	for p in [game.save_path, game.shop_save_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().root.add_child(game)
	await _wait(1.5)
	_hide_ui()
	cam = Camera3D.new()
	cam.fov = 55.0
	game.add_child(cam)
	if only == "" or "g1".begins_with(only) or only.begins_with("g1"):
		game.player.global_position = Vector3(0.8, 0.1, 1.0)
		game.player.rotation.y = 0.0
		game.sim.hour = 11.0
		_look(Vector3(0.2, 1.5, -1.6), Vector3(0.8, 1.15, 1.0))
		await _wait(2.5)
		await _shot("g1_character_closeup.png")
	if only == "" or only.begins_with("g2"):
		game.player.global_position = Vector3(0.0, 0.1, 1.5)
		game.sim.hour = 11.0
		_look(Vector3(2.5, 2.6, 4.5), Vector3(-0.5, 0.8, -5.0))
		await _wait(2.5)
		await _shot("g2_gym_inside_day.png")
	if only == "" or only.begins_with("g3"):
		game.sim.hour = 15.0
		await _bench_shot()
	if only == "" or only.begins_with("g4"):
		game.player.global_position = Vector3(0.0, 0.1, 5.0)
		game.sim.hour = 19.2
		_look(Vector3(4.0, 2.0, 14.0), Vector3(0.0, 1.5, 0.0))
		await _wait(3.0)
		await _shot("g4_sunset_driveway.png")
	if only == "" or only.begins_with("g5"):
		game.player.global_position = Vector3(0.0, 0.1, 6.0)
		game.sim.hour = 22.5
		_look(Vector3(3.0, 2.2, 15.0), Vector3(0.0, 1.2, 0.0))
		await _wait(3.5)
		await _shot("g5_night_driveway.png")
	if only == "" or only.begins_with("g6"):
		game.player.global_position = Vector3(0.0, 0.1, 6.0)
		game.sim.hour = 22.5
		_look(Vector3(1.5, 1.7, -1.0), Vector3(-0.5, 1.0, -7.0))
		await _wait(3.0)
		await _shot("g6_night_inside.png")
	get_tree().quit()


func _bench_shot() -> void:
	for n in get_tree().get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") != "bench":
			continue
		game.player.global_position = n.global_position + Vector3(0, 0.1, 0)
		await _wait(0.2)
		game._interact()
		var p: Vector3 = n.global_position
		var side: Vector3 = n.global_transform.basis.x
		_look(p + side * 2.6 + Vector3(0, 1.3, 0) + n.global_transform.basis.z * 0.8, p + Vector3(0, 0.6, 0))
		await _wait(0.6)
		await _shot("g3_bench_get_set.png")
		await _wait(2.5)
		await _shot("g3b_bench_in_set.png")
		if game.has_method("_end_set"):
			game._end_set()
		return


func _look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at)
	cam.make_current()


func _hide_ui() -> void:
	var polish = game.get_node_or_null("Polish")
	if polish and polish.get("prompt_bar"):
		polish.prompt_bar.show_help(false)
	for c in game.find_children("*", "CanvasLayer", true, false):
		c.visible = false


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(file: String) -> void:
	_hide_ui()
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(out + "/" + file)
	print("saved ", file)
