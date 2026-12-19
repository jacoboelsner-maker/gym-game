extends SceneTree
## Ranks, rank unlocks in the shop, and the Big Show (game/swole_rank.gd).
## Run: godot --headless --path . -s res://tests/swole_rank_test.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	check(SwoleRank.rank_for(0.0)["id"] == "twig", "everyone starts a Twig")
	check(SwoleRank.rank_for(300.0)["id"] == "gym_rat", "300 kg total is Gym Rat")
	check(SwoleRank.rank_for(9999.0)["id"] == "mythic", "top rank is Mythic Swole")
	check(SwoleRank.next_for(9999.0).is_empty(), "no rank after the top")
	var sim := GymSim.new()
	var t := SwoleRank.big3_total(sim)
	check(t > 100.0 and t < SwoleRank.RANKS[2]["total"], "a new character is near the bottom (%.0f kg)" % t)
	var g := SwoleRank.board_goal(250.0)
	check(g["text"].begins_with("RANK: Noodle > Gym Rat") and g["progress"] == 250 and g["target"] == 300, "board shows the next rank and how close")
	check(SwoleRank.gate("gold_chain", 200.0).begins_with("Reach rank Unit"), "gold chain waits for Unit")
	check(SwoleRank.gate("gold_chain", 400.0) == "", "Unit can buy the gold chain")
	check(SwoleRank.gate("protein_powder", 0.0) == "", "basics are never locked")
	check(SwoleRank.ranks_gained(290.0, 310.0).size() == 1, "crossing 300 kg is one rank up")
	check(SwoleRank.rank_up_text(SwoleRank.RANKS[2]).contains("GYM RAT"), "rank-up line names the rank")
	check(SwoleRank.is_big_show(7) and SwoleRank.is_big_show(14) and not SwoleRank.is_big_show(6), "every 7th night is the Big Show")
	# Every unlock must be a real shop item.
	var cat := ShopCatalog.load_from_file()
	var missing := []
	for r in SwoleRank.RANKS:
		for id in r["unlocks"]:
			if not cat.has_item(id):
				missing.append(id)
	check(missing.is_empty(), "every rank unlock is a real shop item %s" % str(missing))
	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
