## Gym equipment built from primitives. Each function builds one piece into `parent`
## at local `pos` / `rot_y` (degrees) and returns its root Node3D.
## Stations get group "exercise_station", meta "station" (String) and a child
## Marker3D "UsePoint" showing where the player stands to use it.
extends RefCounted

const B := preload("res://modules/gym-level/level/builder.gd")
const P := preload("res://modules/gym-level/level/palette.gd")

const K := preload("res://modules/gym-level/level/mesh_kit.gd")

const BAR_R := 0.03           # chunky cartoon barbell
const NO_INK := {"outline": false}

# Equipment colours (guess: one family so the gym reads as a set, not a toy box).
const FRAME := Color("343c4f")        # powder-coated charcoal frames
const FRAME_LIGHT := Color("4a5469")
const PAD := Color("e2434b")          # red upholstery
const PAD_DARK := Color("b8323b")
const ACCENT := Color("ffcc33")       # yellow J-hooks, grips, collars
const CHROME := Color("c9d3df")
const RUBBER := Color("23252e")
const ORANGE := Color("ff8c2b")


static func _station(parent: Node3D, name: String, station: String, pos: Vector3, rot_y: float, use_point: Vector3) -> Node3D:
	var root := B.group_node(parent, name, pos, rot_y)
	root.add_to_group("exercise_station")
	root.set_meta("station", station)
	B.marker(root, "UsePoint", use_point, "station_use_point", {"station": station})
	return root


static func plate_radius(kg: int) -> float:
	return {25: 0.25, 20: 0.235, 15: 0.21, 10: 0.18, 5: 0.13}.get(kg, 0.2)


static func plate_thickness(kg: int) -> float:
	return {25: 0.085, 20: 0.075, 15: 0.065, 10: 0.055, 5: 0.04}.get(kg, 0.06)


static func _axis_rot(axis: String) -> Vector3:
	return Vector3(0, 0, 90) if axis == "x" else (Vector3(90, 0, 0) if axis == "z" else Vector3.ZERO)


## Square steel tube with soft edges, from a to b (any direction).
static func tube(parent: Node3D, a: Vector3, b: Vector3, w: float, color: Color, opts := {}) -> Node3D:
	var d := b - a
	var n := B.rbox(parent, Vector3(w, d.length(), w), (a + b) * 0.5, color, opts.merged({"bevel": w * 0.22}))
	if d.length() > 0.0001:
		var up := d.normalized()
		var side := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
		var x := up.cross(side).normalized()
		n.basis = Basis(x, up, x.cross(up).normalized()).orthonormalized()
	return n


## Round chrome bar from a to b.
static func bar(parent: Node3D, a: Vector3, b: Vector3, r: float, color := CHROME, opts := {}) -> Node3D:
	var d := b - a
	var n := B.mesh(parent, K.soft_cylinder(r, d.length(), 0.5), (a + b) * 0.5, color, opts.merged({"metal": true, "outline": false}))
	var up := d.normalized()
	var side := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x := up.cross(side).normalized()
	n.basis = Basis(x, up, x.cross(up).normalized()).orthonormalized()
	return n


## One bumper plate lying along `axis` (its hole axis): rounded rubber rim,
## recessed face and a chrome hub.
static func plate(parent: Node3D, kg: int, pos: Vector3, axis := "x") -> Node3D:
	return plate_sized(parent, plate_radius(kg), plate_thickness(kg), P.PLATE_COLORS.get(kg, P.STEEL), pos, axis)


static func plate_sized(parent: Node3D, radius: float, thick: float, col: Color, pos: Vector3, axis := "x") -> Node3D:
	var p := B.mesh(parent, K.lathe(K.plate_profile(radius, thick), 28), pos, col, {"rot": _axis_rot(axis)})
	B.mesh(p, K.soft_cylinder(radius * 0.26, thick * 1.08, 0.4), Vector3.ZERO, CHROME, {"metal": true, "outline": false})
	B.mesh(p, K.soft_cylinder(radius * 0.11, thick * 1.12, 0.2), Vector3.ZERO, RUBBER, NO_INK.duplicate())
	return p


## Barbell along local X, centred on `pos`. `plates` lists kg per side, inside-out.
static func barbell(parent: Node3D, pos: Vector3, plates: Array = []) -> Node3D:
	var root := B.group_node(parent, "Barbell", pos)
	root.add_to_group("barbell")
	B.mesh(root, K.soft_cylinder(BAR_R, 1.44, 0.3), Vector3.ZERO, CHROME, {"metal": true, "outline": false, "rot": Vector3(0, 0, 90)})
	# knurl bands
	for x in [-0.42, 0.42]:
		B.mesh(root, K.soft_cylinder(BAR_R * 1.08, 0.28, 0.2), Vector3(x, 0, 0), P.STEEL_DARK, {"metal": true, "outline": false, "rot": Vector3(0, 0, 90)})
	for side in [-1, 1]:
		B.mesh(root, K.soft_cylinder(0.075, 0.05, 0.4), Vector3(side * 0.72, 0, 0), CHROME, {"metal": true, "rot": Vector3(0, 0, 90)})
		B.mesh(root, K.soft_cylinder(0.05, 0.42, 0.25), Vector3(side * 0.96, 0, 0), CHROME, {"metal": true, "rot": Vector3(0, 0, 90)})
		var x := 0.75
		for kg in plates:
			var t := plate_thickness(kg)
			plate(root, kg, Vector3(side * (x + t / 2), 0, 0))
			x += t + 0.004
		if not plates.is_empty():
			B.mesh(root, K.soft_cylinder(0.068, 0.05, 0.35), Vector3(side * (x + 0.027), 0, 0), ACCENT, {"rot": Vector3(0, 0, 90)})
	return root


## Round pro-style dumbbell: rubber heads with a colour-coded end cap.
static func dumbbell(parent: Node3D, pos: Vector3, kg: int, axis := "x") -> Node3D:
	var root := B.group_node(parent, "Dumbbell%d" % kg, pos)
	var head_r := 0.055 + kg * 0.0022
	var handle := 0.13
	var head_len := 0.055 + kg * 0.0022
	var rot := _axis_rot(axis)
	var dir := Vector3.RIGHT if axis == "x" else Vector3.BACK
	B.mesh(root, K.soft_cylinder(0.019, handle + head_len * 2, 0.5), Vector3.ZERO, CHROME, {"metal": true, "outline": false, "rot": rot})
	var cap := _weight_color(kg)
	for side in [-1, 1]:
		var c: Vector3 = dir * side * (handle / 2 + head_len / 2)
		B.mesh(root, K.soft_cylinder(head_r, head_len, 0.45), c, RUBBER, {"rot": rot})
		B.mesh(root, K.soft_cylinder(head_r * 0.62, 0.012, 0.3), c + dir * side * (head_len / 2), cap, {"rot": rot, "outline": false})
	return root


static func _weight_color(kg: int) -> Color:
	if kg >= 25: return P.PLATE_COLORS[25]
	if kg >= 20: return P.PLATE_COLORS[20]
	if kg >= 15: return P.PLATE_COLORS[15]
	if kg >= 10: return P.PLATE_COLORS[10]
	return Color("f1f1f1")


static func kettlebell(parent: Node3D, pos: Vector3, color: Color, scale := 1.0) -> Node3D:
	var root := B.group_node(parent, "Kettlebell", pos)
	var s := scale
	B.mesh(root, K.lathe([
		Vector2(0, 0), Vector2(0.085 * s, 0), Vector2(0.12 * s, 0.035 * s), Vector2(0.14 * s, 0.11 * s),
		Vector2(0.13 * s, 0.17 * s), Vector2(0.095 * s, 0.215 * s), Vector2(0.05 * s, 0.235 * s), Vector2(0, 0.24 * s),
	], 22), Vector3.ZERO, color)
	var t := TorusMesh.new()
	t.inner_radius = 0.055 * s
	t.outer_radius = 0.085 * s
	t.rings = 18
	t.ring_segments = 10
	var h := B.mesh(root, t, Vector3(0, 0.25 * s, 0), RUBBER, {"rot": Vector3(90, 0, 0)})
	h.scale = Vector3(1.15, 1.0, 1.0)
	return root


# ---------------------------------------------------------------- stations

static func squat_rack(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := _station(parent, "SquatRack", "squat", pos, rot_y, Vector3(0, 0, 0.2))
	var w := 1.25
	var d := 1.2
	var h := 2.35
	var t := 0.1
	for x in [-w / 2, w / 2]:
		for z in [-d / 2, d / 2]:
			B.rbox(r, Vector3(t, h, t), Vector3(x, h / 2 + 0.04, z), FRAME, {"bevel": 0.022})
			# hole pattern down the front face
			if z > 0:
				for i in 15:
					B.box(r, Vector3(0.03, 0.03, 0.01), Vector3(x, 0.55 + i * 0.1, z + t / 2 + 0.002), RUBBER, {"collide": false, "outline": false})
		# side top rail + floor foot with rubber caps
		B.rbox(r, Vector3(t, t, d), Vector3(x, h - 0.01, 0), FRAME, {"bevel": 0.022})
		B.rbox(r, Vector3(0.16, 0.07, d + 0.34), Vector3(x, 0.035, 0), FRAME_LIGHT, {"bevel": 0.02})
		for z in [-(d + 0.34) / 2, (d + 0.34) / 2]:
			B.rbox(r, Vector3(0.17, 0.08, 0.06), Vector3(x, 0.04, z), RUBBER, {"collide": false, "bevel": 0.02})
		# yellow J-hook
		var j := B.group_node(r, "JHook", Vector3(x, 1.42, d / 2 + 0.1))
		B.rbox(j, Vector3(0.12, 0.08, 0.16), Vector3.ZERO, ACCENT, {"bevel": 0.025})
		B.rbox(j, Vector3(0.12, 0.09, 0.035), Vector3(0, 0.06, 0.07), ACCENT, {"bevel": 0.012, "collide": false})
		# safety arm: chrome tube with a red end cap
		bar(r, Vector3(x, 0.75, -d / 2 - 0.1), Vector3(x, 0.75, d / 2 + 0.25), 0.035, CHROME, {"collide": true})
		B.mesh(r, K.soft_cylinder(0.04, 0.05, 0.4), Vector3(x, 0.75, d / 2 + 0.27), PAD, {"rot": Vector3(90, 0, 0)})
	B.rbox(r, Vector3(w, t, t), Vector3(0, h - 0.01, -d / 2), FRAME, {"bevel": 0.022})
	B.rbox(r, Vector3(w, 0.07, 0.12), Vector3(0, 0.035, -d / 2), FRAME_LIGHT, {"bevel": 0.02})
	# pull-up bar with grips across the front top
	bar(r, Vector3(-w / 2 - 0.12, h + 0.02, d / 2 + 0.02), Vector3(w / 2 + 0.12, h + 0.02, d / 2 + 0.02), 0.026)
	for x in [-0.42, 0.42]:
		B.mesh(r, K.soft_cylinder(0.034, 0.2, 0.5), Vector3(x, h + 0.02, d / 2 + 0.02), RUBBER, {"rot": Vector3(0, 0, 90), "outline": false})
	# plate storage pegs on the back uprights
	for side in [-1, 1]:
		var px: float = side * (w / 2 + 0.13)
		bar(r, Vector3(side * w / 2, 0.45, -d / 2), Vector3(px + side * 0.08, 0.45, -d / 2), 0.025)
		plate(r, 20, Vector3(px, 0.45, -d / 2), "x")
	barbell(r, Vector3(0, 1.5, d / 2 + 0.08), [20, 10])
	return r


static func flat_bench(parent: Node3D, pos: Vector3, rot_y := 0.0, incline := 0.0) -> Node3D:
	var root := B.group_node(parent, "Bench", pos, rot_y)
	var pad := B.group_node(root, "Pad", Vector3(0, 0.45, 0))
	pad.rotation_degrees.x = incline
	B.rbox(pad, Vector3(0.34, 0.1, 1.18), Vector3(0, 0.02, 0), PAD, {"bevel": 0.045})
	B.rbox(pad, Vector3(0.3, 0.035, 1.1), Vector3(0, -0.045, 0), RUBBER, {"bevel": 0.01, "collide": false, "outline": false})
	# spine and two T legs
	B.rbox(root, Vector3(0.08, 0.08, 1.0), Vector3(0, 0.36, 0), FRAME, {"bevel": 0.018, "collide": false})
	for z in [-0.42, 0.42]:
		B.rbox(root, Vector3(0.08, 0.36, 0.08), Vector3(0, 0.2, z), FRAME, {"bevel": 0.018})
		B.rbox(root, Vector3(0.52, 0.065, 0.1), Vector3(0, 0.035, z), FRAME_LIGHT, {"bevel": 0.02})
		for x in [-0.27, 0.27]:
			B.rbox(root, Vector3(0.06, 0.07, 0.11), Vector3(x, 0.035, z), RUBBER, {"collide": false, "bevel": 0.02})
	return root


static func bench_press(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := _station(parent, "BenchPress", "bench", pos, rot_y, Vector3(0, 0, 0))
	flat_bench(r, Vector3(0, 0, 0.2))
	for x in [-0.6, 0.6]:
		B.rbox(r, Vector3(0.1, 1.2, 0.1), Vector3(x, 0.62, -0.38), FRAME, {"bevel": 0.022})
		B.rbox(r, Vector3(0.16, 0.07, 0.62), Vector3(x, 0.035, -0.38), FRAME_LIGHT, {"bevel": 0.02})
		var j := B.group_node(r, "JHook", Vector3(x, 1.12, -0.3))
		B.rbox(j, Vector3(0.12, 0.08, 0.15), Vector3.ZERO, ACCENT, {"bevel": 0.025})
		B.rbox(j, Vector3(0.12, 0.09, 0.035), Vector3(0, 0.06, 0.065), ACCENT, {"bevel": 0.012, "collide": false})
	B.rbox(r, Vector3(1.3, 0.08, 0.1), Vector3(0, 0.12, -0.38), FRAME, {"bevel": 0.02, "collide": false})
	barbell(r, Vector3(0, 1.2, -0.26), [20])
	return r


static func deadlift_platform(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := _station(parent, "DeadliftPlatform", "deadlift", pos, rot_y, Vector3(0, 0.06, 0.3))
	B.rbox(r, Vector3(1.2, 0.06, 2.4), Vector3(0, 0.03, 0), P.WOOD, {"bevel": 0.015})
	for x in [-1.05, 1.05]:
		B.rbox(r, Vector3(0.9, 0.06, 2.4), Vector3(x, 0.03, 0), RUBBER, {"bevel": 0.015})
	# painted chalk line for where to stand
	B.box(r, Vector3(0.9, 0.004, 0.04), Vector3(0, 0.062, 0.15), Color.WHITE, {"collide": false, "outline": false})
	barbell(r, Vector3(0, 0.06 + plate_radius(20), 0), [20, 20])
	return r


static func dumbbell_rack(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := _station(parent, "DumbbellRack", "dumbbell", pos, rot_y, Vector3(0, 0, 0.7))
	var length := 2.2
	# A-frame ends + middle
	for x in [-length / 2, 0.0, length / 2]:
		tube(r, Vector3(x, 0.03, 0.28), Vector3(x, 0.98, -0.02), 0.08, FRAME, {"collide": true})
		tube(r, Vector3(x, 0.03, -0.3), Vector3(x, 0.98, -0.1), 0.08, FRAME, {"collide": false})
		B.rbox(r, Vector3(0.1, 0.06, 0.72), Vector3(x, 0.03, 0), FRAME_LIGHT, {"bevel": 0.018})
	# two sloped trays with red lips
	for tier in [[0.6, 0.1], [0.9, -0.06]]:
		var tray := B.group_node(r, "Tray", Vector3(0, tier[0], tier[1]))
		tray.rotation_degrees.x = -14
		B.rbox(tray, Vector3(length + 0.1, 0.05, 0.3), Vector3.ZERO, FRAME_LIGHT, {"bevel": 0.015})
		B.rbox(tray, Vector3(length + 0.1, 0.07, 0.04), Vector3(0, 0.04, 0.16), PAD, {"bevel": 0.015, "collide": false})
	var weights := [5, 7, 10, 12, 15, 17, 20, 22, 25, 30]
	for i in weights.size():
		var row := 0 if i < 5 else 1
		var x := -0.84 + (i % 5) * 0.42
		var y := 0.69 if row == 0 else 0.99
		var z := 0.09 if row == 0 else -0.07
		dumbbell(r, Vector3(x, y, z), weights[i], "x")
	return r


static func treadmill(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := _station(parent, "Treadmill", "treadmill", pos, rot_y, Vector3(0, 0.25, 0.2))
	B.rbox(r, Vector3(0.86, 0.2, 1.95), Vector3(0, 0.12, 0.05), FRAME, {"bevel": 0.05})
	for x in [-0.37, 0.37]:
		B.rbox(r, Vector3(0.12, 0.06, 1.9), Vector3(x, 0.24, 0.05), ORANGE, {"bevel": 0.025, "collide": false})
	B.rbox(r, Vector3(0.6, 0.02, 1.7), Vector3(0, 0.225, 0.1), RUBBER, {"collide": false, "bevel": 0.008, "outline": false})
	for z in [-0.5, 0.0, 0.5]:
		B.box(r, Vector3(0.58, 0.003, 0.03), Vector3(0, 0.237, z + 0.1), Color("3a3d4a"), {"collide": false, "outline": false})
	# motor hood at the front
	B.rbox(r, Vector3(0.9, 0.26, 0.36), Vector3(0, 0.18, -0.9), ORANGE, {"bevel": 0.08})
	# uprights, console, handles
	for x in [-0.4, 0.4]:
		tube(r, Vector3(x, 0.25, -0.88), Vector3(x, 1.22, -0.98), 0.075, FRAME, {"collide": true})
		bar(r, Vector3(x, 1.08, -0.92), Vector3(x, 1.08, -0.45), 0.028)
		B.mesh(r, K.soft_cylinder(0.034, 0.22, 0.5), Vector3(x, 1.08, -0.56), RUBBER, {"rot": Vector3(90, 0, 0), "outline": false})
	var console := B.group_node(r, "Console", Vector3(0, 1.32, -0.98))
	console.rotation_degrees.x = -28
	B.rbox(console, Vector3(0.86, 0.3, 0.12), Vector3.ZERO, ORANGE, {"bevel": 0.04})
	B.rbox(console, Vector3(0.5, 0.16, 0.02), Vector3(0, 0.01, 0.06), P.NEON_CYAN, {"collide": false, "outline": false, "emission": 1.6, "bevel": 0.006})
	for x in [-0.33, 0.33]:
		B.mesh(console, K.soft_cylinder(0.035, 0.02, 0.3), Vector3(x, 0, 0.065), PAD, {"rot": Vector3(90, 0, 0), "outline": false, "emission": 0.6})
	return r


static func pullup_dip_station(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := _station(parent, "PullupStation", "pullup", pos, rot_y, Vector3(0, 0, 0.4))
	for x in [-0.55, 0.55]:
		B.rbox(r, Vector3(0.1, 2.3, 0.1), Vector3(x, 1.17, 0), FRAME, {"bevel": 0.022})
		B.rbox(r, Vector3(0.14, 0.07, 1.1), Vector3(x, 0.035, 0), FRAME_LIGHT, {"bevel": 0.02})
		for z in [-0.55, 0.55]:
			B.rbox(r, Vector3(0.15, 0.08, 0.06), Vector3(x, 0.04, z), RUBBER, {"collide": false, "bevel": 0.02})
		# dip handles with yellow grips
		bar(r, Vector3(x, 1.25, 0.0), Vector3(x * 0.55, 1.25, 0.5), 0.03)
		B.mesh(r, K.soft_cylinder(0.038, 0.24, 0.5), Vector3(x * 0.62, 1.25, 0.42), ACCENT, {"rot": Vector3(90, 0, 0)}).rotation_degrees.y = -x * 25.0
	B.rbox(r, Vector3(1.2, 0.1, 0.1), Vector3(0, 2.3, -0.02), FRAME, {"bevel": 0.022})
	bar(r, Vector3(-0.75, 2.3, 0.14), Vector3(0.75, 2.3, 0.14), 0.026)
	for x in [-0.7, 0.7]:
		B.mesh(r, K.soft_cylinder(0.036, 0.16, 0.5), Vector3(x, 2.3, 0.14), ACCENT, {"rot": Vector3(0, 0, 90)})
	# back pad on a crossbar between the uprights
	B.rbox(r, Vector3(1.0, 0.08, 0.08), Vector3(0, 1.35, -0.02), FRAME, {"bevel": 0.018, "collide": false})
	B.rbox(r, Vector3(0.5, 0.36, 0.08), Vector3(0, 1.38, 0.05), PAD, {"bevel": 0.035})
	return r


static func plate_tree(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := B.group_node(parent, "PlateTree", pos, rot_y)
	B.rbox(r, Vector3(0.62, 0.06, 0.62), Vector3(0, 0.03, 0), FRAME_LIGHT, {"bevel": 0.02})
	B.rbox(r, Vector3(0.08, 1.35, 0.08), Vector3(0, 0.7, 0), FRAME, {"bevel": 0.018})
	B.mesh(r, K.soft_cylinder(0.035, 0.08, 0.5), Vector3(0, 1.4, 0), ACCENT, {})
	var pegs := [[0.35, 25, 1], [0.35, 25, -1], [0.75, 20, 1], [0.75, 15, -1], [1.1, 10, 1], [1.1, 5, -1]]
	for p in pegs:
		bar(r, Vector3(0, p[0], 0), Vector3(0.3 * p[2], p[0] + 0.03, 0), 0.022)
		plate(r, p[1], Vector3(0.14 * p[2], p[0] + 0.014, 0), "x")
	return r


## Kit visual for a Blender-made loose prop, sized to its bounding box so the
## physics shape still matches. Returns null for items without a kit version.
static func art_visual(item: String, aabb: AABB) -> Node3D:
	var root := Node3D.new()
	root.name = "KitVisual"
	var c := aabb.get_center()
	if item.begins_with("Plate_"):
		var kg := int(item.trim_prefix("Plate_").trim_suffix("kg").replace("_", ""))
		if item == "Plate_2_5kg":
			kg = 5
		plate_sized(root, minf(aabb.size.y, aabb.size.z) * 0.5, aabb.size.x, P.PLATE_COLORS.get(kg, Color("f1f1f1")), c, "x")
	elif item.begins_with("Dumbbell_"):
		var kg := int(item.trim_prefix("Dumbbell_").trim_suffix("kg"))
		var d := dumbbell(root, c, kg, "x")
		var natural := 0.13 + (0.055 + kg * 0.0022) * 2.0
		d.scale = Vector3.ONE * (aabb.size.x / natural)
	elif item.begins_with("Kettlebell"):
		kettlebell(root, Vector3(c.x, aabb.position.y, c.z), Color("e63946"), aabb.size.y / 0.32)
	else:
		root.free()
		return null
	return root


static func mirror_wall(parent: Node3D, pos: Vector3, width: float, height: float, rot_y := 0.0) -> Node3D:
	var r := B.group_node(parent, "MirrorWall", pos, rot_y)
	r.add_to_group("mirror")
	var frame := 0.09
	B.box(r, Vector3(width + frame * 2, frame, 0.08), Vector3(0, height + 0.4 + frame / 2, 0), P.MIRROR_FRAME)
	B.box(r, Vector3(width + frame * 2, frame, 0.08), Vector3(0, 0.4 - frame / 2, 0), P.MIRROR_FRAME)
	for x in [-width / 2 - frame / 2, width / 2 + frame / 2]:
		B.box(r, Vector3(frame, height + frame * 2, 0.08), Vector3(x, 0.4 + height / 2, 0), P.MIRROR_FRAME)
	var glass := B.quad(r, Vector2(width, height), Vector3(0, 0.4 + height / 2, 0.01), P.mirror())
	glass.name = "MirrorGlass"
	B.box(r, Vector3(width, height, 0.02), Vector3(0, 0.4 + height / 2, -0.02), P.STEEL_DARK, {"outline": false})
	# Static reflection of the room. Real-time player reflections are a posing-module job.
	var probe := ReflectionProbe.new()
	probe.name = "MirrorProbe"
	probe.size = Vector3(10, 3.6, 12)
	probe.position = Vector3(0, 1.4, 5.5)
	probe.box_projection = true
	probe.interior = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	r.add_child(probe)
	return r


static func fridge(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := B.group_node(parent, "ProteinFridge", pos, rot_y)
	r.add_to_group("food_spot")
	B.box(r, Vector3(0.75, 1.75, 0.7), Vector3(0, 0.875, 0), P.FRIDGE)
	B.box(r, Vector3(0.04, 0.5, 0.05), Vector3(-0.3, 1.1, 0.37), P.STEEL, {"metal": true, "collide": false})
	B.box(r, Vector3(0.73, 0.02, 0.02), Vector3(0, 1.25, 0.355), P.STEEL_DARK, {"collide": false, "outline": false})
	B.label(r, "PROTEIN", Vector3(0.05, 1.5, 0.36), Color("ff5fa2"), 40)
	B.label(r, "(and chicken)", Vector3(0.05, 1.36, 0.37), Color("2d7dd2"), 24)
	B.marker(r, "UsePoint", Vector3(0, 0, 0.8), "station_use_point", {"station": "eat"})
	return r


static func boombox(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := B.group_node(parent, "Boombox", pos, rot_y)
	r.add_to_group("music_source")
	B.box(r, Vector3(0.6, 0.32, 0.18), Vector3(0, 0.16, 0), Color("b23cff"))
	for x in [-0.17, 0.17]:
		B.cylinder(r, 0.1, 0.03, Vector3(x, 0.16, 0.09), P.PAD_BLACK, "z", {"collide": false})
		B.cylinder(r, 0.04, 0.035, Vector3(x, 0.16, 0.095), P.NEON_CYAN, "z", {"collide": false, "outline": false, "emission": 1.5})
	B.box(r, Vector3(0.5, 0.03, 0.03), Vector3(0, 0.38, 0), P.STEEL, {"collide": false, "metal": true})
	return r


static func whiteboard(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := B.group_node(parent, "Whiteboard", pos, rot_y)
	r.add_to_group("whiteboard")
	B.box(r, Vector3(1.4, 0.9, 0.04), Vector3.ZERO, Color.WHITE)
	B.label(r, "LEG DAY\n(no skipping)", Vector3(0, 0.14, 0.03), Color("e63946"), 22, {"outline_size": 6})
	B.label(r, "PR: ???", Vector3(0, -0.33, 0.03), Color("1d70d6"), 20, {"outline_size": 6})
	return r


static func big_fan(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := B.group_node(parent, "BigFan", pos, rot_y)
	B.cylinder(r, 0.22, 0.05, Vector3(0, 0.025, 0), P.PAD_BLACK)
	B.cylinder(r, 0.03, 1.1, Vector3(0, 0.55, 0), P.STEEL, "y", {"metal": true, "outline": false})
	B.cylinder(r, 0.38, 0.12, Vector3(0, 1.25, 0), P.NEON_CYAN, "z", {"collide": false})
	var blades := B.group_node(r, "Blades", Vector3(0, 1.25, 0.07))
	blades.set_meta("spin_speed", 8.0)
	blades.add_to_group("spinner")
	for i in 3:
		B.box(blades, Vector3(0.08, 0.32, 0.01), Vector3(0, 0.17, 0).rotated(Vector3.BACK, i * TAU / 3), Color.WHITE, {"collide": false, "rot": Vector3(0, 0, rad_to_deg(i * TAU / 3))})
	return r


## Loose physics props for the chaos module to throw around.
static func loose_plate(parent: Node3D, kg: int, pos: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "LoosePlate%d" % kg
	body.mass = float(kg)
	body.add_to_group("loose_prop")
	var cs := CollisionShape3D.new()
	var s := CylinderShape3D.new()
	s.radius = plate_radius(kg)
	s.height = plate_thickness(kg)
	cs.shape = s
	body.add_child(cs)
	var visual := plate(body, kg, Vector3.ZERO, "y")
	visual.rotation_degrees = Vector3.ZERO
	body.position = pos
	parent.add_child(body)
	return body


static func medicine_ball(parent: Node3D, pos: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "MedicineBall"
	body.mass = 6.0
	body.add_to_group("loose_prop")
	var cs := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.18
	cs.shape = s
	body.add_child(cs)
	B.sphere(body, 0.18, Vector3.ZERO, Color("ffc93c"), {"collide": false})
	body.position = pos
	parent.add_child(body)
	return body
