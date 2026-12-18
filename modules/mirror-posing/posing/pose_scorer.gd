extends RefCounted
## Judges one player's presses against a chart and keeps their score.
##
## Pure logic, no nodes: the same code runs for a local player, a bot, or a
## remote player whose presses arrive over the network.

const RhythmChart = preload("res://modules/mirror-posing/posing/rhythm_chart.gd")

## Seconds either side of the beat. Guesses, tune by playtesting.
const PERFECT_WINDOW := 0.07
const GOOD_WINDOW := 0.15
## A note nobody pressed counts as missed this long after its beat.
const MISS_AFTER := 0.2
const POINTS := {"perfect": 300, "good": 100}
const HYPE_CHANGE := {"perfect": 6.0, "good": 3.0, "miss": -8.0, "wrong": -10.0}

enum { PENDING, HIT, MISSED }

var chart: RhythmChart
var judged := PackedByteArray()
var score := 0
var combo := 0
var max_combo := 0
## 0..100, how much the crowd loves this player right now.
var hype := 50.0
var counts := {"perfect": 0, "good": 0, "miss": 0, "wrong": 0}
## Bonus from the body (muscle, oil). Comes from the body system later.
var body_multiplier := 1.0
var _first_pending := 0


func _init(c: RhythmChart, body_mult: float = 1.0) -> void:
	chart = c
	body_multiplier = body_mult
	judged.resize(c.notes.size())
	judged.fill(PENDING)


func combo_multiplier() -> float:
	return minf(1.0 + floorf(combo / 10.0) * 0.5, 3.0)


## A pose button was pressed at song time t. Returns what happened:
## {"judgement": "perfect"|"good"|"wrong"|"none", "note": index, "points": int, "offset": float}
## "none" means no pose was due (free posing, no penalty).
func press(lane: int, t: float) -> Dictionary:
	var best := -1
	var best_d := INF
	for i in range(_first_pending, chart.notes.size()):
		var nt: float = chart.notes[i]["time"]
		if nt - t > GOOD_WINDOW:
			break
		if judged[i] != PENDING:
			continue
		var d := absf(nt - t)
		if d <= GOOD_WINDOW and d < best_d:
			best = i
			best_d = d
	if best < 0:
		return {"judgement": "none", "note": -1, "points": 0, "offset": 0.0}
	var note_time: float = chart.notes[best]["time"]
	if int(chart.notes[best]["lane"]) != lane:
		judged[best] = MISSED
		_break_combo("wrong")
		_advance()
		return {"judgement": "wrong", "note": best, "points": 0, "offset": t - note_time}
	judged[best] = HIT
	var j := "perfect" if best_d <= PERFECT_WINDOW else "good"
	combo += 1
	max_combo = maxi(max_combo, combo)
	counts[j] += 1
	var pts := int(round(float(POINTS[j]) * combo_multiplier() * body_multiplier))
	score += pts
	hype = clampf(hype + float(HYPE_CHANGE[j]), 0.0, 100.0)
	_advance()
	return {"judgement": j, "note": best, "points": pts, "offset": t - note_time}


## Call every frame. Returns indices of notes that just got missed.
func update(t: float) -> Array:
	var missed: Array = []
	for i in range(_first_pending, chart.notes.size()):
		var nt: float = chart.notes[i]["time"]
		if nt >= t - MISS_AFTER:
			break
		if judged[i] == PENDING:
			judged[i] = MISSED
			_break_combo("miss")
			missed.append(i)
	_advance()
	return missed


## 0..1, perfect counts full, good counts half.
func accuracy() -> float:
	var total := chart.notes.size()
	if total == 0:
		return 0.0
	return (counts["perfect"] + 0.5 * counts["good"]) / float(total)


func grade() -> String:
	var a := accuracy()
	if a >= 0.95:
		return "S"
	if a >= 0.85:
		return "A"
	if a >= 0.7:
		return "B"
	if a >= 0.5:
		return "C"
	return "D"


func _break_combo(kind: String) -> void:
	combo = 0
	counts[kind] += 1
	hype = clampf(hype + float(HYPE_CHANGE[kind]), 0.0, 100.0)


func _advance() -> void:
	while _first_pending < judged.size() and judged[_first_pending] != PENDING:
		_first_pending += 1
