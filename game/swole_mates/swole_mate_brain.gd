class_name SwoleMateBrain
extends RefCounted
## The thinking part of a swole mate, with no nodes, so it can be tested
## headless. It reads the mate's own GymSim and personality and decides what
## to do next. It also scores bodies for the posedown and picks a vote.
##
## decide() returns one of:
##   {kind = "lift", lift, weight, reps}
##   {kind = "eat"}   {kind = "pose"}   {kind = "nap"}   {kind = "bed"}


## Starting body from the personality (fresh characters only).
static func apply_start_body(sim: GymSim, p: Dictionary) -> void:
	var m := float(p.get("start_muscle", 0.05))
	for g in sim.muscles.keys():
		# Small per-muscle wobble so nobody is perfectly symmetric.
		var v := clampf(m + sim.rng.randf_range(-0.03, 0.03), 0.02, 1.0)
		sim.muscles[g]["mass"] = v
		sim.muscles[g]["peak_mass"] = v
	sim.body_fat_pct = float(p.get("start_fat", 22.0))
	sim.fat_kg = sim.lean_mass_kg() * sim.body_fat_pct / (100.0 - sim.body_fat_pct)
	sim.set_diet_phase(str(p.get("diet", "maintain")))


## What to do next. `blocked` = lift ids whose station is taken right now.
static func decide(sim: GymSim, p: Dictionary, rng: RandomNumberGenerator, blocked: Array = []) -> Dictionary:
	if sim.done_for_day:
		return {kind = "bed"}
	# Bedtime: personality hour, or no time / no energy left.
	if sim.hour >= float(p.get("bedtime", 23.0)) or sim.hours_left_today() < 0.5:
		return {kind = "bed"}
	if sim.energy < 12.0:
		return {kind = "nap"} if sim.hours_until_bedtime() > 3.0 and sim.can_do("nap")["ok"] else {kind = "bed"}

	var options := {}   # kind -> weight
	var n := sim.get_nutrition()
	var hunger := 1.0 - clampf(float(n.get("protein", 0.0)) / maxf(1.0, float(n.get("protein_target", 150.0))), 0.0, 1.0)
	var full := sim.stomach >= sim.stomach_capacity * 0.95
	if not full:
		options["eat"] = float(p.get("eat", 0.4)) * (0.4 + hunger * 1.6)
	options["pose"] = float(p.get("pose", 0.2)) * (0.5 + _avg_pump(sim) * 2.0)
	if sim.energy < 40.0 and sim.hours_until_bedtime() > 3.0:
		options["nap"] = float(p.get("nap", 0.1)) * 3.0
	var lift := _pick_lift(sim, p, rng, blocked)
	if lift != "":
		options["lift"] = 1.0
	var kind := _weighted(options, rng)
	match kind:
		"lift":
			return {kind = "lift", lift = lift, weight = weight_for(sim, lift, p), reps = int(p.get("reps", 8))}
		"":
			return {kind = "pose"}
	return {kind = kind}


static func weight_for(sim: GymSim, lift: String, p: Dictionary) -> float:
	var bar := float(GSData.lift(lift).get("bar", 0.0))
	return maxf(maxf(bar, 2.5), snappedf(sim.current_1rm(lift) * float(p.get("intensity", 0.75)), 2.5))


static func _pick_lift(sim: GymSim, p: Dictionary, rng: RandomNumberGenerator, blocked: Array) -> String:
	var w := {}
	var likes: Dictionary = p.get("lifts", {})
	for lift in likes.keys():
		if lift in blocked:
			continue
		var d := GSData.lift(lift)
		if d.is_empty():
			continue
		# Skip lifts that hit an injured or wrecked muscle.
		var tired := 0.0
		var hurt := false
		for g in d["muscles"].keys():
			var share := float(d["muscles"][g])
			tired += float(sim.muscles[g]["fatigue"]) * share
			if int(sim.muscles[g]["injury_days"]) > 0 and share >= 0.5:
				hurt = true
		if hurt:
			continue
		w[lift] = float(likes[lift]) / (1.0 + tired / 30.0)
	return _weighted(w, rng)


static func _avg_pump(sim: GymSim) -> float:
	var t := 0.0
	for m in sim.muscles.values():
		t += float(m["pump"])
	return t / maxf(1.0, sim.muscles.size())


static func _weighted(w: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in w.keys():
		total += maxf(0.0, float(w[k]))
	if total <= 0.0:
		return ""
	var r := rng.randf() * total
	for k in w.keys():
		r -= maxf(0.0, float(w[k]))
		if r <= 0.0:
			return k
	return w.keys()[-1]


## Run one rep with a simulated player. Returns the commit_rep result plus "success".
static func sim_rep(sim: GymSim, p: Dictionary) -> Dictionary:
	var rp := sim.next_rep_params()
	var rep := GSRepMinigame.simulate_rep(rp["difficulty"], rp["technique"], float(p.get("skill", 0.7)), sim.rng)
	if rp.get("impossible", false):
		rep["success"] = false
	var c := sim.commit_rep(rep)
	c["success"] = rep["success"]
	c["difficulty"] = rp["difficulty"]
	return c


## Skip the rest of a mate's day in one go (the human pressed "done" and
## nobody wants to watch bots lift until 11 PM). Same sim rules, no walking.
static func fast_forward_day(sim: GymSim, p: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var out := {"sets": 0, "meals": 0, "poses": 0}
	var guard := 0
	while guard < 60:
		guard += 1
		var a := decide(sim, p, rng)
		match a["kind"]:
			"bed":
				break
			"lift":
				var s := sim.auto_set(a["lift"], a["weight"], a["reps"], float(p.get("skill", 0.7)))
				if s.get("ok", false):
					out["sets"] += 1
				else:
					break
			"eat":
				var r := sim.eat("boiled_chicken", 1, 0.5)
				if int(r.get("eaten", 0)) == 0 and not sim.do_activity("hang_out", 0.5)["ok"]:
					break
				out["meals"] += 1
			"pose":
				if not sim.do_activity("posing")["ok"]:
					break
				out["poses"] += 1
			"nap":
				if not sim.do_activity("nap")["ok"]:
					break
	sim.set_done_for_day(true)
	return out


# ------------------------------------------------------------------ posedown

## A body score for the posedown, about 0..100. Same formula works for humans
## (pass any GymSim snapshot). Muscle counts most, being lean helps, pump and
## oil add shine. TUNING guess.
static func body_score(snapshot: Dictionary, pump := 0.0, oil := 0.0) -> float:
	var m: Dictionary = snapshot.get("muscle", {})
	var avg := 0.0
	for v in m.values():
		avg += float(v)
	avg /= maxf(1.0, m.size())
	var lean := 1.0 - float(snapshot.get("body_fat", 0.5))
	var bloat := float(snapshot.get("bloat", 0.0))
	return clampf(avg * 70.0 + lean * 20.0 + pump * 6.0 + oil * 4.0 - bloat * 8.0, 0.0, 100.0)


## Pick who to vote for. candidates: Array of {id, name, score, is_local?}.
## Never votes for itself. Returns {id, name, line} ({} if nobody to vote for).
##   honest -> best score
##   loyal  -> the local human if they're close to the best (70%), else best
##   hater  -> second best (won't hand the leader the crown)
##   chaos  -> anyone, at random
static func pick_vote(self_id: String, candidates: Array, p: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var pool := candidates.filter(func(c): return str(c.get("id", "")) != self_id)
	if pool.is_empty():
		return {}
	pool.sort_custom(func(a, b): return float(a.get("score", 0.0)) > float(b.get("score", 0.0)))
	var pick: Dictionary = pool[0]
	match str(p.get("vote", "honest")):
		"loyal":
			for c in pool:
				if c.get("is_local", false) and float(c.get("score", 0.0)) >= float(pool[0].get("score", 0.0)) * 0.7:
					pick = c
		"hater":
			if pool.size() > 1:
				pick = pool[1]
		"chaos":
			pick = pool[rng.randi() % pool.size()]
	var lines: Array = p.get("barks", {}).get("vote", ["%s."])
	var line: String = lines[rng.randi() % lines.size()] % str(pick.get("name", "?"))
	return {id = pick.get("id", ""), name = pick.get("name", "?"), line = line}
