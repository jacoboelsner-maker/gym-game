extends Node
## Headless test run. From this folder:
##   godot --headless --fixed-fps 60 res://modules/npcs/tests/test_runner.tscn
## Exit code 0 = all passed.

const Demo = preload("res://modules/npcs/demo/demo.gd")
const Barks = preload("res://modules/npcs/npcs/barks.gd")

var demo: Node3D
var barks: Array = []   # [archetype_id, kind, text]
var failures := 0
var passes := 0


func _ready() -> void:
	NpcEvents.npc_barked.connect(func(npc, text, kind): barks.append([npc.archetype_id, kind, text]))
	demo = Demo.new()
	demo.player_input = false
	demo.show_hud = false
	demo.seed_base = 1000
	add_child(demo)
	await _run()
	print("\n%d passed, %d failed" % [passes, failures])
	get_tree().quit(1 if failures > 0 else 0)


func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
		print("PASS  ", what)
	else:
		failures += 1
		print("FAIL  ", what)


func sim(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await get_tree().physics_frame


func barked(archetype: String, kind: String) -> bool:
	for b in barks:
		if b[0] == archetype and b[1] == kind:
			return true
	return false


func wait_for(cond: Callable, max_seconds: float) -> bool:
	for i in int(max_seconds * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _run() -> void:
	var n: Dictionary = demo.npcs
	var player: CharacterBody3D = demo.player
	check(n.size() == 6, "six caricatures spawned")

	# Every kind an archetype can use has at least one line.
	var kinds := ["arrive", "idle", "waiting", "knocked_down", "got_up", "hit_again", "angry", "cool_off", "witness", "found_mess", "annoyed_by_noise"]
	var all_ok := true
	for a in n:
		for k in kinds + Barks.LINES.get(a, {}).keys():
			if Barks.lines_for(a, k).is_empty():
				all_ok = false
				print("   no lines: ", a, "/", k)
	check(all_ok, "every archetype has lines for every situation")

	# Influencer: walk the player into the shot.
	var inf = n["influencer"]
	var filming := await wait_for(func(): return inf.state == inf.State.ACTIVITY and inf._phone != null, 20.0)
	check(filming, "influencer sets up phone and starts filming")
	if filming:
		player.global_position = (inf.global_position + inf._phone.global_position) * 0.5
		player.global_position.y = 0.05
		var yelled := await wait_for(func(): return barked("influencer", "in_my_shot"), 3.0)
		check(yelled, "influencer yells when player walks into the shot")
		var mad := await wait_for(func(): return inf.state == inf.State.ANGRY, 4.0)
		check(mad, "influencer gets angry if you stay in the shot")
	player.global_position = Vector3(8, 0.05, -6)

	await sim(25.0)
	check(barked("mirror_hog", "flex"), "mirror hog flexes at the mirror")
	check(n["mirror_hog"].states_visited.has("ACTIVITY"), "mirror hog reached an activity")
	check(barked("grunter", "grunt"), "grunter grunts")
	var grunts: Array = barks.filter(func(b): return b[0] == "grunter" and b[1] == "grunt").map(func(b): return b[2])
	check(grunts.size() >= 3 and grunts[0] != grunts[2], "grunts escalate rep to rep")
	check(n["plate_hoarder"].plates_abandoned > 0, "plate hoarder loads plates")
	check(barked("plate_hoarder", "leaving"), "plate hoarder walks off")
	var left := 0
	for s in get_tree().get_nodes_in_group("gym_spot"):
		left += s.loose_plates
	check(left > 0, "plates are left lying on the spot (%d)" % left)
	check(barked("advice_guy", "advice"), "advice guy gives unsolicited advice")
	check(barked("squat_rack_curler", "curl"), "someone curls in the squat rack")

	# Knockdown and recovery.
	var g = n["grunter"]
	g.apply_hit(Vector3(5, 0, 0), null)
	check(g.state == g.State.KNOCKED_DOWN, "apply_hit knocks the grunter down")
	check(barked("grunter", "knocked_down"), "grunter barks when knocked down")
	await sim(6.0)
	check(not g.is_down(), "grunter gets back up")

	# Chaos near the mirror hog.
	var hog = n["mirror_hog"]
	var before := barks.filter(func(b): return b[1] == "witness").size()
	NpcEvents.report_chaos(hog.global_position, 1.5, player)
	check(hog.state == hog.State.KNOCKED_DOWN, "dumbbell drop knocks over the nearby mirror hog")
	await sim(0.1)
	var witnesses := barks.filter(func(b): return b[1] == "witness").size() - before
	print("   witness barks: ", witnesses)

	# Bully someone repeatedly and they come after you.
	var curler = n["squat_rack_curler"]
	await sim(6.0)
	for i in 3:
		player.global_position = curler.global_position + Vector3(0, 0, -1.0)
		player.look_at(curler.global_position, Vector3.UP, true)
		player.shove()
		await sim(4.5)
	check(curler.states_visited.has("ANGRY"), "repeatedly shoved NPC gets angry and chases")

	# Re-racking.
	var dirty: Node3D = null
	for s in get_tree().get_nodes_in_group("gym_spot"):
		if s.loose_plates > 0:
			dirty = s
	if dirty:
		player.global_position = dirty.global_position
		check(player.rerack() > 0 and dirty.loose_plates == 0, "player can re-rack abandoned plates")
