extends SceneTree
## Headless check that the playable gym loads, the player can do a set, eat and sleep.
## Run: godot --headless --path . -s res://tests/smoke_test.gd

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	var packed: PackedScene = load("res://game/gym_game.tscn")
	check(packed != null, "gym scene loads")
	if packed == null:
		quit(1)
		return
	var game = packed.instantiate()
	if not ("save_path" in game):
		check(false, "gym_game.gd compiles")
		quit(1)
		return
	game.save_path = "user://smoke_test_save.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	root.add_child(game)
	for i in 10:
		await process_frame
	var player: Node3D = game.get_node_or_null("Player")
	check(player != null, "player spawned")
	check(player.body != null, "player has a cartoon body")
	check(get_nodes_in_group("station_use_point").size() >= 4, "level has stations")
	var art_props := get_nodes_in_group("loose_prop").filter(func(n): return n.has_meta("art_item"))
	check(art_props.size() >= 5 and art_props[0] is RigidBody3D, "Blender plates/dumbbells are rigid bodies (%d)" % art_props.size())
	check(art_props[0].get_children().any(func(c): return c is CollisionShape3D), "art props kept their collision")
	player.toggle_blender_character()
	check(player.using_blender and player.blender_char != null and player.blender_char.visible, "Blender character swaps in")
	player.toggle_blender_character()
	check(not player.using_blender and player.body.visible, "and back to the cartoon body")
	# Walk to the bench and do a set via the real minigame.
	var bench: Node3D
	for n in get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") == "bench":
			bench = n
	player.global_position = bench.global_position + Vector3(0, 0.1, 0)
	for i in 5:
		await process_frame
	check(game._target.get("station", "") == "bench", "bench is the interaction target")
	game._interact()
	check(game.sim.is_set_active(), "set started at bench")
	# Play 2 perfect-ish reps by driving the minigame directly.
	for rep in 2:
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
	
	game._end_set()
	check(not game.sim.is_set_active(), "set ended")
	check(int(game.last_set.get("reps", 0)) == 2, "2 reps counted (got %s)" % game.last_set.get("reps", 0))
	check(game._goals[0].progress == 1, "set goal ticked")
	var day: int = game.sim.day
	root.get_node("UiBus").day_done_requested.emit(true)
	check(game.sim.day == day + 1, "done for the day flips to day %d" % (day + 1))
	for i in 30:
		await process_frame
	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	quit(0 if fails == 0 else 1)
