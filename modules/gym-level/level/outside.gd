## The small suburban block around the garage: driveway, yards, street, neighbours.
extends RefCounted

const B := preload("res://modules/gym-level/level/builder.gd")
const P := preload("res://modules/gym-level/level/palette.gd")


static func build(root: Node3D) -> void:
	var o := B.group_node(root, "Outside")
	# Ground
	B.box(o, Vector3(240, 0.1, 240), Vector3(0, -0.11, 0), P.GRASS, {"outline": false, "name": "Grass"})
	for i in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = i * 7919
		var p := Vector3(rng.randf_range(-30, 30), -0.055, rng.randf_range(-25, 9))
		if abs(p.x) < 7 and p.z > -13:
			continue
		B.box(o, Vector3(rng.randf_range(1, 3), 0.01, rng.randf_range(1, 3)), p, P.GRASS_DARK, {"collide": false, "outline": false})
	# Driveway + path
	B.box(o, Vector3(8, 0.08, 8), Vector3(0, -0.042, 4), P.CONCRETE, {"outline": false, "name": "Driveway"})   # 2 mm under the garage slab so the two tops don't fight
	for z in [2.0, 4.0, 6.0]:
		B.box(o, Vector3(8, 0.005, 0.04), Vector3(0, 0.002, z), Color("aaa49b"), {"collide": false, "outline": false})
	# Sidewalks, curb, street
	B.box(o, Vector3(90, 0.14, 2), Vector3(0, -0.03, 9), P.CONCRETE, {"outline": false, "name": "SidewalkNear"})
	B.box(o, Vector3(90, 0.14, 2), Vector3(0, -0.03, 21), P.CONCRETE, {"outline": false, "name": "SidewalkFar"})
	B.box(o, Vector3(90, 0.1, 10), Vector3(0, -0.07, 15), P.ASPHALT, {"outline": false, "name": "Street"})
	for x in range(-44, 45, 4):
		B.box(o, Vector3(2, 0.005, 0.18), Vector3(x, -0.018, 15), P.LANE, {"collide": false, "outline": false})
	# Neighbour houses (left, right, across the street)
	house(o, Vector3(-15, 0, -4), 0.0, Color("8ecae6"), Color("e76f51"))
	house(o, Vector3(15, 0, -4), 0.0, Color("ffb4a2"), Color("6d597a"))
	house(o, Vector3(-9, 0, 28), 180.0, Color("caffbf"), Color("3a86ff"))
	house(o, Vector3(9, 0, 28), 180.0, Color("fdffb6"), Color("ef476f"))
	# Fences between yards
	fence(o, Vector3(-8, 0, -14), Vector3(-8, 0, 7.5))
	fence(o, Vector3(8, 0, -14), Vector3(8, 0, 7.5))
	fence(o, Vector3(-8, 0, -14), Vector3(8, 0, -14))
	# Trees, lamps, street furniture
	for t in [Vector3(-6, 0, 7), Vector3(6.5, 0, 6.5), Vector3(-20, 0, 8), Vector3(21, 0, 7.5), Vector3(-3, 0, 23), Vector3(17, 0, 23), Vector3(-6.5, 0, -12), Vector3(6.8, 0, -11.5)]:
		tree(o, t)
	for x in [-12.0, 12.0]:
		street_lamp(o, Vector3(x, 0, 9.6))
	mailbox(o, Vector3(4.6, 0, 8.3))
	hydrant(o, Vector3(-4.8, 0, 9.4))
	trash_cans(o, Vector3(-5.7, 0, 0.6))
	car(o, Vector3(-7, 0, 12.4), 90.0, Color("06d6a0"))
	car(o, Vector3(13, 0, 17.6), -90.0, Color("ff9f1c"))
	# Off to the side: centred over the door it covered the IRON DISTRICT sign.
	hoop(o, Vector3(4.25, 2.55, 0.05))


static func house(parent: Node3D, pos: Vector3, rot_y: float, wall: Color, roof: Color) -> void:
	var h := B.group_node(parent, "House", pos, rot_y)
	B.box(h, Vector3(9, 4, 8), Vector3(0, 2, 0), wall)
	B.prism(h, Vector3(9.8, 2.4, 8.8), Vector3(0, 5.2, 0), roof, {"rot": Vector3(0, 90, 0)})
	B.box(h, Vector3(1.1, 2.1, 0.1), Vector3(0, 1.05, 4.02), Color("8d5524"))
	B.sphere(h, 0.06, Vector3(0.35, 1.05, 4.1), Color("ffd23f"), {"collide": false})
	for x in [-2.8, 2.8]:
		B.box(h, Vector3(1.6, 1.2, 0.08), Vector3(x, 2.3, 4.02), Color.WHITE)
		B.box(h, Vector3(1.4, 1.0, 0.04), Vector3(x, 2.3, 4.07), Color.WHITE, {"collide": false, "material": P.glass()})
	B.box(h, Vector3(0.7, 1.4, 0.7), Vector3(2.5, 5.3, -1.5), Color("9c6644"))


static func fence(parent: Node3D, a: Vector3, b: Vector3) -> void:
	var f := B.group_node(parent, "Fence")
	var d := b - a
	var length := d.length()
	var dir := d.normalized()
	var rot_y := rad_to_deg(atan2(-dir.z, dir.x))
	var mid := (a + b) / 2
	B.box(f, Vector3(length, 0.08, 0.05), mid + Vector3(0, 0.5, 0), Color.WHITE, {"rot": Vector3(0, rot_y, 0)})
	B.box(f, Vector3(length, 0.08, 0.05), mid + Vector3(0, 0.9, 0), Color.WHITE, {"rot": Vector3(0, rot_y, 0), "collide": false})
	var n := int(length / 0.6)
	for i in n + 1:
		B.box(f, Vector3(0.1, 1.1, 0.04), a + dir * (i * length / n) + Vector3(0, 0.55, 0), Color.WHITE, {"collide": false, "rot": Vector3(0, rot_y, 0)})


static func tree(parent: Node3D, pos: Vector3) -> void:
	var t := B.group_node(parent, "Tree", pos)
	B.cylinder(t, 0.22, 2.4, Vector3(0, 1.2, 0), Color("8d5a3b"), "y", {"bottom_radius": 0.3})
	B.sphere(t, 1.4, Vector3(0, 3.2, 0), Color("52b788"), {"collide": false})
	B.sphere(t, 1.0, Vector3(0.8, 3.9, 0.3), Color("74c69d"), {"collide": false})
	B.sphere(t, 0.9, Vector3(-0.7, 3.8, -0.4), Color("40916c"), {"collide": false})


static func street_lamp(parent: Node3D, pos: Vector3) -> void:
	var l := B.group_node(parent, "StreetLamp", pos)
	B.cylinder(l, 0.08, 5, Vector3(0, 2.5, 0), P.STEEL_DARK, "y", {"metal": true})
	B.box(l, Vector3(0.12, 0.12, 1.2), Vector3(0, 5, 0.6), P.STEEL_DARK, {"collide": false, "metal": true})
	B.sphere(l, 0.22, Vector3(0, 4.85, 1.15), Color("fff3b0"), {"collide": false, "emission": 3.0})
	var light := OmniLight3D.new()
	light.name = "LampLight"
	light.position = Vector3(0, 4.6, 1.15)
	light.omni_range = 9
	light.light_energy = 0.0   # switched on at night
	light.light_color = Color("ffe8a8")
	light.add_to_group("night_light")
	l.add_child(light)


static func mailbox(parent: Node3D, pos: Vector3) -> void:
	var m := B.group_node(parent, "Mailbox", pos)
	B.box(m, Vector3(0.08, 1.0, 0.08), Vector3(0, 0.5, 0), P.WOOD)
	B.box(m, Vector3(0.3, 0.3, 0.5), Vector3(0, 1.1, 0), Color("3a86ff"))
	B.box(m, Vector3(0.03, 0.2, 0.08), Vector3(0.17, 1.25, -0.1), Color("e63946"), {"collide": false})


static func hydrant(parent: Node3D, pos: Vector3) -> void:
	var h := B.group_node(parent, "Hydrant", pos)
	B.cylinder(h, 0.16, 0.65, Vector3(0, 0.32, 0), Color("e63946"))
	B.sphere(h, 0.16, Vector3(0, 0.66, 0), Color("e63946"), {"collide": false})
	B.cylinder(h, 0.06, 0.45, Vector3(0, 0.4, 0), Color("ffd23f"), "x", {"collide": false})


static func trash_cans(parent: Node3D, pos: Vector3) -> void:
	var t := B.group_node(parent, "TrashCans", pos)
	B.cylinder(t, 0.32, 1.0, Vector3(0, 0.5, 0), Color("2a9d8f"))
	B.cylinder(t, 0.32, 1.0, Vector3(0, 0.5, -0.75), Color("264653"))
	B.cylinder(t, 0.35, 0.06, Vector3(0, 1.03, 0), Color("2a9d8f"), "y", {"collide": false})


static func car(parent: Node3D, pos: Vector3, rot_y: float, color: Color) -> void:
	var c := B.group_node(parent, "Car", pos, rot_y)
	B.box(c, Vector3(4.0, 0.8, 1.8), Vector3(0, 0.75, 0), color)
	B.box(c, Vector3(2.2, 0.7, 1.6), Vector3(-0.2, 1.5, 0), color)
	B.box(c, Vector3(2.0, 0.55, 1.62), Vector3(-0.2, 1.5, 0), Color.WHITE, {"collide": false, "material": P.glass()})
	for x in [-1.3, 1.3]:
		for z in [-0.85, 0.85]:
			B.cylinder(c, 0.38, 0.28, Vector3(x, 0.38, z), P.PAD_BLACK, "z", {"collide": false})
	B.box(c, Vector3(0.05, 0.2, 0.4), Vector3(2.0, 0.85, 0.55), Color("fff3b0"), {"collide": false, "emission": 1.0})
	B.box(c, Vector3(0.05, 0.2, 0.4), Vector3(2.0, 0.85, -0.55), Color("fff3b0"), {"collide": false, "emission": 1.0})


static func hoop(parent: Node3D, pos: Vector3) -> void:
	var h := B.group_node(parent, "Hoop", pos)
	B.box(h, Vector3(1.2, 0.8, 0.05), Vector3(0, 0, 0.25), Color.WHITE)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.2
	rim.outer_radius = 0.23
	var mi := MeshInstance3D.new()
	mi.mesh = rim
	mi.material_override = P.mat(Color("ff6b35"))
	mi.position = Vector3(0, -0.3, 0.5)
	h.add_child(mi)
