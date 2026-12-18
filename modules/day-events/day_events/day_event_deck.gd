class_name DayEventDeck
extends RefCounted
## Loads the random daily events and weekly goal pool from JSON and picks
## from them. No nodes, no art: DayLife does the scene side.
##
## Picks are seeded by (world_seed, day), so every co-op player with the same
## world_seed gets the same event on the same day.

const EVENTS_PATH := "res://modules/day-events/data/events.json"
const WEEKLY_PATH := "res://modules/day-events/data/weekly_goals.json"

const EFFECT_TYPES := ["energy", "mood", "money", "time", "pump", "jiggle", "bloat", "eat",
		"spawn_props", "npc_chaos", "lights", "music_off", "sound", "feed"]
const GOAL_KINDS := ["sets", "reps", "chicken", "food", "pose", "pr", "volume", "lift_sets",
		"lift_weight", "early_bed", "days_trained", "grade"]

var events: Array = []
var by_id: Dictionary = {}
var quiet_day_chance := 0.1
var first_day_event := ""
var weekly_pool: Array = []
var weekly_per_week := 2
var errors: Array = []


func load_data(events_path := EVENTS_PATH, weekly_path := WEEKLY_PATH) -> Array:
	errors.clear()
	var e = _read_json(events_path)
	if e is Dictionary:
		events = e.get("events", [])
		quiet_day_chance = float(e.get("quiet_day_chance", 0.1))
		first_day_event = str(e.get("first_day_event", ""))
	var w = _read_json(weekly_path)
	if w is Dictionary:
		weekly_pool = w.get("pool", [])
		weekly_per_week = int(w.get("per_week", 2))
	by_id.clear()
	for ev in events:
		_validate_event(ev)
		by_id[str(ev.get("id", ""))] = ev
	for g in weekly_pool:
		if not str(g.get("kind", "")) in GOAL_KINDS:
			errors.append("weekly goal %s: unknown kind '%s'" % [g.get("id", "?"), g.get("kind", "")])
	if first_day_event != "" and not by_id.has(first_day_event):
		errors.append("first_day_event '%s' is not an event id" % first_day_event)
	for err in errors:
		push_warning("DayEventDeck: " + err)
	return errors


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		errors.append("missing " + path)
		return null
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null:
		errors.append("bad JSON in " + path)
	return parsed


func _validate_event(ev: Dictionary) -> void:
	var id := str(ev.get("id", ""))
	if id == "":
		errors.append("event without id")
	if by_id.has(id):
		errors.append("duplicate event id " + id)
	if (ev.get("intro", []) as Array).is_empty():
		errors.append(id + ": no intro lines")
	for fx in ev.get("effects", []):
		if not str(fx.get("type", "")) in EFFECT_TYPES:
			errors.append("%s: unknown effect '%s'" % [id, fx.get("type", "")])
	var g: Dictionary = ev.get("goal", {})
	if not g.is_empty() and not str(g.get("kind", "")) in GOAL_KINDS:
		errors.append("%s: unknown goal kind '%s'" % [id, g.get("kind", "")])


func _rng(world_seed: int, salt: String, n: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([world_seed, salt, n])
	return r


## The event for a day, or {} on a quiet day. Returns a copy with:
## intro_text (the picked line) and fire_hour (when it happens; morning = wake).
func pick_for_day(day: int, world_seed: int, wake_hour := 7.0) -> Dictionary:
	var r := _rng(world_seed, "event", day)
	var ev: Dictionary = {}
	if day == 1 and by_id.has(first_day_event):
		ev = by_id[first_day_event]
	else:
		if r.randf() < quiet_day_chance:
			return {}
		var options := events.filter(func(e): return int(e.get("min_day", 1)) <= day and float(e.get("weight", 1)) > 0.0)
		var total := 0.0
		for e in options:
			total += float(e.get("weight", 1))
		var roll := r.randf() * total
		for e in options:
			roll -= float(e.get("weight", 1))
			if roll <= 0.0:
				ev = e
				break
		if ev.is_empty() and not options.is_empty():
			ev = options.back()
	if ev.is_empty():
		return {}
	var out: Dictionary = ev.duplicate(true)
	var intros: Array = out.get("intro", ["Something weird happened."])
	out["intro_text"] = str(intros[r.randi_range(0, intros.size() - 1)])
	if str(out.get("when", "random")) == "morning":
		out["fire_hour"] = wake_hour
	else:
		var lo := float(out.get("at_min", 9))
		var hi := maxf(lo, float(out.get("at_max", 20)))
		out["fire_hour"] = snappedf(r.randf_range(lo, hi), 0.25)
	return out


## Weekly goals for week number `week` (1 = days 1-7).
func pick_weekly(week: int, world_seed: int) -> Array:
	var r := _rng(world_seed, "week", week)
	var pool := weekly_pool.duplicate()
	var out: Array = []
	for i in mini(weekly_per_week, pool.size()):
		var g: Dictionary = pool.pop_at(r.randi_range(0, pool.size() - 1))
		var grow := week - 1
		var target := int(g.get("target", 1)) + int(g.get("grow_per_week", 0)) * grow
		target = mini(target, int(g.get("max", target)))
		var reward := int(g.get("reward", 50)) + int(g.get("reward_grow_per_week", 0)) * grow
		out.append({
			"id": "week_%d_%s" % [week, g.get("id", str(i))], "scope": "week",
			"kind": g.get("kind", "sets"), "lift": g.get("lift", ""),
			"text": str(g.get("text", "{n}")).replace("{n}", _num(target)),
			"progress": 0, "target": target, "done": false, "reward": reward,
			"done_text": str(g.get("done_text", "")),
		})
	return out


static func _num(n: int) -> String:
	var s := str(n)
	if n < 10000:
		return s
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out
