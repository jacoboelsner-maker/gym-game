class_name TapLift
extends GSRepMinigame
## The controller-style rep: mash to push the bar, grind through the sticking
## point, then hold to lower it slowly. Pure logic, no drawing (RepMeter draws it).
##
## It keeps GSRepMinigame's phases, signals and result so the sim, the juice
## layer and the tests don't need to change:
##   BRACE  "GET SET" beat (short, automatic)
##   LIFT   mash A / SPACE (or alternate LB+RB / Q+E for curls and rows).
##          Every tap pushes the bar up, the weight pulls it back down.
##          Your grip/stamina meter drains while you're under the bar.
##          Heavy reps get a sticking point halfway up: the bar sinks harder,
##          everything shakes. That's the struggle.
##   LOWER  hold A / SPACE and the bar comes down slowly. Let go and it falls.
##          Hold it all the way to the bottom for perfect form. No timing window:
##          the rep ends by itself when the bar is back down.
## result = {success, form, brace, lift, lower, dropped, difficulty} like before,
## so GymSim.commit_rep scores it the same way. Only how a rep is played changed.

signal tapped(good: bool)
signal locked_out

enum Style { MASH, ALTERNATE }

const GET_SET_SEC := 0.55
const PUSH_PER_TAP := 0.07          # bar travel per good tap (0..1 = chest to lockout)
const PUSH_EASE := 14.0             # how fast a tap's push is applied (smooth bar)
const SINK_EASY := 0.04             # bar sink per second on a warmup
const SINK_HEAVY := 0.3             # ...and right at failure (~4-5 taps/s just to hold it)
const STICK_FROM := 0.4             # sticking point band on the way up
const STICK_TO := 0.72
const DRAIN_EASY := 0.05            # stamina lost per second under the bar
const DRAIN_HEAVY := 0.15
const FUMBLE_COST := 0.03           # same hand twice on an alternate lift
const LOCKOUT_PAUSE := 0.3          # beat at the top before lowering takes input
const MIN_TAP_GAP := 0.025          # ignore key bounce
const LOWER_WAIT_SEC := 1.2         # bar hangs at the top this long before it falls by itself
const DROP_SPEED := 3.0             # letting go: the bar falls this many times faster than a slow lower

## Set from Settings (mash difficulty / hold to mash). How far each tap pushes,
## and whether holding the push button taps for you.
static var mash_scale := 1.0
static var hold_to_mash := false
const AUTO_MASH_RATE := 8.0         # taps per second while held (an OK human mash)

const ALTERNATE_LIFTS := ["curl", "row"]

const FAIL_LINES := [
	"The bar has chosen violence.",
	"Pinned. The bar is now your landlord.",
	"You and the bar both agreed: not today.",
	"Gravity: 1. You: 0.",
	"That rep is going in the blooper reel.",
	"Your muscles filed a complaint with HR.",
]
const UGLY_LINES := [
	"Ugly rep. Your form left the building.",
	"That rep counted, but nobody is proud of it.",
	"Half rep, full ego.",
]

var style: int = Style.MASH
var bar := 0.0                      # 0..1 bar height
var stamina := 1.0                  # 1 fresh .. 0 gassed out
var struggling := false             # in the sticking point on a heavy rep
var shake := 0.0                    # 0..1, for screen shake / rumble / wobble
var fumbles := 0
var taps := 0
var last_side := -1
var tap_flash := 0.0                # 1 right after a good tap, fades
var fumble_flash := 0.0
var gassed := false                 # stamina ran out this rep
var drop_time := 0.0                # seconds the bar spent falling (not held) on the way down
var hanging := false                # at the top, waiting for the player to start lowering
var _pending := 0.0
var _phase_t := 0.0
var _last_tap_t := -1.0
var _gaps: Array[float] = []
var _push_held := false
var _auto_t := 0.0


static func style_for(lift_id: String) -> int:
	return Style.ALTERNATE if lift_id in ALTERNATE_LIFTS else Style.MASH


func start(p_difficulty: float, p_technique: float) -> void:
	bar = 0.0
	stamina = 1.0
	struggling = false
	shake = 0.0
	fumbles = 0
	taps = 0
	last_side = -1
	tap_flash = 0.0
	fumble_flash = 0.0
	gassed = false
	drop_time = 0.0
	hanging = false
	_pending = 0.0
	_phase_t = 0.0
	_last_tap_t = -1.0
	_gaps.clear()
	_push_held = false
	_auto_t = 0.0
	super.start(p_difficulty, p_technique)


## A / SPACE. Mash push on MASH lifts, start lowering in LOWER.
func press() -> void:
	_push_held = true
	_auto_t = 0.0
	match phase:
		Phase.LIFT:
			if style == Style.MASH:
				_tap(true)
		Phase.LOWER:
			if _phase_t >= LOCKOUT_PAUSE:
				lower_held = true


## LB / Q = side 0, RB / E = side 1. Only pushes on ALTERNATE lifts.
func press_side(side: int) -> void:
	if phase != Phase.LIFT or style != Style.ALTERNATE:
		return
	if side == last_side:
		fumbles += 1
		fumble_flash = 1.0
		stamina = maxf(0.0, stamina - FUMBLE_COST)
		tapped.emit(false)
		return
	last_side = side
	_tap(true)


func release() -> void:
	_push_held = false
	if phase == Phase.LOWER:
		lower_held = false   # let go: the bar starts to fall until you hold again


func _tap(good: bool) -> void:
	if _last_tap_t >= 0.0:
		var gap := t - _last_tap_t
		if gap < MIN_TAP_GAP:
			return
		if gap < 0.6:
			_gaps.append(gap)
	_last_tap_t = t
	taps += 1
	tap_flash = 1.0
	_pending += PUSH_PER_TAP * mash_scale
	tapped.emit(good)


func update(delta: float) -> void:
	if phase == Phase.IDLE or phase == Phase.DONE:
		return
	t += delta
	_phase_t += delta
	tap_flash = maxf(0.0, tap_flash - delta * 6.0)
	fumble_flash = maxf(0.0, fumble_flash - delta * 3.0)
	match phase:
		Phase.BRACE:
			if _phase_t >= GET_SET_SEC:
				brace_meter = 1.0
				_enter(Phase.LIFT)
		Phase.LIFT:
			_update_lift(delta)
		Phase.LOWER:
			_update_lower(delta)


## Hold to lower: the bar comes down on the same track it went up. Held time
## is "controlled", time spent falling is not. Ends when the bar is at the bottom.
func _update_lower(delta: float) -> void:
	shake = maxf(0.0, shake - delta * 3.0)
	if _phase_t < LOCKOUT_PAUSE:
		return
	if _push_held and not lower_held:
		lower_held = true    # still holding from the last tap (or hold-to-mash): that lowers it
	if lower_held:
		hanging = false
		lower_time += delta
	elif lower_time == 0.0 and drop_time == 0.0 and lower_wait < LOWER_WAIT_SEC:
		hanging = true       # bar sits at the top for a moment, waiting for the hold
		lower_wait += delta
		return
	else:
		hanging = false
		drop_time += delta
	var travelled := (lower_time + drop_time * DROP_SPEED) / LOWER_TARGET_SEC
	bar = clampf(1.0 - travelled, 0.0, 1.0)
	lift_pos = bar
	if travelled >= 1.0:
		var controlled := clampf(lower_time / LOWER_TARGET_SEC, 0.0, 1.0)
		lower_score = controlled
		lower_held = false
		_finish_rep(true, controlled < 0.3)


func _update_lift(delta: float) -> void:
	if hold_to_mash and _push_held:
		# Accessibility: holding the push button taps steadily (alternating hands on curls).
		_auto_t += delta
		while _auto_t >= 1.0 / AUTO_MASH_RATE:
			_auto_t -= 1.0 / AUTO_MASH_RATE
			if style == Style.ALTERNATE:
				press_side(0 if last_side != 0 else 1)
			else:
				_tap(true)
	var tech := 1.1 - 0.04 * technique            # 5-star lifts sink ~20% slower
	var sink := lerpf(SINK_EASY, SINK_HEAVY, pow(difficulty, 1.2)) * tech
	var in_stick := bar > STICK_FROM and bar < STICK_TO
	if in_stick:
		sink *= 1.0 + 0.5 * difficulty
	struggling = in_stick and difficulty > 0.45
	var push := minf(_pending, _pending * PUSH_EASE * delta + 0.0005)
	_pending -= push
	bar = clampf(bar + push - sink * delta, 0.0, 1.05)
	lift_pos = bar
	stamina = maxf(0.0, stamina - lerpf(DRAIN_EASY, DRAIN_HEAVY, difficulty) * delta)
	var target_shake := 0.0
	if struggling:
		target_shake = 0.35 + 0.65 * difficulty
	if stamina < 0.25:
		target_shake = maxf(target_shake, 0.5)
	shake = lerpf(shake, target_shake, 1.0 - exp(-8.0 * delta))
	if bar >= 1.0:
		lift_score = clampf(0.35 + 0.75 * stamina - 0.05 * fumbles, 0.0, 1.0)
		brace_score = _rhythm_score()
		locked_out.emit()
		_enter(Phase.LOWER)
	elif stamina <= 0.0:
		gassed = true
		brace_score = _rhythm_score()
		if difficulty >= 0.75:
			# Near failure: the bar wins. Ragdoll time (gym_game rolls for it).
			lift_score = 0.0
			_finish_rep(false, false)
		else:
			# Light enough to survive: an ugly grind that still counts.
			lift_score = 0.2
			bar = 1.0
			locked_out.emit()
			_enter(Phase.LOWER)


## Steady tapping = good brace. 1 - spread of the gaps between taps.
func _rhythm_score() -> float:
	if _gaps.size() < 3:
		return 0.6
	var mean := 0.0
	for g in _gaps:
		mean += g
	mean /= _gaps.size()
	var v := 0.0
	for g in _gaps:
		v += (g - mean) * (g - mean)
	var cv := sqrt(v / _gaps.size()) / maxf(mean, 0.001)
	return clampf(1.0 - (cv - 0.12) * 1.6, 0.2, 1.0)


func _enter(p: int) -> void:
	_phase_t = 0.0
	struggling = false
	_set_phase(p)


func _finish_rep(success: bool, dropped: bool) -> void:
	struggling = false
	_finish(success, dropped)


## What the HUD should say right now (the big word under the button).
func hint() -> String:
	match phase:
		Phase.BRACE:
			return "GET SET..."
		Phase.LIFT:
			if struggling:
				return "STUCK! MASH HARDER!"
			if stamina < 0.25:
				return "OUT OF BREATH!"
			return "PUSH IT UP!"
		Phase.LOWER:
			if _phase_t < LOCKOUT_PAUSE:
				return "TOP!"
			if lower_held:
				return "slooowly..."
			if hanging or lower_time == 0.0 and drop_time == 0.0:
				return "NOW HOLD IT"
			return "IT'S FALLING! HOLD!"
	return ""


func fail_line(rng: RandomNumberGenerator = null) -> String:
	var lines: Array = FAIL_LINES if not (result.get("success", false)) else UGLY_LINES
	var i := rng.randi_range(0, lines.size() - 1) if rng else randi() % lines.size()
	return lines[i]
