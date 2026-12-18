extends Node
## Scripted multi-day playthrough of the real gym scene, pressing the same keys a
## player would: lift, eat, pose, work, shop, sleep, save and reload, pull an
## all-nighter, mash keys. Looks for crashes, softlocks, save/load drift and odd stats.
## Run: godot --headless --path . res://tests/playtest.tscn -- --days=30
## Also check the output for "SCRIPT ERROR" lines (crashes print those, not FAIL).

const SAVE := "user://playtest_save.json"
const SHOP_SAVE := "user://playtest_shop.json"
var fails := 0
var game
var hud
var player
var last_feed := ""


func check(ok: bool, what: String) -> void:
	if not ok:
		print("FAIL  " + what)
		fails += 1


func pass_(what: String) -> void:
	print("PASS  " + what)


func _ready() -> void:
	await get_tree().process_frame
	var days := 30
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--days="):
			days = int(a.trim_prefix("--days="))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SHOP_SAVE))
	UiBus.feed_message.connect(func(t, _c): last_feed = t)
	await _boot()
	check(hud.get_node_or_null("Tutorial") != null or game.get("tutorial") != null, "first-day tutorial exists")

	# --- normal days: lift at every station, eat, pose, press N -------------------
	var log_rows := []
	for d in days:
		var start_day: int = game.sim.day
		var sets := 0
		for st in ["bench", "squat", "deadlift", "dumbbell", "pullup"]:
			for i in 2:
				if await _do_set(st, 0.7):
					sets += 1
		for i in 4:
			await _eat()
		await _pose()
		check(not player.input_locked, "day %d: player can walk after the mirror" % start_day)
		if start_day % 2 == 0:
			var m: int = Shop.get_money(game.PID)
			await _key(KEY_J)
			check(Shop.get_money(game.PID) > m or game.sim.hours_left_today() < 4.0, "day %d: J pays for a shift" % start_day)
		if Shop.get_money(game.PID) >= 60 and game.sim.hours_left_today() > 2.0:
			await _key(KEY_B)
			check(game.shop_ui != null, "day %d: B opens the shop" % start_day)
			var kcal: float = game.sim.kcal_today
			var r: Dictionary = Shop.buy(game.PID, "mass_gainer")
			if r["ok"]:
				Shop.use_item(game.PID, "mass_gainer")
				check(game.sim.kcal_today > kcal, "day %d: a bought mass gainer counts as food" % start_day)
			await _key(KEY_B)
			check(game.shop_ui == null and not player.input_locked, "day %d: B closes the shop" % start_day)
		await _key(KEY_N)
		check(game.sim.day == start_day + 1, "day %d: N flips the day (now %d)" % [start_day, game.sim.day])
		check(not game.sim.done_for_day, "day %d: not stuck in bed after the flip" % start_day)
		check(not hud.is_local_done(), "day %d: HUD done button reset after the flip" % start_day)
		check(sets >= 6, "day %d: could do at least 6 sets (did %d)" % [start_day, sets])
		var s: Dictionary = game.sim.get_stats()
		log_rows.append("day %2d  $%4d  sets %2d  bench %5.1f  squat %5.1f  dead %5.1f  bw %5.1f  bf %4.1f%%  energy %3d  mood %3d" % [
			start_day, Shop.get_money(game.PID), sets, game.sim.base_1rm("bench"), game.sim.base_1rm("squat"), game.sim.base_1rm("deadlift"),
			s["bodyweight_kg"], s["body_fat_pct"], int(s["energy"]), int(s["mood"])])
		for k in ["energy", "mood", "body_fat_pct", "bodyweight_kg"]:
			check(is_finite(float(s[k])) and float(s[k]) >= 0.0, "day %d: %s is sane (%s)" % [start_day, k, s[k]])
	for r in log_rows:
		print(r)
	pass_("%d normal days played" % days)

	# --- save / load round trip --------------------------------------------------
	var before: Dictionary = game.sim.to_dict()
	await _reboot()
	var after: Dictionary = game.sim.to_dict()
	for k in before.keys():
		check(JSON.stringify(before[k]) == JSON.stringify(after[k]), "save/load keeps '%s'" % k)  # 15 digits
	check(game.get("tutorial") == null or not game.tutorial.active, "tutorial doesn't come back after day 1")
	pass_("save/load round trip")

	# --- the grinder: lift until the game stops you, past 2 AM --------------------
	var start_day: int = game.sim.day
	var refusals := {}
	var guard := 0
	while game.sim.day == start_day and guard < 80:
		guard += 1
		if not await _do_set("bench", 0.9):
			refusals[last_feed] = true
			if game.sim.day == start_day:
				game.sim.pass_time(1.0)  # skip ahead like an idle player
	check(game.sim.day == start_day + 1, "pulling an all-nighter ends the day (day %d -> %d)" % [start_day, game.sim.day])
	check(not game.sim.is_set_active(), "no set left running after passing out")
	check(not player.input_locked, "player not frozen after passing out mid-set")
	check(not hud.is_local_done(), "HUD done button reset after passing out")
	print("refusal messages seen: ", refusals.keys())
	pass_("all-nighter")

	# --- a set that runs past 2 AM (used to crash: endless loop in the sim) --------
	start_day = game.sim.day
	game.sim.hour = 25.7
	game.sim.energy = 90.0
	await _do_set("bench", 0.7)
	check(game.sim.day == start_day + 1, "a set that runs past 2 AM passes you out into the next day")
	check(not game.sim.is_set_active() and not player.input_locked, "and leaves you free to move")
	check(not hud.is_local_done(), "and the done button is reset")
	pass_("set past 2 AM")

	# --- quit while in bed, reload: no softlock -----------------------------------
	game.sim.done_for_day = true
	game.sim.save_to_file(SAVE)
	var d0: int = game.sim.day
	await _reboot()
	check(not game.sim.done_for_day, "loading a save made in bed starts a fresh day")
	await _do_set("bench", 0.7)
	check(game.last_set.get("reps", 0) > 0 or game.sim.day > d0, "can lift after loading an in-bed save")
	pass_("in-bed save")

	# --- weight buttons can't go below the bar -----------------------------------
	_go_to("bench")
	await _frames(3)
	for i in 60:
		await _key(KEY_DOWN)
	check(game._weight_for("bench") >= 20.0, "bench weight never goes below the empty bar (%.1f)" % game._weight_for("bench"))
	await _key(KEY_E)
	check(game.sim.is_set_active(), "can start a set at the lightest weight")
	await _key(KEY_R)

	# --- spam keys mid-set and mid-pose -------------------------------------------
	await _key(KEY_E)
	for k in [KEY_E, KEY_N, KEY_F2, KEY_UP, KEY_1, KEY_ESCAPE]:
		await _key(k)
	await _key(KEY_R)
	await _frames(5)
	check(not game.sim.is_set_active(), "set ends after key spam")
	if game.sim.done_for_day:
		await _key(KEY_N)
	check(not player.input_locked, "player free after key spam")

	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)


# ------------------------------------------------------------------ helpers

func _boot() -> void:
	game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = SAVE
	game.shop_save_path = SHOP_SAVE
	get_tree().root.add_child(game)
	await _frames(5)
	hud = game.hud
	player = game.player


func _reboot() -> void:
	game.queue_free()
	await _frames(2)
	await _boot()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _key(k: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = pressed
		get_viewport().push_input(ev)
		await get_tree().process_frame


func _go_to(station: String) -> void:
	for n in get_tree().get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") == station:
			player.global_position = n.global_position + Vector3(0, 0.1, 0)
			return


## Walks to a station, presses E, plays reps with a simulated player, racks with R.
## Returns true if a set with at least one rep happened.
func _do_set(station: String, skill: float) -> bool:
	if player.input_locked or player.is_ragdoll:
		await _frames(1)
		var g := 0
		while player.is_ragdoll and g < 600:  # wait for the player to get back up
			g += 1
			await get_tree().physics_frame
		if player.input_locked:
			return false
	_go_to(station)
	await _frames(3)
	if game._target.get("station", "") != station:
		check(false, "%s is targetable when standing on it" % station)
		return false
	await _key(KEY_E)
	if not game.sim.is_set_active():
		return false
	var rng := RandomNumberGenerator.new()
	var reps := 0
	while game.sim.is_set_active() and reps < 8:
		var p: Dictionary = game.sim.next_rep_params()
		game.mg.phase = GSRepMinigame.Phase.IDLE
		game._on_rep_finished(GSRepMinigame.simulate_rep(p["difficulty"], p["technique"], skill, rng))
		reps += 1
		await get_tree().process_frame
	if game.sim.is_set_active():
		await _key(KEY_R)
	await _frames(2)
	check(not player.input_locked, "player unlocked after a %s set" % station)
	return int(game.last_set.get("reps", 0)) > 0


func _eat() -> void:
	var spot: Node3D = get_tree().get_first_node_in_group("food_spot")
	player.global_position = spot.global_position + Vector3(0, 0.1, 0)
	await _frames(3)
	await _key(KEY_E)


func _pose() -> void:
	var spot: Node3D = get_tree().get_first_node_in_group("pose_spot")
	player.global_position = spot.global_position + Vector3(0, 0.1, 0)
	await _frames(3)
	await _key(KEY_E)
	if game._mirror_layer == null:
		check(game.sim.hours_left_today() < 0.5, "E at the mirror opens the posing game")
		return
	var solo = game._mirror_layer.get_child(0)
	var guard := 0
	while solo.state == "play" and guard < 4000:
		guard += 1
		for n in solo.chart.notes:
			if absf(float(n["time"]) - solo.song_time) < 0.02 and not n.get("_hit", false):
				n["_hit"] = true
				solo.press(int(n["lane"]))
		solo.step(1.0 / 60.0)
	solo.finished.emit(solo._result())
	await _frames(2)
