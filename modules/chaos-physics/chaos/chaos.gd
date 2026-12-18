## Chaos — the single autoload of the chaos-physics module.
## Owns the global "chaos slider" (0 = calm, 1 = maximum nonsense) and the
## event bus every other system (sim core, HUD, networking, audio) listens to.
##
## Networking note: gameplay chaos (ragdolls, plate strips, launches) should be
## decided on the HOST only. Every function that makes such a decision lives on a
## node and is plain-callable, so the networking layer can wrap it in an RPC.
extends Node

signal chaos_changed(level: float)
## A player went limp. reason: &"faceplant", &"treadmill", &"hit", &"flop".
signal player_ragdolled(player: Node, reason: StringName)
signal player_recovered(player: Node)
## A prop hit a player hard enough to knock them down.
signal prop_knocked(prop: Node, victim: Node)
## Plates flew off a bar.
signal plates_stripped(barbell: Node, count: int)
signal lift_started(player: Node, weight_kg: float)
signal lift_finished(player: Node, success: bool, weight_kg: float)
signal relay_finished(results: Array)
## Human-readable gag line for a kill-feed style log.
signal gag(text: String)

const LAYER_WORLD := 1
const LAYER_PLAYERS := 2
const LAYER_PROPS := 4
const LAYER_RAGDOLLS := 8

## 0..1. Set from the chaos slider (HUD) or from lobby settings.
var level: float = 0.5:
	set(v):
		level = clampf(v, 0.0, 1.0)
		chaos_changed.emit(level)

## Host-side RNG. Seed it from the lobby so replays are reproducible.
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	_ensure_input_actions()


## Linear blend between the calm value and the wild value at the current level.
func mix(calm: float, wild: float) -> float:
	return lerpf(calm, wild, level)


## True with a probability that blends from calm to wild.
func roll(calm_chance: float, wild_chance: float) -> bool:
	return rng.randf() < mix(calm_chance, wild_chance)


# ---- Tuning knobs, all driven by the slider. Tweak numbers here. ----------

## Multiplier on treadmill launches, throws and failed-lift flings.
func launch_mult() -> float:
	return mix(0.35, 2.6)

## Momentum (kg * m/s) a prop needs to knock a player down.
func knockdown_momentum() -> float:
	return mix(220.0, 22.0)

## Chance that plates fly off when a bar hits the floor hard.
func strip_chance() -> float:
	return mix(0.1, 1.0)

## How bouncy plates and props are.
func bounce() -> float:
	return mix(0.05, 0.75)

## How hard the balance meter wobbles during a lift.
func lift_wobble() -> float:
	return mix(0.5, 1.8)

## Seconds a ragdolled player stays down.
func ragdoll_time() -> float:
	return mix(1.6, 3.5)

## Treadmill top speed in m/s (a player runs at ~6).
func treadmill_max_speed() -> float:
	return mix(9.0, 26.0)


func _ensure_input_actions() -> void:
	var keys := {
		&"move_forward": [KEY_W], &"move_back": [KEY_S],
		&"move_left": [KEY_A], &"move_right": [KEY_D],
		&"jump": [KEY_SPACE], &"interact": [KEY_E], &"lift": [KEY_F],
		&"flop": [KEY_R], &"treadmill_up": [KEY_UP], &"treadmill_down": [KEY_DOWN],
		&"plate_rain": [KEY_G], &"reset_room": [KEY_BACKSPACE],
		&"chaos_up": [KEY_EQUAL], &"chaos_down": [KEY_MINUS],
		&"release_mouse": [KEY_ESCAPE],
	}
	for action in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	if not InputMap.has_action(&"throw"):
		InputMap.add_action(&"throw")
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event(&"throw", mb)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"chaos_up"):
		level += 0.1
	elif event.is_action_pressed(&"chaos_down"):
		level -= 0.1


## Shared helper: quick bright cartoon material for placeholder shapes.
static func toon(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.85
	m.rim_enabled = true
	m.rim = 0.3
	return m
