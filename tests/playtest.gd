extends Node
## Scripted multi-day playthrough of the real gym scene, pressing the same keys a
## player would: lift, eat, pose, work, shop, sleep, save and reload, pull an
## all-nighter, mash keys. Looks for crashes, softlocks, save/load drift and odd stats.
## Run: godot --headless --path . res://tests/playtest.tscn -- --days=30
## Add --bots=3 to play the same days with AI swole mates in the crew.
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
	var bots := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--days="):
			days = int(a.trim_prefix("--days="))
		elif a.begins_with("--bots="):
			bots = int(a.trim_prefix("--bots="))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SHOP_SAVE))
	UiBus.feed_message.connect(func(t, _c): last_feed = t)
	await _boot()
	if bots > 0:
		game.mates.set_count(bots)
		for i in 10: await get_tree().process_frame
		check(game.mates.mates.size() == bots, "%d swole mate bots joined" % bots)
	check(hud.get_node_or_null("Tutorial") != null or game.get("tutorial") != null, "first-day tutorial exists")

	# --- normal days: lift at every station, eat, pose, press N -------------------
	var log_rows := []
	var bw_start: float = game.sim.bodyweight_kg()
	for d in days:
		var start_day: int = game.sim.day
		var sets := 0
		for st in ["bench", "squat", "deadlift", "dumbbell", "pullup"]:
			for i in 2:
				if await _do_set(st, 0.7):
					sets += 1
		# A normal day's eating from the fridge (~2,500 kcal, about an hour of the clock):
		# chicken x3 plus breakfast, lunch, dinner and a snack.
		for food in ["oats_pb", "boiled_chicken", "chicken_rice_box", "boiled_chicken", "pb_sandwich", "boiled_chicken", "protein_shake"]:
			await _eat(food)
		await _pose()
		check(not player.input_locked, "day %d: player can walk after the mirror" % start_day)
		check(game.loop.all_done() or game.sim.day != start_day, "day %d: LIFT, EAT and POSE goals all ticked" % start_day)
		if start_day % 5 == 0 and game.sim.hours_left_today() > 2.0:
			await _key(KEY_B)
			check(game.shop_ui != null, "day %d: B opens the shop" % start_day)
			var kcal: float = game.sim.kcal_today
			var r: Dictionary = Shop.buy(game.PID, "protein_powder")
			if r["ok"]:
				var prot: float = game.sim.protein_today
				Shop.use_item(game.PID, "protein_powder")
				check(game.sim.protein_today > prot, "day %d: protein powder adds protein" % start_day)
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
	check(game.sim.bodyweight_kg() >= bw_start - 1.0, "normal eating holds weight (%.1f -> %.1f kg)" % [bw_start, game.sim.bodyweight_kg()])
	print("body fat after %d days of normal eating: %.1f%%" % [days, game.sim.body_fat_pct])
	pass_("%d normal days played" % days)

	# --- save / load round trip --------------------------------------------------
	# Random daily events can nudge mood/energy between autosaves; compare what was saved.
	game.sim.save_to_file(SAVE)
	var before: Dictionary = game.sim.to_dict()
	await _reboot()
	var after: Dictionary = game.sim.to_dict()
	for k in before.keys():
		var same := _same(before[k], after[k])
		check(same, "save/load keeps '%s'" % k)
		if not same:
			_print_diff(k, before[k], after[k])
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
	# Start the set first, then jump the clock, so injuries, low energy or a random
	# daily event can't stop the set from starting at all.
	if game.sim.done_for_day:
		await _key(KEY_N)
	for m in game.sim.muscles.values():
		m["injury_days"] = 0
	game.sim.energy = 90.0
	_go_to("bench")
	await _frames(3)
	await _key(KEY_E)
	check(game.sim.is_set_active(), "late set starts")
	start_day = game.sim.day
	game.sim.hour = 25.7
	var rng2 := RandomNumberGenerator.new()
	var p2: Dictionary = game.sim.next_rep_params()
	game.mg.phase = GSRepMinigame.Phase.IDLE
	game._on_rep_finished(GSRepMinigame.simulate_rep(0.0, p2["technique"], 1.0, rng2))
	if game.sim.is_set_active():
		await _key(KEY_R)
	await _frames(2)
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
	if get_tree().paused:  # Esc opened the pause menu: Esc again closes it
		await _key(KEY_ESCAPE)
	check(not get_tree().paused, "Esc closes the pause menu")
	if game.sim.done_for_day:
		await _key(KEY_N)
	check(not player.input_locked, "player free after key spam")

	# --- diet: a dirty bulk clearly adds fat, normal eating stays lean -----------
	var normal_bf := _diet_run(["oats_pb", "boiled_chicken", "chicken_rice_box", "boiled_chicken", "pb_sandwich", "boiled_chicken", "eggs_6"])
	var dirty_bf := _diet_run(["oats_pb", "chicken_rice_box", "pb_sandwich", "chicken_rice_box", "eggs_6", "pb_sandwich", "chicken_rice_box", "boiled_chicken", "oats_pb"])
	check(normal_bf > 8.0 and normal_bf < 14.0, "skinny start, normal eating: about 10-12%% fat after 30 days (%.1f%%)" % normal_bf)
	check(dirty_bf > normal_bf + 8.0, "dirty bulk clearly adds fat (%.1f%% vs %.1f%%)" % [dirty_bf, normal_bf])

	# --- supplements and substances change the sim ------------------------------
	await _supplements()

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


func _bot_on(station: String) -> bool:
	for n in get_tree().get_nodes_in_group("station_use_point"):
		if n.get_meta("station", "") == station and game.mates and game.mates.spot_busy(n):
			return true
	return false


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
		# A swole mate bot using this station blocks it on purpose.
		check(_bot_on(station), "%s is targetable when standing on it" % station)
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


func _eat(food := "boiled_chicken") -> void:
	var spot: Node3D = get_tree().get_first_node_in_group("food_spot")
	player.global_position = spot.global_position + Vector3(0, 0.1, 0)
	await _frames(3)
	var guard := 0
	while game.FRIDGE[game._fridge_pick] != food and guard < 30:  # Down arrow through the fridge
		guard += 1
		await _key(KEY_DOWN)
	check(game.FRIDGE[game._fridge_pick] == food, "fridge has %s" % food)
	var kcal: float = game.sim.kcal_today
	await _key(KEY_E)
	check(game.sim.kcal_today > kcal or game.sim.stomach > game.sim.stomach_capacity, "ate %s" % food)


func _pose() -> void:
	var spot: Node3D = get_tree().get_first_node_in_group("pose_spot")
	player.global_position = spot.global_position + Vector3(0, 0.1, 0)
	await _frames(3)
	await _key(KEY_E)
	if game.mirror == null:
		check(game.sim.hours_left_today() < 0.5, "E at the mirror opens the posing game")
		return
	var solo = game.mirror
	solo.auto_play = true   # a bot holds and releases poses
	var guard := 0
	while solo.state == "play" and guard < 4000:
		guard += 1
		solo.step(1.0 / 60.0)
	solo.close()
	await _frames(2)


func _use(item: String) -> void:
	Shop.earn(game.PID, 5000, "test money")
	var r: Dictionary = Shop.buy(game.PID, item)
	check(r["ok"], "bought %s (%s)" % [item, r.get("reason", "")])
	r = Shop.use_item(game.PID, item)
	check(r["ok"], "used %s (%s)" % [item, r.get("reason", "")])


func _supplements() -> void:
	var sim: GymSim = game.sim
	var base: float = sim.current_1rm("bench")
	await _use("creatine")
	var cr: float = sim.current_1rm("bench")
	check(cr > base * 1.03, "creatine raises today's bench (%.1f -> %.1f)" % [base, cr])
	var rir0: float = sim.mod("stamina_add", 0.0)
	await _use("pre_workout")
	check(sim.mod("stamina_add", 0.0) > rir0 + 10.0, "pre-workout adds stamina (extra reps)")
	check(sim.mod("sleep_quality_add", 0.0) < 0.0, "pre-workout hurts sleep while it lasts")
	Shop.advance_time(4.0)
	check(sim.mod("sleep_quality_add", 0.0) == 0.0, "pre-workout wears off after 3 hours")
	check(str(Shop.can_buy(game.PID, "steroid_starter").get("reason", "")).begins_with("Reach rank"), "steroids wait for rank Unit")
	var gate: Callable = Shop.buy_gate
	Shop.buy_gate = Callable()   # this test checks the drug itself, not the rank lock
	await _use("steroid_starter")
	Shop.buy_gate = gate
	check(sim.mod("muscle_gain_mult", 1.0) > 1.4, "steroids boost muscle growth")
	check(sim.mod("injury_risk_mult", 1.0) > 1.0, "steroids raise injury risk")
	check(sim.current_1rm("bench") > cr * 1.1, "steroids raise strength (%.1f)" % sim.current_1rm("bench"))
	# Sleep through the 7-day cycle: shop time follows nights now, not just awake hours.
	var d0 := sim.day
	for d in 8:
		await _key(KEY_N)
	check(sim.mod("muscle_gain_mult", 1.0) < 1.4, "steroid cycle ends after a week of nights (day %d -> %d, x%.2f)" % [d0, sim.day, sim.mod("muscle_gain_mult", 1.0)])
	check(sim.mod("strength_mult", 1.0) < 1.0, "then the post-cycle crash hits")
	for d in 4:
		await _key(KEY_N)
	check(is_equal_approx(sim.mod("strength_mult", 1.0), 1.0), "crash wears off")
	await _use("weed_joint")
	check(sim.mod("form_stability_add", 0.0) < 0.0, "weed makes your form wobbly")
	check(sim.mod("appetite_mult", 1.0) > 1.0, "weed gives the munchies (more fits in the stomach)")
	check(sim.mod("recovery_mult", 1.0) > 1.0, "weed helps recovery")
	var rng := RandomNumberGenerator.new()
	sim.start_set("bench", 30.0)
	var p := sim.next_rep_params()
	check(float(p["difficulty"]) > 0.05, "weed makes the timing harder (difficulty %.2f)" % p["difficulty"])
	sim.end_set()
	pass_("supplements and substances")


func _print_diff(path: String, a: Variant, b: Variant) -> void:
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		for key in a.keys():
			if JSON.stringify(a[key]) != JSON.stringify(b.get(key)):
				_print_diff(path + "." + str(key), a[key], b.get(key))
		for key in b.keys():
			if not a.has(key):
				print("   %s.%s only after load: %s" % [path, key, JSON.stringify(b[key])])
	else:
		print("   %s: saved %s, loaded %s" % [path, JSON.stringify(a), JSON.stringify(b)])


## Equal, allowing the last-digit float wobble a JSON round trip can add.
func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) == TYPE_DICTIONARY and typeof(b) == TYPE_DICTIONARY:
		if a.size() != b.size():
			return false
		for key in a.keys():
			if not b.has(key) or not _same(a[key], b[key]):
				return false
		return true
	if typeof(a) == TYPE_ARRAY and typeof(b) == TYPE_ARRAY:
		if a.size() != b.size():
			return false
		for i in a.size():
			if not _same(a[i], b[i]):
				return false
		return true
	if typeof(a) in [TYPE_FLOAT, TYPE_INT] and typeof(b) in [TYPE_FLOAT, TYPE_INT]:
		return absf(float(a) - float(b)) <= 1e-9 * maxf(1.0, absf(float(a)))
	return a == b


## 30 days of a fresh skinny (11% fat) sim: 10 sets a day, the menu spread between sets.
func _diet_run(menu: Array) -> float:
	var s := GymSim.new()
	s.rng.seed = 7
	s.body_fat_pct = 11.0
	s.fat_kg = s.lean_mass_kg() * 11.0 / 89.0
	for d in 30:
		var mi := 0
		for lift in ["bench", "squat", "deadlift", "curl", "row"]:
			for k in 2:
				if mi < menu.size():
					s.eat(menu[mi], 1, 0.5)
					mi += 1
				var bar: float = GSData.lift(lift)["bar"]
				s.auto_set(lift, maxf(maxf(bar, 2.5), snappedf(s.current_1rm(lift) * 0.72, 2.5)), 8, 0.7)
		while mi < menu.size():
			s.eat(menu[mi], 1, 0.5)
			mi += 1
		s.set_done_for_day(true)
		s.end_day()
	return s.body_fat_pct
