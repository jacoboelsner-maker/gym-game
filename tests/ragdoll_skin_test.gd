extends Node
## Flopping shows your own character, not grey ovals, and you get back up normal.
## Run: godot --headless --path . res://tests/ragdoll_skin_test.tscn
## Add `-- <dir>` under xvfb for screenshots of the flop.

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else ""
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://ragdoll_skin_save.json"
	game.shop_save_path = "user://ragdoll_skin_shop.json"
	get_tree().root.add_child.call_deferred(game)
	await get_tree().create_timer(1.0).timeout
	var p: GymPlayer = game.player
	p.global_position = Vector3(0, 0.1, -5)
	p.set_camera_yaw(PI * 0.5)
	await get_tree().create_timer(0.5).timeout
	var rest: Transform3D = p.body.transform
	p.ragdoll(Vector3(0, 2, -2), &"flop", Vector3(0, 0, -1))
	await get_tree().create_timer(0.8).timeout
	if out != "":
		await RenderingServer.frame_post_draw
		get_tree().root.get_texture().get_image().save_png(out + "/ragdoll_skin.png")
	check(p.is_ragdoll, "player is ragdolled")
	check(p.body.is_visible_in_tree(), "the character stays visible while flopping")
	var shown := 0
	for part in p.ragdoll_body.parts.values():
		for c in part.get_children():
			if c is MeshInstance3D and c.visible:
				shown += 1
	check(shown == 0, "the grey ragdoll shapes are hidden")
	var pelvis: Node3D = p.ragdoll_body.parts[&"pelvis"]
	check(p.body._hips.global_position.distance_to(pelvis.global_position) < 0.15, "the body's hips follow the ragdoll")
	for i in 80:
		await get_tree().physics_frame
		if not p.is_ragdoll:
			break
	await get_tree().create_timer(4.0).timeout
	check(not p.is_ragdoll, "gets back up")
	check(p.body.transform.is_equal_approx(rest), "body is back in place after getting up")
	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails else 0)
