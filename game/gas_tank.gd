class_name GasTank
extends RefCounted
## THE GAS TANK: plain-words feedback for energy and tired muscles.
##
##   - Every set burns energy (more for heavy, long sets). Food refills it.
##   - Below 25 energy you're "on fumes": sets only count 60-100%.
##   - A muscle you've hammered all day is "cooked": sets on it barely grow
##     anything (junk sets). Train something fresh, or eat and come back.
##
## The numbers live in GymSim (ENERGY_* and FATIGUE_* constants). This file only
## turns them into the short lines the player reads.

const STATE_TEXT := {"fresh": "FRESH", "tired": "TIRED", "cooked": "COOKED"}
const STATE_COLOR := {"fresh": Color("7cff4f"), "tired": Color("ffd23f"), "cooked": Color("ff6b6b")}

const JUNK_LINES := [
	"JUNK SET: your %s is cooked. That set barely counted. Train something else.",
	"Your %s has left the chat. Junk set. Hit a fresh muscle.",
	"Your %s is fully cooked, medium-well. More sets here grow nothing today.",
]
const FUMES_LINES := [
	"Running on fumes. Sets count less until you EAT something.",
	"Low gas. Your muscles are filing for overtime. Go to the fridge.",
	"Fumes mode: you lift like a phone on 3%. Eat!",
]


## Short tag for the station prompt, like "CHEST FRESH  -9 ENERGY".
## (Low energy gets its own line after the set; the prompt bar is short on room.)
static func station_tag(sim: GymSim, lift_id: String, weight_kg: float) -> String:
	var prime := sim._prime_mover(lift_id)
	var st := sim.muscle_state(prime)
	var cost := roundi(sim.set_energy_estimate(lift_id, weight_kg))
	return "%s %s  -%d ENERGY" % [prime.to_upper(), STATE_TEXT[st], cost]


## Lines to show after a set (0-2 of them), as [{text, color}].
static func after_set(sim: GymSim, summary: Dictionary) -> Array:
	var out: Array = []
	if int(summary.get("reps", 0)) <= 0:
		return out
	if str(summary.get("prime_state", "")) == "cooked":
		out.append({text = JUNK_LINES.pick_random() % str(summary.get("prime", "muscle")), color = STATE_COLOR.cooked})
	elif str(summary.get("prime_state", "")) == "tired":
		out.append({text = "Your %s is getting tired. One or two more sets, then switch." % str(summary.get("prime", "muscle")), color = STATE_COLOR.tired})
	if bool(summary.get("on_fumes", false)):
		out.append({text = FUMES_LINES.pick_random(), color = Color("ff8a1f")})
	return out


## Line after eating: how much gas the food gave back (empty if none).
static func after_meal(energy_before: float, energy_after: float) -> String:
	var got := roundi(energy_after - energy_before)
	return ", +%d energy" % got if got > 0 else ""
