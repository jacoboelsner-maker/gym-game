class_name SwolelordPerks
extends RefCounted
## Everything the Swolelord vote remembers between nights, saved as one JSON file:
##   - today's highlights for the stat cards (sets, PRs, calories, disasters)
##   - the all-time crown tally and this week's crowns
##   - who wears the crown today, and the perks that go with it
##   - the underdog "Hungry" buff for whoever got the fewest votes
##   - the Wall of Swole: one plaque per week for that week's top Swolelord
##
## Perk sizes are guesses to playtest. They stay small so one player can't snowball.

const PRIZE := 100                     # cash for the winner ($)
const SWOLELORD_POSING_BONUS := 1.10   # the crown wearer poses 10% better the next day
const HUNGRY_STIMULUS_BONUS := 0.15    # underdog: +15% training stimulus the next day
const WEEK_DAYS := 7

var path := "user://swolelord.json"
var tally := {}            # name -> crowns, all time
var week_tally := {}       # name -> crowns this week
var wall: Array = []       # [{week, name, crowns}], oldest first
var crown_holder := ""     # name of today's Swolelord ("" = nobody yet)
var crown_is_local := false
var hungry := false        # local player got the fewest votes last night
var today := {}            # sets, prs, kcal, fails, ragdolls (local player)
var last_growth := 0.0     # local muscle gained overnight (sum of groups, 0..)


func _init() -> void:
	reset_today()


func reset_today() -> void:
	today = {"sets": 0, "prs": 0, "kcal": 0.0, "fails": 0, "ragdolls": 0}


static func week_of(day: int) -> int:
	return int((max(day, 1) - 1) / WEEK_DAYS) + 1


## Bank one night's result. day = the day that just ended. Returns what changed:
## {winner, local_won, hungry, weekly: {} or {week, name, crowns}}.
func record_night(day: int, standings: Array, local_id: String) -> Dictionary:
	var out := {"winner": "", "local_won": false, "hungry": false, "weekly": {}}
	if standings.is_empty():
		return out
	var w: Dictionary = standings[0]
	var nm: String = w["name"]
	tally[nm] = int(tally.get(nm, 0)) + 1
	week_tally[nm] = int(week_tally.get(nm, 0)) + 1
	crown_holder = nm
	crown_is_local = w["id"] == local_id
	out["winner"] = nm
	out["local_won"] = crown_is_local
	# Underdog: fewest votes (last in the standings). Only if they're not also the winner.
	var last: Dictionary = standings[standings.size() - 1]
	hungry = standings.size() > 1 and last["id"] == local_id
	out["hungry"] = hungry
	if day % WEEK_DAYS == 0:
		out["weekly"] = _close_week(day)
	reset_today()
	save()
	return out


func _close_week(day: int) -> Dictionary:
	var best := ""
	for n in week_tally:
		if best == "" or int(week_tally[n]) > int(week_tally[best]):
			best = n
	week_tally = {}
	if best == "":
		return {}
	var entry := {"week": week_of(day), "name": best, "crowns": int(tally.get(best, 0))}
	wall.append(entry)
	return entry


## Extra stimulus banked after a set while Hungry (underdog buff).
func apply_hungry(sim: Object, set_summary: Dictionary) -> void:
	if not hungry or sim == null:
		return
	var stim: Dictionary = set_summary.get("stim_by_muscle", {})
	var muscles = sim.get("muscles")
	if not (muscles is Dictionary):
		return
	for g in stim:
		if muscles.has(g):
			muscles[g]["stimulus"] = float(muscles[g]["stimulus"]) + float(stim[g]) * HUNGRY_STIMULUS_BONUS


func posing_bonus() -> float:
	return SWOLELORD_POSING_BONUS if crown_is_local else 1.0


func load_file(p: String) -> void:
	path = p
	if not FileAccess.file_exists(path):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Dictionary):
		return
	tally = d.get("tally", {})
	week_tally = d.get("week_tally", {})
	wall = d.get("wall", [])
	crown_holder = str(d.get("crown_holder", ""))
	crown_is_local = bool(d.get("crown_is_local", false))
	hungry = bool(d.get("hungry", false))
	var t = d.get("today", {})
	if t is Dictionary and not t.is_empty():
		today.merge(t, true)


func save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"tally": tally, "week_tally": week_tally, "wall": wall,
			"crown_holder": crown_holder, "crown_is_local": crown_is_local, "hungry": hungry, "today": today}))
