extends Node
## Headless check for the AI swole mates.
## Run: godot --headless --path . res://tests/swole_mates_test.tscn

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://mates_test_save.json"
	game.shop_save_path = "user://mates_test_shop.json"
	for p in [game.save_path, game.shop_save_path, "user://mates_test_save_mates.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().root.add_child(game)
	for i in 10:
		await get_tree().process_frame
	var mates: SwoleMates = game.mates
	check(mates != null and mates.mates.is_empty(), "no swole mates by default (empty gym)")
	mates.set_count(3)
	check(mates != null and mates.mates.size() == 3, "3 swole mates join a solo game")
	check(game.day_flow.players.size() == 4, "they count for the day flip (4 sims)")
	var names := mates.mates.map(func(m): return m.player_name)
	print("      crew: ", names)
	var lines := []
	mates.mate_barked.connect(func(m, t, _k): lines.append("%s: %s" % [m.player_name, t]))

	# Let them live for a while (sped up).
	Engine.time_scale = 6.0
	var did := {"lift": 0, "eat": 0, "pose": 0}
	var hours_before: float = mates.mates[0].sim.hour
	for i in 900:
		await get_tree().physics_frame
		for m in mates.mates:
			if m.state == SwoleMate.State.LIFT: did["lift"] += 1
			if m.state == SwoleMate.State.EAT: did["eat"] += 1
			if m.state == SwoleMate.State.POSE: did["pose"] += 1
	Engine.time_scale = 1.0
	print("      frames spent: ", did, "  lines: ", lines.slice(0, 6))
	check(did["lift"] > 0, "bots walked to a station and lifted")
	check(mates.mates.any(func(m): return m.sim.hour > hours_before), "bots spend their day's time budget")
	check(not lines.is_empty(), "bots talk in the feed")

	# Votes: never for themselves.
	var cands := [{id = "local", name = "You", score = 40.0, is_local = true}]
	for e in mates.get_entrants():
		cands.append({id = e.id, name = e.name, score = e.score})
	var votes := mates.cast_votes(cands)
	check(votes.size() == 3, "every bot votes (%d)" % votes.size())
	check(votes.all(func(v): return v.id != v.voter_id), "no bot votes for itself")
	for v in votes:
		print("      ", v.voter_name, " -> ", v.name, ": ", v.line)
	var big := SwoleMateBrain.body_score({muscle = {chest = 0.9, arms = 0.9}, body_fat = 0.1})
	var small := SwoleMateBrain.body_score({muscle = {chest = 0.1, arms = 0.1}, body_fat = 0.5})
	check(big > small, "bigger, leaner body scores higher (%.0f vs %.0f)" % [big, small])

	# Human goes to bed -> bots finish their day -> the day flips.
	var day: int = game.sim.day
	UiBus.day_done_requested.emit(true)
	check(game.sim.day == day + 1, "day flips when the human goes to bed (bots fast-forward)")
	check(mates.mates.all(func(m): return m.sim.day == day + 1 and not m.sim.done_for_day), "bots woke up on the new day")
	check(FileAccess.file_exists("user://mates_test_save_mates.json"), "bot bodies are saved")

	# F3 cycles the bot count; bodies come back from the save.
	var brenda_mass: float = mates.mates[1].sim.muscles["chest"]["mass"]
	mates.cycle_count()
	check(mates.mates.size() == 0 and game.day_flow.players.size() == 1, "F3: 0 bots")
	mates.cycle_count(); mates.cycle_count()
	check(mates.mates.size() == 2 and game.day_flow.players.size() == 3, "F3: 2 bots")
	check(is_equal_approx(mates.mates[1].sim.muscles["chest"]["mass"], brenda_mass), "returning bot keeps its body")
	mates.cycle_count()

	# Solo-style: bots alone go to bed by themselves at bedtime.
	var m0: SwoleMate = mates.mates[2]
	m0.sim.hour = 25.9
	m0._think()
	check(m0.sim.done_for_day and m0.state == SwoleMate.State.BED, "a bot goes to bed by itself late at night")

	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)
