extends SceneTree
## Headless checks + a pacing simulation.
## Run:  godot --headless --path . -s res://modules/sim-core/tests/run_tests.gd

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS  ", msg)
	else:
		failures += 1
		print("  FAIL  ", msg)


func _init() -> void:
	print("== Rep minigame (real-time logic) ==")
	test_minigame()
	print("== Sim basics ==")
	test_basics()
	print("== Bulking with boiled chicken ==")
	test_bulk()
	print("== Plateau near genetic ceiling ==")
	test_plateau()
	print("== Save / load ==")
	test_save_load()
	print("== Pacing: 60 in-game days, push/pull/legs, decent player ==")
	pacing_sim()
	print("")
	print("RESULT: %s (%d failure(s))" % ["OK" if failures == 0 else "FAILED", failures])
	quit(1 if failures > 0 else 0)


func test_minigame() -> void:
	var g := GSRepMinigame.new()
	g.start(0.2, 2.0)
	check(g.phase == GSRepMinigame.Phase.BRACE, "starts in brace")
	g.press()
	_tick(g, 0.83)  # meter ~0.75
	g.release()
	check(g.phase == GSRepMinigame.Phase.LIFT, "brace -> lift")
	check(g.brace_score > 0.8, "good brace scores high (%.2f)" % g.brace_score)
	# Wait until marker reaches the zone center then press.
	var guard := 0
	while g.marker_pos() < GSRepMinigame.LIFT_ZONE_CENTER and guard < 1000:
		g.update(0.01)
		guard += 1
	g.press()
	check(g.phase == GSRepMinigame.Phase.LOWER, "lift -> lower")
	g.press()
	_tick(g, 1.2)
	g.release()
	check(g.finished and g.result["success"], "rep finished successfully")
	check(g.result["form"] > 0.8, "clean rep form > 0.8 (%.2f)" % g.result["form"])

	# Missed lockout near failure fails the rep.
	g.start(0.95, 1.0)
	g.press(); _tick(g, 0.8); g.release()
	g.press()  # press immediately at the bottom: way outside the zone
	check(g.finished and not g.result["success"], "early press at failure = failed rep")


func _tick(g: GSRepMinigame, secs: float) -> void:
	var t := 0.0
	while t < secs:
		g.update(0.01)
		t += 0.01


func test_basics() -> void:
	var s := GymSim.new()
	s.rng.seed = 1
	var bench := s.base_1rm("bench")
	check(bench > 40.0 and bench < 60.0, "starting bench 1RM is beginner level (%.1f kg)" % bench)
	var r := s.start_set("bench", 10.0)
	check(not r["ok"], "cannot load below the empty bar")
	var prs := []
	s.personal_record.connect(func(l, k, v): prs.append([l, k, v]))
	var sum := s.auto_set("bench", 35.0, 8, 0.8)
	check(sum["ok"] and sum["reps"] > 0, "auto set ran (%d reps, grade %s)" % [sum["reps"], sum["grade"]])
	check(prs.size() >= 1, "first set sets a PR")
	check(float(s.muscles["chest"]["fatigue"]) > 5.0, "chest gained fatigue (%.1f)" % s.muscles["chest"]["fatigue"])
	check(float(s.muscles["chest"]["stimulus"]) > 0.0, "chest banked stimulus")
	var fat_before: float = s.muscles["chest"]["fatigue"]
	var mass_before: float = s.muscles["chest"]["mass"]
	s.eat("boiled_chicken", 5)
	s.eat("rice_bowl", 3)
	var rep := s.sleep(8.0, 0.9)
	check(float(s.muscles["chest"]["fatigue"]) < fat_before, "sleep cleared fatigue")
	check(float(s.muscles["chest"]["mass"]) > mass_before, "chest grew overnight (+%.4f)" % (float(s.muscles["chest"]["mass"]) - mass_before))
	check(s.day == 2, "day advanced")
	# Impossible weight fails.
	var heavy := s.auto_set("bench", 200.0, 3, 1.0)
	check(heavy["reps"] == 0 and heavy["failed"], "200 kg bench fails for a beginner")


func test_bulk() -> void:
	var s := GymSim.new()
	s.rng.seed = 2
	var events := []
	s.comedy_event.connect(func(id, _t): events.append(id))
	s.set_diet_phase("dirty_bulk")
	var res := s.eat("boiled_chicken", 20, 0.5)
	check(res["eaten"] < 20, "stomach refuses before 20 breasts (ate %d)" % res["eaten"])
	check("stomach_refuses" in events, "refusal comedy event fired")
	check("meat_sweats" in events, "meat sweats fired")
	check(s.bloat > 0.0, "bloat rose (%.0f)" % s.bloat)
	var snap := s.get_body_snapshot()
	check(snap["bloat"] > 0.0, "bloat reaches body snapshot")
	var info := s.eating_challenge_info("boiled_chicken")
	check(info.has("servings_until_refuse"), "eating challenge hook returns info")
	var cap0 := s.stomach_capacity
	for d in range(10):
		s.pass_time(4.0)
		s.eat("chicken_bucket", 1)
		s.pass_time(4.0)
		s.eat("mass_gainer", 2)
		s.eat("oats_pb", 2)
		s.sleep(8.0, 0.8)
	check(s.stomach_capacity > cap0, "bulking stretched stomach (%.2f -> %.2f)" % [cap0, s.stomach_capacity])
	check(s.body_fat_pct > 22.0, "dirty bulk raised body fat (%.1f%%)" % s.body_fat_pct)
	check("bulk_week" in events, "one-week bulk event fired")
	print("    chicken eaten total: %.0f breasts" % s.chicken_total)


func test_save_load() -> void:
	var s := GymSim.new()
	s.rng.seed = 3
	s.auto_set("squat", 40.0, 10, 0.7)
	s.eat("boiled_chicken", 3)
	s.sleep(8.0, 0.8)
	s.auto_set("squat", 45.0, 8, 0.7)
	var path := "user://test_save.json"
	check(s.save_to_file(path), "saved")
	var t := GymSim.new()
	check(t.load_from_file(path), "loaded")
	check(JSON.stringify(s.to_dict()) == JSON.stringify(t.to_dict()), "round trip is identical")
	check(is_equal_approx(s.base_1rm("squat"), t.base_1rm("squat")), "same squat 1RM after load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func pacing_sim() -> void:
	var s := GymSim.new()
	s.rng.seed = 42
	s.set_diet_phase("bulk")
	var plateaus := []
	s.plateau_detected.connect(func(l, h): plateaus.append(l))
	var injuries := []
	s.injured.connect(func(m, d): injuries.append(m))
	var days_plan := [
		[["bench", 4], ["ohp", 3], ["curl", 3]],
		[["deadlift", 3], ["row", 4], ["curl", 2]],
		[["squat", 4], ["leg_press", 3], ["calf_raise", 3]],
		[],
	]
	var start := s.get_body_snapshot()
	for d in range(60):
		var plan: Array = days_plan[d % days_plan.size()]
		for item in plan:
			var lid: String = item[0]
			for k in range(int(item[1])):
				var w := snappedf(s.base_1rm(lid) * 0.72, 2.5)
				w = maxf(w, float(GSData.lift(lid)["bar"]))
				s.auto_set(lid, w, 10, 0.7)
		# Eat roughly to target with lots of chicken.
		var guard := 0
		while s.protein_today < s.protein_target() and guard < 20:
			s.pass_time(1.5)
			s.eat("boiled_chicken", 2)
			guard += 1
		guard = 0
		while s.kcal_today < s.kcal_target() and guard < 20:
			s.pass_time(1.0)
			s.eat("rice_bowl", 1)
			s.eat("oats_pb", 1)
			guard += 1
		s.sleep(8.0, 0.8)
		if d == 2 or d == 9 or d == 29 or d == 59:
			var snap := s.get_body_snapshot()
			print("    day %2d  chest %.2f  quads %.2f  arms %.2f  bf %.1f%%  bw %.1fkg  bench %.0f  squat %.0f  dead %.0f" % [
				s.day, snap["muscle"]["chest"], snap["muscle"]["quads"], snap["muscle"]["arms"],
				snap["body_fat_pct"], snap["bodyweight_kg"], s.base_1rm("bench"), s.base_1rm("squat"), s.base_1rm("deadlift")])
	var end := s.get_body_snapshot()
	check(end["muscle"]["chest"] > start["muscle"]["chest"] + 0.15, "chest clearly grew over 60 days")
	check(end["muscle"]["chest"] < 0.95, "not maxed out after 60 days (diminishing returns)")
	check(s.base_1rm("bench") > 70.0, "bench went up meaningfully (%.0f kg)" % s.base_1rm("bench"))
	print("    plateaus hit: %d, injuries: %d, chicken eaten: %.0f" % [plateaus.size(), injuries.size(), s.chicken_total])


func test_plateau() -> void:
	var s := GymSim.new()
	s.rng.seed = 7
	for g in s.muscles.keys():
		s.muscles[g]["mass"] = 0.97
		s.muscles[g]["peak_mass"] = 0.97
	s.lifts["bench"]["neural"] = 1.0
	s.lifts["bench"]["technique"] = 5.0
	var hits := []
	s.plateau_detected.connect(func(l, h): hits.append(h))
	for d in range(12):
		var w := snappedf(s.base_1rm("bench") * 0.8, 2.5)
		for k in range(4):
			s.auto_set("bench", w, 8, 0.7)
		s.eat("boiled_chicken", 6)
		s.eat("rice_bowl", 4)
		s.sleep(8.0, 0.8)
	check(hits.size() >= 1, "plateau detected for a maxed lifter (%d)" % hits.size())
	if hits.size() > 0:
		print("    hint: ", hits[0])
