extends RefCounted
## A pose-off for up to 4 players on one shared routine.
##
## Deterministic: the same seed and the same presses give the same result on
## every machine. For online co-op, send the seed once, then each press as
## (player, lane, song_time). Bots are planned from the seed too, so they need
## no network traffic at all.

const RhythmChart = preload("res://modules/mirror-posing/posing/rhythm_chart.gd")
const PoseScorer = preload("res://modules/mirror-posing/posing/pose_scorer.gd")

var seed_value := 0
var chart: RhythmChart
## Each player: {"name", "is_bot", "skill", "scorer", "plan", "plan_i"}
var players: Array = []


func _init(seed_v: int, bpm: float = 104.0, bars: int = 16) -> void:
	seed_value = seed_v
	chart = RhythmChart.new()
	chart.generate(seed_v, bpm, bars)


## skill 0..1 only matters for bots. body_mult comes from the player's body.
func add_player(player_name: String, is_bot: bool = false, skill: float = 0.6,
		body_mult: float = 1.0) -> int:
	var p := {
		"name": player_name, "is_bot": is_bot, "skill": skill,
		"scorer": PoseScorer.new(chart, body_mult), "plan": [], "plan_i": 0,
	}
	if is_bot:
		p["plan"] = _make_bot_plan(players.size(), skill)
	players.append(p)
	return players.size() - 1


func scorer(i: int) -> PoseScorer:
	return players[i]["scorer"]


## A human player pressed a pose button.
func press(player_index: int, lane: int, t: float) -> Dictionary:
	var r: Dictionary = scorer(player_index).press(lane, t)
	r["player"] = player_index
	r["lane"] = lane
	return r


## Call every frame. Runs bots and misses, returns the events that happened.
func update(t: float) -> Array:
	var events: Array = []
	for i in players.size():
		var p: Dictionary = players[i]
		if p["is_bot"]:
			var plan: Array = p["plan"]
			while int(p["plan_i"]) < plan.size() and float(plan[p["plan_i"]]["time"]) <= t:
				var step: Dictionary = plan[p["plan_i"]]
				p["plan_i"] = int(p["plan_i"]) + 1
				events.append(press(i, int(step["lane"]), float(step["time"])))
		for m in scorer(i).update(t):
			events.append({"player": i, "judgement": "miss", "note": m, "points": 0,
				"lane": int(chart.notes[m]["lane"])})
	return events


func is_finished(t: float) -> bool:
	return t > chart.end_time()


## Average hype of everyone on stage, 0..100.
func crowd_hype() -> float:
	if players.is_empty():
		return 0.0
	var total := 0.0
	for i in players.size():
		total += scorer(i).hype
	return total / players.size()


## Final standings, best first. Each entry gets a fun title.
func results() -> Array:
	var rows: Array = []
	for i in players.size():
		var s := scorer(i)
		rows.append({"index": i, "name": players[i]["name"], "score": s.score,
			"accuracy": s.accuracy(), "max_combo": s.max_combo, "hype": s.hype,
			"misses": s.counts["miss"] + s.counts["wrong"], "grade": s.grade(), "title": ""})
	rows.sort_custom(func(a, b):
		if a["score"] != b["score"]:
			return a["score"] > b["score"]
		return a["index"] < b["index"])
	for place in rows.size():
		rows[place]["place"] = place + 1
	if rows.is_empty():
		return rows
	rows[0]["title"] = "Mirror Champion"
	_give_title(rows, "Crowd Favorite", func(r): return r["hype"])
	_give_title(rows, "Combo Machine", func(r): return r["max_combo"])
	_give_title(rows, "Biggest Flop", func(r): return r["misses"])
	for r in rows:
		if r["title"] == "":
			r["title"] = "Tried Their Best"
	return rows


func _give_title(rows: Array, title: String, value: Callable) -> void:
	var best: Dictionary = {}
	for r in rows:
		if r["title"] != "":
			continue
		if best.is_empty() or value.call(r) > value.call(best):
			best = r
	if not best.is_empty() and value.call(best) > 0:
		best["title"] = title


func _make_bot_plan(index: int, skill: float) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 31 + index * 7919 + 1
	var timing_spread := lerpf(0.13, 0.03, skill)
	var forget_chance := lerpf(0.25, 0.02, skill)
	var wrong_chance := lerpf(0.15, 0.01, skill)
	var plan: Array = []
	for n in chart.notes:
		if rng.randf() < forget_chance:
			continue
		var lane: int = n["lane"]
		if rng.randf() < wrong_chance:
			lane = (lane + rng.randi_range(1, chart.lane_count - 1)) % chart.lane_count
		plan.append({"time": float(n["time"]) + rng.randfn(0.0, timing_spread), "lane": lane})
	plan.sort_custom(func(a, b): return a["time"] < b["time"])
	return plan
