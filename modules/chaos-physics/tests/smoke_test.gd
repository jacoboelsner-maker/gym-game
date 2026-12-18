## Headless smoke test. Run:
##   godot --headless res://modules/chaos-physics/tests/smoke_test.tscn
## Loads the test room and forces every gag once. Exit code 0 = all passed.
extends Node

var room: Node
var failures: Array[String] = []
var ragdoll_events: Array = []


func _ready() -> void:
	print("Physics engine: ", ProjectSettings.get_setting("physics/3d/physics_engine"))
	Chaos.rng.seed = 1234
	Chaos.level = 0.6
	Chaos.player_ragdolled.connect(func(p: Node, r: StringName) -> void: ragdoll_events.append([p.player_name, r]))
	Chaos.gag.connect(func(t: String) -> void: print("  gag: ", t))
	room = load("res://modules/chaos-physics/scenes/test_room.tscn").instantiate()
	add_child(room)
	await _frames(30)
	await _test_chaos_slider()
	await _test_plate_knockdown()
	await _test_treadmill_launch()
	await _test_failed_lift()
	await _test_successful_lift()
	await _test_strip_on_drop()
	await _test_relay()
	await _test_throw()
	print("")
	if failures.is_empty():
		print("SMOKE TEST: ALL PASSED")
		get_tree().quit(0)
	else:
		for f in failures:
			print("FAIL: ", f)
		print("SMOKE TEST: %d FAILED" % failures.size())
		get_tree().quit(1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		failures.append(what)


func _test_chaos_slider() -> void:
	print("[chaos slider]")
	Chaos.level = 0.0
	var calm := Chaos.launch_mult()
	var calm_k := Chaos.knockdown_momentum()
	Chaos.level = 1.0
	check(Chaos.launch_mult() > calm * 3.0, "launch force scales with chaos")
	check(Chaos.knockdown_momentum() < calm_k / 3.0, "knockdown gets easier with chaos")
	Chaos.level = 0.6
	await _frames(1)


func _test_plate_knockdown() -> void:
	print("[rolling plate knocks a dummy over]")
	var deb: ChaosPlayer = room.dummies[2]
	var plate := ChaosPlate.new()
	plate.weight_kg = 20.0
	room.add_child(plate)
	plate.global_position = deb.global_position + Vector3(0, 0.25, 4)
	plate.rotation_degrees = Vector3(0, 0, 90)
	plate.linear_velocity = Vector3(0, 0, -7)
	plate.angular_velocity = Vector3(-7.0 / 0.225, 0, 0)   # rolling forward
	await _frames(90)
	check(deb.is_ragdoll, "Dummy Deb is ragdolled by a 20 kg plate at 7 m/s")
	await _frames(400)
	check(not deb.is_ragdoll, "Dummy Deb got back up")


func _test_treadmill_launch() -> void:
	print("[treadmill launch]")
	var dave: ChaosPlayer = room.dummies[0]
	var z0 := dave.global_position.z
	await _frames(60)
	check(not dave.is_ragdoll and absf(dave.global_position.z - z0) < 1.0, "Dave jogs in place at 3 m/s (belt carries him)")
	room.treadmill2.set_speed(16.0)
	var launched := false
	var max_dist := 0.0
	for i in 240:
		await get_tree().physics_frame
		if dave.is_ragdoll:
			launched = true
			max_dist = maxf(max_dist, dave.get_focus_point().z - room.treadmill2.global_position.z)
	check(launched, "Dave launched when the belt went to 16 m/s")
	check(max_dist > 3.0, "Dave flew %.1f m behind the treadmill" % max_dist)
	room.treadmill2.set_speed(0.0)


func _test_failed_lift() -> void:
	print("[failed squat -> faceplant]")
	var p: ChaosPlayer = room.player
	p.is_local = false   # drive by code
	p.strength_kg = 100.0
	var rack: ChaosLiftStation = room.heavy_rack
	p.global_position = rack.global_position + Vector3(0, 0, 1.5)
	await _frames(5)
	check(rack.try_start_lift(p), "player starts a 140 kg squat")
	rack.push_input = true
	rack.steer_input = 0.0   # no balance correction -> should lose it
	var t := 0
	while rack.lifter and t < 600:
		await get_tree().physics_frame
		t += 1
	rack.push_input = false
	check(p.is_ragdoll, "player faceplanted after losing balance (%d frames)" % t)
	var face := false
	for e in ragdoll_events:
		if e[0] == p.player_name and e[1] == &"faceplant":
			face = true
	check(face, "ragdoll reason was faceplant")
	check(not rack.is_racked(), "bar left the rack")
	await _frames(400)
	check(not p.is_ragdoll, "player recovered")


func _test_successful_lift() -> void:
	print("[successful squat with balance correction]")
	var p: ChaosPlayer = room.player
	var rack: ChaosLiftStation = room.light_rack
	p.global_position = rack.global_position + Vector3(0, 0, 1.5)
	await _frames(5)
	var result := [null]
	var cb := func(_pl: Node, ok: bool, _kg: float) -> void: result[0] = ok
	rack.lift_finished.connect(cb)
	check(rack.try_start_lift(p), "player starts a 40 kg squat")
	rack.push_input = true
	var t := 0
	while rack.lifter and t < 900:
		rack.steer_input = clampf(rack.balance * 4.0, -1.0, 1.0)   # a "perfect" balancer
		await get_tree().physics_frame
		t += 1
	rack.push_input = false
	rack.lift_finished.disconnect(cb)
	check(result[0] == true, "40 kg x3 completed (%d frames)" % t)
	check(rack.is_racked(), "bar re-racked after success")


func _test_strip_on_drop() -> void:
	print("[bar dropped from height strips plates]")
	Chaos.level = 1.0
	var bar := ChaosBarbell.new()
	var typed: Array[float] = [20.0, 10.0]
	bar.plates_per_side = typed
	room.add_child(bar)
	bar.global_position = Vector3(0, 4.0, 10)
	var before := _count_plates()
	await _frames(120)
	check(_count_plates() >= before + 4, "4 loose plates after a 4 m drop at full chaos (%d new)" % (_count_plates() - before))
	check(is_equal_approx(bar.total_kg(), 20.0), "bar is now empty (%.0f kg)" % bar.total_kg())
	Chaos.level = 0.6


func _test_relay() -> void:
	print("[bar-carry relay]")
	var p: ChaosPlayer = room.player
	var relay: ChaosBarCarryRelay = room.relay
	relay.legs = 2
	p.global_position = relay.pad_position(0) + Vector3(0, 0, 0.9)
	p.rotation.y = 0
	await _frames(10)
	relay.barbell.global_position = p.global_position + Vector3(0, 0.6, -0.7)
	await _frames(10)
	p.pick_up(relay.barbell)
	await _frames(30)
	check(relay.running, "relay started when the bar was picked up on START")
	# Walk to TURN and back by steering toward the target pad.
	var t := 0
	while relay.running and t < 1800:
		var to := relay.target_pad() - p.global_position
		to.y = 0
		var dir := to.normalized()
		p.move_input = Vector2(dir.x, dir.z)
		await get_tree().physics_frame
		t += 1
	p.move_input = Vector2.ZERO
	check(not relay.running and relay.results.size() == 2, "2 legs done in %.1fs, results %s" % [relay.elapsed, str(relay.results)])
	check(p.held == relay.barbell, "still holding the bar at the end")
	p.drop()


func _test_throw() -> void:
	print("[throw a plate at Dan]")
	var p: ChaosPlayer = room.player
	var dan: ChaosPlayer = room.dummies[1]
	p.global_position = dan.global_position + Vector3(0, 0, 3.0)
	p.rotation.y = 0   # facing -Z, toward Dan
	await _frames(20)
	var plate := ChaosPlate.new()
	plate.weight_kg = 10.0
	room.add_child(plate)
	plate.global_position = p.global_position + Vector3(0, 1.15, -0.75)
	await _frames(2)
	p.pick_up(plate)
	await _frames(20)
	p.throw()
	await _frames(90)
	check(dan.is_ragdoll, "Dan got hit by a thrown 10 kg plate")


func _count_plates() -> int:
	var n := 0
	for c in room.get_children():
		if c is ChaosPlate:
			n += 1
	return n
