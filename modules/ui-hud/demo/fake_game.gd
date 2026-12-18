## Pretend game: feeds the HUD fake numbers through UiBus so the UI can be seen alone.
## Delete this once the sim module is wired to UiBus.
## Keys: N = done for the day, P = PR flash, G = goal progress, F = funny feed line, E = toggle prompt, Esc = pause.
extends Node

const LIFTS := [["Bench Press", 135.0, 5.0], ["Squat", 185.0, 10.0], ["Deadlift", 225.0, 10.0], ["Curl", 25.0, 2.5], ["Overhead Press", 95.0, 5.0]]
const FEED := [
	"Big Dave dropped the bar on his own face",
	"Tiny Tim is flexing at the water fountain",
	"Someone oiled the treadmill again",
	"Gains Goblin ate 14 boiled chickens",
	"Protein Pete got launched by the cable machine",
	"Sweaty Steph is posing in the mirror. For 10 minutes.",
]

var hud: Control
var stats := {"strength": 22.0, "stamina": 40.0, "energy": 90.0, "hunger": 70.0, "pump": 0.0}
var prs := {}
var goals := [
	{"id": "bench", "text": "Bench 3 sets", "progress": 0, "target": 3},
	{"id": "eat", "text": "Eat a boiled chicken", "progress": 0, "target": 1},
	{"id": "mirror", "text": "Pose in the mirror", "progress": 0, "target": 1},
	{"id": "squat", "text": "Squat PR", "progress": 0, "target": 1},
]
var money := 120
var minutes := 6 * 60
var day := 1
var _t := 0.0
var _next_pr := 4.0
var _next_feed := 2.5
var _prompt_on := false
var crew: Array = []


## Co-op day rule: the day only flips when EVERY player has pressed "done".
## Fake friends finish a few seconds after you do.
func _on_local_done(done: bool) -> void:
	crew[0]["done_for_day"] = done
	UiBus.crew_changed.emit(crew)
	if not done:
		return
	UiBus.feed_message.emit("%s is done for the day" % UiBus.local_name, Color("3fd0ff"))
	for i in range(1, crew.size()):
		if crew[i]["done_for_day"]:
			continue
		var p: Dictionary = crew[i]
		get_tree().create_timer(randf_range(1.0, 4.0)).timeout.connect(func():
			if not crew[0]["done_for_day"] or p["done_for_day"]:
				return
			p["done_for_day"] = true
			UiBus.feed_message.emit("%s hit the showers" % p["name"], Color("3fd0ff"))
			UiBus.crew_changed.emit(crew)
			_maybe_flip_day())
	_maybe_flip_day()


func _maybe_flip_day() -> void:
	for p in crew:
		if not p["done_for_day"]:
			return
	day += 1
	minutes = 6 * 60
	for p in crew:
		p["done_for_day"] = false
	stats["energy"] = 100.0
	_push_all()
	UiBus.clock_changed.emit(day, 6, 0)
	UiBus.day_flipped.emit(day)
	UiBus.crew_changed.emit(crew)


func _ready() -> void:
	for l in LIFTS:
		prs[l[0]] = l[1]
	await get_tree().process_frame
	_push_all()
	crew = [
		{"name": UiBus.local_name, "color_index": 0, "pump": 0.2, "is_host": UiBus.is_host, "is_local": true, "done_for_day": false},
		{"name": "Big Dave", "color_index": 1, "pump": 0.7, "is_host": not UiBus.is_host, "done_for_day": false},
		{"name": "Gains Goblin", "color_index": 2, "pump": 0.4, "done_for_day": false},
		{"name": "Tiny Tim", "color_index": 3, "pump": 0.1, "done_for_day": false},
	]
	UiBus.crew_changed.emit(crew)
	UiBus.day_done_requested.connect(_on_local_done)
	UiBus.goals_changed.emit(goals)
	UiBus.money_changed.emit(money)


func _push_all() -> void:
	for id in stats:
		UiBus.stat_changed.emit(id, stats[id], 100.0)


func _process(delta: float) -> void:
	_t += delta
	# Game clock: 1 real second = 2 game minutes.
	minutes += int(delta * 120.0) if randf() < 0.5 else 0
	minutes = mini(minutes, 24 * 60 - 1)  # clock waits at midnight until the whole crew is done
	if Engine.get_process_frames() % 30 == 0:
		UiBus.clock_changed.emit(day, minutes / 60, minutes % 60)
		stats["energy"] = maxf(stats["energy"] - 0.6, 5.0)
		stats["hunger"] = maxf(stats["hunger"] - 0.4, 5.0)
		stats["pump"] = maxf(stats["pump"] - 1.0, 0.0)
		_push_all()
	if _t > _next_pr:
		_next_pr = _t + randf_range(7.0, 12.0)
		do_rep_and_pr()
	if _t > _next_feed:
		_next_feed = _t + randf_range(3.0, 6.0)
		UiBus.feed_message.emit(FEED.pick_random(), Color("fff6e0"))


func do_rep_and_pr() -> void:
	var lift: Array = LIFTS.pick_random()
	prs[lift[0]] += lift[2]
	stats["strength"] = minf(stats["strength"] + 3.0, 100.0)
	stats["stamina"] = minf(stats["stamina"] + 1.5, 100.0)
	stats["pump"] = minf(stats["pump"] + 25.0, 100.0)
	stats["energy"] = maxf(stats["energy"] - 6.0, 5.0)
	_push_all()
	money += 15
	UiBus.money_changed.emit(money)
	var who: String = [UiBus.local_name, "Big Dave", "Gains Goblin"].pick_random()
	UiBus.report_pr(who, lift[0], prs[lift[0]], "LB")
	if lift[0] == "Squat":
		_progress("squat")
	if lift[0] == "Bench Press":
		_progress("bench")


func _progress(id: String) -> void:
	for g in goals:
		if g["id"] == id and g["progress"] < g["target"]:
			g["progress"] += 1
			if g["progress"] >= g["target"]:
				money += 50
				UiBus.money_changed.emit(money)
				UiBus.feed_message.emit("Goal done: %s  +$50" % g["text"], Color("7cff4f"))
	UiBus.goals_changed.emit(goals)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_P:
			do_rep_and_pr()
		KEY_G:
			for g in goals:
				if g["progress"] < g["target"]:
					_progress(g["id"])
					break
		KEY_F:
			UiBus.feed_message.emit(FEED.pick_random(), Color("fff6e0"))
		KEY_E:
			_prompt_on = not _prompt_on
			if hud:
				hud.set_prompt("[E]  BENCH PRESS" if _prompt_on else "")
