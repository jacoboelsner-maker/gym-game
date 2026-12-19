class_name RagdollSkin
extends Node
## Makes a ragdoll look like the character instead of a pile of grey ovals.
## The chaos-physics ragdoll (modules/chaos-physics/chaos/ragdoll.gd) is a
## handful of capsules and boxes joined together. While it flops, this node
## hides those shapes and bends the CartoonBody to match them every frame:
## the hips follow the pelvis, the spine the torso, the neck the head, and
## each arm and leg its capsule. When the ragdoll goes away, it frees itself
## and the body goes back to its normal animation.
##
##   RagdollSkin.attach(body, ragdoll, visual_root)

## The ragdoll is built facing -Z; CartoonBody faces +Z (turned half way round).
const FLIP := Basis(Vector3.UP, PI)

var body: CartoonBody
var rag: ChaosRagdoll
var visual: Node3D
var _rest: Transform3D


static func attach(the_body: CartoonBody, the_rag: ChaosRagdoll, the_visual: Node3D) -> RagdollSkin:
	if the_body == null or the_rag == null or the_rag.parts.is_empty():
		return null
	var s := RagdollSkin.new()
	s.name = "RagdollSkin"
	s.body = the_body
	s.rag = the_rag
	s.visual = the_visual
	# Runs after the body's own _process, so the ragdoll gets the last word.
	s.process_priority = 100
	the_rag.add_child(s)
	return s


func _ready() -> void:
	_rest = body.transform
	for p in rag.parts.values():
		for c in (p as Node).get_children():
			if c is MeshInstance3D:
				(c as MeshInstance3D).visible = false
	if visual:
		visual.visible = true
	_follow()


func _process(_delta: float) -> void:
	_follow()


func _exit_tree() -> void:
	# The ragdoll is being freed (the player got back up): hand the body back.
	if is_instance_valid(body):
		body.transform = _rest


static func _conj(b: Basis) -> Basis:
	return FLIP.inverse() * b * FLIP


func _rel(parent: StringName, child: StringName) -> Basis:
	var a: RigidBody3D = rag.parts.get(parent)
	var b: RigidBody3D = rag.parts.get(child)
	if a == null or b == null:
		return Basis.IDENTITY
	return _conj(a.global_basis.orthonormalized().inverse() * b.global_basis.orthonormalized())


func _follow() -> void:
	if not is_instance_valid(body) or not body.is_inside_tree():
		return
	var pelvis: RigidBody3D = rag.parts.get(&"pelvis")
	if pelvis == null or not pelvis.global_position.is_finite():
		return
	var s := visual.scale if visual else Vector3.ONE
	var b := pelvis.global_basis.orthonormalized() * FLIP * Basis.from_scale(s)
	body.global_transform = Transform3D(b, pelvis.global_position - b * Vector3(0, CartoonBody.HIPS_Y, 0))
	# Undo the body's own placement (bench lie-down, squash, lean) under the hips.
	body._pivot.transform = Transform3D.IDENTITY
	body._hips.position = Vector3(0, CartoonBody.HIPS_Y, 0)
	body._hips.basis = Basis.IDENTITY
	body._spine.basis = _rel(&"pelvis", &"torso")
	body._chest.basis = Basis.IDENTITY
	body._neck.basis = _rel(&"torso", &"head")
	for side in ["l", "r"]:
		var j: Dictionary = body._j
		var arm := StringName("arm_" + side)
		var leg := StringName("leg_" + side)
		(j["shoulder_" + side] as Node3D).basis = _rel(&"torso", arm)
		# A little bend so the limbs read as floppy, not as planks.
		(j["elbow_" + side] as Node3D).basis = Basis(Vector3.RIGHT, -0.35)
		(j["hip_" + side] as Node3D).basis = _rel(&"pelvis", leg)
		(j["knee_" + side] as Node3D).basis = Basis(Vector3.RIGHT, 0.3)
		(j["ankle_" + side] as Node3D).basis = Basis(Vector3.RIGHT, -0.3)
