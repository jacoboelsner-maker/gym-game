extends "res://modules/npcs/npcs/gym_npc.gd"
## The Gym Influencer: sets a phone up on the floor, films himself barely
## working out, and screams at anyone who walks through the shot.

var _phone: MeshInstance3D = null
var _film_timer := 0.0
var _session := 20.0


func _init() -> void:
	archetype_id = "influencer"
	display_name = "Gym Influencer"
	favorite_spots = PackedStringArray(["phone_spot", "open_floor"])
	shirt_color = Color(0.1, 0.1, 0.1)
	temper = 2.0


var _was_blocked := false


func _activity_start() -> void:
	_was_blocked = false
	_film_timer = 1.0
	_session = rng.randf_range(18.0, 26.0)
	_phone = MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(0.1, 0.18, 0.02)
	_phone.mesh = m
	_phone.material_override = _mat(Color(0.05, 0.05, 0.05))
	get_parent().add_child(_phone)
	_phone.global_position = phone_position()


## Where the phone sits: 2.5 m in front of the influencer.
func phone_position() -> Vector3:
	return global_position + global_transform.basis.z * 2.5 + Vector3(0, 0.5, 0)


func _activity_tick(delta: float) -> bool:
	_film_timer -= delta
	if _film_timer <= 0.0:
		_film_timer = rng.randf_range(2.0, 3.5)
		pulse(0.1)
		bark("filming")
	if _phone:
		var in_shot := bodies_near_segment(global_position, _phone.global_position, 0.6)
		if in_shot.is_empty():
			_was_blocked = false
		else:
			var who: Node3D = in_shot[0]
			annoy(delta * 1.2, who)
			bark("in_my_shot", not _was_blocked or _bark_cooldown_left < 1.0)
			_was_blocked = true
			if annoyance >= anger_threshold:
				get_angry_at(who)
				return false
	if state_time > _session:
		bark("wrap", true)
		return true
	return false


func _activity_end() -> void:
	if _phone and is_instance_valid(_phone):
		_phone.queue_free()
	_phone = null
