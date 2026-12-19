class_name SwoleRank
extends RefCounted
## THE LONG GAME: ranks you earn with real strength, and what each one unlocks.
##
## Your rank comes from your BIG 3 TOTAL: best squat + bench + deadlift (the
## sim's fresh 1RM, in kg). It's the most "real gym" number there is, it only
## goes up when you actually train, and everyone understands it.
##
## Each rank unlocks shop items (you can see them, but the shop says "Reach Gym
## Rat first"). The goals board always shows the next rank, how close you are,
## and what it unlocks, so there's always a reason to play one more day.
##
## Every 7th night is THE BIG SHOW: double prize money, and the week's top
## Swolelord goes on the Wall of Swole (that part already existed).
##
## All thresholds and unlock picks are guesses to playtest. A new skinny
## character starts near 190 kg; the playtest robot reaches ~260 kg by day 10.

const RANKS := [
	{id = "twig", name = "Twig", total = 0.0, unlocks = []},
	{id = "noodle", name = "Noodle", total = 225.0, unlocks = ["stringer_tank", "tiny_shorts", "glitter_oil"]},
	{id = "gym_rat", name = "Gym Rat", total = 300.0, unlocks = ["lifting_belt", "knee_sleeves", "lifting_shoes", "posing_trunks"]},
	{id = "unit", name = "Unit", total = 375.0, unlocks = ["gold_chain", "selfie_ring_light", "steroid_starter"]},
	{id = "absolute_unit", name = "Absolute Unit", total = 475.0, unlocks = ["infinite_shaker", "steroid_heavy"]},
	{id = "mythic", name = "Mythic Swole", total = 600.0, unlocks = []},
]
const LIFTS := ["squat", "bench", "deadlift"]

const BIG_SHOW_EVERY := 7          # same as SwolelordPerks.WEEK_DAYS
const BIG_SHOW_PRIZE_MULT := 2     # guess


static func big3_total(sim: GymSim) -> float:
	var t := 0.0
	for id in LIFTS:
		t += sim.base_1rm(id)
	return t


static func index_for(total: float) -> int:
	var i := 0
	for r in RANKS.size():
		if total >= float(RANKS[r]["total"]):
			i = r
	return i


static func rank_for(total: float) -> Dictionary:
	return RANKS[index_for(total)]


static func next_for(total: float) -> Dictionary:
	var i := index_for(total)
	return RANKS[i + 1] if i + 1 < RANKS.size() else {}


## The rank an item needs ({} = no rank needed).
static func rank_needed(item_id: String) -> Dictionary:
	for r in RANKS:
		if item_id in r["unlocks"]:
			return r
	return {}


## Shop gate: "" if this total may buy it, else the reason shown in the shop.
static func gate(item_id: String, total: float) -> String:
	var need := rank_needed(item_id)
	if need.is_empty() or index_for(total) >= RANKS.find(need):
		return ""
	return "Reach rank %s first (Big 3 total %d kg)" % [need["name"], int(need["total"])]


static func is_big_show(day: int) -> bool:
	return day > 0 and day % BIG_SHOW_EVERY == 0


static func big_show_banner(day: int) -> String:
	return "TONIGHT IS THE BIG SHOW (week %d finale): double prize money, and the week's top Swolelord goes on the Wall of Swole." % (int((day - 1) / BIG_SHOW_EVERY) + 1)


## Sticky note for the goals board: progress toward the next rank.
static func board_goal(total: float) -> Dictionary:
	var nxt := next_for(total)
	if nxt.is_empty():
		return {id = "rank", text = "RANK: %s. You've won gym." % rank_for(total)["name"], progress = 1, target = 1, done = true}
	return {id = "rank", text = "RANK: %s > %s (Big 3 kg)" % [rank_for(total)["name"], nxt["name"]],
		progress = int(total), target = int(nxt["total"]), done = false}


## Ranks gained going from old_total to new_total (usually none or one).
static func ranks_gained(old_total: float, new_total: float) -> Array:
	var out := []
	for i in range(index_for(old_total) + 1, index_for(new_total) + 1):
		out.append(RANKS[i])
	return out


static func rank_up_text(r: Dictionary) -> String:
	var names := []
	for id in r["unlocks"]:
		names.append(str(id).replace("_", " "))
	var tail := (" New in the shop: %s." % ", ".join(names)) if not names.is_empty() else ""
	return "RANK UP: you are now a %s!%s" % [str(r["name"]).to_upper(), tail]
