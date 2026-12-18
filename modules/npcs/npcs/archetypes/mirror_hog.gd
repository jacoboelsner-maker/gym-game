extends "res://modules/npcs/npcs/gym_npc.gd"
## The Mirror Hog: camps the mirror for ages, flexes nonstop, and loses it
## when anyone walks between him and his reflection.

var _flex_timer := 0.0
var _session := 20.0


func _init() -> void:
	archetype_id = "mirror_hog"
	display_name = "Mirror Hog"
	favorite_spots = PackedStringArray(["mirror"])
	shirt_color = Color(1.0, 0.45, 0.7)
	bulk = 1.3
	temper = 1.5


var _was_blocked := false


func _activity_start() -> void:
	_was_blocked = false
	_flex_timer = 0.5
	_session = rng.randf_range(18.0, 30.0)


func _activity_tick(delta: float) -> bool:
	_flex_timer -= delta
	if _flex_timer <= 0.0:
		_flex_timer = rng.randf_range(1.2, 2.2)
		pulse(0.35)
		bark("flex")
	var blockers := bodies_near_segment(global_position, current_spot.global_position, 0.7)
	if blockers.is_empty():
		_was_blocked = false
	else:
		var who: Node3D = blockers[0]
		annoy(delta * 1.5, who)
		bark("blocked", not _was_blocked or _bark_cooldown_left < 1.0)
		_was_blocked = true
		if annoyance >= anger_threshold:
			get_angry_at(who)
			return false
	if state_time > _session:
		bark("leave", true)
		return true
	return false
