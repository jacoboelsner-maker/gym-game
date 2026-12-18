class_name ArtProps
extends RefCounted
## Helpers for the Blender-made art in modules/art/output/.

const EQUIP_DIR := "res://modules/art/output/equipment/"
const CHARACTER := "res://modules/art/output/character/gym_character.glb"
const CharacterBodyScript := preload("res://modules/art/godot/gym_character_body.gd")


## Loads an equipment .glb as a loose physics prop. The importer turns the
## Blender collision proxies into StaticBody3D; we move those shapes onto a
## RigidBody3D so chaos physics can throw it around.
static func make_loose(item: String, mass_kg: float) -> ChaosProp:
	var packed: PackedScene = load(EQUIP_DIR + item + ".glb")
	if packed == null:
		return null
	var scene := packed.instantiate()
	var rb := ChaosProp.new()
	rb.name = item
	rb.weight_kg = maxf(mass_kg, 0.5)
	rb.add_to_group("loose_prop")
	rb.set_meta("art_item", item)
	for sb in scene.find_children("*", "StaticBody3D", true, false):
		var to_root := _rel(scene, sb)
		for cs in sb.get_children():
			if cs is CollisionShape3D:
				sb.remove_child(cs)
				cs.transform = to_root * (cs as Node3D).transform
				rb.add_child(cs)
		sb.get_parent().remove_child(sb)
		sb.free()
	rb.add_child(scene)
	return rb


static func _rel(root: Node, n: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur := n
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


## The Blender character with a script that maps body stats onto shape keys.
static func make_character() -> Node3D:
	var packed: PackedScene = load(CHARACTER)
	if packed == null:
		return null
	var c: Node3D = packed.instantiate()
	c.set_script(CharacterBodyScript)
	return c
