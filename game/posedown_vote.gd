class_name PosedownVote
extends RefCounted
## The nightly Swolelord vote, as pure data (no nodes), so the host can own it
## in co-op and the same rules run in single player.
##
## Contestants: {id, name, is_human, stats (body-morph stat dict), oil, pump, bonus}
## Voters: every contestant plus any extra judges (NPC regulars). Nobody may vote
## for themselves, and everyone votes once. Bots/NPCs vote with a seeded RNG, so a
## host can send just the seed and the contestant list and every machine agrees.

const NO_SELF_VOTE := "You can't vote for yourself. Nice try, narcissist."

## Muscle groups that count for "looking jacked" (body-morph stat names).
const MUSCLES := ["chest", "shoulders", "back", "arms", "forearms", "core", "glutes", "quads", "calves", "neck"]

## Why a bot voted for someone, picked by what stands out about that body.
const REASONS := {
	"huge": ["Those delts blocked out the sun.", "I'm scared of him, so: him.", "Absolute unit.", "He has muscles I don't have names for."],
	"oiled": ["He's GLISTENING.", "So shiny I saw my own reflection.", "The oil did the talking."],
	"pumped": ["Look at that pump. Veins on veins.", "He's vascular. I'm emotional."],
	"chunky": ["Strong AND huggable.", "Big man energy.", "He looks like he eats the chicken AND the bones."],
	"small": ["Pity vote.", "He tried his best.", "I voted for the underdog. Literally a dog-sized guy."],
	"any": ["Calves.", "Vibes.", "He nodded at me once at the water fountain.", "The lats. Obviously the lats."],
}
const TITLE_SWOLELORD := "SWOLELORD"
const TITLE_FLOP := "Certified Twig"
const TITLE_SELF := "Tried to vote for himself"

var seed_value := 0
var day := 1
var contestants: Array = []     # Array of Dictionary (see top)
var judges: Array = []          # Array of {id, name}: voters who don't compete
var votes := {}                 # voter id -> {target, reason}
var self_vote_attempts := {}    # voter id -> times they tried
var theme_id := ""              # tonight's NightTheme id ("" = none)
var _rng := RandomNumberGenerator.new()


func _init(seed_v: int = 0, day_v: int = 1) -> void:
	seed_value = seed_v if seed_v != 0 else randi()
	day = day_v
	_rng.seed = seed_value


func add_contestant(id: String, display_name: String, is_human: bool, stats: Dictionary,
		oil := 0.0, pump := 0.0, bonus := 0.0) -> void:
	contestants.append({"id": id, "name": display_name, "is_human": is_human, "stats": stats,
		"oil": oil, "pump": pump, "bonus": bonus})


func add_judge(id: String, display_name: String) -> void:
	judges.append({"id": id, "name": display_name})


## How jacked a body looks, about 0 (twig) to 1.3 (oiled, pumped bodybuilder).
static func jacked_score(stats: Dictionary, oil := 0.0, pump := 0.0, bonus := 0.0) -> float:
	var total := 0.0
	for m in MUSCLES:
		total += float(stats.get(m, 0.0))
	var muscle := total / MUSCLES.size()
	var fat := float(stats.get("fat", 0.2))
	return maxf(0.0, muscle + pump * 0.15 + oil * 0.1 - maxf(0.0, fat - 0.25) * 0.3 + bonus)


func jacked(c: Dictionary) -> float:
	return jacked_score(c["stats"], c["oil"], c["pump"], c["bonus"])


func contestant(id: String) -> Dictionary:
	for c in contestants:
		if c["id"] == id:
			return c
	return {}


func voters() -> Array:
	var out := []
	for c in contestants:
		out.append({"id": c["id"], "name": c["name"], "is_human": c["is_human"]})
	for j in judges:
		out.append({"id": j["id"], "name": j["name"], "is_human": false})
	return out


func human_voter_ids() -> Array:
	return contestants.filter(func(c): return c["is_human"]).map(func(c): return c["id"])


## A vote. Refuses self votes, double votes and unknown names. Returns {ok, reason}.
func cast(voter_id: String, target_id: String, reason := "") -> Dictionary:
	if voters().filter(func(v): return v["id"] == voter_id).is_empty():
		return {"ok": false, "reason": "Not a judge tonight."}
	if contestant(target_id).is_empty():
		return {"ok": false, "reason": "Not on stage."}
	if voter_id == target_id:
		self_vote_attempts[voter_id] = int(self_vote_attempts.get(voter_id, 0)) + 1
		return {"ok": false, "reason": NO_SELF_VOTE}
	if votes.has(voter_id):
		return {"ok": false, "reason": "You already voted."}
	votes[voter_id] = {"target": target_id, "reason": reason if reason != "" else _reason_for(contestant(target_id))}
	return {"ok": true, "reason": ""}


func has_voted(voter_id: String) -> bool:
	return votes.has(voter_id)


func all_voted() -> bool:
	for v in voters():
		if not votes.has(v["id"]):
			return false
	return true


## Every bot/NPC (and, with include_humans, any human who ran out the clock) votes.
## Bigger bodies get more votes, but there's luck in it so upsets happen.
func cast_ai_votes(include_humans := false) -> void:
	for v in voters():
		if votes.has(v["id"]) or (v["is_human"] and not include_humans):
			continue
		var pool := contestants.filter(func(c): return c["id"] != v["id"])
		if pool.is_empty():
			continue
		var weights := []
		var total := 0.0
		for c in pool:
			var w := 0.25 + pow(jacked(c) * 1.6, 2.0) + _rng.randf() * 0.35
			weights.append(w)
			total += w
		var pick := _rng.randf() * total
		var chosen: Dictionary = pool[pool.size() - 1]
		for i in pool.size():
			pick -= float(weights[i])
			if pick <= 0.0:
				chosen = pool[i]
				break
		cast(v["id"], chosen["id"])


func tally() -> Dictionary:
	var t := {}
	for c in contestants:
		t[c["id"]] = 0
	for v in votes.values():
		t[v["target"]] = int(t.get(v["target"], 0)) + 1
	return t


## Contestants sorted by votes, then today's best mirror score, then how jacked they look, then id.
func standings() -> Array:
	var t := tally()
	var rows := []
	for c in contestants:
		rows.append({"id": c["id"], "name": c["name"], "votes": int(t[c["id"]]), "jacked": jacked(c),
			"posing": int(c.get("posing", 0)), "is_human": c["is_human"], "titles": []})
	rows.sort_custom(func(a, b):
		if a["votes"] != b["votes"]:
			return a["votes"] > b["votes"]
		if a["posing"] != b["posing"]:
			return a["posing"] > b["posing"]   # ties go to the better mirror routine today
		if not is_equal_approx(a["jacked"], b["jacked"]):
			return a["jacked"] > b["jacked"]
		return a["id"] < b["id"])
	if rows.size() > 0:
		rows[0]["titles"].append(TITLE_SWOLELORD)
	if rows.size() > 1 and rows[-1]["votes"] == 0:
		rows[-1]["titles"].append(TITLE_FLOP)
	for r in rows:
		if int(self_vote_attempts.get(r["id"], 0)) > 0:
			r["titles"].append(TITLE_SELF)
	return rows


func winner() -> Dictionary:
	var s := standings()
	return s[0] if s.size() > 0 else {}


## Votes in the order they get revealed on stage (judges first, humans last for drama).
func reveal_order() -> Array:
	var out := []
	for v in voters():
		if votes.has(v["id"]):
			out.append({"voter": v["id"], "voter_name": v["name"], "target": votes[v["id"]]["target"],
				"target_name": contestant(votes[v["id"]]["target"])["name"], "reason": votes[v["id"]]["reason"],
				"is_human": v["is_human"]})
	out.sort_custom(func(a, b): return int(a["is_human"]) < int(b["is_human"]))
	return out


func _reason_for(c: Dictionary) -> String:
	var s: Dictionary = c["stats"]
	var kind := "any"
	var j := jacked(c)
	if float(c["oil"]) > 0.5:
		kind = "oiled"
	elif j > 0.6:
		kind = "huge"
	elif float(c["pump"]) > 0.6:
		kind = "pumped"
	elif float(s.get("fat", 0.0)) > 0.55:
		kind = "chunky"
	elif j < 0.15:
		kind = "small"
	if _rng.randf() < 0.25:
		kind = "any"
	if theme_id != "" and float(c.get("theme", 0.0)) >= 1.0 and _rng.randf() < 0.6:
		for t in NightTheme.THEMES:
			if t["id"] == theme_id:
				var tl: Array = t["reasons"]
				return tl[_rng.randi() % tl.size()]
	var lines: Array = REASONS[kind]
	return lines[_rng.randi() % lines.size()]


# ------------------------------------------------------------------ co-op

## What the host sends so clients can rebuild the same vote.
func to_dict() -> Dictionary:
	return {"seed": seed_value, "day": day, "contestants": contestants.duplicate(true),
		"judges": judges.duplicate(true), "votes": votes.duplicate(true),
		"self_vote_attempts": self_vote_attempts.duplicate(), "theme_id": theme_id}


static func from_dict(d: Dictionary) -> PosedownVote:
	var v := PosedownVote.new(int(d.get("seed", 1)), int(d.get("day", 1)))
	v.contestants = d.get("contestants", []).duplicate(true)
	v.judges = d.get("judges", []).duplicate(true)
	v.votes = d.get("votes", {}).duplicate(true)
	v.self_vote_attempts = d.get("self_vote_attempts", {}).duplicate()
	v.theme_id = str(d.get("theme_id", ""))
	return v
