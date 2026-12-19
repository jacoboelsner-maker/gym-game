class_name NightTheme
extends RefCounted
## TONIGHT'S THEME: what the posedown judges care about tonight.
##
## Every morning you wake up to a theme, like "LEG NIGHT: the judges only look
## below the belt". It has one goal on the board ("Train LEGS: 3 sets"). Hit it
## and you walk on stage with a THEME BONUS: the bot and NPC judges rate you
## higher, and your stat card shows a gold star. Humans vote however they like,
## but now they have something to argue about.
##
## The theme comes from the day number alone, so every player in co-op gets the
## same one without sending anything. Each player's own score rides along with
## their body stats (key "theme_scores", see coop_game.gd).
##
## Sizes are guesses to playtest. Jacked scores run about 0 (twig) to 1.3.

const BONUS := 0.12   # added to the jacked score at a full theme score

## kind: "lift" = sets on these lifts; "sets" = any sets; "heavy" = sets of 5 reps
## or fewer at 80%+; "pr" = new weight PRs; "meals" = protein meals.
const THEMES := [
	{id = "legs", title = "LEG NIGHT", blurb = "The judges only look below the belt tonight.",
		goal = "THEME: 3 leg sets (squat/deadlift)", kind = "lift", lifts = ["squat", "deadlift"], target = 3,
		reasons = ["It's LEG NIGHT and those quads have their own postcode.", "Calves like that? On LEG NIGHT? Easy vote."]},
	{id = "chest", title = "CHEST DAY NIGHT", blurb = "Big pecs or go home.",
		goal = "THEME: 3 bench sets", kind = "lift", lifts = ["bench"], target = 3,
		reasons = ["Those pecs could hold a tray of drinks.", "Chest night, and that chest showed up."]},
	{id = "back", title = "BACK ATTACK", blurb = "Lats so wide they need a permit.",
		goal = "THEME: 3 back sets (row/deadlift)", kind = "lift", lifts = ["row", "deadlift"], target = 3,
		reasons = ["Lat spread blocked the exit.", "That back has a back."]},
	{id = "arms", title = "ARMS RACE", blurb = "Sleeves are illegal tonight.",
		goal = "THEME: 3 curl sets", kind = "lift", lifts = ["curl"], target = 3,
		reasons = ["Those guns need a licence.", "Biceps peaking like a mountain range."]},
	{id = "pump", title = "PUMP NIGHT", blurb = "Most sets wins. Veins on veins.",
		goal = "THEME: 6 sets of anything", kind = "sets", target = 6,
		reasons = ["Look at that pump. He trained ALL day.", "Vascular. Emotional. Voting."]},
	{id = "heavy", title = "HEAVY METAL", blurb = "The judges want to see heavy, ugly reps.",
		goal = "THEME: 2 heavy sets (5 reps or fewer)", kind = "heavy", target = 2,
		reasons = ["Pure heavy-metal energy.", "I heard him grunt from the driveway. Respect."]},
	{id = "pr", title = "PR HUNTERS", blurb = "Beat a personal record today or don't bother.",
		goal = "THEME: set a weight PR", kind = "pr", target = 1,
		reasons = ["He hit a PR today. You can see it in his eyes.", "New PR energy is undefeated."]},
	{id = "chicken", title = "CHICKEN NIGHT", blurb = "The judges can smell who ate their protein.",
		goal = "THEME: 4 protein meals", kind = "meals", target = 4,
		reasons = ["Smells like boiled chicken. Smells like a winner.", "That's a well-fed physique."]},
]

var day := 0
var theme: Dictionary = {}
var progress := 0
var last_scores := {}     # str(day) -> score 0..1, today and the last closed night
var _path := ""


func _init(save_file := "") -> void:
	_path = save_file


## The theme for a day: a shuffled deck, so no repeats within one 8-day run.
static func for_day(d: int) -> Dictionary:
	var n := THEMES.size()
	var cycle := int((maxi(d, 1) - 1) / n)
	var order := range(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (cycle + 1)
	for i in range(n - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = order[i]
		order[i] = order[j]
		order[j] = t
	return THEMES[order[(maxi(d, 1) - 1) % n]]


func reset(new_day: int) -> void:
	day = new_day
	theme = for_day(day)
	progress = 0
	last_scores[str(day)] = 0.0
	_trim_scores()
	save()


func load_for(today: int) -> void:
	if _path != "" and FileAccess.file_exists(_path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if d is Dictionary:
			last_scores = d.get("scores", {})
			if int(d.get("day", -1)) == today:
				day = today
				theme = for_day(day)
				progress = int(d.get("progress", 0))
				return
	reset(today)


func score() -> float:
	return clampf(float(progress) / maxf(1.0, float(theme.get("target", 1))), 0.0, 1.0)


func done() -> bool:
	return score() >= 1.0


## Score for a given day's posedown (0 if unknown).
func score_for(d: int) -> float:
	return float(last_scores.get(str(d), 0.0))


## A set ended. Returns true if this moved the theme goal.
func on_set(summary: Dictionary) -> bool:
	var reps := int(summary.get("reps", 0))
	if reps <= 0:
		return false
	match str(theme.get("kind", "")):
		"lift":
			if not str(summary.get("lift_id", "")) in theme.get("lifts", []):
				return false
		"sets":
			pass
		"heavy":
			if reps > 5 or float(summary.get("relative_intensity", 0.0)) < 0.8:
				return false
		"pr":
			var hit := false
			for pr in summary.get("prs", []):
				if str(pr.get("kind", "")) == "weight":
					hit = true
			if not hit:
				return false
		_:
			return false
	return _step()


## A protein meal was eaten.
func on_protein_meal() -> bool:
	return _step() if str(theme.get("kind", "")) == "meals" else false


func _step() -> bool:
	if done():
		return false
	progress += 1
	last_scores[str(day)] = score()
	save()
	return true


## Sticky note for the goals board (same shape as DailyLoop goals).
func board_goal() -> Dictionary:
	return {id = "theme", text = "%s: %s" % [theme.get("title", ""), str(theme.get("goal", "")).trim_prefix("THEME: ")],
		progress = progress, target = int(theme.get("target", 1)), done = done()}


## Morning banner text.
func banner() -> String:
	return "TONIGHT'S THEME: %s. %s Hit the goal for a judges' bonus." % [theme.get("title", ""), theme.get("blurb", "")]


func _trim_scores() -> void:
	# Keep today and yesterday only (it rides along with body stats in co-op).
	for k in last_scores.keys():
		if int(k) < day - 1:
			last_scores.erase(k)


func save() -> void:
	if _path == "":
		return
	var f := FileAccess.open(_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"day": day, "progress": progress, "scores": last_scores}))
