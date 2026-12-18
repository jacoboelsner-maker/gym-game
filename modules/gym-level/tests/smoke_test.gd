## Headless check: godot --headless --script res://modules/gym-level/tests/smoke_test.gd
extends SceneTree

func _initialize() -> void:
	var level = load("res://modules/gym-level/main.tscn").instantiate()
	root.add_child(level)
	await process_frame
	await physics_frame
	var fails := []
	var spawns: Array = level.get_player_spawns()
	if spawns.size() != 4: fails.append("expected 4 player spawns, got %d" % spawns.size())
	var slots: Array = level.get_upgrade_slots()
	if slots.size() < 8: fails.append("expected >= 8 upgrade slots, got %d" % slots.size())
	var stations := get_nodes_in_group("exercise_station")
	var kinds := {}
	for s in stations: kinds[s.get_meta("station")] = true
	for k in ["squat", "bench", "deadlift", "dumbbell", "treadmill", "pullup"]:
		if not kinds.has(k): fails.append("missing station " + k)
	for g in ["pose_spot", "mirror", "food_spot", "loose_prop", "station_use_point"]:
		if get_nodes_in_group(g).is_empty(): fails.append("empty group " + g)
	var box := Node3D.new()
	if not level.place_upgrade("cable_machine", box): fails.append("place_upgrade failed")
	if level.place_upgrade("cable_machine", Node3D.new()): fails.append("slot accepted twice")
	if level.place_upgrade("nope", Node3D.new()): fails.append("unknown slot accepted")
	level.clear_upgrade("cable_machine")
	for t in ["sunset", "night", "day"]: level.set_time_of_day(t)
	# Loose props should land on the floor, not fall through it.
	for i in 120: await physics_frame
	for p in get_nodes_in_group("loose_prop"):
		if p.global_position.y < -0.05: fails.append("%s fell through floor (y=%.2f)" % [p.name, p.global_position.y])
	var count := _count(level)
	print("nodes in level: %d, stations: %d, slots: %d" % [count, stations.size(), slots.size()])
	if fails.is_empty():
		print("SMOKE TEST PASSED")
		quit(0)
	else:
		for f in fails: printerr("FAIL: " + f)
		quit(1)

func _count(n: Node) -> int:
	var c := 1
	for ch in n.get_children(): c += _count(ch)
	return c
