class_name CoopPlayer
extends CharacterBody3D
## One networked player. Placeholder capsule, but the networking hooks are the
## real ones: other threads can make their character scene extend this script
## (or copy the three hooks: simulate, reconcile, push_snapshot).
##
## Who moves this node:
##   host:            CoopNet calls simulate() for every player (authoritative)
##   client, own:     CoopNet calls simulate() locally (prediction), then
##                    reconcile() when the host's answer arrives
##   client, others:  push_snapshot() + interpolation in _process()

const SPEED := 5.0
const ACCEL := 30.0
const GRAVITY := 20.0
const JUMP_VELOCITY := 7.0
const BTN_JUMP := 1

const SLOT_COLORS := [
	Color(0.95, 0.45, 0.2), Color(0.25, 0.6, 0.95),
	Color(0.4, 0.85, 0.35), Color(0.9, 0.3, 0.75),
]

var peer_id := 0
var slot := 0
var is_local := false
var display_name := "":
	set(v):
		display_name = v
		if is_node_ready():
			$NameLabel.text = v
var body_stats: Dictionary = {}
## Facing angle (radians around Y). Cosmetic for the capsule.
var yaw := 0.0

## Debug stats for the local player's prediction (client only).
var debug_corrections := 0
var debug_err_sum := 0.0
var debug_err_max := 0.0

var _history: Array = []    # local prediction: [seq, position]
var _snapshots: Array = []  # remote interpolation: [host_time, pos, vel, yaw]


func _ready() -> void:
	$NameLabel.text = display_name
	var mat := StandardMaterial3D.new()
	mat.albedo_color = SLOT_COLORS[slot % SLOT_COLORS.size()]
	$Visual/Body.material_override = mat
	apply_body_stats(body_stats)


## Shared movement code: identical on host and on predicting client.
## input = {move: Vector2 (world x/z, length<=1), yaw: float, buttons: int}
func simulate(input: Dictionary, delta: float) -> void:
	var move: Vector2 = input.get("move", Vector2.ZERO)
	if move.length() > 1.0:
		move = move.normalized()
	var target := Vector3(move.x, 0.0, move.y) * SPEED * _speed_multiplier()
	velocity.x = move_toward(velocity.x, target.x, ACCEL * delta)
	velocity.z = move_toward(velocity.z, target.z, ACCEL * delta)
	if is_on_floor():
		if int(input.get("buttons", 0)) & BTN_JUMP:
			velocity.y = JUMP_VELOCITY
	else:
		velocity.y -= GRAVITY * delta
	yaw = input.get("yaw", yaw)
	move_and_slide()
	_apply_yaw()


## Hook: heavier/stronger bodies could move differently. Must be deterministic
## from body_stats so host and client agree.
func _speed_multiplier() -> float:
	return 1.0


## Client, own player: remember where prediction put us for input #seq.
func record_prediction(seq: int) -> void:
	_history.append([seq, global_position])
	if _history.size() > 120:
		_history.pop_front()


## Client, own player: host says "after your input #ack_seq you were at pos".
func reconcile(ack_seq: int, pos: Vector3, vel: Vector3) -> void:
	while _history.size() > 0 and _history[0][0] < ack_seq:
		_history.pop_front()
	if _history.is_empty() or _history[0][0] != ack_seq:
		if _history.is_empty() and global_position.distance_to(pos) > 0.5:
			global_position = pos
		return
	var err: Vector3 = pos - _history[0][1]
	_history.pop_front()
	debug_corrections += 1
	debug_err_sum += err.length()
	debug_err_max = maxf(debug_err_max, err.length())
	if err.length() > 3.0:
		# Way off (teleport, big shove from chaos physics): snap.
		global_position = pos
		velocity = vel
		_history.clear()
	elif err.length() > 0.01:
		# Shift present position and the rest of the history by the error.
		global_position += err
		for h in _history:
			h[1] += err


## Client, other players: queue a host snapshot for interpolation.
func push_snapshot(host_time: float, pos: Vector3, vel: Vector3, snap_yaw: float) -> void:
	if _snapshots.is_empty():
		global_position = pos
	_snapshots.append([host_time, pos, vel, snap_yaw])
	if _snapshots.size() > 30:
		_snapshots.pop_front()


func _process(_delta: float) -> void:
	if is_local or _snapshots.is_empty() or CoopNet.is_host():
		return
	var t: float = CoopNet.get_render_time()
	while _snapshots.size() > 2 and _snapshots[1][0] <= t:
		_snapshots.pop_front()
	var a: Array = _snapshots[0]
	if _snapshots.size() >= 2 and t >= a[0]:
		var b: Array = _snapshots[1]
		var w: float = clampf((t - a[0]) / maxf(b[0] - a[0], 0.001), 0.0, 1.0)
		global_position = (a[1] as Vector3).lerp(b[1], w)
		yaw = lerp_angle(a[3], b[3], w)
	else:
		# No newer data: extrapolate a little using velocity.
		var last: Array = _snapshots[-1]
		var ahead: float = clampf(t - last[0], 0.0, 0.15)
		global_position = last[1] + last[2] * ahead
		yaw = last[3]
	_apply_yaw()


func _apply_yaw() -> void:
	$Visual.rotation.y = yaw


## Hook for the body-morph system. Placeholder: wider capsule = more muscle/fat.
func apply_body_stats(stats: Dictionary) -> void:
	body_stats = stats
	if not is_node_ready():
		return
	var width := 1.0 + float(stats.get("muscle", 0.0)) * 0.8 + float(stats.get("fat", 0.0)) * 0.5
	$Visual/Body.scale = Vector3(width, 1.0, width)
