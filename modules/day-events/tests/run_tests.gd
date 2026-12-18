extends SceneTree
## (DayLife is loaded at runtime: it uses the UiBus autoload, which a -s script cannot see at compile time.)
## Headless checks for the day events + goals module.
## Run: godot --headless --path . -s res://modules/day-events/tests/run_tests.gd

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	# --- data loads cleanly
	var deck := DayEventDeck.new()
	var errs := deck.load_data()
	check(errs.is_empty(), "event + weekly data has no errors %s" % [errs])
	check(deck.events.size() >= 15, "at least 15 events (%d)" % deck.events.size())

	# --- picks are seeded: same seed + day = same event (co-op sync)
	var a := deck.pick_for_day(5, 1234)
	var b := deck.pick_for_day(5, 1234)
	check(a.get("id") == b.get("id") and a.get("fire_hour") == b.get("fire_hour"), "same seed and day give the same event")
	check(deck.pick_for_day(1, 99).get("id") == deck.first_day_event, "day 1 is always the first-day event")
	var seen := {}
	var quiet := 0
	for d in range(2, 202):
		var ev := deck.pick_for_day(d, 777)
		if ev.is_empty():
			quiet += 1
			continue
		if int(ev.get("min_day", 1)) > d:
			check(false, "event %s respects min_day on day %d" % [ev["id"], d])
		seen[ev["id"]] = true
		if str(ev.get("when")) == "morning":
			if float(ev["fire_hour"]) != GymSim.WAKE_HOUR:
				check(false, "morning event %s fires at wake" % ev["id"])
	check(seen.size() >= deck.events.size() - 2, "200 days show nearly every event (%d of %d)" % [seen.size(), deck.events.size()])
	check(quiet > 5 and quiet < 45, "some quiet days, not too many (%d of 200)" % quiet)

	# --- weekly goals
	var w1 := deck.pick_weekly(1, 5)
	var w3 := deck.pick_weekly(3, 5)
	check(w1.size() == deck.weekly_per_week, "week 1 has %d goals" % deck.weekly_per_week)
	check(w1 == deck.pick_weekly(1, 5), "weekly goals are seeded")
	check(not "{n}" in str(w3[0]["text"]), "weekly text filled in: " + str(w3[0]["text"]))

	# --- goal progress
	var g := DayGoals.new()
	g.load_clubs()
	check(g.plate_clubs.size() >= 10, "plate clubs loaded from content-data")
	g.week_goals = [{"id": "w", "kind": "sets", "lift": "", "text": "x", "progress": 0, "target": 2, "done": false, "reward": 10}]
	g.set_event_goal(deck.by_id["rival_lifter"], 70.0)
	check(g.event_goal["kg"] == 55.0, "rival goal is 80%% of max, snapped (got %s)" % g.event_goal["kg"])
	check(not "{kg}" in g.event_goal["text"], "rival goal text: " + g.event_goal["text"])
	check(g.note("lift_weight", 1, {"lift": "squat", "weight": 100.0}).is_empty(), "wrong lift doesn't count")
	check(g.note("lift_weight", 1, {"lift": "bench", "weight": 50.0}).is_empty(), "too light doesn't count")
	check(g.note("lift_weight", 1, {"lift": "bench", "weight": 55.0}).size() == 1, "55 kg bench beats the rival")
	g.note("sets")
	check(g.note("sets").size() == 1 and g.week_goals[0]["done"], "2 sets finish the weekly goal")
	check(g.note("sets").is_empty(), "a done goal doesn't finish twice")
	var best := {"bench": 62.5, "squat": 40.0, "deadlift": 50.0}
	var got := g.check_clubs(best, 3)
	check(got.size() == 1 and got[0]["id"] == "bench_1p", "62.5 kg bench joins the One Plate Club")
	check(g.check_clubs(best, 3).is_empty(), "clubs only award once")
	check(g.next_club(best)["id"] == "dead_1p", "next club is the closest one (deadlift 50/60)")
	var board := g.board(best)
	check(board.size() == 3 and str(board.back()["text"]).begins_with("PLATE CLUB"), "board: event + weekly + plate club")
	var g2 := DayGoals.new()
	g2.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())))
	check(g2.claimed_clubs.has("bench_1p") and g2.week_goals[0]["target"] is int, "goals survive save/load")

	# --- DayLife with a real sim (no level / player)
	var sim := GymSim.new()
	var life = load("res://modules/day-events/day_events/day_life.gd").new()
	life.save_path = "user://day_life_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(life.save_path))
	life.world_seed = 42
	life.morning_delay_sec = 0.0
	life.setup(sim)
	life.save_path = "user://day_life_test.json"
	root.add_child(life)
	await process_frame
	check(life.today_day == 1 and life.today.get("id") == deck.first_day_event, "day 1 event rolled")
	check(life.fired, "morning event fired on wake")
	check(not life.goals.event_goal.is_empty(), "event added a bonus goal")
	check(life.goals.week_goals.size() == 2, "weekly goals rolled")
	var shop: Node = root.get_node("Shop")
	var money_before: int = shop.get_money("local") if shop.has_player("local") else 0
	for i in 2:
		sim.auto_set("bench", 30.0, 5, 0.9)
	check(life.goals.event_goal["done"], "2 sets finish the cat's bonus goal")
	check(shop.get_money("local") > money_before, "bonus goal paid out (%d -> %d)" % [money_before, shop.get_money("local")])
	check(life.goals.claimed_clubs.is_empty(), "no plate club yet at 30 kg")
	var clubs := [0]
	life.club_reached.connect(func(_c): clubs[0] += 1)
	sim.lifts["bench"]["best_weight"] = 57.5  # pretend: one more heavy single gets us there
	sim.auto_set("bench", 20.0, 3, 0.9)
	check(clubs[0] == 0, "57.5 kg best is not a plate yet")
	sim.lifts["bench"]["best_weight"] = 60.0
	sim.auto_set("bench", 20.0, 3, 0.9)
	check(clubs[0] == 1 and life.goals.claimed_clubs.has("bench_1p"), "60 kg bench joins the One Plate Club")
	check(life.force_event("power_outage"), "can force an event")
	check(str(life.goals.event_goal.get("id")) == "event_power_outage", "forced event replaces today's bonus goal")
	# Flip a week of days; weekly goals roll over on day 8.
	var flow := GSDayFlow.new()
	flow.add_player("local", sim)
	var first_week_ids = life.goals.week_goals.map(func(x): return x["id"])
	for d in 7:
		sim.set_done_for_day(true)  # the flow flips the day once everyone (just us) is done
	check(sim.day == 8, "a week passed (day %d)" % sim.day)
	check(life.today_day == 8 and life.goals.week == 2, "day 8 is week 2")
	check(life.goals.week_goals.map(func(x): return x["id"]) != first_week_ids, "new weekly goals on week 2")
	# Reload from the save file.
	var life2 = load("res://modules/day-events/day_events/day_life.gd").new()
	life2.setup(sim)
	life2.save_path = "user://day_life_test.json"
	root.add_child(life2)
	await process_frame
	check(life2.world_seed == 42 and life2.today_day == 8 and life2.goals.week == 2, "state reloads from save")

	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	quit(0 if fails == 0 else 1)
