## ChaosBarbell — a 20 kg bar along local X with plates loaded symmetrically.
## Loaded plates are part of the bar's body. On a hard landing (or a failed
## lift) they can strip off and become loose, rolling ChaosPlates.
class_name ChaosBarbell
extends ChaosProp

signal plates_changed(total_kg: float)

const BAR_KG := 20.0
const BAR_LENGTH := 2.2
const SLEEVE_START := 0.72   # where plates begin, from centre

## Plates loaded on EACH side, inner to outer, in kg.
@export var plates_per_side: Array[float] = [20.0]
## Landing speed (m/s) above which plates may strip.
@export var strip_speed: float = 5.5

var _plate_nodes: Array = []   # [CollisionShape3D, MeshInstance3D, kg]
var _bar_shape: CollisionShape3D


func _ready() -> void:
	weight_kg = BAR_KG
	placeholder_shape = Shape.CYLINDER
	_bar_shape = CollisionShape3D.new()
	var s := CylinderShape3D.new(); s.radius = 0.03; s.height = BAR_LENGTH
	_bar_shape.shape = s
	_bar_shape.rotation_degrees = Vector3(0, 0, 90)
	add_child(_bar_shape)
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new(); m.top_radius = 0.025; m.bottom_radius = 0.025; m.height = BAR_LENGTH
	mi.mesh = m
	mi.rotation_degrees = Vector3(0, 0, 90)
	mi.material_override = Chaos.toon(Color(0.75, 0.75, 0.8))
	add_child(mi)
	super._ready()
	_rebuild_plates()
	body_entered.connect(_on_body_entered)


func total_kg() -> float:
	var t := BAR_KG
	for p in plates_per_side:
		t += p * 2.0
	return t


## Load one plate on each side.
func add_plate_pair(kg: float) -> void:
	plates_per_side.append(kg)
	_rebuild_plates()


func clear_plates() -> void:
	plates_per_side.clear()
	_rebuild_plates()


func _rebuild_plates() -> void:
	for n in _plate_nodes:
		n[0].queue_free(); n[1].queue_free()
	_plate_nodes.clear()
	for side in [-1.0, 1.0]:
		var x := SLEEVE_START
		for kg in plates_per_side:
			var d := ChaosPlate.dims_for(kg)
			var cs := CollisionShape3D.new()
			var sh := CylinderShape3D.new(); sh.radius = d[0]; sh.height = d[1]
			cs.shape = sh
			cs.position = Vector3(side * (x + d[1] * 0.5), 0, 0)
			cs.rotation_degrees = Vector3(0, 0, 90)
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new(); cm.top_radius = d[0]; cm.bottom_radius = d[0]; cm.height = d[1]
			mi.mesh = cm
			mi.transform = cs.transform
			mi.material_override = Chaos.toon(ChaosPlate.color_for(kg))
			add_child(cs); add_child(mi)
			_plate_nodes.append([cs, mi, kg])
			x += d[1] + 0.005
	mass = total_kg()
	plates_changed.emit(total_kg())


## Fling every loaded plate off as a loose rolling plate. Returns the plates.
## `fling` scales how violently they leave (1 = normal).
func strip_plates(fling: float = 1.0) -> Array:
	var spawned: Array = []
	var parent := get_parent()
	for n in _plate_nodes:
		var cs: CollisionShape3D = n[0]
		var plate := ChaosPlate.new()
		plate.weight_kg = n[2]
		plate.name = "LoosePlate"
		parent.add_child(plate)
		plate.global_transform = cs.global_transform
		var outward := (cs.global_position - global_position).normalized()
		plate.linear_velocity = linear_velocity + outward * Chaos.rng.randf_range(1.0, 3.0) * fling \
			+ Vector3.UP * Chaos.rng.randf_range(0.5, 2.5) * fling
		plate.angular_velocity = global_basis.x * Chaos.rng.randf_range(-12, 12) * fling
		plate.last_touched_by = last_touched_by
		spawned.append(plate)
	if spawned.size() > 0:
		plates_per_side.clear()
		_rebuild_plates()
		Chaos.plates_stripped.emit(self, spawned.size())
		Chaos.gag.emit("%d plates went flying!" % spawned.size())
	return spawned


func _on_body_entered(_body: Node) -> void:
	if holder != null or freeze or _plate_nodes.is_empty():
		return
	if prev_velocity.length() > strip_speed and Chaos.rng.randf() < Chaos.strip_chance():
		strip_plates(Chaos.launch_mult())
