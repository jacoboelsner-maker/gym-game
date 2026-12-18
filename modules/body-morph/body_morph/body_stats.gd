## Body stats that drive the cartoon body shape. Every value is 0..1.
## 0 = untrained / no fat, 1 = cartoon maximum. The sim core owns the real numbers
## and pushes them here; this resource only describes the look.
class_name CartoonBodyStats
extends Resource

## Names of every stat, in UI order. "fat" first, then muscle groups.
## "core" is the abs: they only show through when fat is low.
const NAMES: Array[String] = [
	"fat", "chest", "shoulders", "back", "arms", "forearms",
	"core", "glutes", "quads", "calves", "neck",
]

## Preset bodies, handy for testing, NPCs and character creation.
const PRESETS := {
	"skinny": {"fat": 0.02, "chest": 0.0, "shoulders": 0.0, "back": 0.0, "arms": 0.0, "forearms": 0.0, "core": 0.1, "glutes": 0.0, "quads": 0.0, "calves": 0.0, "neck": 0.0},
	"average": {"fat": 0.3, "chest": 0.25, "shoulders": 0.25, "back": 0.25, "arms": 0.25, "forearms": 0.25, "core": 0.2, "glutes": 0.3, "quads": 0.3, "calves": 0.3, "neck": 0.2},
	"dad_bod": {"fat": 0.9, "chest": 0.2, "shoulders": 0.2, "back": 0.2, "arms": 0.25, "forearms": 0.35, "core": 0.0, "glutes": 0.2, "quads": 0.3, "calves": 0.3, "neck": 0.2},
	"gym_bro": {"fat": 0.12, "chest": 0.95, "shoulders": 0.85, "back": 0.6, "arms": 1.0, "forearms": 0.6, "core": 0.7, "glutes": 0.1, "quads": 0.05, "calves": 0.0, "neck": 0.5},
	"bodybuilder": {"fat": 0.03, "chest": 1.0, "shoulders": 1.0, "back": 1.0, "arms": 1.0, "forearms": 0.9, "core": 1.0, "glutes": 0.8, "quads": 1.0, "calves": 0.9, "neck": 0.8},
	"strongman": {"fat": 0.75, "chest": 0.85, "shoulders": 0.9, "back": 1.0, "arms": 0.8, "forearms": 1.0, "core": 0.2, "glutes": 0.9, "quads": 0.95, "calves": 0.8, "neck": 1.0},
}

@export_range(0.0, 1.0) var fat: float = 0.3:
	set(v): fat = clampf(v, 0.0, 1.0); emit_changed()
@export_range(0.0, 1.0) var chest: float = 0.25:
	set(v): chest = clampf(v, 0.0, 1.0); emit_changed()
@export_range(0.0, 1.0) var shoulders: float = 0.25:
	set(v): shoulders = clampf(v, 0.0, 1.0); emit_changed()
@export_range(0.0, 1.0) var back: float = 0.25:
	set(v): back = clampf(v, 0.0, 1.0); emit_changed()
@export_range(0.0, 1.0) var arms: float = 0.25:
	set(v): arms = clampf(v, 0.0, 1.0); emit_changed()
@export_range(0.0, 1.0) var forearms: float = 0.25:
	set(v): forearms = clampf(v, 0.0, 1.0); emit_changed()
@export_range(0.0, 1.0) var core: float = 0.2:
	set(v): core = clampf(v, 0.0, 1.0); emit_changed()
@export_range(0.0, 1.0) var glutes: float = 0.3:
	set(v): glutes = clampf(v, 0.0, 1.0); emit_changed()
@export_range(0.0, 1.0) var quads: float = 0.3:
	set(v): quads = clampf(v, 0.0, 1.0); emit_changed()
@export_range(0.0, 1.0) var calves: float = 0.3:
	set(v): calves = clampf(v, 0.0, 1.0); emit_changed()
@export_range(0.0, 1.0) var neck: float = 0.2:
	set(v): neck = clampf(v, 0.0, 1.0); emit_changed()


func get_stat(stat: String) -> float:
	return float(get(stat))


func set_stat(stat: String, value: float) -> void:
	assert(stat in NAMES, "Unknown body stat: " + stat)
	set(stat, value)


## Adds to a stat (negative to shrink). Returns the new value.
func add_stat(stat: String, amount: float) -> float:
	set_stat(stat, get_stat(stat) + amount)
	return get_stat(stat)


## Plain dictionary, small enough to send over the network (11 floats).
func to_dict() -> Dictionary:
	var d := {}
	for n in NAMES:
		d[n] = get_stat(n)
	return d


func from_dict(d: Dictionary) -> void:
	for n in NAMES:
		if d.has(n):
			set(n, float(d[n]))


static func from_preset(preset_name: String) -> CartoonBodyStats:
	var s := CartoonBodyStats.new()
	s.from_dict(PRESETS.get(preset_name, PRESETS["average"]))
	return s
