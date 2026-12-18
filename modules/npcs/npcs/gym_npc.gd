extends CharacterBody3D
## Base gym NPC: a placeholder capsule with a small state machine, text barks
## and slapstick reactions. Each caricature (mirror hog, grunter...) extends
## this and overrides the _activity_* hooks.
##
## Public API other modules can use:
##   apply_hit(impulse, by)      knock this NPC over (physics chaos, player shove)
##   NpcEvents.report_chaos(...) knock over / startle everyone near a point
##   NpcEvents.report_noise(...) annoy everyone near a point
##   bark(kind)                  make the NPC say a line of that kind

const Barks = preload("res://modules/npcs/npcs/barks.gd")

enum State { IDLE, WALKING, ACTIVITY, KNOCKED_DOWN, GETTING_UP, ANGRY }

@export var archetype_id := "generic"
@export var display_name := "Gym Regular"
@export var body_color := Color(0.85, 0.65, 0.5)
@export var shirt_color := Color(0.5, 0.5, 0.5)
## Bigger = wider capsule. Placeholder stand-in for the body-morph module.
@export var bulk := 1.0
@export var walk_speed := 2.0
## Spot types this NPC likes, in order of preference.
@export var favorite_spots: PackedStringArray = []
## Seconds between barks (forced barks ignore this).
@export var bark_cooldown := 2.5
## How fast this NPC gets mad. 1 = normal.
@export var temper := 1.0
## Annoyance level at which the NPC goes after whoever bugged it.
@export var anger_threshold := 3.0
## 0 = random each run. Set for reproducible behavior (tests, networking).
@export var rng_seed := 0

var state: State = State.IDLE
var state_time := 0.0
var current_spot: Node3D = null
var annoyance := 0.0
var knockdowns := 0
var rng := RandomNumberGenerator.new()
var last_bark := ""
var states_visited := {}
## Seconds since spawn.
var age := 0.0
## Set this inside _activity_tick to move while doing an activity.
var activity_move := Vector3.ZERO

var _visual: Node3D
var _bark_label: Label3D
var _bark_show_left := 0.0
var _bark_cooldown_left := 0.0
var _ordered_index := {}
var _idle_wait := 1.0
var _walk_target := Vector3.ZERO
var _has_walk_target := false
var _walk_spot: Node3D = null
var _fall_axis := Vector3.RIGHT
var _fall_amount := 0.0
var _down_left := 0.0
var _knock_velocity := Vector3.ZERO
var _anger_target: Node3D = null
var _last_bully: Node3D = null
var _pulse := 0.0
var _bob := 0.0


func _ready() -> void:
	add_to_group("gym_npc")
	if rng_seed != 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	_build_body()
	NpcEvents.chaos_happened.connect(_on_chaos)
	NpcEvents.noise_made.connect(_on_noise)
	_idle_wait = rng.randf_range(0.2, 1.5)
	states_visited[state_name()] = true


func state_name(s: int = -1) -> String:
	return State.keys()[state if s == -1 else s]


# ---------------------------------------------------------------- state machine

func change_state(new_state: State) -> void:
	if new_state == state:
		return
	var old := state
	_exit_state(old)
	state = new_state
	state_time = 0.0
	states_visited[state_name()] = true
	NpcEvents.npc_state_changed.emit(self, state_name(old), state_name())


func _exit_state(s: State) -> void:
	if s == State.ACTIVITY:
		_activity_end()


func _physics_process(delta: float) -> void:
	state_time += delta
	age += delta
	_bark_cooldown_left -= delta
	_update_bark_label(delta)
	annoyance = maxf(0.0, annoyance - delta * 0.15)

	var move := Vector3.ZERO
	match state:
		State.IDLE:
			_idle_wait -= delta
			if _idle_wait <= 0.0:
				_choose_next_thing()
		State.WALKING:
			move = _tick_walk()
		State.ACTIVITY:
			activity_move = Vector3.ZERO
			if _activity_tick(delta):
				_finish_activity()
			move = activity_move
		State.KNOCKED_DOWN:
			_tick_knocked_down(delta)
		State.GETTING_UP:
			_fall_amount = move_toward(_fall_amount, 0.0, delta * 2.5)
			if _fall_amount <= 0.0:
				_on_got_up()
		State.ANGRY:
			move = _tick_angry()

	if state == State.KNOCKED_DOWN:
		velocity.x = _knock_velocity.x
		velocity.z = _knock_velocity.z
	else:
		velocity.x = move.x
		velocity.z = move.z
	if is_on_floor():
		velocity.y = maxf(velocity.y, 0.0)
	else:
		velocity.y -= 9.8 * delta
	move_and_slide()
	_animate(delta, move)


# ---------------------------------------------------------------- choosing what to do

## Default brain: go to a free favorite spot, wait if all are taken, else wander.
## Override for NPCs that do something else (the advice guy hunts players).
func _choose_next_thing() -> void:
	var spot := find_free_spot()
	if spot:
		spot.claim(self)
		walk_to(spot.stand_point(), spot)
		return
	var taken := find_spot_any()
	if taken:
		var away: Vector3 = (global_position - taken.global_position)
		away.y = 0
		walk_to(taken.stand_point() + away.normalized() * 1.5)
		bark("waiting")
		_idle_wait = rng.randf_range(2.0, 4.0)
		return
	wander()


func find_free_spot() -> Node3D:
	for t in favorite_spots:
		var options: Array = []
		for s in get_tree().get_nodes_in_group("gym_spot"):
			if s.spot_type == t and s.is_free_for(self):
				options.append(s)
		if not options.is_empty():
			return options[rng.randi() % options.size()]
	return null


func find_spot_any() -> Node3D:
	for s in get_tree().get_nodes_in_group("gym_spot"):
		if s.spot_type in favorite_spots:
			return s
	return null


func wander() -> void:
	var p := global_position + Vector3(rng.randf_range(-4, 4), 0, rng.randf_range(-4, 4))
	walk_to(p)
	if rng.randf() < 0.3:
		bark("idle")


func walk_to(point: Vector3, spot: Node3D = null) -> void:
	_walk_target = point
	_has_walk_target = true
	_walk_spot = spot
	change_state(State.WALKING)


func _tick_walk() -> Vector3:
	var to := _walk_target - global_position
	to.y = 0
	if to.length() < 0.35 or state_time > 15.0:
		_has_walk_target = false
		if _walk_spot and is_instance_valid(_walk_spot):
			_arrive_at(_walk_spot)
		else:
			_go_idle(rng.randf_range(0.5, 2.0))
		return Vector3.ZERO
	face_dir(to)
	return to.normalized() * walk_speed


func _arrive_at(spot: Node3D) -> void:
	current_spot = spot
	_walk_spot = null
	face_point(spot.global_position)
	if spot.loose_plates > 0 and archetype_id != "plate_hoarder":
		bark("found_mess", true)
		annoy(1.0)
	else:
		bark("arrive")
	change_state(State.ACTIVITY)
	_activity_start()


func _finish_activity() -> void:
	_go_idle(rng.randf_range(1.0, 3.0))


func _go_idle(wait: float) -> void:
	_idle_wait = wait
	change_state(State.IDLE)
	_release_spot()


func _release_spot() -> void:
	if current_spot and is_instance_valid(current_spot):
		current_spot.release(self)
	if _walk_spot and is_instance_valid(_walk_spot):
		_walk_spot.release(self)
	current_spot = null
	_walk_spot = null


# ---------------------------------------------------------------- activity hooks (override)

func _activity_start() -> void:
	pass


## Return true when the activity is done.
func _activity_tick(_delta: float) -> bool:
	return state_time > 8.0


func _activity_end() -> void:
	pass


# ---------------------------------------------------------------- barks

## Say a line of the given kind. Returns the line, or "" if on cooldown / no lines.
func bark(kind: String, force := false) -> String:
	if not force and _bark_cooldown_left > 0.0:
		return ""
	var lines := Barks.lines_for(archetype_id, kind)
	if lines.is_empty():
		return ""
	var text: String
	if kind in Barks.ORDERED:
		var i: int = _ordered_index.get(kind, 0)
		text = lines[mini(i, lines.size() - 1)]
		_ordered_index[kind] = i + 1
	else:
		text = lines[rng.randi() % lines.size()]
	last_bark = text
	_bark_cooldown_left = bark_cooldown
	_bark_show_left = 2.5
	if _bark_label:
		_bark_label.text = text
		_bark_label.modulate.a = 1.0
	NpcEvents.npc_barked.emit(self, text, kind)
	return text


func reset_ordered(kind: String) -> void:
	_ordered_index[kind] = 0


func _update_bark_label(delta: float) -> void:
	if not _bark_label:
		return
	_bark_show_left -= delta
	_bark_label.modulate.a = clampf(_bark_show_left / 0.5, 0.0, 1.0)


# ---------------------------------------------------------------- chaos and reactions

## Knock this NPC over. impulse is a world-space push (direction * strength).
func apply_hit(impulse: Vector3, by: Node3D = null) -> void:
	var flat := Vector3(impulse.x, 0, impulse.z)
	if state == State.KNOCKED_DOWN:
		_knock_velocity += flat
		return
	if by:
		_last_bully = by
	knockdowns += 1
	annoy(1.5 if knockdowns == 1 else 2.5)
	var dir := flat.normalized() if flat.length() > 0.01 else Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
	var local_dir := global_transform.basis.inverse() * dir
	_fall_axis = Vector3.UP.cross(local_dir).normalized()
	_knock_velocity = flat.limit_length(8.0)
	_down_left = 2.0 + minf(flat.length() * 0.3, 2.0)
	change_state(State.KNOCKED_DOWN)
	_release_spot()
	bark("hit_again" if knockdowns > 2 and annoyance > anger_threshold else "knocked_down", true)
	NpcEvents.npc_knocked_down.emit(self, by)


func is_down() -> bool:
	return state == State.KNOCKED_DOWN or state == State.GETTING_UP


func annoy(amount: float, by: Node3D = null) -> void:
	annoyance += amount * temper
	if by:
		_last_bully = by


func _tick_knocked_down(delta: float) -> void:
	_fall_amount = move_toward(_fall_amount, 1.0, delta * 6.0)
	_knock_velocity = _knock_velocity.move_toward(Vector3.ZERO, delta * 6.0)
	_down_left -= delta
	if _down_left <= 0.0:
		change_state(State.GETTING_UP)


func _on_got_up() -> void:
	NpcEvents.npc_got_up.emit(self)
	if annoyance >= anger_threshold and _last_bully and is_instance_valid(_last_bully):
		get_angry_at(_last_bully)
	else:
		bark("got_up", true)
		_go_idle(rng.randf_range(0.5, 1.5))


func get_angry_at(target: Node3D) -> void:
	_anger_target = target
	change_state(State.ANGRY)
	_release_spot()
	bark("angry", true)


func _tick_angry() -> Vector3:
	if state_time > 5.0 or not is_instance_valid(_anger_target):
		annoyance = 0.0
		bark("cool_off", true)
		_go_idle(1.0)
		return Vector3.ZERO
	var to := _anger_target.global_position - global_position
	to.y = 0
	face_dir(to)
	if to.length() < 1.3:
		bark("angry")
		return Vector3.ZERO
	return to.normalized() * walk_speed * 1.6


func _on_chaos(pos: Vector3, strength: float, source: Node) -> void:
	if source == self or not is_inside_tree():
		return
	var d := global_position.distance_to(pos)
	if d < 1.0 + strength:
		var away := global_position - pos
		away.y = 0
		apply_hit(away.normalized() * strength * 5.0, source as Node3D)
	elif d < 4.0 + strength * 4.0 and not is_down():
		annoy(0.3)
		if rng.randf() < 0.6:
			bark("witness")
		_on_witness(pos, source)


## Override for archetype-specific reactions to nearby chaos.
func _on_witness(_pos: Vector3, _source: Node) -> void:
	pass


func _on_noise(pos: Vector3, loudness: float, source: Node) -> void:
	if source == self or is_down():
		return
	if global_position.distance_to(pos) < loudness * 4.0:
		annoy(0.15 * loudness, source as Node3D)
		if rng.randf() < 0.15:
			bark("annoyed_by_noise")


# ---------------------------------------------------------------- helpers

func face_dir(dir: Vector3) -> void:
	if Vector3(dir.x, 0, dir.z).length() > 0.01:
		rotation.y = atan2(dir.x, dir.z)


func face_point(p: Vector3) -> void:
	face_dir(p - global_position)


## Players and NPCs (other than self) within radius of the line from a to b.
func bodies_near_segment(a: Vector3, b: Vector3, radius: float) -> Array:
	var out: Array = []
	var bodies: Array = get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("gym_npc")
	for n in bodies:
		if n == self or not (n is Node3D):
			continue
		var p: Vector3 = n.global_position
		var closest := Geometry3D.get_closest_point_to_segment(Vector3(p.x, a.y, p.z), a, Vector3(b.x, a.y, b.z))
		if closest.distance_to(Vector3(p.x, a.y, p.z)) < radius:
			out.append(n)
	return out


func nearest_in_group(group: String, max_dist := 1000.0) -> Node3D:
	var best: Node3D = null
	var best_d := max_dist
	for n in get_tree().get_nodes_in_group(group):
		if n == self or not (n is Node3D):
			continue
		var d: float = global_position.distance_to(n.global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


## Quick "flex" squash for the placeholder body.
func pulse(amount := 0.25) -> void:
	_pulse = amount


## Quick "rep" dip for the placeholder body.
func bob(amount := 0.2) -> void:
	_bob = amount


func _animate(delta: float, move: Vector3) -> void:
	if not _visual:
		return
	_pulse = move_toward(_pulse, 0.0, delta * 0.8)
	_bob = move_toward(_bob, 0.0, delta * 0.8)
	var walk_wobble := 0.0
	if move.length() > 0.1:
		walk_wobble = sin(Time.get_ticks_msec() * 0.015) * 0.08
	var b := Basis.IDENTITY
	if _fall_amount > 0.0:
		b = Basis(_fall_axis, _fall_amount * PI * 0.5)
	b = b * Basis(Vector3.FORWARD, walk_wobble)
	_visual.basis = b.scaled(Vector3(1.0 + _pulse, 1.0 - _bob, 1.0 + _pulse))


func _build_body() -> void:
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35 * bulk
	shape.height = 1.8
	col.shape = shape
	col.position.y = 0.9
	add_child(col)

	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	var torso := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.35 * bulk
	cap.height = 1.5
	torso.mesh = cap
	torso.position.y = 0.75
	torso.material_override = _mat(shirt_color)
	_visual.add_child(torso)
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.22
	sph.height = 0.44
	head.mesh = sph
	head.position.y = 1.65
	head.material_override = _mat(body_color)
	_visual.add_child(head)
	var nose := MeshInstance3D.new()
	var nb := BoxMesh.new()
	nb.size = Vector3(0.08, 0.08, 0.15)
	nose.mesh = nb
	nose.position = Vector3(0, 1.65, 0.24)
	nose.material_override = _mat(body_color.darkened(0.2))
	_visual.add_child(nose)

	var name_label := Label3D.new()
	name_label.text = display_name
	name_label.font_size = 24
	name_label.pixel_size = 0.005
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_label.position.y = 2.05
	name_label.modulate = Color(1, 1, 0.6)
	name_label.outline_size = 6
	add_child(name_label)

	_bark_label = Label3D.new()
	_bark_label.font_size = 36
	_bark_label.pixel_size = 0.005
	_bark_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bark_label.no_depth_test = true
	_bark_label.outline_size = 10
	_bark_label.position.y = 2.35
	_bark_label.width = 600
	_bark_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_bark_label.modulate.a = 0.0
	add_child(_bark_label)


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m
