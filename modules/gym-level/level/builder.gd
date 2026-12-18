## Tiny helpers that turn primitive meshes into level geometry.
## Everything solid gets a StaticBody3D + collision shape so physics props can land on it.
extends RefCounted

const P := preload("res://modules/gym-level/level/palette.gd")
const K := preload("res://modules/gym-level/level/mesh_kit.gd")


static func _apply_opts(node: Node3D, pos: Vector3, opts: Dictionary) -> void:
	node.position = pos
	if opts.has("rot"):
		node.rotation_degrees = opts["rot"]
	if opts.has("name"):
		node.name = opts["name"]


static func _material(color: Color, opts: Dictionary) -> Material:
	if opts.has("material"):
		return opts["material"]
	if opts.get("metal", false):
		return P.metal(color, opts.get("outline", true))
	return P.mat(color, opts.get("outline", true), opts.get("emission", 0.0))


static func _wrap(parent: Node3D, mesh: Mesh, shape: Shape3D, pos: Vector3, color: Color, opts: Dictionary) -> Node3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _material(color, opts)
	if opts.get("no_shadow", false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var root: Node3D = mi
	if opts.get("collide", true) and shape != null:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		body.add_child(mi)
		root = body
	_apply_opts(root, pos, opts)
	parent.add_child(root)
	return root


static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, opts := {}) -> Node3D:
	var m := BoxMesh.new()
	m.size = size
	var s := BoxShape3D.new()
	s.size = size
	return _wrap(parent, m, s, pos, color, opts)


## Box with bevelled edges (opts.bevel, default 0.02). Same collision as box().
static func rbox(parent: Node3D, size: Vector3, pos: Vector3, color: Color, opts := {}) -> Node3D:
	var s := BoxShape3D.new()
	s.size = size
	return _wrap(parent, K.chamfer_box(size, opts.get("bevel", 0.02)), s, pos, color, opts)


## Any mesh, wrapped like the other helpers. Collision only if `shape` is given.
static func mesh(parent: Node3D, m: Mesh, pos: Vector3, color: Color, opts := {}, shape: Shape3D = null) -> Node3D:
	if shape == null:
		opts["collide"] = false
	return _wrap(parent, m, shape, pos, color, opts)


## Rounded-end cylinder (soft edges). axis like cylinder().
static func rcylinder(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, axis := "y", opts := {}) -> Node3D:
	var s := CylinderShape3D.new()
	s.radius = radius
	s.height = height
	if not opts.has("rot"):
		if axis == "x":
			opts["rot"] = Vector3(0, 0, 90)
		elif axis == "z":
			opts["rot"] = Vector3(90, 0, 0)
	if not opts.get("collide", true):
		s = null
	return _wrap(parent, K.soft_cylinder(radius, height, opts.get("round", 0.3)), s, pos, color, opts)


## axis: "y" (upright), "x" or "z" (lying along that axis).
static func cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, axis := "y", opts := {}) -> Node3D:
	var m := CylinderMesh.new()
	m.top_radius = radius
	m.bottom_radius = opts.get("bottom_radius", radius)
	m.height = height
	m.radial_segments = opts.get("segments", 18)
	m.rings = 1
	var s := CylinderShape3D.new()
	s.radius = max(radius, m.bottom_radius)
	s.height = height
	if not opts.has("rot"):
		if axis == "x":
			opts["rot"] = Vector3(0, 0, 90)
		elif axis == "z":
			opts["rot"] = Vector3(90, 0, 0)
	return _wrap(parent, m, s, pos, color, opts)


static func sphere(parent: Node3D, radius: float, pos: Vector3, color: Color, opts := {}) -> Node3D:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 16
	m.rings = 8
	var s := SphereShape3D.new()
	s.radius = radius
	return _wrap(parent, m, s, pos, color, opts)


## Triangular prism, used for house roofs. Collision is a box approximation.
static func prism(parent: Node3D, size: Vector3, pos: Vector3, color: Color, opts := {}) -> Node3D:
	var m := PrismMesh.new()
	m.size = size
	var s := ConvexPolygonShape3D.new()
	s.points = PackedVector3Array([
		Vector3(-size.x / 2, -size.y / 2, -size.z / 2), Vector3(size.x / 2, -size.y / 2, -size.z / 2),
		Vector3(-size.x / 2, -size.y / 2, size.z / 2), Vector3(size.x / 2, -size.y / 2, size.z / 2),
		Vector3(0, size.y / 2, -size.z / 2), Vector3(0, size.y / 2, size.z / 2),
	])
	return _wrap(parent, m, s, pos, color, opts)


static func quad(parent: Node3D, size: Vector2, pos: Vector3, material: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := QuadMesh.new()
	m.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi


static func label(parent: Node3D, text: String, pos: Vector3, color: Color, font_size := 64, opts := {}) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = font_size
	l.pixel_size = opts.get("pixel_size", 0.01)
	l.modulate = color
	l.outline_modulate = P.INK
	l.outline_size = opts.get("outline_size", 12)
	l.position = pos
	if opts.has("rot"):
		l.rotation_degrees = opts["rot"]
	if opts.get("billboard", false):
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.double_sided = true
	parent.add_child(l)
	return l


static func group_node(parent: Node, name: String, pos := Vector3.ZERO, rot_y := 0.0) -> Node3D:
	var n := Node3D.new()
	n.name = name
	n.position = pos
	n.rotation_degrees.y = rot_y
	parent.add_child(n)
	return n


static func marker(parent: Node3D, name: String, pos: Vector3, group: String, meta := {}, rot_y := 0.0) -> Marker3D:
	var mk := Marker3D.new()
	mk.name = name
	mk.position = pos
	mk.rotation_degrees.y = rot_y
	mk.add_to_group(group)
	for k in meta:
		mk.set_meta(k, meta[k])
	parent.add_child(mk)
	return mk
