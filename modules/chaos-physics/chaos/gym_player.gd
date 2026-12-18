## ChaosPlayer — placeholder gym-goer: walks, carries and throws props, and
## turns into a ChaosRagdoll when something goes wrong.
##
## Public API (what the sim core / networking / body-morph threads use):
##   ragdoll(impulse, reason, faceplant_dir)  make them go limp
##   recover()                                stand back up now
##   pick_up(prop) / drop() / throw()         carrying
##   strength_kg                              set by the sim core (drives grip, lifts)
##   body_scale                               set by body-morph code (ragdoll_body matches)
##   move_input / want_jump                   drive a non-local player (AI, network)
##   input_locked                             true while a station controls them
##   get_focus_point()                        where a camera should look
class_name ChaosPlayer
extends CharacterBody3D

signal ragdolled(reason: StringName)
signal recovered
signal picked_up(prop: ChaosProp)
signal dropped(prop: ChaosProp)

@export var player_name: String = "Player"
## Reads keyboard/mouse if true. Dummies and remote players set this false.
@export var is_local: bool = true
@export var color: Color = Color(0.2, 0.6, 1.0)
## Roughly "how much can this person lift" in kg. The sim core owns this.
@export var strength_kg: float = 100.0
@export var run_speed: float = 6.0
@export var jump_velocity: float = 5.0
@export var body_scale: Vector3 = Vector3.ONE
## Node whose yaw makes movement camera-relative (the camera rig).
@export var camera_rig: Node3D

var is_ragdoll: bool = false
var ragdoll_body: ChaosRagdoll = null
var held: ChaosProp = null
var input_locked: bool = false
var move_input: Vector2 = Vector2.ZERO
var want_jump: bool = false

var _ragdoll_timer: float = 0.0
var _grace: float = 0.0
var _visual: Node3D
var _shape: CollisionShape3D
var _hurtbox: Area3D
var _hold_point: Node3D


func _ready() -> void:
	add_to_group(&"chaos_players")
	collision_layer = Chaos.LAYER_PLAYERS
	collision_mask = Chaos.LAYER_WORLD | Chaos.LAYER_PROPS | Chaos.LAYER_PLAYERS
	floor_snap_length = 0.2
	_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new(); cap.radius = 0.32; cap.height = 1.8
	_shape.shape = cap
	_shape.position = Vector3(0, 0.9, 0)
	add_child(_shape)
	_build_visual()
	_hurtbox = Area3D.new()
	_hurtbox.collision_layer = 0
	_hurtbox.collision_mask = Chaos.LAYER_PROPS
	var hcs := CollisionShape3D.new()
	var hcap := CapsuleShape3D.new(); hcap.radius = 0.45; hcap.height = 2.0
	hcs.shape = hcap
	hcs.position = Vector3(0, 0.95, 0)
	_hurtbox.add_child(hcs)
	add_child(_hurtbox)
	_hurtbox.body_entered.connect(_on_hurtbox_body_entered)
	_hold_point = Node3D.new()
	_hold_point.position = Vector3(0, 1.15, -0.75)
	add_child(_hold_point)


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.scale = body_scale
	add_child(_visual)
	var body := MeshInstance3D.new()
	var cm := CapsuleMesh.new(); cm.radius = 0.32; cm.height = 1.45
	body.mesh = cm
	body.position = Vector3(0, 0.75, 0)
	body.material_override = Chaos.toon(color)
	_visual.add_child(body)
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.2; sm.height = 0.4
	head.mesh = sm
	head.position = Vector3(0, 1.62, 0)
	head.material_override = Chaos.toon(Color(1.0, 0.78, 0.6))
	_visual.add_child(head)
	for x in [-0.08, 0.08]:   # googly eyes so you can tell which way is forward
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new(); em.radius = 0.055; em.height = 0.11
		eye.mesh = em
		eye.position = Vector3(x, 1.67, -0.18)
		eye.material_override = Chaos.toon(Color.WHITE)
		_visual.add_child(eye)
	var label := Label3D.new()
	label.text = player_name
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0, 2.1, 0)
	label.font_size = 48
	label.outline_size = 12
	add_child(label)


func get_focus_point() -> Vector3:
	if is_ragdoll and is_instance_valid(ragdoll_body):
		return ragdoll_body.center()
	return global_position + Vector3(0, 1.4, 0)


## Squash the placeholder body vertically (1 = normal). Used by lift stations.
func set_squash(f: float) -> void:
	_visual.scale = body_scale * Vector3(1.0 / sqrt(f), f, 1.0 / sqrt(f))


func forward() -> Vector3:
	return -global_basis.z


func _physics_process(delta: float) -> void:
	_grace = maxf(_grace - delta, 0.0)
	if is_ragdoll:
		_ragdoll_timer -= delta
		if is_instance_valid(ragdoll_body):
			var c := ragdoll_body.center()
			global_position = Vector3(c.x, c.y - 0.9, c.z)
			if (_ragdoll_timer <= 0.0 and ragdoll_body.speed() < 1.5) or _ragdoll_timer < -3.0:
				recover()
		else:
			recover()
		return

	if is_local and not input_locked:
		_read_input()

	if not is_on_floor():
		velocity += get_gravity() * delta
	elif want_jump and not input_locked:
		velocity.y = jump_velocity
	want_jump = false

	var mv := move_input if not input_locked else Vector2.ZERO
	var yaw := camera_rig.global_rotation.y if camera_rig else 0.0
	var dir := Vector3(mv.x, 0, mv.y).rotated(Vector3.UP, yaw)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var speed := run_speed
	if held:
		speed *= clampf(strength_kg / (strength_kg + held.mass * 1.5) * 1.6, 0.35, 1.0)
	var target := dir * speed
	var accel := 14.0 if is_on_floor() else 3.0
	velocity.x = move_toward(velocity.x, target.x, accel * speed * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * speed * delta)
	if dir.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 10.0 * delta)

	move_and_slide()
	_push_bodies()
	_update_held()


func _read_input() -> void:
	move_input = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
	if Input.is_action_just_pressed(&"jump"):
		want_jump = true
	if Input.is_action_just_pressed(&"interact"):
		if held:
			drop()
		else:
			var p := _nearest_prop(1.7)
			if p:
				pick_up(p)
	if Input.is_action_just_pressed(&"throw") and held:
		throw()
	if Input.is_action_just_pressed(&"flop"):
		ragdoll(forward() * 2.0, &"flop")
	if Input.is_action_just_pressed(&"lift"):
		for s in get_tree().get_nodes_in_group(&"chaos_lift_stations"):
			if s.global_position.distance_to(global_position) < 2.2 and s.try_start_lift(self):
				break


func _push_bodies() -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var b := c.get_collider()
		if b is RigidBody3D and b != held and not (b as RigidBody3D).freeze:
			var rb := b as RigidBody3D
			var push := -c.get_normal() * minf(velocity.length(), 6.0) * 0.6
			push.y = maxf(push.y, 0.0)
			rb.apply_impulse(push, c.get_position() - rb.global_position)


func _nearest_prop(radius: float) -> ChaosProp:
	var best: ChaosProp = null
	var best_d := radius
	for n in get_tree().get_nodes_in_group(&"chaos_props"):
		var p := n as ChaosProp
		if p == null or not p.can_carry or p.holder != null or p.freeze:
			continue
		var d := p.global_position.distance_to(_hold_point.global_position)
		if d < best_d:
			best_d = d
			best = p
	return best


# ---- carrying --------------------------------------------------------------

func pick_up(prop: ChaosProp) -> void:
	if held or is_ragdoll or prop == null:
		return
	held = prop
	add_collision_exception_with(prop)
	prop.add_collision_exception_with(self)
	prop.on_picked_up(self)
	picked_up.emit(prop)


func drop() -> ChaosProp:
	var p := held
	if p == null:
		return null
	held = null
	if is_instance_valid(p):
		remove_collision_exception_with(p)
		p.remove_collision_exception_with(self)
		p.on_dropped(self)
		dropped.emit(p)
	return p


func throw() -> void:
	var p := drop()
	if p:
		var power := clampf(strength_kg / p.mass, 0.2, 4.0) * 4.0 * Chaos.launch_mult()
		p.linear_velocity = velocity + (forward() + Vector3.UP * 0.35).normalized() * power
		p.angular_velocity = Vector3(Chaos.rng.randf_range(-6, 6), Chaos.rng.randf_range(-6, 6), 0)


func _update_held() -> void:
	if held == null:
		return
	if not is_instance_valid(held):
		held = null
		return
	var to := _hold_point.global_position - held.global_position
	if to.length() > 1.8:
		Chaos.gag.emit("%s lost their grip" % player_name)
		drop()
		return
	# Velocity-blend "spring": strong people hold steady, weak people wobble/sag.
	var grip := clampf(strength_kg / held.mass, 0.15, 3.0)
	var blend := clampf(0.3 * grip, 0.04, 0.45)
	var want := velocity + to * 12.0
	held.linear_velocity = held.linear_velocity.lerp(want, blend)
	# Rotate it to face the same way as the player (a bar goes across the body).
	var q := global_basis.get_rotation_quaternion() * held.global_basis.get_rotation_quaternion().inverse()
	if q.w < 0.0:
		q = -q
	var angle := 2.0 * acos(clampf(q.w, -1.0, 1.0))
	var axis := Vector3(q.x, q.y, q.z)
	axis = axis.normalized() if axis.length() > 0.0001 else Vector3.ZERO
	held.angular_velocity = held.angular_velocity.lerp(axis * angle * 8.0, blend)


# ---- ragdoll ---------------------------------------------------------------

## Go limp. `impulse` is a velocity-ish kick in m/s, `faceplant_dir` (optional)
## makes them topple head-first that way.
func ragdoll(impulse: Vector3 = Vector3.ZERO, reason: StringName = &"hit", faceplant_dir: Vector3 = Vector3.ZERO) -> void:
	if is_ragdoll:
		if is_instance_valid(ragdoll_body):
			ragdoll_body.shove(impulse)
		return
	if held:
		drop()
	is_ragdoll = true
	_ragdoll_timer = Chaos.ragdoll_time()
	ragdoll_body = ChaosRagdoll.new()
	ragdoll_body.name = "%s_Ragdoll" % player_name
	get_parent().add_child(ragdoll_body)
	ragdoll_body.build(global_transform, velocity, color, body_scale)
	ragdoll_body.shove(impulse, faceplant_dir)
	_visual.visible = false
	_shape.set_deferred(&"disabled", true)
	_hurtbox.set_deferred(&"monitoring", false)
	velocity = Vector3.ZERO
	ragdolled.emit(reason)
	Chaos.player_ragdolled.emit(self, reason)


func recover() -> void:
	if not is_ragdoll:
		return
	if is_instance_valid(ragdoll_body):
		var c := ragdoll_body.center()
		global_position = Vector3(c.x, c.y + 0.05, c.z)
		ragdoll_body.queue_free()
	ragdoll_body = null
	is_ragdoll = false
	_grace = 0.8
	velocity = Vector3.ZERO
	_visual.visible = true
	_shape.set_deferred(&"disabled", false)
	_hurtbox.set_deferred(&"monitoring", true)
	recovered.emit()
	Chaos.player_recovered.emit(self)


func _on_hurtbox_body_entered(body: Node3D) -> void:
	var prop := body as ChaosProp
	if prop == null or prop == held or is_ragdoll or _grace > 0.0 or prop.freeze:
		return
	if prop.holder == self:
		return
	var m := prop.momentum_against(velocity)
	if m < Chaos.knockdown_momentum():
		return
	var v := prop.prev_velocity if prop.prev_velocity.length() > prop.linear_velocity.length() else prop.linear_velocity
	ragdoll(v * 0.6 * Chaos.launch_mult() + Vector3.UP * 2.0, &"hit")
	Chaos.prop_knocked.emit(prop, self)
	var who := ""
	if prop.last_touched_by and prop.last_touched_by != self and "player_name" in prop.last_touched_by:
		who = " (thanks, %s)" % prop.last_touched_by.player_name
	Chaos.gag.emit("%s got flattened by a %d kg %s%s" % [player_name, int(prop.mass), _prop_word(prop), who])


func _prop_word(p: ChaosProp) -> String:
	if p is ChaosPlate: return "plate"
	if p is ChaosBarbell: return "barbell"
	return String(p.name).to_lower()
