## Saves screenshots of the test room (needs a display; used for docs).
extends Node

func _ready() -> void:
	Chaos.rng.seed = 7
	var room: Node = load("res://modules/chaos-physics/scenes/test_room.tscn").instantiate()
	add_child(room)
	for i in 30: await get_tree().physics_frame
	room.camera_rig.rotation.y = 0.6
	room.camera_rig._arm.spring_length = 9.0
	for i in 30: await get_tree().process_frame
	_save("user://shot_room.png")
	room.player.global_position = room.heavy_rack.global_position + Vector3(0, 0, 1)
	for i in 5: await get_tree().physics_frame
	room.heavy_rack.try_start_lift(room.player)
	room.heavy_rack.push_input = true
	room.treadmill2.set_speed(16)
	room.plate_rain(room.dummies[2].global_position, 6)
	for i in 150: await get_tree().physics_frame
	room.camera_rig.rotation.y = 0.2
	for i in 10: await get_tree().process_frame
	_save("user://shot_chaos.png")
	get_tree().quit()

func _save(p: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(p)
	print("saved ", ProjectSettings.globalize_path(p))
