class_name GymSim
extends RefCounted
## Single-player training sim core. One instance = one character's progress.
## No nodes, no drawing: UI, body morphing, networking and the shop all talk to
## this object through the public API below and its signals.
##
## PUBLIC API (stable, other modules may rely on it)
##   Training
##     start_set(lift_id, weight_kg) -> Dictionary {ok, reason}
##     next_rep_params() -> {difficulty, technique, reps_in_reserve_hint}
##     commit_rep(rep_result: Dictionary) -> Dictionary   (rep_result from GSRepMinigame)
##     end_set() -> Dictionary  (set summary: reps, form, stimulus, PRs, injury)
##     current_1rm(lift_id) -> float,  is_set_active() -> bool
##   Food and bulking
##     eat(food_id, servings := 1, speed_skill := 0.5) -> Dictionary
##     set_diet_phase(phase_id)  ("maintain" | "bulk" | "dirty_bulk" | "cut")
##     get_nutrition() -> Dictionary  (kcal, protein, targets, stomach, bloat, chicken)
##     eating_challenge_info(food_id) -> Dictionary  (hook for an eating minigame)
##   Day clock and action budget (each activity costs time; the day ends at bed)
##     can_do(activity_id) -> {ok, reason, hours, hours_left}
##     do_activity(activity_id) -> {ok, reason}   ("nap", "shop_trip", "job_shift", ...)
##     hours_left_today(), actions_left(activity_id), clock_text()
##     set_done_for_day(done)   (player is in bed; co-op waits for everyone)
##     end_day() -> overnight report   (call when the day flips; growth happens here)
##   Low-level time
##     sleep(hours, quality 0..1) -> Dictionary (overnight report)
##     pass_time(hours)   (awake time: digest, recover a little)
##   Read-outs
##     get_body_snapshot() -> Dictionary  (normalised 0..1 values for the body/morph module)
##     get_stats() -> Dictionary
##   Save / load
##     to_dict() / from_dict(d), save_to_file(path), load_from_file(path)
##
## Tuning numbers are guesses for a first playtest; see TUNING comments.

signal set_started(lift_id: String, weight: float)
signal rep_committed(rep_index: int, rep_result: Dictionary)
signal set_finished(summary: Dictionary)
signal personal_record(lift_id: String, kind: String, value: float)
signal plateau_detected(lift_id: String, hint: String)
signal injured(muscle: String, days: int)
signal food_eaten(food_id: String, result: Dictionary)
signal comedy_event(event_id: String, text: String)
signal day_started(day: int, report: Dictionary)
signal body_changed(snapshot: Dictionary)
signal clock_changed(hour: float, hours_left: float)
signal done_for_day_changed(done: bool)

const SAVE_VERSION := 1
const DEFAULT_SAVE_PATH := "user://gymsim_save.json"

# --- TUNING (guesses) -------------------------------------------------------
const GROWTH_RATE := 0.004          # mass gained per stimulus point at mass 0
const FAT_SPEED := 2.0              # time compression for fat change (x real life)
const KCAL_PER_KG_FAT := 7700.0
## Calories a kg of new muscle costs out of the day's surplus. Real life is ~3000,
## but game muscle grows many times faster than real muscle, so charging the real
## bill drained a normal eater to 3% body fat in a month. TUNING guess (static so
## tuning scripts can try values): a skinny start eating ~2,500 kcal ends a month
## near 10-11% fat with lots of new muscle; a ~4,400 kcal dirty bulk ends near 24%.
static var LEAN_GAIN_KCAL_PER_KG := 300.0
## Scales calories burned per rep (was ~6 kcal a rep; a 10-set day burned ~500).
static var TRAINING_KCAL_SCALE := 0.4
const FATIGUE_PER_REP := 2.4        # scaled by intensity, share and form
const FATIGUE_AWAKE_RECOVERY := 0.8 # per hour
const FATIGUE_SLEEP_RECOVERY := 7.0 # per hour of perfect sleep
## ENERGY ("the gas tank"). TUNING guesses (static so tuning scripts can try
## values). With a full tank and no food a day fits about 12 normal sets; eating
## refills it, so a fed day fits about 16-18. The day clock fits 32.
static var ENERGY_PER_SET := 3.0          # flat cost of a set, on top of the per-rep cost
static var ENERGY_PER_REP := 0.6          # x relative intensity, per attempted rep
static var ENERGY_AWAKE_PER_HOUR := 2.0   # just being awake (was 3.5)
static var FOOD_ENERGY_PER_KCAL := 0.02   # 500 kcal meal = +10 energy
static var FOOD_ENERGY_MAX_PER_MEAL := 15.0
const LOW_ENERGY := 25.0                  # below this you're "running on fumes"
const FUMES_STIMULUS_MIN := 0.6           # at 0 energy a set only counts 60%
## Muscle fatigue bands for the "fresh / tired / cooked" labels. Stimulus already
## shrinks with fatigue (see commit_rep), cooked muscles make "junk sets".
const FATIGUE_TIRED := 45.0
const FATIGUE_COOKED := 75.0
const PROTEIN_G_PER_KG := 2.0
const DETRAIN_AFTER_DAYS := 7
const DETRAIN_PER_DAY := 0.002
const PLATEAU_SESSIONS := 4
const STOMACH_BASE_CAPACITY := 1.0
const STOMACH_MAX_STRETCH := 1.8
const DIGEST_PER_HOUR := 0.15
const BLOAT_DECAY_PER_HOUR := 8.0
# Day clock. Hours past midnight count on (25.0 = 1 AM) until the day flips.
const WAKE_HOUR := 7.0
const BEDTIME_HOUR := 23.0       # after this you are "up late": sleep gets shorter
const PASS_OUT_HOUR := 26.0      # 2 AM: you pass out wherever you are
## Hours each activity costs. Other modules may add their own ids by passing
## hours to do_activity(). TUNING guesses: a full day fits about 16 sets + meals.
const ACTIVITY_HOURS := {
	"set": 0.5, "meal": 0.5, "nap": 1.5, "shop_trip": 1.0, "job_shift": 4.0,
	"cardio": 0.75, "posing": 0.25, "cook": 1.0, "hang_out": 1.0,
}
# ----------------------------------------------------------------------------

var rng := RandomNumberGenerator.new()

var day := 1
var hour := WAKE_HOUR
var done_for_day := false        # in bed, waiting for the day to flip
var bedtime_hour := -1.0         # when this player got into bed (sets sleep hours)
var passed_out := false
var bed_quality := 0.75          # 0..1, the shop can sell better beds
var muscles: Dictionary = {}     # group -> {mass, fatigue, stimulus, pump, last_trained_day, peak_mass, injury_days}
var lifts: Dictionary = {}       # lift_id -> {neural, technique, best_e1rm, best_weight, rep_prs, history, staleness, sessions_since_pr, today_best_e1rm, last_bracket}
var body_fat_pct := 22.0
var fat_kg := 0.0                # derived on init
var energy := 80.0               # 0..100, falls when awake, refills with sleep
var mood := 60.0                 # 0..100
var endurance := 0.0             # 0..1, stamina pool size (grows with high-rep work)

# Nutrition / bulking
var diet_phase := "maintain"
var kcal_today := 0.0
var protein_today := 0.0
var training_kcal_today := 0.0
var stomach := 0.0               # current fullness, 1.0 = full at base capacity
var stomach_capacity := STOMACH_BASE_CAPACITY
var bloat := 0.0                 # 0..100, visual belly + slows lifts
var chicken_today := 0.0         # servings of chicken today
var chicken_total := 0.0         # lifetime boiled chicken servings (for jokes/achievements)
var bulk_days := 0               # consecutive days in a bulk phase hitting surplus

# Active set
var _set: Dictionary = {}

## Optional buff hook (shop supplements, gear, gym upgrades):
## func(stat: String, base: float) -> float. The game wires it to Shop.get_stat.
## Stats read: strength_mult, stamina_add, fatigue_rate_mult, form_stability_add,
## injury_risk_mult, reaction_speed_mult, muscle_gain_mult, recovery_mult,
## sleep_quality_add, mood_add, calorie_burn_mult, appetite_mult.
var modifier: Callable = Callable()


func mod(stat: String, base: float) -> float:
	return float(modifier.call(stat, base)) if modifier.is_valid() else base


func _init() -> void:
	rng.randomize()
	reset_new_character()


func reset_new_character() -> void:
	day = 1
	hour = WAKE_HOUR
	done_for_day = false
	bedtime_hour = -1.0
	passed_out = false
	bed_quality = 0.75
	muscles.clear()
	for m in GSData.MUSCLES:
		muscles[m] = {
			"mass": 0.05, "fatigue": 0.0, "stimulus": 0.0, "pump": 0.0,
			"last_trained_day": 0, "peak_mass": 0.05, "injury_days": 0,
		}
	lifts.clear()
	for id in GSData.LIFTS.keys():
		lifts[id] = {
			"neural": 0.0, "technique": 1.0, "best_e1rm": 0.0, "best_weight": 0.0,
			"rep_prs": {}, "history": [], "staleness": 0.0, "sessions_since_pr": 0,
			"today_best_e1rm": 0.0, "last_bracket": "",
		}
	body_fat_pct = 22.0
	fat_kg = lean_mass_kg() * body_fat_pct / (100.0 - body_fat_pct)
	energy = 80.0
	mood = 60.0
	endurance = 0.0
	diet_phase = "maintain"
	_reset_daily_nutrition()
	stomach = 0.0
	stomach_capacity = STOMACH_BASE_CAPACITY
	bloat = 0.0
	chicken_total = 0.0
	bulk_days = 0
	_set = {}


# ============================================================================
# Derived values
# ============================================================================

func lean_mass_kg() -> float:
	# TUNING guess: 52 kg lean for an untrained character, ~82 kg at the ceiling.
	return 52.0 + 30.0 * average_muscle_mass()


func bodyweight_kg() -> float:
	return lean_mass_kg() + fat_kg


func average_muscle_mass() -> float:
	var total := 0.0
	for m in muscles.values():
		total += float(m["mass"])
	return total / max(1, muscles.size())


func tdee() -> float:
	return (bodyweight_kg() * 30.0 + training_kcal_today) * mod("calorie_burn_mult", 1.0)


func kcal_target() -> float:
	return tdee() + float(GSData.DIET_PHASES.get(diet_phase, {"kcal_offset": 0.0})["kcal_offset"])


func protein_target() -> float:
	return bodyweight_kg() * PROTEIN_G_PER_KG


func _lift_muscle_factor(lift_id: String) -> float:
	var shares: Dictionary = GSData.lift(lift_id)["muscles"]
	var total := 0.0
	var wsum := 0.0
	for g in shares.keys():
		total += float(muscles[g]["mass"]) * float(shares[g])
		wsum += float(shares[g])
	return total / max(0.001, wsum)


func _prime_mover(lift_id: String) -> String:
	var shares: Dictionary = GSData.lift(lift_id)["muscles"]
	var best := ""
	var best_v := -1.0
	for g in shares.keys():
		if float(shares[g]) > best_v:
			best_v = float(shares[g])
			best = g
	return best


## Fresh 1RM ignoring today's fatigue/energy. Used for lift log and stats.
func base_1rm(lift_id: String) -> float:
	var d := GSData.lift(lift_id)
	if d.is_empty():
		return 0.0
	var L: Dictionary = lifts[lift_id]
	# Muscle is 70% of strength, neural skill 30%. Technique adds up to +10%.
	var strength := 0.7 * pow(_lift_muscle_factor(lift_id), 1.3) + 0.3 * float(L["neural"])
	var tech_mult := 1.0 + 0.025 * (float(L["technique"]) - 1.0)
	return (float(d["base_1rm"]) + (float(d["elite_1rm"]) - float(d["base_1rm"])) * strength) * tech_mult


## 1RM right now, after fatigue, energy and bloat.
func current_1rm(lift_id: String) -> float:
	var prime := _prime_mover(lift_id)
	var fat := float(muscles[prime]["fatigue"])
	var mult := (1.0 - 0.25 * fat / 100.0) * (0.88 + 0.12 * energy / 100.0) * (1.0 - 0.08 * bloat / 100.0)
	return base_1rm(lift_id) * mult * mod("strength_mult", 1.0)  # creatine, steroids


## "fresh", "tired" or "cooked" for one muscle group, from its fatigue.
func muscle_state(group: String) -> String:
	var f := float(muscles.get(group, {}).get("fatigue", 0.0))
	if f >= FATIGUE_COOKED:
		return "cooked"
	if f >= FATIGUE_TIRED:
		return "tired"
	return "fresh"


## Share of a set's growth you keep at today's energy: 1.0 above LOW_ENERGY,
## sliding to FUMES_STIMULUS_MIN at an empty tank.
func fumes_mult() -> float:
	if energy >= LOW_ENERGY:
		return 1.0
	return lerpf(FUMES_STIMULUS_MIN, 1.0, energy / LOW_ENERGY)


## Rough energy a set costs (for prompts): flat cost + reps + half an hour awake.
func set_energy_estimate(lift_id: String, weight_kg: float) -> float:
	var rel := weight_kg / maxf(0.1, current_1rm(lift_id))
	var reps := clampf(max_reps_at(rel) - 1.0, 1.0, 15.0)
	return ENERGY_PER_SET + ENERGY_PER_REP * rel * reps + ENERGY_AWAKE_PER_HOUR * ACTIVITY_HOURS["set"]


static func epley_e1rm(weight: float, reps: int) -> float:
	if reps <= 0:
		return 0.0
	if reps == 1:
		return weight
	return weight * (1.0 + reps / 30.0)


static func max_reps_at(rel_intensity: float) -> float:
	if rel_intensity <= 0.0:
		return 99.0
	return 30.0 * (1.0 / rel_intensity - 1.0) + 1.0


# ============================================================================
# Training
# ============================================================================

func is_set_active() -> bool:
	return not _set.is_empty()


func start_set(lift_id: String, weight_kg: float) -> Dictionary:
	if is_set_active():
		return {"ok": false, "reason": "A set is already running."}
	var d := GSData.lift(lift_id)
	if d.is_empty():
		return {"ok": false, "reason": "Unknown lift: %s" % lift_id}
	if weight_kg < float(d["bar"]):
		return {"ok": false, "reason": "Weight is below the empty bar."}
	for g in d["muscles"].keys():
		if int(muscles[g]["injury_days"]) > 0 and float(d["muscles"][g]) >= 0.5:
			return {"ok": false, "reason": "Your %s is injured for %d more day(s)." % [g, muscles[g]["injury_days"]]}
	var tc := can_do("set")
	if not tc["ok"]:
		return {"ok": false, "reason": tc["reason"]}
	if energy < 5.0:
		return {"ok": false, "reason": "Too tired to lift. Sleep first."}
	if stomach > stomach_capacity * 1.1:
		comedy_event.emit("too_full_to_lift", "You lie on the bench. The chicken lies on you.")
	_set = {
		"lift_id": lift_id, "weight": weight_kg, "reps": 0, "forms": [],
		"rel": weight_kg / max(0.1, current_1rm(lift_id)),
		"rir_penalty": 0.0, "stimulus": 0.0, "failed": false, "injury": {},
		"stim_by_muscle": {}, "fatigue_by_muscle": {},
		"energy_before": energy,
	}
	energy = maxf(0.0, energy - ENERGY_PER_SET)
	set_started.emit(lift_id, weight_kg)
	return {"ok": true, "reason": "", "relative_intensity": _set["rel"]}


func _reps_in_reserve() -> float:
	var rel: float = _set["rel"]
	var endurance_bonus := 1.0 + 0.3 * endurance
	var buff := mod("stamina_add", 0.0) / 10.0  # pre-workout +15 -> 1.5 extra reps
	return max_reps_at(rel) * endurance_bonus + buff - float(_set["reps"]) - 1.0 - float(_set["rir_penalty"])


## Parameters for the next rep's minigame. Feed straight into GSRepMinigame.start().
func next_rep_params() -> Dictionary:
	if not is_set_active():
		return {}
	var rir := _reps_in_reserve()
	var difficulty := clampf(1.0 - rir / 6.0, 0.0, 1.0)
	# Slow reactions (weed) make the timing harder.
	difficulty = clampf(difficulty + (1.0 - mod("reaction_speed_mult", 1.0)) * 0.5, 0.0, 1.0)
	var L: Dictionary = lifts[_set["lift_id"]]
	return {
		"difficulty": difficulty,
		"technique": float(L["technique"]),
		"reps_in_reserve_hint": rir,
		"impossible": rir < -1.0,
	}


func commit_rep(rep: Dictionary) -> Dictionary:
	if not is_set_active():
		return {"ok": false, "reason": "No active set."}
	var lift_id: String = _set["lift_id"]
	var rel: float = _set["rel"]
	var rir := _reps_in_reserve()
	var success: bool = rep.get("success", false) and rir >= -1.0
	var form: float = clampf(float(rep.get("form", 0.0)), 0.0, 1.0)
	if form > 0.0:
		form = clampf(form + mod("form_stability_add", 0.0) / 100.0, 0.05, 1.0)  # belt +, weed -
	var shares: Dictionary = GSData.lift(lift_id)["muscles"]

	# Fatigue accumulates on every attempted rep.
	for g in shares.keys():
		var add := FATIGUE_PER_REP * rel * float(shares[g]) * (1.5 - 0.5 * form) * mod("fatigue_rate_mult", 1.0)
		muscles[g]["fatigue"] = minf(100.0, float(muscles[g]["fatigue"]) + add)
		_set["fatigue_by_muscle"][g] = float(_set["fatigue_by_muscle"].get(g, 0.0)) + add
	energy = maxf(0.0, energy - ENERGY_PER_REP * rel)
	training_kcal_today += (6.0 * rel + 2.0) * TRAINING_KCAL_SCALE

	# Injury check (rare). Bad form + fatigue + heavy + failure multiply risk.
	var prime := _prime_mover(lift_id)
	var risk := 0.0001 * (1.0 + 6.0 * pow(1.0 - form, 2.0)) * (1.0 + float(muscles[prime]["fatigue"]) / 80.0)
	if rel > 0.9:
		risk *= 2.0
	if not success:
		risk *= 3.0
	risk *= mod("injury_risk_mult", 1.0)
	if rng.randf() < risk and _set["injury"].is_empty():
		var days := 2 if rng.randf() < 0.75 else 7
		muscles[prime]["injury_days"] = days
		_set["injury"] = {"muscle": prime, "days": days}
		injured.emit(prime, days)

	if success:
		_set["reps"] = int(_set["reps"]) + 1
		_set["forms"].append(form)
		# Stimulus: reps close to failure with good form count the most.
		var proximity := 1.0 if rir <= 4.0 else maxf(0.2, 1.0 - (rir - 4.0) * 0.15)
		var intensity_gate := 1.0 if rel >= 0.3 else 0.3
		var stim := form * proximity * intensity_gate
		for g in shares.keys():
			var fatigue_mult := 1.0 - float(muscles[g]["fatigue"]) / 130.0
			var s := stim * float(shares[g]) * fatigue_mult * fumes_mult()
			_set["stim_by_muscle"][g] = float(_set["stim_by_muscle"].get(g, 0.0)) + s
		_set["stimulus"] = float(_set["stimulus"]) + stim
		if form < 0.4:
			_set["rir_penalty"] = float(_set["rir_penalty"]) + 0.5
		# Technique improves with clean reps.
		var L: Dictionary = lifts[lift_id]
		L["technique"] = clampf(float(L["technique"]) + 0.04 * (form - 0.5) / (0.5 + float(L["technique"]) * 0.3), 1.0, 5.0)
	else:
		_set["failed"] = true
		comedy_event.emit("failed_rep", _fail_text(lift_id))
	if rep.get("dropped", false):
		comedy_event.emit("dropped_weight", "You let it drop. Plates are rolling. Somebody yells.")

	var idx: int = _set["reps"]
	rep_committed.emit(idx, rep)
	return {"ok": true, "success": success, "reps": idx, "set_over": not success or not _set["injury"].is_empty()}


func _fail_text(lift_id: String) -> String:
	match lift_id:
		"bench":
			return "The bar pins you to the bench. You flail like a beetle."
		"squat":
			return "You sink into the hole and stay there. The safety pins catch your dignity."
		"deadlift":
			return "The bar refuses to leave the floor. Your face turns purple."
		"curl":
			return "The dumbbell wins. Your arm unfolds like a sad lawn chair."
		_:
			return "The weight wins this round."


func end_set() -> Dictionary:
	if not is_set_active():
		return {}
	var lift_id: String = _set["lift_id"]
	var weight: float = _set["weight"]
	var reps: int = _set["reps"]
	var forms: Array = _set["forms"]
	var avg_form := 0.0
	for f in forms:
		avg_form += float(f)
	avg_form = avg_form / max(1, forms.size())
	var L: Dictionary = lifts[lift_id]
	var rel: float = _set["rel"]

	# Bank stimulus for overnight growth and add a visible pump.
	for g in _set["stim_by_muscle"].keys():
		var s: float = _set["stim_by_muscle"][g]
		muscles[g]["stimulus"] = float(muscles[g]["stimulus"]) + s
		muscles[g]["pump"] = minf(1.0, float(muscles[g]["pump"]) + s * 0.06)
		if s > 0.0:
			muscles[g]["last_trained_day"] = day

	# Neural (strength skill) gains from heavy work, reduced by staleness.
	var bracket := "strength" if reps <= 5 else ("hypertrophy" if reps <= 12 else "endurance")
	var stale: float = L["staleness"]
	if reps > 0 and rel >= 0.7:
		L["neural"] = minf(1.0, float(L["neural"]) + 0.006 * reps * avg_form * (1.0 - float(L["neural"])) * (1.0 - stale) * (rel - 0.5) * 2.0)
	if bracket == "endurance" and reps > 0:
		endurance = minf(1.0, endurance + 0.004 * reps * avg_form * (1.0 - endurance))
	# Staleness: same rep range on the same lift gets stale; variety and light
	# deload sets freshen it up.
	if reps > 0:
		if rel < 0.6 and avg_form > 0.6:
			L["staleness"] = maxf(0.0, stale - 0.06)
		elif bracket == L["last_bracket"]:
			L["staleness"] = minf(1.0, stale + 0.025)
		else:
			L["staleness"] = maxf(0.0, stale - 0.05)
		L["last_bracket"] = bracket

	# Personal records.
	var prs: Array = []
	var e1rm := epley_e1rm(weight, reps)
	if reps > 0:
		if weight > float(L["best_weight"]) + 0.01:
			L["best_weight"] = weight
			prs.append({"kind": "weight", "value": weight})
		if e1rm > float(L["best_e1rm"]) + 0.01:
			L["best_e1rm"] = e1rm
			prs.append({"kind": "e1rm", "value": e1rm})
		var wkey := str(snappedf(weight, 0.5))
		if reps > int(L["rep_prs"].get(wkey, 0)):
			if L["rep_prs"].has(wkey):
				prs.append({"kind": "reps_at_weight", "value": float(reps)})
			L["rep_prs"][wkey] = reps
		L["today_best_e1rm"] = maxf(float(L["today_best_e1rm"]), e1rm)
	for pr in prs:
		personal_record.emit(lift_id, pr["kind"], pr["value"])

	var summary := {
		"lift_id": lift_id, "weight": weight, "reps": reps, "avg_form": avg_form,
		"failed": _set["failed"], "e1rm": e1rm, "stimulus": _set["stimulus"],
		"stim_by_muscle": _set["stim_by_muscle"], "fatigue_by_muscle": _set["fatigue_by_muscle"],
		"prs": prs, "injury": _set["injury"], "relative_intensity": rel,
		"grade": _grade(avg_form),
		"energy_used": float(_set.get("energy_before", energy)) - energy,
		"prime": _prime_mover(lift_id),
		"prime_state": muscle_state(_prime_mover(lift_id)),
		"on_fumes": energy < LOW_ENERGY,
	}
	_set = {}
	# Clear the set before time passes: passing out at 2 AM ends the day, and
	# that used to call end_set() again forever (stack overflow crash).
	pass_time(ACTIVITY_HOURS["set"])
	set_finished.emit(summary)
	body_changed.emit(get_body_snapshot())
	return summary


static func _grade(form: float) -> String:
	if form >= 0.9:
		return "S"
	if form >= 0.78:
		return "A"
	if form >= 0.62:
		return "B"
	if form >= 0.45:
		return "C"
	return "D"


## Convenience: run a whole set with a simulated player (bots, tests, auto-train).
func auto_set(lift_id: String, weight_kg: float, target_reps: int, skill := 0.7) -> Dictionary:
	var r := start_set(lift_id, weight_kg)
	if not r["ok"]:
		return {"ok": false, "reason": r["reason"]}
	for i in range(target_reps):
		var p := next_rep_params()
		var rep := GSRepMinigame.simulate_rep(p["difficulty"], p["technique"], skill, rng)
		if p["impossible"]:
			rep["success"] = false
		var c := commit_rep(rep)
		if c["set_over"]:
			break
	var s := end_set()
	s["ok"] = true
	return s


# ============================================================================
# Food and bulking
# ============================================================================

func set_diet_phase(phase_id: String) -> bool:
	if not GSData.DIET_PHASES.has(phase_id):
		return false
	diet_phase = phase_id
	if phase_id == "dirty_bulk":
		comedy_event.emit("dirty_bulk_start", "Dirty bulk activated. Your fridge is now 90% chicken.")
	return true


## Hook for an eating minigame (another thread can build the UI). Tells it how
## many servings fit before the stomach taps out and how hard each bite is.
func eating_challenge_info(food_id: String) -> Dictionary:
	var f := GSData.food(food_id)
	if f.is_empty():
		return {}
	var room := stomach_capacity * 1.25 - stomach
	return {
		"servings_until_full": int(floor(maxf(0.0, stomach_capacity - stomach) / float(f["volume"]))),
		"servings_until_refuse": int(floor(maxf(0.0, room) / float(f["volume"]))),
		"chew_difficulty": clampf(0.3 + chicken_today * 0.06 + bloat / 200.0, 0.0, 1.0) if "chicken" in f["tags"] else clampf(0.2 + bloat / 200.0, 0.0, 1.0),
		"stomach": stomach, "capacity": stomach_capacity,
	}


## Eat servings of a food. speed_skill 0..1 comes from an eating minigame (or
## 0.5 by default): good eaters squeeze a bit more in and bloat less.
func eat(food_id: String, servings: int = 1, speed_skill: float = 0.5) -> Dictionary:
	var f := GSData.food(food_id)
	if f.is_empty():
		return {"ok": false, "reason": "Unknown food.", "eaten": 0}
	var tc := can_do("meal")
	if not tc["ok"]:
		return {"ok": false, "reason": tc["reason"], "eaten": 0}
	var eaten := 0
	var events: Array = []
	var hard_limit := stomach_capacity * (1.2 + 0.15 * speed_skill) * mod("appetite_mult", 1.0)  # munchies
	var is_chicken: bool = "chicken" in f["tags"]
	for i in range(maxi(1, servings)):
		if stomach + float(f["volume"]) > hard_limit:
			events.append(_comedy("stomach_refuses", "Your body physically refuses. You stare at the chicken. The chicken stares back."))
			break
		stomach = maxf(0.0, stomach - DIGEST_PER_HOUR * 0.1)  # digest a bit between servings
		stomach += float(f["volume"])
		kcal_today += float(f["kcal"])
		energy = minf(100.0, energy + minf(FOOD_ENERGY_MAX_PER_MEAL, float(f["kcal"]) * FOOD_ENERGY_PER_KCAL))
		protein_today += float(f["protein"])
		var chicken_fatigue := 0.0
		if is_chicken:
			chicken_today += float(f["volume"]) / 0.10   # count in breast-equivalents
			chicken_total += float(f["volume"]) / 0.10
			chicken_fatigue = minf(3.0, maxf(0.0, chicken_today - 4.0) * 0.3)  # "not chicken AGAIN"
		mood = clampf(mood + float(f["mood"]) - chicken_fatigue, 0.0, 100.0)
		if stomach > stomach_capacity:
			bloat = minf(100.0, bloat + minf(stomach - stomach_capacity, float(f["volume"])) * 150.0 * (1.2 - 0.6 * speed_skill))
		eaten += 1
	# Funny thresholds, each fires once per day.
	if is_chicken and chicken_today >= 6.0 and not _daily_flag("meat_sweats"):
		events.append(_comedy("meat_sweats", "Meat sweats. You are 40% chicken by volume."))
	if is_chicken and chicken_today >= 12.0 and not _daily_flag("cluck"):
		events.append(_comedy("cluck", "You involuntarily clucked. Nobody saw. Everyone saw."))
	if bloat >= 60.0 and not _daily_flag("food_coma"):
		events.append(_comedy("food_coma", "Food coma incoming. Your belt files a complaint."))
	if is_chicken and chicken_total >= 100.0 and not _daily_flag("chicken_100"):
		events.append(_comedy("chicken_100", "Lifetime: 100 boiled chicken breasts. A farm somewhere is nervous."))
	var result := {
		"ok": eaten > 0, "eaten": eaten, "food_id": food_id, "events": events,
		"stomach": stomach, "bloat": bloat, "kcal_today": kcal_today, "protein_today": protein_today,
		"reason": "" if eaten > 0 else "Too full.",
	}
	if eaten > 0:
		# One meal, however many servings. Foods from the content sheet carry their
		# own eating time ("minutes"); the rest use the default meal cost.
		pass_time(maxf(5.0, float(f["minutes"]) * eaten) / 60.0 if f.has("minutes") else ACTIVITY_HOURS["meal"])
	food_eaten.emit(food_id, result)
	body_changed.emit(get_body_snapshot())
	return result


var _flags_today: Dictionary = {}

func _daily_flag(id: String) -> bool:
	if _flags_today.has(id):
		return true
	_flags_today[id] = true
	return false


func _comedy(id: String, text: String) -> String:
	comedy_event.emit(id, text)
	return id


func get_nutrition() -> Dictionary:
	return {
		"diet_phase": diet_phase, "kcal": kcal_today, "kcal_target": kcal_target(),
		"protein": protein_today, "protein_target": protein_target(),
		"stomach": stomach, "stomach_capacity": stomach_capacity, "bloat": bloat,
		"chicken_today": chicken_today, "chicken_total": chicken_total, "bulk_days": bulk_days,
	}


func _reset_daily_nutrition() -> void:
	kcal_today = 0.0
	protein_today = 0.0
	training_kcal_today = 0.0
	chicken_today = 0.0
	_flags_today = {}


# ============================================================================
# Time, sleep and recovery
# ============================================================================

func pass_time(hours: float) -> void:
	if hours <= 0.0:
		return
	hour += hours
	stomach = maxf(0.0, stomach - DIGEST_PER_HOUR * hours)
	bloat = maxf(0.0, bloat - BLOAT_DECAY_PER_HOUR * hours)
	energy = maxf(0.0, energy - ENERGY_AWAKE_PER_HOUR * hours)
	for m in muscles.values():
		m["fatigue"] = maxf(0.0, float(m["fatigue"]) - FATIGUE_AWAKE_RECOVERY * hours * mod("recovery_mult", 1.0))
		m["pump"] = maxf(0.0, float(m["pump"]) - 0.25 * hours)
	clock_changed.emit(hour, hours_left_today())
	if hour >= PASS_OUT_HOUR and not done_for_day:
		passed_out = true
		_comedy("passed_out", "2 AM. You pass out face-first into a bag of chicken. Bed is wherever you are now.")
		set_done_for_day(true)


# ============================================================================
# Day clock and action budget
# ============================================================================

## Hours left before you pass out (0 once you are in bed).
func hours_left_today() -> float:
	if done_for_day:
		return 0.0
	return maxf(0.0, PASS_OUT_HOUR - hour)


## Hours left before bedtime. Going past it is allowed but shortens sleep.
func hours_until_bedtime() -> float:
	return maxf(0.0, BEDTIME_HOUR - hour) if not done_for_day else 0.0


func activity_hours(activity_id: String) -> float:
	return float(ACTIVITY_HOURS.get(activity_id, 1.0))


## How many more of this activity fit today (before passing out).
func actions_left(activity_id: String) -> int:
	return int(floor(hours_left_today() / activity_hours(activity_id) + 0.001))


func can_do(activity_id: String, hours: float = -1.0) -> Dictionary:
	var h := activity_hours(activity_id) if hours < 0.0 else hours
	var left := hours_left_today()
	if done_for_day:
		return {"ok": false, "reason": "You're in bed. Waiting for the day to end.", "hours": h, "hours_left": 0.0}
	if left <= 0.0:
		return {"ok": false, "reason": "No time left today.", "hours": h, "hours_left": 0.0}
	return {"ok": true, "reason": "", "hours": h, "hours_left": left}


## Spend time on an activity owned by another module (shop trip, job, posing,
## hanging out). Passing hours overrides the default cost.
func do_activity(activity_id: String, hours: float = -1.0) -> Dictionary:
	var c := can_do(activity_id, hours)
	if not c["ok"]:
		return c
	match activity_id:
		"nap":
			energy = minf(100.0, energy + 25.0)
			for m in muscles.values():
				m["fatigue"] = maxf(0.0, float(m["fatigue"]) - 5.0)
			if hour > 18.0:
				_comedy("late_nap", "A 6 PM nap. You wake up not knowing what year it is.")
		"cardio":
			endurance = minf(1.0, endurance + 0.01 * (1.0 - endurance))
			training_kcal_today += 350.0
		"job_shift":
			energy = maxf(0.0, energy - 10.0)
	pass_time(float(c["hours"]))
	return {"ok": true, "reason": "", "hour": hour, "hours_left": hours_left_today()}


## Mark yourself done for the day (in bed) or get back up. In co-op the day
## only flips when every player is done (see GSDayFlow / coop-net).
func set_done_for_day(done: bool) -> bool:
	if done == done_for_day:
		return true
	if not done and (passed_out or hour >= PASS_OUT_HOUR):
		return false  # can't un-pass-out
	if is_set_active():
		end_set()
	done_for_day = done
	bedtime_hour = hour if done else -1.0
	done_for_day_changed.emit(done)
	clock_changed.emit(hour, hours_left_today())
	return true


## Hours of sleep you will get if the day flipped right now.
func expected_sleep_hours() -> float:
	var bed := bedtime_hour if done_for_day else hour
	return clampf(WAKE_HOUR + 24.0 - bed, 0.0, 14.0)


## The day flips: sleep from your bedtime until WAKE_HOUR, then grow.
## Solo: call right after set_done_for_day(true). Co-op: call on day flip.
func end_day() -> Dictionary:
	if not done_for_day:
		# Forced flip (e.g. host skipped an AFK player). Don't emit: the flags
		# for the new day are already reset on the network side.
		if is_set_active():
			end_set()
		done_for_day = true
		bedtime_hour = hour
	var hours := expected_sleep_hours()
	var quality := clampf(bed_quality + mod("sleep_quality_add", 0.0) / 100.0, 0.0, 1.0)  # late pre-workout
	if passed_out:
		quality *= 0.4
	var report := sleep(hours, quality)
	report["passed_out"] = passed_out
	report["slept_hours"] = hours
	return report


func clock_text() -> String:
	var h := fmod(hour, 24.0)
	var hh := int(h)
	var mm := int(round((h - hh) * 60.0))
	if mm == 60:
		hh += 1
		mm = 0
	var ampm := "AM" if hh % 24 < 12 else "PM"
	var h12 := hh % 12
	if h12 == 0:
		h12 = 12
	return "%d:%02d %s" % [h12, mm, ampm]


## Sleep, then wake up on the next day. Growth, fat change and recovery are
## applied overnight. quality 0..1 (bed, noise, late caffeine; shop can raise it).
func sleep(hours: float = 8.0, quality: float = 0.8) -> Dictionary:
	if is_set_active():
		end_set()
	hours = clampf(hours, 0.0, 14.0)
	quality = clampf(quality, 0.0, 1.0)
	var bw := bodyweight_kg()
	var report := {"day": day, "growth": {}, "fat_change_kg": 0.0, "notes": []}

	# Nutrition factors for the day just ended.
	var balance := kcal_today - tdee()
	var protein_factor := clampf(protein_today / maxf(1.0, protein_target()), 0.3, 1.1)
	var calorie_factor := clampf(1.0 + balance / 2000.0, 0.5, 1.25)
	var sleep_factor := clampf(hours / 8.0, 0.4, 1.1) * (0.7 + 0.3 * quality)
	report["kcal_balance"] = balance
	report["protein_factor"] = protein_factor
	report["sleep_factor"] = sleep_factor

	# Muscle growth from the day's stimulus.
	var lean_before := lean_mass_kg()
	var grew := false
	for g in muscles.keys():
		var m: Dictionary = muscles[g]
		var stim: float = m["stimulus"]
		if stim > 0.0:
			var mass: float = m["mass"]
			var ceiling_factor := pow(maxf(0.0, 1.0 - mass), 1.5)
			var memory := 2.0 if mass < float(m["peak_mass"]) - 0.01 else 1.0
			var gain := stim * GROWTH_RATE * protein_factor * sleep_factor * calorie_factor * ceiling_factor * memory * mod("muscle_gain_mult", 1.0)
			m["mass"] = minf(1.0, mass + gain)
			m["peak_mass"] = maxf(float(m["peak_mass"]), float(m["mass"]))
			report["growth"][g] = gain
			grew = grew or gain > 0.0005
		elif day - int(m["last_trained_day"]) > DETRAIN_AFTER_DAYS:
			m["mass"] = maxf(0.0, float(m["mass"]) - DETRAIN_PER_DAY)
		m["stimulus"] = 0.0
		m["pump"] = 0.0
		m["fatigue"] = maxf(0.0, float(m["fatigue"]) - FATIGUE_SLEEP_RECOVERY * hours * (0.5 + 0.5 * quality) * (0.7 + 0.3 * protein_factor) * mod("recovery_mult", 1.0))
		if int(m["injury_days"]) > 0:
			m["injury_days"] = int(m["injury_days"]) - 1

	# Fat change from calorie balance (compressed time).
	# Part of a surplus is spent building the new muscle (guess: 3000 kcal/kg lean).
	var lean_gain_kcal := maxf(0.0, lean_mass_kg() - lean_before) * LEAN_GAIN_KCAL_PER_KG
	var fat_change := (balance - lean_gain_kcal) / KCAL_PER_KG_FAT * FAT_SPEED
	if kcal_today <= 0.0:
		fat_change = -0.15 * FAT_SPEED / 3.0  # skipped all meals: small loss, sad mood
		mood = maxf(0.0, mood - 10.0)
	fat_kg = maxf(2.0, fat_kg + fat_change)
	report["fat_change_kg"] = fat_change
	body_fat_pct = 100.0 * fat_kg / bodyweight_kg()

	# Bulking streak and stomach stretch (the more you bulk, the more fits).
	if (diet_phase == "bulk" or diet_phase == "dirty_bulk") and balance > 200.0:
		bulk_days += 1
		stomach_capacity = minf(STOMACH_MAX_STRETCH, stomach_capacity + 0.03)
		if bulk_days == 7:
			report["notes"].append(_comedy("bulk_week", "One week of bulk. Your shirts are tight in all the right and wrong places."))
	else:
		bulk_days = 0
		stomach_capacity = maxf(STOMACH_BASE_CAPACITY, stomach_capacity - 0.01)

	# Plateau check per lift that was trained today.
	for id in lifts.keys():
		var L: Dictionary = lifts[id]
		var today_best: float = L["today_best_e1rm"]
		if today_best > 0.0:
			var hist: Array = L["history"]
			var prev_best := 0.0
			for v in hist:
				prev_best = maxf(prev_best, float(v))
			if today_best > prev_best + 0.5:
				L["sessions_since_pr"] = 0
			else:
				L["sessions_since_pr"] = int(L["sessions_since_pr"]) + 1
			hist.append(today_best)
			if hist.size() > 30:
				hist.pop_front()
			if int(L["sessions_since_pr"]) >= PLATEAU_SESSIONS:
				var hint := _plateau_hint(id)
				plateau_detected.emit(id, hint)
				report["notes"].append("plateau:%s" % id)
				L["sessions_since_pr"] = 0
		L["today_best_e1rm"] = 0.0
		L["staleness"] = maxf(0.0, float(L["staleness"]) - 0.01)

	# Energy and mood.
	energy = clampf(energy + hours * 12.0 * (0.6 + 0.4 * quality), 0.0, 100.0)
	if hours < 6.0:
		mood = maxf(0.0, mood - 8.0)
		report["notes"].append("short_sleep")
	else:
		# A good night pulls mood back toward a neutral 60 (moved by gym upgrades, steroid crash...).
		var neutral := 60.0 + mod("mood_add", 0.0)
		mood = clampf(mood + (neutral - mood) * 0.3 * quality + 2.0, 0.0, 100.0)

	stomach = maxf(0.0, stomach - DIGEST_PER_HOUR * hours)
	bloat = 0.0
	day += 1
	hour = WAKE_HOUR
	done_for_day = false
	bedtime_hour = -1.0
	passed_out = false
	_reset_daily_nutrition()
	clock_changed.emit(hour, hours_left_today())
	report["bodyweight_kg"] = bodyweight_kg()
	report["bodyweight_change_kg"] = bodyweight_kg() - bw
	report["grew"] = grew
	day_started.emit(day, report)
	body_changed.emit(get_body_snapshot())
	return report


func _plateau_hint(lift_id: String) -> String:
	var L: Dictionary = lifts[lift_id]
	if float(L["staleness"]) > 0.4:
		return "Same rep range for too long. Try a light deload week or switch rep ranges."
	if protein_today < protein_target() * 0.7:
		return "Not enough protein. More chicken. Always more chicken."
	if _lift_muscle_factor(lift_id) > 0.85:
		return "You are near your genetic ceiling on this lift. Gains are slow now."
	return "Your muscles are tired. More sleep, fewer sets, then try again."


# ============================================================================
# Read-outs
# ============================================================================

## Normalised values for the body/morph module. Stable keys:
##   muscle: {group: 0..1}   pump: {group: 0..1}   body_fat: 0..1 (5% -> 0, 40% -> 1)
##   body_fat_pct, bloat: 0..1, bodyweight_kg, chicken_total
func get_body_snapshot() -> Dictionary:
	var mm := {}
	var pp := {}
	for g in muscles.keys():
		mm[g] = float(muscles[g]["mass"])
		pp[g] = float(muscles[g]["pump"])
	return {
		"muscle": mm, "pump": pp,
		"body_fat": clampf((body_fat_pct - 5.0) / 35.0, 0.0, 1.0),
		"body_fat_pct": body_fat_pct,
		"bloat": bloat / 100.0,
		"bodyweight_kg": bodyweight_kg(),
		"chicken_total": chicken_total,
	}


func get_stats() -> Dictionary:
	var lift_log := {}
	for id in lifts.keys():
		var L: Dictionary = lifts[id]
		lift_log[id] = {
			"name": GSData.lift(id)["name"], "1rm": base_1rm(id), "1rm_now": current_1rm(id),
			"best_e1rm": L["best_e1rm"], "best_weight": L["best_weight"],
			"technique": L["technique"], "staleness": L["staleness"],
		}
	return {
		"day": day, "hour": hour, "clock": clock_text(), "hours_left": hours_left_today(),
		"done_for_day": done_for_day, "energy": energy, "mood": mood, "endurance": endurance,
		"bodyweight_kg": bodyweight_kg(), "body_fat_pct": body_fat_pct,
		"muscles": muscles.duplicate(true), "lifts": lift_log, "nutrition": get_nutrition(),
	}


# ============================================================================
# Save / load
# ============================================================================

func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"day": day, "hour": hour, "muscles": muscles.duplicate(true), "lifts": lifts.duplicate(true),
		"fat_kg": fat_kg, "body_fat_pct": body_fat_pct, "energy": energy, "mood": mood,
		"endurance": endurance, "diet_phase": diet_phase, "kcal_today": kcal_today,
		"protein_today": protein_today, "training_kcal_today": training_kcal_today,
		"stomach": stomach, "stomach_capacity": stomach_capacity, "bloat": bloat,
		"chicken_today": chicken_today, "chicken_total": chicken_total, "bulk_days": bulk_days,
		"flags_today": _flags_today.duplicate(),
		"done_for_day": done_for_day, "bedtime_hour": bedtime_hour,
		"passed_out": passed_out, "bed_quality": bed_quality,
	}


func from_dict(d: Dictionary) -> bool:
	if int(d.get("version", 0)) != SAVE_VERSION:
		push_warning("GymSim: save version mismatch")
		return false
	reset_new_character()
	day = int(d["day"])
	hour = float(d["hour"])
	# Merge so saves survive new muscles/lifts being added later.
	for g in d["muscles"].keys():
		if muscles.has(g):
			for k in d["muscles"][g].keys():
				muscles[g][k] = d["muscles"][g][k]
			for k in ["last_trained_day", "injury_days"]:
				muscles[g][k] = int(muscles[g][k])
	for id in d["lifts"].keys():
		if lifts.has(id):
			for k in d["lifts"][id].keys():
				lifts[id][k] = d["lifts"][id][k]
			lifts[id]["sessions_since_pr"] = int(lifts[id]["sessions_since_pr"])
			var rp: Dictionary = {}
			for wk in lifts[id]["rep_prs"].keys():
				rp[wk] = int(lifts[id]["rep_prs"][wk])
			lifts[id]["rep_prs"] = rp
	fat_kg = float(d["fat_kg"])
	body_fat_pct = float(d["body_fat_pct"])
	energy = float(d["energy"])
	mood = float(d["mood"])
	endurance = float(d["endurance"])
	diet_phase = str(d["diet_phase"])
	kcal_today = float(d["kcal_today"])
	protein_today = float(d["protein_today"])
	training_kcal_today = float(d["training_kcal_today"])
	stomach = float(d["stomach"])
	stomach_capacity = float(d["stomach_capacity"])
	bloat = float(d["bloat"])
	chicken_today = float(d["chicken_today"])
	chicken_total = float(d["chicken_total"])
	bulk_days = int(d["bulk_days"])
	_flags_today = d.get("flags_today", {}).duplicate()
	done_for_day = bool(d.get("done_for_day", false))
	bedtime_hour = float(d.get("bedtime_hour", -1.0))
	passed_out = bool(d.get("passed_out", false))
	bed_quality = float(d.get("bed_quality", 0.75))
	body_changed.emit(get_body_snapshot())
	return true


func save_to_file(path: String = DEFAULT_SAVE_PATH) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("GymSim: cannot write %s" % path)
		return false
	f.store_string(JSON.stringify(to_dict(), "\t", true, true))  # full precision: no drift on reload
	f.close()
	return true


func load_from_file(path: String = DEFAULT_SAVE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var txt := FileAccess.get_file_as_string(path)
	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GymSim: corrupt save %s" % path)
		return false
	return from_dict(parsed)
