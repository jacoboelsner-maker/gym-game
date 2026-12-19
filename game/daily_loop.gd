class_name DailyLoop
extends RefCounted
## THE DAILY LOOP, in one place (see docs/GAME_LOOP.md).
##
##   Every day you do three things, in any order, on one clock:
##     LIFT  at a station      -> strength, PRs, muscle (grows overnight)
##     EAT   at the fridge     -> fuel; protein turns training into muscle
##     POSE  at the mirror     -> pump, tips, and a head start at tonight's vote
##   Each one has a goal on the board, and every goal you tick PAYS CASH.
##   Press N when you're done. When the whole crew is in bed: the POSEDOWN.
##   Everyone votes for the SWOLELORD, then you sleep and the gains show up.
##
## Cash only comes from the loop now (goals, mirror tips, the crown), so the
## old "work a 4-hour shift" button is off. Every switch below turns a trimmed
## extra back on if we miss it.

## Trimmed extras. true = back in the game.
const JOB_SHIFT := false          # J: 4 hours of stacking protein tubs for $120
const SHOW_CHAOS_SLIDER := false  # the CHAOS slider at the top of the HUD (+/- still work)
const SHOW_WEEKLY_GOALS := false  # weekly goals on the board (they still pay if you hit them)

## The fridge: five foods that each do a different job (was eleven).
const FRIDGE := [
	"boiled_chicken",    # lean protein, the star
	"chicken_rice_box",  # the big meal: protein AND calories
	"protein_shake",     # quick protein, barely costs any clock
	"oats_pb",           # breakfast calories for bulking
	"pb_sandwich",       # cheap calories snack
]
## A meal with at least this much protein counts for the EAT goal.
const PROTEIN_MEAL_G := 20.0

## Cash for ticking a goal, and the bonus for ticking all three in one day (guesses).
const GOAL_PAY := 40
const ALL_DONE_BONUS := 40

var day := 0
var goals: Array = []
var _path := ""


func _init(save_file := "") -> void:
	_path = save_file
	goals = fresh_goals()   # load_for() picks up today's saved progress


static func fresh_goals() -> Array:
	return [
		{id = "sets", text = "LIFT: 3 sets", progress = 0, target = 3, done = false},
		{id = "eat", text = "EAT: 3 protein meals", progress = 0, target = 3, done = false},
		{id = "pose", text = "POSE: flex once", progress = 0, target = 1, done = false},
	]


static func is_protein_meal(food: Dictionary) -> bool:
	return float(food.get("protein", 0.0)) >= PROTEIN_MEAL_G


## A new day: fresh goals.
func reset(new_day: int) -> void:
	day = new_day
	goals = fresh_goals()
	save()


## After loading a save: keep today's progress (so quitting and coming back
## can't pay the same goal twice), or start fresh if it's another day.
func load_for(today: int) -> void:
	if _path != "" and FileAccess.file_exists(_path):
		var d = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if d is Dictionary and int(d.get("day", -1)) == today:
			day = today
			goals = fresh_goals()
			var saved: Dictionary = d.get("progress", {})
			for g in goals:
				g.progress = mini(int(saved.get(g.id, 0)), g.target)
				g.done = g.progress >= g.target
			return
	reset(today)


## One step on a goal. Returns the cash this step earned (0 most of the time),
## and the line to show, as {pay, text}.
func bump(id: String) -> Dictionary:
	var out := {pay = 0, text = ""}
	for g in goals:
		if g.id != id or g.done:
			continue
		g.progress = mini(g.progress + 1, g.target)
		g.done = g.progress >= g.target
		if g.done:
			out.pay = GOAL_PAY
			out.text = "Goal done: %s  +$%d" % [g.text, GOAL_PAY]
			if all_done():
				out.pay += ALL_DONE_BONUS
				out.text += "   ALL THREE! +$%d bonus" % ALL_DONE_BONUS
	save()
	return out


func all_done() -> bool:
	for g in goals:
		if not g.done:
			return false
	return true


func save() -> void:
	if _path == "":
		return
	var progress := {}
	for g in goals:
		progress[g.id] = g.progress
	var f := FileAccess.open(_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"day": day, "progress": progress}))
