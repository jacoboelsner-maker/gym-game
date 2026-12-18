## ChaosRagdoll — a floppy stand-in body made of jointed rigid bodies.
## Built entirely from code with placeholder shapes, so it works before the real
## character rig exists. When the real rig lands, swap this for PhysicalBone3D
## simulation on the skeleton and keep the same three functions.
class_name ChaosRagdoll
extends Node3D

var parts: Dictionary = {}   # name -> RigidBody3D
var _color: Color

# name: [shape, size, local position, mass]
const LAYOUT := {
	&"pelvis": [&"box", Vector3(0.36, 0.22, 0.22), Vector3(0, 0.95, 0), 12.0],
	&"torso": [&"box", Vector3(0.46, 0.48, 0.26), Vector3(0, 1.32, 0), 22.0],
	&"head": [&"sphere", Vector3(0.15, 0, 0), Vector3(0, 1.72, 0), 5.0],
	&"arm_l": [&"capsule", Vector3(0.065, 0.62, 0), Vector3(-0.32, 1.22, 0), 4.0],
	&"arm_r": [&"capsule", Vector3(0.065, 0.62, 0), Vector3(0.32, 1.22, 0), 4.0],
	&"leg_l": [&"capsule", Vector3(0.09, 0.86, 0), Vector3(-0.11, 0.43, 0), 10.0],
	&"leg_r": [&"capsule", Vector3(0.09, 0.86, 0), Vector3(0.11, 0.43, 0), 10.0],
}
# child, parent, joint point (local), swing degrees, twist degrees
const JOINTS := [
	[&"torso", &"pelvis", Vector3(0, 1.07, 0), 35.0, 25.0],
	[&"head", &"torso", Vector3(0, 1.58, 0), 45.0, 40.0],
	[&"arm_l", &"torso", Vector3(-0.3, 1.52, 0), 110.0, 60.0],
	[&"arm_r", &"torso", Vector3(0.3, 1.52, 0), 110.0, 60.0],
	[&"leg_l", &"pelvis", Vector3(-0.11, 0.86, 0), 70.0, 20.0],
	[&"leg_r", &"pelvis", Vector3(0.11, 0.86, 0), 70.0, 20.0],
]


## Build at the given transform (feet at origin), inheriting `velocity`.
func build(at: Transform3D, velocity: Vector3, color: Color, scale_xyz := Vector3.ONE) -> void:
	_color = color
	global_transform = Transform3D.IDENTITY
	var mat := Chaos.toon(color)
	var skin := Chaos.toon(Color(1.0, 0.78, 0.6))
	for part_name in LAYOUT:
		var d: Array = LAYOUT[part_name]
		var body := RigidBody3D.new()
		body.name = String(part_name)
		body.mass = d[3]
		body.collision_layer = Chaos.LAYER_RAGDOLLS
		body.collision_mask = Chaos.LAYER_WORLD | Chaos.LAYER_PROPS | Chaos.LAYER_RAGDOLLS
		body.continuous_cd = true
		body.angular_damp = 1.5
		var pm := PhysicsMaterial.new()
		pm.friction = 0.9
		pm.bounce = 0.1
		body.physics_material_override = pm
		var cs := CollisionShape3D.new()
		var mi := MeshInstance3D.new()
		var size: Vector3 = d[1] * scale_xyz
		match d[0]:
			&"box":
				var s := BoxShape3D.new(); s.size = size; cs.shape = s
				var m := BoxMesh.new(); m.size = size; mi.mesh = m
			&"sphere":
				var s := SphereShape3D.new(); s.radius = size.x; cs.shape = s
				var m := SphereMesh.new(); m.radius = size.x; m.height = size.x * 2; mi.mesh = m
			&"capsule":
				var s := CapsuleShape3D.new(); s.radius = size.x; s.height = size.y; cs.shape = s
				var m := CapsuleMesh.new(); m.radius = size.x; m.height = size.y; mi.mesh = m
		mi.material_override = skin if part_name in [&"head", &"arm_l", &"arm_r"] else mat
		body.add_child(cs)
		body.add_child(mi)
		add_child(body)
		var local_pos: Vector3 = d[2] * scale_xyz
		body.global_transform = at * Transform3D(Basis.IDENTITY, local_pos)
		body.linear_velocity = velocity
		parts[part_name] = body
	for j in JOINTS:
		var joint := ConeTwistJoint3D.new()
		add_child(joint)
		joint.global_transform = at * Transform3D(Basis.IDENTITY, j[2] * scale_xyz)
		joint.node_a = joint.get_path_to(parts[j[1]])
		joint.node_b = joint.get_path_to(parts[j[0]])
		joint.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(j[3]))
		joint.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(j[4]))


## Kick the whole body. `faceplant` adds a forward topple (head first).
func shove(impulse: Vector3, faceplant_dir := Vector3.ZERO) -> void:
	for p in parts.values():
		(p as RigidBody3D).apply_central_impulse(impulse * (p as RigidBody3D).mass / 10.0)
	if faceplant_dir != Vector3.ZERO:
		var f := faceplant_dir.normalized()
		parts[&"head"].apply_central_impulse(f * 9.0)
		parts[&"torso"].apply_central_impulse(f * 25.0)
		parts[&"leg_l"].apply_central_impulse(-f * 6.0)
		parts[&"leg_r"].apply_central_impulse(-f * 6.0)


func center() -> Vector3:
	return parts[&"pelvis"].global_position if parts.has(&"pelvis") else global_position


func speed() -> float:
	return parts[&"pelvis"].linear_velocity.length() if parts.has(&"pelvis") else 0.0
