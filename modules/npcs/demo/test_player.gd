extends CharacterBody3D
## Stand-in player for the demo only. The real player lives in other modules.
## WASD move, SPACE shove, Q drop a dumbbell (chaos), E re-rack nearby plates.

@export var speed := 4.0
@export var use_input := true

var _visual: MeshInstance3D


func _ready() -> void:
	add_to_group("player")
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.8
	col.shape = shape
	col.position.y = 0.9
	add_child(col)
	_visual = MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.35
	cap.height = 1.8
	_visual.mesh = cap
	_visual.position.y = 0.9
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.8, 1.0)
	_visual.material_override = m
	add_child(_visual)
	var nose := MeshInstance3D.new()
	var nb := BoxMesh.new()
	nb.size = Vector3(0.1, 0.1, 0.3)
	nose.mesh = nb
	nose.position = Vector3(0, 1.6, 0.35)
	add_child(nose)
	var l := Label3D.new()
	l.text = "YOU"
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = 2.1
	l.pixel_size = 0.006
	add_child(l)


func _physics_process(delta: float) -> void:
	var dir := Vector3.ZERO
	if use_input:
		if Input.is_physical_key_pressed(KEY_W): dir.z -= 1
		if Input.is_physical_key_pressed(KEY_S): dir.z += 1
		if Input.is_physical_key_pressed(KEY_A): dir.x -= 1
		if Input.is_physical_key_pressed(KEY_D): dir.x += 1
	if dir.length() > 0:
		dir = dir.normalized()
		rotation.y = atan2(dir.x, dir.z)
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - 9.8 * delta
	move_and_slide()


func _unhandled_input(event: InputEvent) -> void:
	if not use_input or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.physical_keycode:
		KEY_SPACE: shove()
		KEY_Q: drop_dumbbell()
		KEY_E: rerack()


func forward() -> Vector3:
	return global_transform.basis.z


## Push over any NPC right in front of you.
func shove() -> int:
	var hit := 0
	for n in get_tree().get_nodes_in_group("gym_npc"):
		var to: Vector3 = n.global_position - global_position
		to.y = 0
		if to.length() < 1.8 and to.normalized().dot(forward()) > 0.3:
			n.apply_hit(to.normalized() * 6.0, self)
			hit += 1
	return hit


## Drop a dumbbell 1.5 m ahead: knocks over whoever is right there, everyone else reacts.
func drop_dumbbell() -> void:
	var p := global_position + forward() * 1.5
	var db := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(0.6, 0.2, 0.2)
	db.mesh = m
	get_parent().add_child(db)
	db.global_position = p + Vector3(0, 0.1, 0)
	get_tree().create_timer(4.0).timeout.connect(db.queue_free)
	NpcEvents.report_chaos(p, 1.5, self)


func rerack() -> int:
	var total := 0
	for s in get_tree().get_nodes_in_group("gym_spot"):
		if s.global_position.distance_to(global_position) < 2.5:
			total += s.clear_plates()
	return total
