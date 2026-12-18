## ChaosProp — any physics object that can be carried, thrown, and can knock
## players over (plates, barbells, cones, water jugs, kettlebells...).
## If the node has no CollisionShape3D child it builds a placeholder shape.
class_name ChaosProp
extends RigidBody3D

enum Shape { BOX, CYLINDER, SPHERE }

@export var weight_kg: float = 5.0
@export var can_carry: bool = true
@export var placeholder_shape: Shape = Shape.BOX
@export var placeholder_size: Vector3 = Vector3(0.3, 0.3, 0.3)
@export var placeholder_color: Color = Color(1.0, 0.55, 0.1)
## Who is carrying it right now (a ChaosPlayer), or null.
var holder: Node = null
## Last player who threw/dropped it, for blame in the gag feed.
var last_touched_by: Node = null
## Velocity from the previous physics frame (pre-impact, for hit checks).
var prev_velocity: Vector3 = Vector3.ZERO


func _ready() -> void:
	add_to_group(&"chaos_props")
	mass = maxf(weight_kg, 0.1)
	collision_layer = Chaos.LAYER_PROPS
	collision_mask = Chaos.LAYER_WORLD | Chaos.LAYER_PLAYERS | Chaos.LAYER_PROPS | Chaos.LAYER_RAGDOLLS
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	if physics_material_override == null:
		physics_material_override = PhysicsMaterial.new()
	_apply_chaos(Chaos.level)
	Chaos.chaos_changed.connect(_apply_chaos)
	if not _has_shape():
		_build_placeholder()


func _apply_chaos(_lvl: float) -> void:
	physics_material_override.bounce = Chaos.bounce()


func _has_shape() -> bool:
	for c in get_children():
		if c is CollisionShape3D:
			return true
	return false


func _build_placeholder() -> void:
	var cs := CollisionShape3D.new()
	var mi := MeshInstance3D.new()
	match placeholder_shape:
		Shape.BOX:
			var s := BoxShape3D.new(); s.size = placeholder_size; cs.shape = s
			var m := BoxMesh.new(); m.size = placeholder_size; mi.mesh = m
		Shape.CYLINDER:
			var s := CylinderShape3D.new(); s.radius = placeholder_size.x; s.height = placeholder_size.y; cs.shape = s
			var m := CylinderMesh.new(); m.top_radius = placeholder_size.x; m.bottom_radius = placeholder_size.x; m.height = placeholder_size.y; mi.mesh = m
		Shape.SPHERE:
			var s := SphereShape3D.new(); s.radius = placeholder_size.x; cs.shape = s
			var m := SphereMesh.new(); m.radius = placeholder_size.x; m.height = placeholder_size.x * 2; mi.mesh = m
	mi.material_override = Chaos.toon(placeholder_color)
	add_child(cs)
	add_child(mi)


func _physics_process(_delta: float) -> void:
	prev_velocity = linear_velocity


## Momentum relative to something moving at `other_velocity`.
func momentum_against(other_velocity: Vector3) -> float:
	var v := prev_velocity if prev_velocity.length() > linear_velocity.length() else linear_velocity
	return (v - other_velocity).length() * mass


## Called by ChaosPlayer when grabbed / released. Override for special props.
func on_picked_up(by: Node) -> void:
	holder = by
	last_touched_by = by


func on_dropped(by: Node) -> void:
	holder = null
	last_touched_by = by
