extends "res://modules/npcs/npcs/gym_npc.gd"
## The Squat Rack Curler: takes the only squat rack to do bicep curls and
## defends it from anyone who comes close.

var _curl_timer := 0.0
var _session := 20.0


func _init() -> void:
	archetype_id = "squat_rack_curler"
	display_name = "Rack Curler"
	favorite_spots = PackedStringArray(["squat_rack"])
	shirt_color = Color(0.95, 0.95, 0.95)


func _activity_start() -> void:
	_curl_timer = 0.6
	_session = rng.randf_range(18.0, 28.0)


func _activity_tick(delta: float) -> bool:
	_curl_timer -= delta
	if _curl_timer <= 0.0:
		_curl_timer = rng.randf_range(1.0, 1.6)
		pulse(0.2)
		bark("curl")
	var intruder := nearest_in_group("player", 1.8)
	if intruder:
		face_point(intruder.global_position)
		bark("defend_rack", _bark_cooldown_left < 1.0)
	return state_time > _session
