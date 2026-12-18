extends "res://modules/npcs/npcs/gym_npc.gd"
## The Grunter: every rep is louder than the last. Annoys everyone nearby
## through NpcEvents.noise_made (the sound module can listen to that too).

var _rep_timer := 0.0
var _reps_left := 0
var _sets_left := 0
var _resting := 0.0


func _init() -> void:
	archetype_id = "grunter"
	display_name = "The Grunter"
	favorite_spots = PackedStringArray(["bench", "squat_rack"])
	shirt_color = Color(0.2, 0.6, 0.2)
	bulk = 1.4
	bark_cooldown = 0.4


func _activity_start() -> void:
	_sets_left = 3
	_start_set()


func _start_set() -> void:
	_reps_left = rng.randi_range(6, 10)
	_rep_timer = 0.8
	reset_ordered("grunt")


func _activity_tick(delta: float) -> bool:
	if _resting > 0.0:
		_resting -= delta
		if _resting <= 0.0:
			_start_set()
		return false
	_rep_timer -= delta
	if _rep_timer <= 0.0:
		_rep_timer = rng.randf_range(0.9, 1.4)
		_reps_left -= 1
		bob(0.3)
		bark("grunt", true)
		var loud := 1.0 + float(_ordered_index.get("grunt", 0)) * 0.35
		NpcEvents.report_noise(global_position, loud, self)
		if _reps_left <= 0:
			_sets_left -= 1
			if _sets_left <= 0:
				return true
			_resting = rng.randf_range(3.0, 5.0)
			bark("rest", true)
	return false
