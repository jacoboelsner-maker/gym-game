class_name GSRepMinigame
extends RefCounted
## One rep as a three-phase timing minigame. Pure logic, no drawing, so any
## scene (or a network host) can drive it and any UI can render it.
##
## Controls are a single "action" button (press/release):
##   BRACE: hold the button. The brace meter fills. Release in the green band.
##   LIFT:  a marker climbs the bar path. Press when it is inside the lockout zone.
##          Near failure the marker wobbles and the zone shrinks.
##   LOWER: hold the button to lower under control. Release when the
##          lowering meter reaches the target band. Letting go instantly = "dropped".
##
## Call start(), feed press()/release(), call update(delta) every frame.
## When the rep ends, `finished` is true and `result` holds the scores.

signal phase_changed(phase: int)
signal rep_finished(result: Dictionary)

enum Phase { IDLE, BRACE, LIFT, LOWER, DONE }

const BRACE_FILL_RATE := 0.9     # meter units per second while held
const BRACE_TARGET := 0.75       # ideal release point
const BRACE_TOLERANCE := 0.35
const LIFT_ZONE_CENTER := 0.85
const LOWER_TARGET_SEC := 1.2
const LOWER_TOLERANCE_SEC := 0.9
const LIFT_TIMEOUT_OVERSHOOT := 1.05
const LOWER_GRACE_SEC := 1.0     # time allowed to start holding for the lowering

var phase: int = Phase.IDLE
var difficulty := 0.0            # 0 = easy warmup, 1 = grinding at failure
var technique := 1.0             # 1..5 stars, widens the zone

var brace_meter := 0.0
var brace_held := false
var lift_pos := 0.0
var lift_speed := 0.6
var lift_zone_width := 0.25
var lower_held := false
var lower_time := 0.0
var lower_wait := 0.0
var t := 0.0

var brace_score := 0.0
var lift_score := 0.0
var lower_score := 0.0
var finished := false
var result: Dictionary = {}


## difficulty: 0..1 from the sim (how close to failure). technique: 1..5.
func start(p_difficulty: float, p_technique: float) -> void:
	difficulty = clampf(p_difficulty, 0.0, 1.0)
	technique = clampf(p_technique, 1.0, 5.0)
	lift_zone_width = zone_width_for(difficulty, technique)
	# Heavier/closer to failure = slower bar speed (grinding), but with wobble.
	lift_speed = lerpf(0.9, 0.35, difficulty)
	brace_meter = 0.0
	brace_held = false
	lift_pos = 0.0
	lower_held = false
	lower_time = 0.0
	lower_wait = 0.0
	t = 0.0
	brace_score = 0.0
	lift_score = 0.0
	lower_score = 0.0
	finished = false
	result = {}
	_set_phase(Phase.BRACE)


static func zone_width_for(p_difficulty: float, p_technique: float) -> float:
	var base := lerpf(0.32, 0.07, clampf(p_difficulty, 0.0, 1.0))
	return base * (0.8 + 0.1 * clampf(p_technique, 1.0, 5.0))


func wobble() -> float:
	# Bar shake near failure: 0 when fresh, up to ~0.08 path units at failure.
	return sin(t * 17.0) * 0.08 * pow(difficulty, 2.0)


func marker_pos() -> float:
	return clampf(lift_pos + wobble(), 0.0, 1.1)


func press() -> void:
	match phase:
		Phase.BRACE:
			brace_held = true
		Phase.LIFT:
			_resolve_lift(marker_pos())
		Phase.LOWER:
			lower_held = true


func release() -> void:
	match phase:
		Phase.BRACE:
			if brace_held:
				brace_held = false
				brace_score = clampf(1.0 - absf(brace_meter - BRACE_TARGET) / BRACE_TOLERANCE, 0.0, 1.0)
				_set_phase(Phase.LIFT)
		Phase.LOWER:
			if lower_held:
				lower_held = false
				lower_score = clampf(1.0 - absf(lower_time - LOWER_TARGET_SEC) / LOWER_TOLERANCE_SEC, 0.0, 1.0)
				_finish(true, lower_time < 0.3)


func update(delta: float) -> void:
	if phase == Phase.IDLE or phase == Phase.DONE:
		return
	t += delta
	match phase:
		Phase.BRACE:
			if brace_held:
				brace_meter += BRACE_FILL_RATE * delta
				if brace_meter >= 1.3:
					# Held breath too long: comedic face-turns-purple moment.
					brace_held = false
					brace_score = 0.1
					_set_phase(Phase.LIFT)
		Phase.LIFT:
			lift_pos += lift_speed * delta
			if lift_pos >= LIFT_TIMEOUT_OVERSHOOT:
				_resolve_lift(lift_pos)
		Phase.LOWER:
			if lower_held:
				lower_time += delta
				if lower_time > LOWER_TARGET_SEC + LOWER_TOLERANCE_SEC:
					lower_held = false
					lower_score = 0.0
					_finish(true, false)
			else:
				lower_wait += delta
				if lower_wait > LOWER_GRACE_SEC:
					# Never caught the weight on the way down.
					lower_score = 0.0
					_finish(true, true)


func _resolve_lift(pos: float) -> void:
	var dist := absf(pos - LIFT_ZONE_CENTER)
	var half := lift_zone_width * 0.5
	if dist <= half:
		lift_score = 1.0 - 0.5 * (dist / half)
		_set_phase(Phase.LOWER)
	else:
		# Missed the lockout zone. Easy reps survive with bad form,
		# reps near failure are failed (bar pins you, ragdoll moment).
		lift_score = clampf(0.4 - (dist - half) * 2.0, 0.0, 0.4)
		if difficulty >= 0.75:
			_finish(false, false)
		else:
			_set_phase(Phase.LOWER)


func _finish(success: bool, dropped: bool) -> void:
	finished = true
	var form := 0.0
	if success:
		form = brace_score * 0.25 + lift_score * 0.5 + lower_score * 0.25
	result = {
		"success": success,
		"form": form,
		"brace": brace_score,
		"lift": lift_score,
		"lower": lower_score,
		"dropped": dropped,
		"difficulty": difficulty,
	}
	_set_phase(Phase.DONE)
	rep_finished.emit(result)


func _set_phase(p: int) -> void:
	phase = p
	phase_changed.emit(p)


## Headless shortcut for bots, tests and "auto-train" UI. skill 0..1 is how
## good the simulated player is at timing.
static func simulate_rep(p_difficulty: float, p_technique: float, skill: float, rng: RandomNumberGenerator) -> Dictionary:
	var d := clampf(p_difficulty, 0.0, 1.0)
	var zone := zone_width_for(d, p_technique)
	var aim_error := absf(rng.randfn(0.0, lerpf(0.12, 0.02, skill) * (1.0 + d)))
	var half := zone * 0.5
	var success := true
	var lift_s := 0.0
	if aim_error <= half:
		lift_s = 1.0 - 0.5 * (aim_error / half)
	else:
		lift_s = clampf(0.4 - (aim_error - half) * 2.0, 0.0, 0.4)
		if d >= 0.75:
			success = false
	var brace_s := clampf(1.0 - absf(rng.randfn(0.0, lerpf(0.3, 0.05, skill))) / BRACE_TOLERANCE, 0.0, 1.0)
	var lower_s := clampf(1.0 - absf(rng.randfn(0.0, lerpf(0.7, 0.15, skill))) / LOWER_TOLERANCE_SEC, 0.0, 1.0)
	var form := 0.0
	if success:
		form = brace_s * 0.25 + lift_s * 0.5 + lower_s * 0.25
	return {
		"success": success, "form": form, "brace": brace_s, "lift": lift_s,
		"lower": lower_s, "dropped": false, "difficulty": d,
	}
