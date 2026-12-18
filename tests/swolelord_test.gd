extends SceneTree
## Rules of the nightly Swolelord vote (no scene needed).
## Run: godot --headless --path . -s res://tests/swolelord_test.gd

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	var big := CartoonBodyStats.PRESETS["bodybuilder"]
	var twig := CartoonBodyStats.PRESETS["skinny"]
	check(PosedownVote.jacked_score(big, 1.0, 1.0) > PosedownVote.jacked_score(twig), "a bodybuilder looks more jacked than a twig")
	var v := PosedownVote.new(1234, 3)
	v.add_contestant("a", "Ann", true, big)
	v.add_contestant("b", "Bob", true, twig)
	v.add_contestant("c", "Cat", false, CartoonBodyStats.PRESETS["average"])
	v.add_judge("j1", "Old Man Deadlift")
	check(not v.cast("a", "a")["ok"], "no voting for yourself")
	check(v.cast("a", "b")["ok"], "vote for someone else")
	check(not v.cast("a", "c")["ok"], "only one vote each")
	check(not v.cast("zz", "a")["ok"], "strangers can't vote")
	v.cast_ai_votes(true)
	check(v.all_voted() and v.votes.size() == 4, "everyone voted (%d)" % v.votes.size())
	var total := 0
	for n in v.tally().values():
		total += int(n)
	check(total == 4, "tally adds up")
	var s := v.standings()
	check(s[0]["titles"].has("SWOLELORD"), "winner is SWOLELORD")
	check(v.standings()[0]["id"] == s[0]["id"], "standings are stable")
	var v2 := PosedownVote.from_dict(v.to_dict())
	check(v2.standings()[0]["id"] == s[0]["id"], "host -> client copy gives the same winner")
	# Same seed, same bot votes (co-op clients can trust the host's seed).
	var r1 := PosedownVote.new(77)
	var r2 := PosedownVote.new(77)
	for r in [r1, r2]:
		for i in 4:
			r.add_contestant(str(i), "P%d" % i, false, CartoonBodyStats.PRESETS["average"])
		r.cast_ai_votes()
	check(r1.votes == r2.votes, "bot votes are deterministic from the seed")
	# Tie goes to the better mirror routine.
	var t := PosedownVote.new(5)
	t.add_contestant("x", "X", true, big)
	t.add_contestant("y", "Y", true, twig)
	t.contestants[1]["posing"] = 9000
	t.cast("x", "y")
	t.cast("y", "x")
	check(t.standings()[0]["id"] == "y", "tie goes to the higher posing score")
	# Self-vote attempt earns a title.
	t.cast("x", "x")
	check(t.standings().any(func(r): return r["id"] == "x" and r["titles"].has(PosedownVote.TITLE_SELF)), "self-voter gets shamed")
	# Perks: crown, Hungry underdog, weekly Wall of Swole.
	var p := SwolelordPerks.new()
	p.path = "user://swolelord_test.json"
	var night := p.record_night(6, [{"id": "me", "name": "Me", "votes": 3}, {"id": "b", "name": "B", "votes": 0}], "me")
	check(night["local_won"] and p.crown_is_local and p.posing_bonus() > 1.0, "winner wears the crown and gets the posing perk")
	night = p.record_night(7, [{"id": "b", "name": "B", "votes": 2}, {"id": "me", "name": "Me", "votes": 0}], "me")
	check(p.hungry and not p.crown_is_local, "last place wakes up Hungry, crown moves")
	check(night["weekly"].get("week", 0) == 1 and p.wall.size() == 1, "day 7 puts the week's top Swolelord on the Wall")
	var sim := GymSim.new()
	var before := float(sim.muscles["chest"]["stimulus"])
	p.apply_hungry(sim, {"stim_by_muscle": {"chest": 1.0}})
	check(float(sim.muscles["chest"]["stimulus"]) > before, "Hungry adds training stimulus")
	p.save()
	var p2 := SwolelordPerks.new()
	p2.load_file(p.path)
	check(p2.wall.size() == 1 and p2.tally.get("Me", 0) == 1 and p2.hungry, "perks save and load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p.path))
	# Flex-off rules.
	var f := FlexOff.new(42)
	f.press(0)
	for i in 50:
		f.update(0.016)        # ~0.8 s: in the gold zone
	f.release(0)
	check(f.counts["huge"] == 1 and f.score > 0, "letting go in the gold is a HUGE flex")
	f.press(1)
	f.update(0.6)
	f.update(0.4)
	f.release(1)
	check(f.chain == 2, "switching poses builds a chain")
	var gags := [""]
	f.over_flexed.connect(func(_l, g): gags[0] = g)
	f.press(2)
	for i in 100:
		f.update(0.016)
	check(gags[0] != "" and f.chain == 0 and f.stun > 0.0, "holding too long over-flexes (%s)" % gags[0])
	var score_before := f.score
	f.update(10.0)
	check(f.hype_left > 0.0, "a hype moment starts")
	for i in 10:
		f.press(f.hype_lane)
	f.update(FlexOff.HYPE_SEC + 0.1)
	check(f.score > score_before, "mashing during the hype moment scores")
	f.update(FlexOff.ROUND_SEC)
	check(f.done and f.grade() in ["S", "A", "B", "C", "D"], "round ends with a grade (%s)" % f.grade())
	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	quit(0 if fails == 0 else 1)
