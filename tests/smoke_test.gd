extends Node
## Headless check that the playable gym loads, the player can do a set, eat and sleep.
## Run: godot --headless --path . res://tests/smoke_test.tscn

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	var packed: PackedScene = load("res://game/gym_game.tscn")
	check(packed != null, "gym scene loads")
	if packed == null:
		get_tree().quit(1)
		return
	var game = packed.instantiate()
	if not ("save_path" in game):
		check(false, "gym_game.gd compiles")
		get_tree().quit(1)
		return
	game.save_path = "user://smoke_test_save.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path.get_basename() + "_swolelord.json"))
	game.shop_save_path = "user://smoke_test_shop.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.shop_save_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://smoke_test_save_events.json"))
	get_tree().root.add_child(game)
	for i in 10:
		await get_tree().process_frame
	var player: Node3D = game.get_node_or_null("Player")
	check(player != null, "player spawned")
	check(player.body != null, "player has a cartoon body")
	check(get_tree().get_nodes_in_group("station_use_point").size() >= 4, "level has stations")
	var art_props := get_tree().get_nodes_in_group("loose_prop").filter(func(n): return n.has_meta("art_item"))
	check(art_props.size() >= 5 and art_props[0] is RigidBody3D, "Blender plates/dumbbells are rigid bodies (%d)" % art_props.size())
	check(art_props[0].get_children().any(func(c): return c is CollisionShape3D), "art props kept their collision")
	player.toggle_blender_character()
	check(player.using_blender and player.blender_char != null and player.blender_char.visible, "Blender character swaps in")
	player.toggle_blender_character()
	check(not player.using_blender and player.body.visible, "and back to the cartoon body")
	# Walk to the bench and do a set via the real minigame.
	var bench: Node3D
	for n in get_tree().get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") == "bench":
			bench = n
	player.global_position = bench.global_position + Vector3(0, 0.1, 0)
	for i in 5:
		await get_tree().process_frame
	check(game._target.get("station", "") == "bench", "bench is the interaction target")
	game._interact()
	check(game.sim.is_set_active(), "set started at bench")
	# Play 2 reps of the controller minigame: mash to lockout, hold to lower.
	var mg: TapLift = game.mg
	check(mg.style == TapLift.Style.MASH, "bench is a mash lift")
	for rep in 2:
		var guard := 0
		while mg.phase == GSRepMinigame.Phase.BRACE and guard < 200:
			guard += 1
			mg.update(0.016)
		guard = 0
		while mg.phase == GSRepMinigame.Phase.LIFT and guard < 2000:
			guard += 1
			if guard % 6 == 0:   # ~10 taps a second
				game._unhandled_input(_key_event(KEY_SPACE, true))
				game._unhandled_input(_key_event(KEY_SPACE, false))
			mg.update(0.016)
		check(mg.phase == GSRepMinigame.Phase.LOWER, "rep %d: mashing locks the bar out" % (rep + 1))
		while mg._phase_t < TapLift.LOCKOUT_PAUSE:
			mg.update(0.016)
		game._unhandled_input(_key_event(KEY_SPACE, true))
		while mg.lower_time < GSRepMinigame.LOWER_TARGET_SEC:
			mg.update(0.016)
		game._unhandled_input(_key_event(KEY_SPACE, false))
		check(mg.result.get("success", false) and float(mg.result.get("form", 0)) > 0.6, "rep %d: good form (%.2f)" % [rep + 1, float(mg.result.get("form", 0))])
		game._next_rep_in = -1.0
		if game.sim.is_set_active():
			game._begin_rep()
	
	game._end_set()
	check(not game.sim.is_set_active(), "set ended")
	check(int(game.last_set.get("reps", 0)) == 2, "2 reps counted (got %s)" % game.last_set.get("reps", 0))
	check(game._goals[0].progress == 1, "set goal ticked")
	# Chaos: pick up a Blender plate, throw it, get ragdolled, get back up.
	var plate: ChaosProp = art_props[0]
	player.global_position = plate.global_position + Vector3(0.6, 0.1, 0)
	for i in 3:
		await get_tree().physics_frame
	player.pick_up(plate)
	check(player.held == plate, "picked up a %s" % plate.name)
	player.throw()
	check(player.held == null, "threw it")
	player.ragdoll(Vector3(0, 3, 2), &"hit")
	check(player.is_ragdoll, "player ragdolls")
	for i in 20:
		await get_tree().physics_frame
	player.recover()
	check(not player.is_ragdoll and player.body.visible, "player gets back up")
	# NPCs: five regulars wander the garage, bark, and fall over when hit.
	check(get_tree().get_nodes_in_group("gym_npc").is_empty(), "gym starts empty (no NPC regulars)")
	game._toggle_npcs()   # the rest of the test uses them
	await get_tree().process_frame
	var npcs := get_tree().get_nodes_in_group("gym_npc")
	check(npcs.size() == 5, "5 NPC regulars spawned (%d)" % npcs.size())
	var barks := [0]
	NpcEvents.npc_barked.connect(func(_n, _t, _k): barks[0] += 1)
	Engine.time_scale = 6.0
	for i in 360:
		await get_tree().physics_frame
	Engine.time_scale = 1.0
	check(barks[0] > 0, "NPCs barked %d times in ~6 game-seconds x6" % barks[0])
	var victim: Node3D = npcs[0]
	plate.global_position = victim.global_position + Vector3(0, 1.0, 1.2)
	plate.linear_velocity = Vector3(0, 0, -9)
	plate.prev_velocity = plate.linear_velocity
	var downs := [0]
	NpcEvents.npc_knocked_down.connect(func(_n, _b): downs[0] += 1)
	for i in 30:
		await get_tree().physics_frame
	check(downs[0] > 0, "thrown plate knocks an NPC down")
	# Mirror posing: walk to the mirror, play a routine by auto-hitting every pose.
	var pose_spot: Node3D = get_tree().get_first_node_in_group("pose_spot")
	player.global_position = pose_spot.global_position + Vector3(0, 0.1, 0)
	for i in 5:
		await get_tree().process_frame
	check(game._target.get("kind", "") == "pose", "mirror is the interaction target")
	var money_before: int = Shop.get_money(game.PID)
	game._interact()
	check(game.mirror != null, "mirror posing minigame opens")
	var solo = game.mirror
	check(solo._cam != null and solo._cam.current, "mirror camera shows your front")
	solo.auto_play = true   # a bot holds and releases poses
	var guard := 0
	while solo.state == "play" and guard < 4000:
		guard += 1
		solo.step(1.0 / 60.0)
	check(solo.state == "results", "flex-off finished (grade %s, %d pts, gags %s)" % [solo.flex.grade(), solo.flex.score, solo.flex.gags_seen])
	solo.close()
	check(game.mirror == null and game.mirror_grade_today != "" and Shop.get_money(game.PID) > money_before, "posing pays tips")
	# Money comes from the daily loop now: ticking a goal pays, J does nothing.
	var before: int = Shop.get_money(game.PID)
	var hour_before: float = game.sim.hour
	game._unhandled_input(_key_event(KEY_J, true))
	check(Shop.get_money(game.PID) == before and game.sim.hour == hour_before, "J (job shift) is trimmed out")
	game._bump_goal("pose")   # the mirror already ticked POSE: no double pay
	check(Shop.get_money(game.PID) == before, "a ticked goal doesn't pay twice")
	for i in 3:
		game._bump_goal("eat")
	check(game.loop.goals[1].done and Shop.get_money(game.PID) > before, "EAT goal done pays ($%d -> $%d)" % [before, Shop.get_money(game.PID)])
	check(not game.hud._chaos_panel.is_visible_in_tree(), "chaos slider hidden")
	# Shop: open it, buy a headband.
	before = Shop.get_money(game.PID)
	game._open_shop()
	check(game.shop_ui != null and player.input_locked, "shop opens and freezes the player")
	var r: Dictionary = Shop.buy(game.PID, "headband")
	check(r["ok"], "bought a headband (%s)" % r.get("reason", ""))
	game._close_shop()
	check(game.shop_ui == null and not player.input_locked, "shop closes")
	# Day events + weekly goals + plate clubs (modules/day-events).
	check(game.life != null and game.life.fired, "day 1 event fired (%s)" % game.life.today.get("id", "none"))
	check(game.life.board_goals().size() >= 3, "goals board has bonus, weekly and plate club notes")
	game.life.force_event("plate_avalanche")
	check(get_tree().get_nodes_in_group("event_prop").size() >= 8, "plate avalanche dropped plates")
	var day: int = game.sim.day
	game.posedown_instant_headless = false   # play the whole show below
	UiBus.day_done_requested.emit(true)
	check(game.sim.day == day + 1, "done for the day flips to day %d" % (day + 1))
	check(game.life.today_day == day + 1, "a new day's event was rolled")
	# Nightly Swolelord vote starts on the day flip.
	var pd = game.posedown
	check(pd != null and pd.vote.contestants.size() == 4, "Swolelord posedown starts with 4 posers")
	check(not pd.vote.cast(pd.local_id, pd.local_id)["ok"], "you can't vote for yourself")
	# Rebindable vote actions: skip ahead, step right, vote (never for yourself).
	for a in ["vote_skip", "vote_next", "vote_confirm"]:
		check(InputMap.has_action(a), "vote action %s exists" % a)
	pd._unhandled_input(_action_event("vote_skip"))
	check(pd.state == "vote", "vote_skip jumps to the vote")
	var before_pick: int = pd._pick
	pd._unhandled_input(_action_event("vote_next"))
	check(pd._pick != before_pick, "vote_next moves the pick")
	if pd.vote.contestants[pd._pick]["id"] == pd.local_id:
		pd._unhandled_input(_action_event("vote_next"))
	pd._unhandled_input(_action_event("vote_confirm"))
	check(pd.vote.has_voted(pd.local_id), "vote_confirm casts your vote")
	pd.auto_play = true
	var g2 := 0
	while is_instance_valid(pd) and pd.is_inside_tree() and g2 < 6000:
		g2 += 1
		pd.step(1.0 / 30.0)
	check(game.posedown == null, "posedown runs to the end and closes")
	check(not pd.standings.is_empty() and pd.standings[0]["titles"].has("SWOLELORD"), "someone is crowned Swolelord")
	check(pd.tally.values().reduce(func(a, b): return a + b, 0) >= 1, "Swolelord tally saved")
	check(player.visible and not player.input_locked, "player is back after the show")
	check(get_tree().get_nodes_in_group("swolelord_crown").size() == 1, "the Swolelord wears the crown in the gym")
	check(game.get_node_or_null("WallOfSwole") != null, "Wall of Swole is up")
	for i in 30:
		await get_tree().process_frame
	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)


func _key_event(k: int, pressed: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = pressed
	return ev


func _action_event(a: String) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = a
	ev.pressed = true
	return ev
