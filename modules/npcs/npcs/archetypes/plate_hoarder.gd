extends "res://modules/npcs/npcs/gym_npc.gd"
## The Guy Who Never Re-Racks: loads every plate in the gym, does half a rep,
## and walks off leaving the plates on the spot. Other NPCs complain when they
## find the mess. Players can call spot.clear_plates() to tidy up.

var plates_abandoned := 0
var _phase := 0  # 0 load, 1 "lift", 2 done
var _timer := 0.0
var _to_load := 0


func _init() -> void:
	archetype_id = "plate_hoarder"
	display_name = "Never Re-Racks"
	favorite_spots = PackedStringArray(["squat_rack", "bench"])
	shirt_color = Color(0.9, 0.8, 0.2)
	bark_cooldown = 1.0


func _activity_start() -> void:
	_phase = 0
	_timer = 0.8
	_to_load = rng.randi_range(4, 6)


func _activity_tick(delta: float) -> bool:
	_timer -= delta
	if _timer > 0.0:
		return false
	match _phase:
		0:
			current_spot.add_loose_plate()
			plates_abandoned += 1
			bark("loading", true)
			pulse(0.15)
			_to_load -= 1
			_timer = 0.9
			if _to_load <= 0:
				_phase = 1
				_timer = 1.0
		1:
			bob(0.4)
			bark("rep", true)
			_phase = 2
			_timer = 2.0
		2:
			bark("leaving", true)
			return true
	return false
