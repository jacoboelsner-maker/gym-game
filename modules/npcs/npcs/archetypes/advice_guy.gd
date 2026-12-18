extends "res://modules/npcs/npcs/gym_npc.gd"
## Unsolicited Advice Guy: finds the nearest player (or anyone mid-workout)
## and follows them around dispensing terrible tips.

var _victim: Node3D = null
var _tips_left := 0
var _tip_timer := 0.0
var _next_hunt_at := 0.0


func _init() -> void:
	archetype_id = "advice_guy"
	display_name = "Advice Guy"
	shirt_color = Color(0.2, 0.3, 0.9)
	walk_speed = 2.4
	bark_cooldown = 1.0


func _choose_next_thing() -> void:
	if age < _next_hunt_at:
		wander()
		return
	_victim = nearest_in_group("player", 25.0)
	if _victim == null:
		_victim = nearest_in_group("gym_npc", 25.0)
	if _victim == null:
		wander()
		return
	_tips_left = rng.randi_range(3, 5)
	_tip_timer = 0.5
	change_state(State.ACTIVITY)
	bark("approach", true)


func _activity_tick(delta: float) -> bool:
	if not is_instance_valid(_victim):
		return true
	var to := _victim.global_position - global_position
	to.y = 0
	face_dir(to)
	if to.length() > 1.6:
		# Follow the victim while talking.
		activity_move = to.normalized() * walk_speed
		return state_time > 25.0
	_tip_timer -= delta
	if _tip_timer <= 0.0:
		_tip_timer = rng.randf_range(2.5, 3.5)
		_tips_left -= 1
		if _tips_left < 0:
			bark("sign_off", true)
			return true
		bark("advice", true)
	return false


func _finish_activity() -> void:
	# Go bother someone else in a while.
	_next_hunt_at = age + rng.randf_range(8.0, 14.0)
	_go_idle(0.5)
