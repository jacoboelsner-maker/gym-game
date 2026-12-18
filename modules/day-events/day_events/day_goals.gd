class_name DayGoals
extends RefCounted
## Tracks the extra sticky notes on the goals board: today's event goal,
## this week's goals, and the next plate club. Pure logic, saved as JSON.
##
## Feed it what happened with note(kind, amount, info). It returns the goals
## that just got finished, so the caller can pay and celebrate.

const MILESTONES_PATH := "res://modules/content-data/data/milestones.json"

var week := 0
var week_goals: Array = []
var event_goal: Dictionary = {}
var claimed_clubs: Dictionary = {}   # club id -> day claimed
var plate_clubs: Array = []          # from content-data milestones.json


func load_clubs(path := MILESTONES_PATH) -> void:
	plate_clubs.clear()
	if not FileAccess.file_exists(path):
		push_warning("DayGoals: missing " + path)
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		plate_clubs = d.get("plate_clubs", [])
		plate_clubs.sort_custom(func(a, b): return float(a["kg"]) < float(b["kg"]))


static func week_of(day: int) -> int:
	return int((maxi(day, 1) - 1) / 7) + 1


## Build today's event goal from the event's goal block. one_rm is the
## player's max on goal.lift (only used by lift_weight goals with "rel").
func set_event_goal(ev: Dictionary, one_rm := 0.0) -> void:
	var g: Dictionary = ev.get("goal", {})
	if g.is_empty():
		event_goal = {}
		return
	var target := int(g.get("target", 1))
	var kg := 0.0
	var text := str(g.get("text", "Bonus goal"))
	if str(g.get("kind", "")) == "lift_weight":
		kg = float(g.get("kg", 0.0))
		if kg <= 0.0:
			kg = maxf(20.0, snappedf(one_rm * float(g.get("rel", 0.8)), 2.5))
		text = text.replace("{kg}", ("%.1f" % kg).trim_suffix(".0"))
		target = 1
	event_goal = {
		"id": "event_" + str(ev.get("id", "")), "scope": "event", "kind": g.get("kind", "sets"),
		"lift": g.get("lift", ""), "kg": kg, "text": "BONUS: " + text, "progress": 0,
		"target": target, "done": false, "reward": int(g.get("reward", 0)),
		"done_text": str(g.get("done_text", "")),
	}


func clear_event_goal() -> void:
	event_goal = {}


## Record something that happened. info can hold lift, weight.
## Returns the goals that this finished.
func note(kind: String, amount := 1.0, info := {}) -> Array:
	var finished: Array = []
	var all := week_goals.duplicate()
	if not event_goal.is_empty():
		all.append(event_goal)
	for g in all:
		if g["done"] or str(g["kind"]) != kind:
			continue
		var lift := str(g.get("lift", ""))
		if lift != "" and lift != str(info.get("lift", "")):
			continue
		if kind == "lift_weight":
			if float(info.get("weight", 0.0)) + 0.01 < float(g.get("kg", 0.0)):
				continue
			g["progress"] = g["target"]
		else:
			g["progress"] = mini(int(g["progress"]) + int(round(amount)), int(g["target"]))
		if int(g["progress"]) >= int(g["target"]):
			g["done"] = true
			finished.append(g)
	return finished


## best: lift id -> best weight lifted (kg). Returns clubs newly reached.
func check_clubs(best: Dictionary, day: int) -> Array:
	var out: Array = []
	for c in plate_clubs:
		var id := str(c["id"])
		if claimed_clubs.has(id):
			continue
		if float(best.get(str(c["lift"]), 0.0)) + 0.01 >= float(c["kg"]):
			claimed_clubs[id] = day
			out.append(c)
	return out


## The unclaimed plate club the player is closest to (by share of the weight).
func next_club(best: Dictionary) -> Dictionary:
	var pick := {}
	var pick_ratio := -1.0
	var seen_lift := {}
	for c in plate_clubs:  # sorted light to heavy: first unclaimed per lift
		var lift := str(c["lift"])
		if claimed_clubs.has(str(c["id"])) or seen_lift.has(lift):
			continue
		seen_lift[lift] = true
		var ratio := float(best.get(lift, 0.0)) / maxf(1.0, float(c["kg"]))
		if ratio > pick_ratio:
			pick_ratio = ratio
			pick = c
	return pick


## Entries for the HUD goals board ({id, text, progress, target, done}).
func board(best: Dictionary) -> Array:
	var out: Array = []
	if not event_goal.is_empty():
		out.append(_board_entry(event_goal))
	for g in week_goals:
		out.append(_board_entry(g))
	var c := next_club(best)
	if not c.is_empty():
		var kg := int(c["kg"])
		out.append({
			"id": "club_" + str(c["id"]),
			"text": "PLATE CLUB: %s %d kg" % [str(c["lift"]).capitalize(), kg],
			"progress": mini(int(float(best.get(str(c["lift"]), 0.0))), kg), "target": kg, "done": false,
		})
	return out


func _board_entry(g: Dictionary) -> Dictionary:
	return {"id": g["id"], "text": g["text"], "progress": g["progress"], "target": g["target"], "done": g["done"]}


func to_dict() -> Dictionary:
	return {"week": week, "week_goals": week_goals, "event_goal": event_goal, "claimed_clubs": claimed_clubs}


func from_dict(d: Dictionary) -> void:
	week = int(d.get("week", 0))
	week_goals = d.get("week_goals", [])
	event_goal = d.get("event_goal", {})
	claimed_clubs = d.get("claimed_clubs", {})
	# JSON turns ints into floats; the board wants ints.
	for g in week_goals + ([event_goal] if not event_goal.is_empty() else []):
		g["progress"] = int(g.get("progress", 0))
		g["target"] = int(g.get("target", 1))
		g["reward"] = int(g.get("reward", 0))
