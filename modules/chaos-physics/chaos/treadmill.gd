## ChaosTreadmill — a conveyor belt that, past running speed, launches whoever
## falls off the back. Faces -Z (you run toward -Z, the belt moves toward +Z).
## Any player within `console_range` can crank it with Up / Down (sabotage!).
class_name ChaosTreadmill
extends Node3D

signal speed_changed(speed: float)
signal launched(player: ChaosPlayer, speed: float)

@export var speed: float = 0.0
@export var belt_length: float = 2.6
@export var belt_width: float = 0.9
## Below this speed falling off the back is just a stumble, not a launch.
@export var launch_min_speed: float = 6.5
@export var console_range: float = 2.8
@export var crank_rate: float = 5.0   # m/s per second while holding Up/Down

const BELT_TOP := 0.25
var _belt: StaticBody3D
var _stripes: Array[MeshInstance3D] = []
var _label: Label3D


func _ready() -> void:
	add_to_group(&"chaos_treadmills")
	var frame := StaticBody3D.new()
	frame.collision_layer = Chaos.LAYER_WORLD
	add_child(frame)
	for x in [-1.0, 1.0]:   # side rails + front console
		_box(frame, Vector3(0.1, 0.3, belt_length + 0.3), Vector3(x * (belt_width * 0.5 + 0.05), 0.15, 0), Color(0.3, 0.3, 0.35))
		_box(frame, Vector3(0.06, 1.1, 0.06), Vector3(x * (belt_width * 0.5 + 0.05), 0.8, -belt_length * 0.5 - 0.1), Color(0.3, 0.3, 0.35))
	_box(frame, Vector3(belt_width + 0.2, 0.25, 0.3), Vector3(0, 1.3, -belt_length * 0.5 - 0.1), Color(0.15, 0.15, 0.2))
	_belt = StaticBody3D.new()
	_belt.collision_layer = Chaos.LAYER_WORLD
	add_child(_belt)
	_box(_belt, Vector3(belt_width, 0.2, belt_length), Vector3(0, BELT_TOP - 0.1, 0), Color(0.1, 0.1, 0.1))
	for i in 6:
		var s := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(belt_width * 0.95, 0.01, 0.08)
		s.mesh = bm
		s.material_override = Chaos.toon(Color(1.0, 0.85, 0.1))
		s.position = Vector3(0, BELT_TOP + 0.005, -belt_length * 0.5 + i * belt_length / 6.0)
		add_child(s)
		_stripes.append(s)
	var zone := Area3D.new()
	zone.collision_layer = 0
	zone.collision_mask = Chaos.LAYER_PLAYERS
	var zcs := CollisionShape3D.new()
	var zb := BoxShape3D.new(); zb.size = Vector3(belt_width + 0.6, 1.8, 0.7)
	zcs.shape = zb
	zcs.position = Vector3(0, 0.9, belt_length * 0.5 + 0.35)
	zone.add_child(zcs)
	add_child(zone)
	zone.body_entered.connect(_on_launch_zone)
	_label = Label3D.new()
	_label.position = Vector3(0, 1.75, -belt_length * 0.5 - 0.1)
	_label.font_size = 64
	_label.outline_size = 14
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(_label)
	set_speed(speed)


func _box(parent: Node3D, size: Vector3, pos: Vector3, c: Color) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = size
	cs.shape = bs; cs.position = pos
	parent.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm; mi.position = pos
	mi.material_override = Chaos.toon(c)
	parent.add_child(mi)


func set_speed(v: float) -> void:
	speed = clampf(v, 0.0, Chaos.treadmill_max_speed())
	if _belt:
		_belt.constant_linear_velocity = global_basis.z * speed
	if _label:
		_label.text = "%.1f m/s" % speed
		_label.modulate = Color.WHITE.lerp(Color.RED, clampf(speed / 15.0, 0, 1))
	speed_changed.emit(speed)


func _physics_process(delta: float) -> void:
	var dv := 0.0
	for p in get_tree().get_nodes_in_group(&"chaos_players"):
		var pl := p as ChaosPlayer
		if pl and pl.is_local and not pl.is_ragdoll and pl.global_position.distance_to(global_position) < console_range:
			dv += Input.get_axis(&"treadmill_down", &"treadmill_up")
	if dv != 0.0:
		set_speed(speed + signf(dv) * crank_rate * delta)
	for s in _stripes:   # fake belt scroll
		s.position.z += speed * delta
		if s.position.z > belt_length * 0.5:
			s.position.z -= belt_length


func _on_launch_zone(body: Node3D) -> void:
	var p := body as ChaosPlayer
	if p == null or p.is_ragdoll or speed < launch_min_speed:
		return
	var back := global_basis.z
	var m := Chaos.launch_mult()
	p.ragdoll(back * speed * 0.9 * m + Vector3.UP * speed * 0.45 * m, &"treadmill")
	launched.emit(p, speed)
	Chaos.gag.emit("%s got launched off the treadmill at %.0f m/s" % [p.player_name, speed])
