class_name FlexOff
extends RefCounted
## The rules of the mirror flex-off, as pure logic (no nodes) so it can be tested.
##
## HOLD a pose button to flex harder. The power meter climbs; let go in the
## gold zone for big points. Hold too long and you OVER-FLEX: a random gag
## (pants rip, cramp, fart, popped bicep) costs you the chain and the crowd
## laughs at you. Chain DIFFERENT poses back to back for a multiplier. Every
## few seconds a HYPE MOMENT asks you to mash one button as fast as you can.
## The whole thing lasts ROUND_SEC seconds.

signal flex_started(lane: int)
signal flexed(lane: int, quality: String, points: int)     # quality: huge, good, weak
signal over_flexed(lane: int, gag: String)
signal hype_started(lane: int)
signal hype_ended(taps: int, points: int)
signal finished

## Tuning guesses (playtest these).
const ROUND_SEC := 25.0
const CHARGE_SEC := 1.1          # seconds of holding to go from 0 to full (1.0)
const ZONE := Vector2(0.72, 0.95)
const OVER := 1.12               # past this you over-flex
const POINTS := {"huge": 500, "good": 200, "weak": 40}
const CHAIN_STEP := 0.2          # +20% per different pose in a row
const CHAIN_MAX := 2.5
const SAME_POSE_PENALTY := 0.5   # the crowd is bored of the same pose
const STUN_SEC := {"pants_rip": 0.8, "cramp": 1.6, "fart": 0.9, "popped_bicep": 1.3}
const GAGS := ["pants_rip", "cramp", "fart", "popped_bicep"]
const HYPE_EVERY := 7.0
const HYPE_SEC := 2.2
const HYPE_POINTS_PER_TAP := 25

var time := 0.0
var score := 0
var chain := 0                   # different poses in a row
var max_chain := 0
var hype := 50.0                 # crowd 0..100
var body_multiplier := 1.0
var holding := -1                # lane being held, -1 = none
var power := 0.0
var last_lane := -1
var stun := 0.0
var counts := {"huge": 0, "good": 0, "weak": 0, "over": 0}
var gags_seen: Array = []
var hype_lane := -1              # lane to mash during a hype moment
var hype_left := 0.0
var hype_taps := 0
var done := false
var _next_hype := HYPE_EVERY * 0.6
var _rng := RandomNumberGenerator.new()


func _init(seed_v := 0, body_mult := 1.0) -> void:
	_rng.seed = seed_v if seed_v != 0 else randi()
	body_multiplier = body_mult


func chain_multiplier() -> float:
	return minf(1.0 + chain * CHAIN_STEP, CHAIN_MAX)


## A pose button went down.
func press(lane: int) -> void:
	if done:
		return
	if hype_left > 0.0:
		if lane == hype_lane:
			hype_taps += 1
			hype = minf(100.0, hype + 1.5)
		return
	if stun > 0.0 or holding != -1:
		return
	holding = lane
	power = 0.0
	flex_started.emit(lane)


## A pose button came up: score the flex.
func release(lane: int) -> void:
	if lane != holding or done:
		return
	holding = -1
	var quality := "weak"
	if power >= ZONE.x and power <= ZONE.y:
		quality = "huge"
	elif power >= 0.45:
		quality = "good"
	var mult := chain_multiplier() * body_multiplier
	if lane == last_lane:
		mult *= SAME_POSE_PENALTY
		chain = 0
	elif quality != "weak":
		chain += 1
		max_chain = maxi(max_chain, chain)
	else:
		chain = 0
	last_lane = lane
	var pts := int(round(POINTS[quality] * mult))
	score += pts
	counts[quality] += 1
	hype = clampf(hype + {"huge": 9.0, "good": 4.0, "weak": -4.0}[quality], 0.0, 100.0)
	power = 0.0
	flexed.emit(lane, quality, pts)


## Advance time. Returns nothing; listen to the signals.
func update(delta: float) -> void:
	if done:
		return
	time += delta
	stun = maxf(0.0, stun - delta)
	if holding != -1:
		power += delta / CHARGE_SEC
		if power > OVER:
			_over_flex()
	if hype_left > 0.0:
		hype_left -= delta
		if hype_left <= 0.0:
			var pts := int(hype_taps * HYPE_POINTS_PER_TAP * body_multiplier)
			score += pts
			hype_ended.emit(hype_taps, pts)
			hype_lane = -1
	elif time >= _next_hype and time < ROUND_SEC - HYPE_SEC:
		_next_hype = time + HYPE_EVERY
		hype_lane = _rng.randi() % 4
		hype_left = HYPE_SEC
		hype_taps = 0
		if holding != -1:
			holding = -1
			power = 0.0
		hype_started.emit(hype_lane)
	if time >= ROUND_SEC:
		done = true
		holding = -1
		finished.emit()


func _over_flex() -> void:
	var lane := holding
	holding = -1
	power = 0.0
	chain = 0
	counts["over"] += 1
	var gag: String = GAGS[_rng.randi() % GAGS.size()]
	# Don't repeat the last gag if we can help it: variety is the joke.
	if not gags_seen.is_empty() and gag == gags_seen[-1]:
		gag = GAGS[(GAGS.find(gag) + 1 + _rng.randi() % (GAGS.size() - 1)) % GAGS.size()]
	gags_seen.append(gag)
	stun = STUN_SEC[gag]
	hype = clampf(hype - 6.0, 0.0, 100.0)
	over_flexed.emit(lane, gag)


func time_left() -> float:
	return maxf(0.0, ROUND_SEC - time)


## S..D from points per second (guess): steady gold flexes with a chain get A.
func grade() -> String:
	var per_sec := score / ROUND_SEC / maxf(0.5, body_multiplier)
	if per_sec >= 750.0:
		return "S"
	if per_sec >= 550.0:
		return "A"
	if per_sec >= 350.0:
		return "B"
	if per_sec >= 180.0:
		return "C"
	return "D"


func accuracy() -> float:
	var total: int = counts["huge"] + counts["good"] + counts["weak"] + counts["over"]
	return float(counts["huge"]) / maxf(1.0, total)
