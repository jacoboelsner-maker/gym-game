## ChaosBarCarryRelay — carry the bar from START to TURN and back, `legs` times.
## Anyone can carry any leg (hand off by dropping it for a teammate).
## Dropping the bar costs `drop_penalty` seconds. Getting flattened mid-leg is
## just funny (and slow).
class_name ChaosBarCarryRelay
extends Node3D

signal started
signal leg_done(player: ChaosPlayer, leg: int, split: float)
signal finished(results: Array)

@export var barbell_path: NodePath
## Where the TURN pad is, relative to this node (the START pad).
@export var turn_offset: Vector3 = Vector3(0, 0, -14)
@export var legs: int = 4
@export var drop_penalty: float = 2.0
@export var pad_radius: float = 1.4

var barbell: ChaosBarbell
var running: bool = false
var leg: int = 0
var elapsed: float = 0.0
var results: Array = []   # [{leg, player, split}]
var best_time: float = INF

var _leg_start: float = 0.0
var _was_held: bool = false
var _start_xf: Transform3D


func _ready() -> void:
	add_to_group(&"chaos_relays")
	_pad(Vector3.ZERO, Color(0.2, 0.85, 0.3), "START")
	_pad(turn_offset, Color(0.95, 0.3, 0.3), "TURN")
	if barbell_path:
		barbell = get_node_or_null(barbell_path) as ChaosBarbell
	if barbell:
		_start_xf = barbell.global_transform


func _pad(pos: Vector3, c: Color, text: String) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = pad_radius; cm.bottom_radius = pad_radius; cm.height = 0.02
	mi.mesh = cm
	mi.position = pos + Vector3(0, 0.011, 0)
	var mat := Chaos.toon(c); mat.albedo_color.a = 0.6
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	add_child(mi)
	var l := Label3D.new()
	l.text = text
	l.font_size = 96; l.outline_size = 18
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = pos + Vector3(0, 2.6, 0)
	add_child(l)


func pad_position(index: int) -> Vector3:
	return global_transform * (Vector3.ZERO if index % 2 == 0 else turn_offset)


## Where the bar must go for the current leg.
func target_pad() -> Vector3:
	return pad_position(leg + 1)


func _on_pad(p: Vector3) -> bool:
	var d := barbell.global_position - p
	d.y = 0
	return d.length() < pad_radius


func _physics_process(delta: float) -> void:
	if barbell == null or not is_instance_valid(barbell):
		return
	var held := barbell.holder != null
	if not running:
		if held and _on_pad(pad_position(0)):
			_start()
		_was_held = held
		return
	elapsed += delta
	if _was_held and not held and not _on_pad(target_pad()):
		elapsed += drop_penalty
		Chaos.gag.emit("Dropped the bar! +%.0fs" % drop_penalty)
	_was_held = held
	if _on_pad(target_pad()) and (held or barbell.linear_velocity.length() < 1.0):
		var carrier := (barbell.holder if held else barbell.last_touched_by) as ChaosPlayer
		var split := elapsed - _leg_start
		results.append({"leg": leg + 1, "player": carrier.player_name if carrier else "?", "split": split})
		leg_done.emit(carrier, leg + 1, split)
		leg += 1
		_leg_start = elapsed
		if leg >= legs:
			_finish()


func _start() -> void:
	running = true
	leg = 0
	elapsed = 0.0
	_leg_start = 0.0
	results.clear()
	started.emit()
	Chaos.gag.emit("Bar-carry relay: GO!")


func _finish() -> void:
	running = false
	best_time = minf(best_time, elapsed)
	Chaos.gag.emit("Relay done in %.1fs (best %.1fs)" % [elapsed, best_time])
	finished.emit(results.duplicate())
	Chaos.relay_finished.emit(results.duplicate())


## Stop the relay and put the bar back on the START pad.
func reset() -> void:
	running = false
	leg = 0
	elapsed = 0.0
	if barbell:
		if barbell.holder:
			barbell.holder.drop()
		barbell.global_transform = _start_xf
		barbell.linear_velocity = Vector3.ZERO
		barbell.angular_velocity = Vector3.ZERO
