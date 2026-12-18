## ChaosLiftStation — a squat rack with a balance mini-game. Walk up, press F.
## Hold F to drive up, A / D to keep the bar level. Lose balance and you
## faceplant, the bar drops, and plates may fly.
##
## This is the chaos side only. The sim core decides what a successful lift is
## worth by listening to `lift_finished` (or Chaos.lift_finished).
class_name ChaosLiftStation
extends Node3D

signal lift_started(player: ChaosPlayer, weight_kg: float)
signal rep_done(player: ChaosPlayer, reps: int)
signal lift_finished(player: ChaosPlayer, success: bool, weight_kg: float)

@export var barbell_path: NodePath
@export var reps_needed: int = 3
@export var rack_height: float = 1.45
@export var bottom_height: float = 0.95

var barbell: ChaosBarbell
var lifter: ChaosPlayer = null
## -1..1, fail at either end. Read by the HUD.
var balance: float = 0.0
## 0..1 progress of the current rep. Read by the HUD.
var progress: float = 0.0
var reps: int = 0
var difficulty: float = 1.0
## For AI / network / tests: set these instead of keyboard input.
var steer_input: float = 0.0
var push_input: bool = false
## Debug: make the next lift fail immediately.
var force_fail_next: bool = false

var _drift: float = 0.0
var _racked: bool = true


func _ready() -> void:
	add_to_group(&"chaos_lift_stations")
	var frame := StaticBody3D.new()
	frame.collision_layer = Chaos.LAYER_WORLD
	add_child(frame)
	for x in [-0.75, 0.75]:
		_box(frame, Vector3(0.08, 2.2, 0.08), Vector3(x, 1.1, 0.35))
		_box(frame, Vector3(0.08, 2.2, 0.08), Vector3(x, 1.1, -0.35))
	_box(frame, Vector3(1.7, 0.05, 1.6), Vector3(0, 0.025, 0))
	if barbell_path:
		barbell = get_node_or_null(barbell_path) as ChaosBarbell
	if barbell:
		rerack.call_deferred()


func _box(parent: Node3D, size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = size
	cs.shape = bs; cs.position = pos
	parent.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm; mi.position = pos
	mi.material_override = Chaos.toon(Color(0.25, 0.25, 0.3))
	parent.add_child(mi)


func is_racked() -> bool:
	return _racked


func rack_transform() -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, Vector3(0, rack_height, 0))


## Put the bar back on the hooks.
func rerack() -> void:
	if barbell == null:
		return
	if barbell.holder:
		barbell.holder.drop()
	barbell.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	barbell.freeze = true
	barbell.global_transform = rack_transform()
	barbell.linear_velocity = Vector3.ZERO
	barbell.angular_velocity = Vector3.ZERO
	_racked = true


func try_start_lift(player: ChaosPlayer) -> bool:
	if lifter or barbell == null or not _racked or player.held or player.is_ragdoll:
		return false
	lifter = player
	player.input_locked = true
	player.velocity = Vector3.ZERO
	player.global_position = global_position
	player.rotation.y = global_rotation.y
	player.add_collision_exception_with(barbell)
	barbell.add_collision_exception_with(player)
	barbell.last_touched_by = player
	difficulty = barbell.total_kg() / maxf(player.strength_kg, 1.0)
	balance = 0.0
	progress = 0.0
	reps = 0
	_drift = 0.0
	lift_started.emit(player, barbell.total_kg())
	Chaos.lift_started.emit(player, barbell.total_kg())
	return true


func _physics_process(delta: float) -> void:
	if lifter == null:
		_auto_rerack()
		return
	if lifter.is_ragdoll:
		_end(false)
		return
	var steer := steer_input
	var push := push_input
	if lifter.is_local:
		steer = Input.get_axis(&"move_left", &"move_right")
		push = Input.is_action_pressed(&"lift")
	# Balance: a random wobble that gets worse the heavier the bar, and
	# runs away on its own once you're off-centre. A/D pulls it back.
	_drift = clampf(_drift + Chaos.rng.randf_range(-1.0, 1.0) * delta * 5.0, -1.0, 1.0)
	var w := Chaos.lift_wobble() * difficulty
	balance += (_drift * 0.8 * w + balance * 0.7 * w) * delta - steer * 1.8 * delta
	balance = clampf(balance, -1.2, 1.2)
	var rate := 0.7 / maxf(difficulty, 0.3) - 0.2
	progress += (maxf(rate, 0.03) if push else -0.25) * delta
	progress = clampf(progress, 0.0, 1.0)
	if progress >= 1.0:
		reps += 1
		progress = 0.0
		rep_done.emit(lifter, reps)
	# Pose the bar and squash the placeholder body.
	var h := lerpf(bottom_height, rack_height, progress)
	var t := global_transform * Transform3D(Basis(Vector3.FORWARD, balance * 0.45), Vector3(balance * 0.15, h, 0))
	barbell.global_transform = t
	lifter.set_squash(lerpf(0.68, 1.0, progress))
	if force_fail_next or absf(balance) >= 1.0:
		force_fail_next = false
		_end(false)
	elif reps >= reps_needed:
		_end(true)


func _end(success: bool) -> void:
	var p := lifter
	var kg := barbell.total_kg()
	lifter = null
	p.set_squash(1.0)
	p.input_locked = false
	p.remove_collision_exception_with(barbell)
	barbell.remove_collision_exception_with(p)
	if success:
		rerack()
		Chaos.gag.emit("%s squatted %d kg x%d. Clean." % [p.player_name, int(kg), reps])
	else:
		_racked = false
		barbell.freeze = false
		var fwd := -global_basis.z
		var side := global_basis.x * signf(balance)
		var m := Chaos.launch_mult()
		barbell.linear_velocity = (fwd * 1.5 + side * 2.0 + Vector3.UP * 1.5) * m
		barbell.angular_velocity = fwd * signf(balance) * 3.0 * m
		if Chaos.roll(0.3, 1.0):
			barbell.strip_plates.call_deferred(m)
		if not p.is_ragdoll:
			p.ragdoll(fwd * 2.0 * m, &"faceplant", fwd)
		Chaos.gag.emit("%s faceplanted under %d kg" % [p.player_name, int(kg)])
	lift_finished.emit(p, success, kg)
	Chaos.lift_finished.emit(p, success, kg)


func _auto_rerack() -> void:
	# Drop a loaded or empty bar near the hooks and it snaps back on.
	if _racked or barbell == null or barbell.holder != null:
		return
	if barbell.global_position.distance_to(rack_transform().origin) < 0.6 and barbell.linear_velocity.length() < 2.0:
		rerack()
