extends Node
## Close-ups of the gym equipment (no HUD, no NPCs) for art passes.
## Run: xvfb-run godot --path . --rendering-driver opengl3 res://tests/equipment_shots.tscn -- <out_dir>

const VIEWS := [
	["e1_overview", Vector3(0.0, 2.5, -0.4), Vector3(0.0, 0.6, -7.5)],
	["e2_squat_bench", Vector3(-0.6, 1.7, -4.2), Vector3(-3.4, 0.9, -8.6)],
	["e3_dumbbells", Vector3(-1.2, 1.5, -2.0), Vector3(-4.4, 0.7, -3.4)],
	["e4_treadmill_pullup", Vector3(1.2, 1.7, -4.0), Vector3(4.2, 1.0, -8.4)],
	["e5_deadlift", Vector3(1.6, 1.5, -5.0), Vector3(0.0, 0.3, -7.4)],
]


func _ready() -> void:
	await get_tree().process_frame
	var out := "/tmp/equipment_shots"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://equipment_shots_save.json"
	game.shop_save_path = "user://equipment_shots_shop.json"
	get_tree().root.add_child(game)
	await _frames(30)
	for n in get_tree().get_nodes_in_group("gym_npc"):
		n.queue_free()
	for n in get_tree().get_nodes_in_group("player"):
		n.visible = false
	if game.has_node("Polish"):
		game.get_node("Polish").set_game_ui_visible(false)
		game.get_node("Polish").ui_layer.visible = false
	var cam := Camera3D.new()
	cam.fov = 62
	game.add_child(cam)
	cam.current = true
	await _frames(60)
	for v in VIEWS:
		cam.global_transform = Transform3D(Basis.IDENTITY, v[1]).looking_at(v[2], Vector3.UP)
		await _frames(8)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, v[0]])
		print("saved ", v[0])
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
