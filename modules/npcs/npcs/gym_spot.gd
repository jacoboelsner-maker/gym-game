extends Node3D
## A place in the gym an NPC can use: mirror, bench, squat rack, fountain...
## Drop one into any level, set spot_type, and NPCs will find it (group "gym_spot").
## The NPC stands at stand_point() and faces the spot's origin.

@export_enum("mirror", "bench", "squat_rack", "fountain", "phone_spot", "open_floor") var spot_type: String = "bench"
## Where the NPC stands, relative to the spot (local space).
@export var stand_offset := Vector3(0, 0, 1.0)
## Build a placeholder box + label so the spot is visible. Turn off in real levels.
@export var show_placeholder := true

var occupant: Node = null
## Plates left lying around by people who never re-rack.
var loose_plates: int = 0

var _plate_nodes: Array[Node3D] = []

const COLORS := {
	"mirror": Color(0.7, 0.9, 1.0),
	"bench": Color(0.25, 0.25, 0.3),
	"squat_rack": Color(0.6, 0.15, 0.15),
	"fountain": Color(0.3, 0.6, 1.0),
	"phone_spot": Color(0.9, 0.4, 0.9),
	"open_floor": Color(0.4, 0.4, 0.4),
}


func _ready() -> void:
	add_to_group("gym_spot")
	if show_placeholder:
		_build_placeholder()


func is_free_for(npc: Node) -> bool:
	return occupant == null or not is_instance_valid(occupant) or occupant == npc


func claim(npc: Node) -> bool:
	if not is_free_for(npc):
		return false
	occupant = npc
	return true


func release(npc: Node) -> void:
	if occupant == npc:
		occupant = null


func stand_point() -> Vector3:
	return global_transform * stand_offset


func add_loose_plate() -> void:
	loose_plates += 1
	if not show_placeholder:
		return
	var plate := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.22
	mesh.bottom_radius = 0.22
	mesh.height = 0.05
	plate.mesh = mesh
	plate.material_override = _mat(Color(0.1, 0.1, 0.1))
	var i := loose_plates - 1
	plate.position = Vector3(-0.6 + (i % 3) * 0.5, 0.03 + (i / 3) * 0.06, -0.7)
	add_child(plate)
	_plate_nodes.append(plate)


## Call this when a player re-racks the plates (good citizen points?).
func clear_plates() -> int:
	var n := loose_plates
	loose_plates = 0
	for p in _plate_nodes:
		if is_instance_valid(p):
			p.queue_free()
	_plate_nodes.clear()
	return n


func _build_placeholder() -> void:
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	match spot_type:
		"mirror":
			mesh.size = Vector3(1.4, 2.2, 0.1)
			box.position.y = 1.1
		"squat_rack":
			mesh.size = Vector3(1.4, 2.2, 0.3)
			box.position.y = 1.1
		"fountain":
			mesh.size = Vector3(0.5, 1.0, 0.4)
			box.position.y = 0.5
		"phone_spot":
			mesh.size = Vector3(0.6, 0.02, 0.6)
			box.position.y = 0.01
		"open_floor":
			mesh.size = Vector3(1.5, 0.02, 1.5)
			box.position.y = 0.01
		_:
			mesh.size = Vector3(0.5, 0.45, 1.4)
			box.position.y = 0.22
	box.mesh = mesh
	box.material_override = _mat(COLORS.get(spot_type, Color.GRAY))
	add_child(box)
	var label := Label3D.new()
	label.text = spot_type.replace("_", " ").to_upper()
	label.font_size = 28
	label.pixel_size = 0.006
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 2.5 if spot_type in ["mirror", "squat_rack"] else 1.2
	label.modulate = Color(1, 1, 1, 0.6)
	add_child(label)


static func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m
