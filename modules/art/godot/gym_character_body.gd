## Drop-in helper: drives the Blender-made character's shape keys from body stats.
## Usage: instance gym_character.glb, attach this script to its root (or any node),
## set `mesh_path` to the GymCharacter MeshInstance3D, then call apply_stats(dict)
## with the same keys as CartoonBodyStats.to_dict() (fat, chest, arms, ...).
extends Node3D

@export var mesh_path: NodePath = ^"GymRig/Skeleton3D/GymCharacter"
## Abs only show when lean: core is faded out as fat goes up.
@export var abs_hidden_by_fat := true

var _mesh: MeshInstance3D


func _ready() -> void:
	_mesh = get_node_or_null(mesh_path)


func apply_stats(stats: Dictionary) -> void:
	if _mesh == null:
		return
	for key in stats:
		var idx := _mesh.find_blend_shape_by_name(key)
		if idx == -1:
			continue
		var v := float(stats[key])
		if key == "core" and abs_hidden_by_fat:
			v *= clampf(1.0 - float(stats.get("fat", 0.0)) * 2.0, 0.0, 1.0)
		_mesh.set_blend_shape_value(idx, v)


func set_face(blink: float, angry: float) -> void:
	if _mesh == null:
		return
	_mesh.set_blend_shape_value(_mesh.find_blend_shape_by_name("face_blink"), blink)
	_mesh.set_blend_shape_value(_mesh.find_blend_shape_by_name("face_angry"), angry)
