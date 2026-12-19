extends Node
## The clearer lifting flow: how-to card first, mash up, hold to lower,
## then the player picks another rep (A / SPACE) or finish (B / R).
## Run: godot --headless --path . res://tests/lift_flow_test.tscn

var fails := 0
var game


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	_rules()
	await get_tree().process_frame
	# Back up the real "seen" counter so the test doesn't eat Jacob's first cards.
	var seen_backup := ""
	if FileAccess.file_exists(HowToCard.SEEN_PATH):
		seen_backup = FileAccess.get_file_as_string(HowToCard.SEEN_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(HowToCard.SEEN_PATH))
	HowToCard.enabled = true
	game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://lift_flow_save.json"
	game.shop_save_path = "user://lift_flow_shop.json"
	for p in [game.save_path, game.shop_save_path, "user://lift_flow_save_events.json", "user://lift_flow_save_swolelord.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().root.add_child(game)
	for i in 10:
		await get_tree().process_frame
	await _flow()
	HowToCard.enabled = false
	if seen_backup != "":
		var f := FileAccess.open(HowToCard.SEEN_PATH, FileAccess.WRITE)
		f.store_string(seen_backup)
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(HowToCard.SEEN_PATH))
	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)


## Pure TapLift lowering rules.
func _rules() -> void:
	var g := _to_top(0.2)
	# Waits at the top for a moment before it falls by itself.
	for i in int(TapLift.LOCKOUT_PAUSE / 0.016) + 20:
		g.update(0.016)
	check(g.hanging and g.bar >= 0.99, "bar waits at the top for the hold")
	for i in int(TapLift.LOWER_WAIT_SEC / 0.016) + 10:
		g.update(0.016)
	check(g.bar < 0.95 and not g.hanging, "nobody holds: the bar starts to fall by itself")
	var guard := 0
	while g.phase != GSRepMinigame.Phase.DONE and guard < 600:
		guard += 1
		g.update(0.016)
	check(g.result.get("success", false) and g.result.get("dropped", false), "let it crash: rep counts but marked dropped")
	# Hold half way, let go, catch it again.
	g = _to_top(0.2)
	for i in int(TapLift.LOCKOUT_PAUSE / 0.016) + 2:
		g.update(0.016)
	g.press()
	for i in int(TapLift.LOWER_TARGET_SEC * 0.5 / 0.016):
		g.update(0.016)
	check(absf(g.bar - 0.5) < 0.08, "holding lowers the bar steadily (%.2f at half time)" % g.bar)
	g.release()
	var before := g.bar
	g.update(0.1)
	check(before - g.bar > 0.2, "let go: it falls fast")
	g.press()
	guard = 0
	while g.phase != GSRepMinigame.Phase.DONE and guard < 600:
		guard += 1
		g.update(0.016)
	var lower: float = g.result.get("lower", 0.0)
	check(lower > 0.5 and lower < 0.95 and not g.result.get("dropped", true), "caught it: partly controlled (%.2f)" % lower)
	# Holding from the last tap straight into the lower works too (no re-press).
	g = TapLift.new()
	g.start(0.1, 3.0)
	guard = 0
	while g.phase != GSRepMinigame.Phase.LOWER and guard < 1000:
		guard += 1
		if guard % 6 == 0:
			g.release()
			g.press()
		g.update(0.016)
	while g.phase != GSRepMinigame.Phase.DONE and guard < 2000:
		guard += 1
		g.update(0.016)
	check(g.result.get("lower", 0.0) > 0.95, "still holding after the last tap lowers it cleanly")


func _to_top(d: float) -> TapLift:
	var g := TapLift.new()
	g.start(d, 3.0)
	var guard := 0
	while g.phase != GSRepMinigame.Phase.LOWER and guard < 1000:
		guard += 1
		if guard % 6 == 0:
			g.press()
			g.release()
		g.update(0.016)
	return g


func _flow() -> void:
	var bench: Node3D
	for n in get_tree().get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") == "deadlift" or (bench == null and n.get_meta("station", "") == "bench"):
			bench = n
	game.player.global_position = bench.global_position + Vector3(0, 0.1, 0)
	for i in 5:
		await get_tree().process_frame
	game._interact()
	check(game.sim.is_set_active(), "set started at %s" % bench.get_meta("station"))
	check(game._howto != null and game.mg.phase == GSRepMinigame.Phase.IDLE, "first set: how-to card shows, rep waits for it")
	check(game.meter.get_child_count() == 1, "card sits on the rep meter")
	_tap(KEY_SPACE)
	check(game._howto != null, "a mash still going can't skip the card by accident")
	await get_tree().create_timer(0.5).timeout
	_tap(KEY_SPACE)
	await get_tree().process_frame
	check(game._howto == null and game.mg.phase == GSRepMinigame.Phase.BRACE, "SPACE / A on the card starts the first rep")
	await _play_rep()
	check(game.sim.is_set_active() and game.meter.reps == 1, "one rep counted, set still going")
	await get_tree().create_timer(0.7).timeout
	check(game._rep_ready and game.mg.phase == GSRepMinigame.Phase.DONE, "after the rep the game waits for the player (no auto rep)")
	_tap(KEY_SPACE)
	check(not game._rep_ready and game.mg.phase == GSRepMinigame.Phase.BRACE, "SPACE / A = another rep")
	await _play_rep()
	await get_tree().create_timer(0.7).timeout
	_tap(KEY_R)
	check(not game.sim.is_set_active() and int(game.last_set.get("reps", 0)) == 2, "R / B finishes the set with 2 reps")
	# Second set: card shows once more (SHOW_TIMES = 2), third set: gone.
	for i in 2:
		game.player.global_position = bench.global_position + Vector3(0, 0.1, 0)
		await get_tree().create_timer(0.4).timeout
		game._interact()
		check(game.sim.is_set_active(), "set %d started" % (i + 2))
		check((game._howto != null) == (i == 0), "set %d: card %s" % [i + 2, "shows" if i == 0 else "is gone"])
		_tap(KEY_R)
		check(not game.sim.is_set_active() and game._howto == null, "R / B on the card backs out of the set")


func _play_rep() -> void:
	var mg: TapLift = game.mg
	var guard := 0
	while mg.phase == GSRepMinigame.Phase.BRACE and guard < 200:
		guard += 1
		await get_tree().process_frame
	guard = 0
	while mg.phase == GSRepMinigame.Phase.LIFT and guard < 2000:
		guard += 1
		mg.update(0.0)
		_tap(KEY_SPACE)
		await get_tree().process_frame
		await get_tree().process_frame
	game._unhandled_input(_key(KEY_SPACE, true))
	guard = 0
	while mg.phase == GSRepMinigame.Phase.LOWER and guard < 2000:
		guard += 1
		await get_tree().process_frame
	game._unhandled_input(_key(KEY_SPACE, false))
	check(mg.result.get("success", false) and mg.result.get("lower", 0.0) > 0.9, "rep: mash up, hold down (form %.2f)" % mg.result.get("form", 0.0))


func _tap(k: int) -> void:
	game._unhandled_input(_key(k, true))
	game._unhandled_input(_key(k, false))


func _key(k: int, pressed: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = pressed
	return ev
