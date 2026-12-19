extends Node
## Screenshots of the world around the garage: backdrop, light, life.
## Run: xvfb-run -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 res://tests/world_shots.tscn -- <out_dir>
## (add --rendering-method forward_plus / omit opengl3 for Vulkan if available)

var game
var out := "/tmp/world_shots"

# name, player position, camera yaw (radians), hour
const VIEWS := [
	["w1_spawn_morning", Vector3(0, 0.1, 2.2), PI, 8.5],
	["w2_inside_looking_out", Vector3(0.5, 0.1, -7.0), 0.0, 11.0],
	["w3_driveway_street", Vector3(0, 0.1, 6.0), 0.0, 13.0],
	["w4_yard_side", Vector3(-4.0, 0.1, 5.0), PI * 0.6, 15.5],
	["w5_sunset_street", Vector3(0.5, 0.1, 7.0), 0.5, 19.2],
	["w6_night_garage", Vector3(0, 0.1, 13.0), PI, 22.5],
	["w7_night_street", Vector3(2, 0.1, 12.0), -1.2, 23.0],
]


func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://world_shots_save.json"
	game.shop_save_path = "user://world_shots_shop.json"
	for p in [game.save_path, game.shop_save_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().root.add_child(game)
	await _wait(1.5)
	var polish = game.get_node_or_null("Polish")
	if polish and polish.get("prompt_bar"):
		polish.prompt_bar.show_help(false)
	for c in game.get_children():
		if c is CanvasLayer:
			c.visible = false
	if polish:
		for c in polish.get_children():
			if c is CanvasLayer:
				c.visible = false
	var only := args[1] if args.size() > 1 else ""
	for v in VIEWS:
		if only != "" and not String(v[0]).begins_with(only):
			continue
		game.player.global_position = v[1]
		game.player.set_camera_yaw(v[2])
		game.sim.hour = v[3]
		await _wait(2.5)
		await _shot(v[0] + ".png")
	# Wide establishing shot from a free camera.
	var cam := Camera3D.new()
	game.add_child(cam)
	cam.global_position = Vector3(8, 16, 40)
	cam.look_at(Vector3(0, 1, 0))
	cam.make_current()
	game.sim.hour = 10.0
	await _wait(2.5)
	await _shot("w8_wide.png")
	game.sim.hour = 20.0
	await _wait(3.5)
	await _shot("w9_wide_dusk.png")
	cam.global_position = Vector3(2, 2.5, 12)
	cam.look_at(Vector3(-120, 3, 15))
	game.sim.hour = 14.0
	await _wait(3.5)
	await _shot("w10_down_the_street.png")
	# Life: force a car past the garage, look at the birds and dust.
	var life: WorldLife = game.get_node("World").life
	cam.global_position = Vector3(-3, 2.2, 10.5)
	cam.look_at(Vector3(4, 1.2, 15))
	game.sim.hour = 12.0
	life._start_car()
	life.car.position.x = -12.0 * life.car_dir
	await _wait(1.6)
	await _shot("w11_passing_car.png")
	cam.global_position = Vector3(0, 1.6, -1.5)
	cam.look_at(Vector3(0, 1.8, -8))
	await _wait(1.0)
	await _shot("w12_dust_motes.png")
	cam.global_position = Vector3(0, 3, 12)
	cam.look_at(life.flocks[0]["root"].get_child(0).global_position)
	await _wait(0.2)
	cam.look_at(life.flocks[0]["root"].get_child(0).global_position)
	await _shot("w13_birds.png")
	cam.global_position = Vector3(0, 1.5, 9)
	cam.look_at(Vector3(0, 1, 0))
	game.sim.hour = 23.0
	await _wait(5.0)
	await _shot("w14_fireflies.png")
	get_tree().quit()


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + name)
	print("saved ", name)
