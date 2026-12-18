## Gym equipment built from primitives. Each function builds one piece into `parent`
## at local `pos` / `rot_y` (degrees) and returns its root Node3D.
## Stations get group "exercise_station", meta "station" (String) and a child
## Marker3D "UsePoint" showing where the player stands to use it.
extends RefCounted

const B := preload("res://modules/gym-level/level/builder.gd")
const P := preload("res://modules/gym-level/level/palette.gd")

const BAR_R := 0.028          # chunky cartoon barbell
const NO_INK := {"outline": false}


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


## One bumper plate lying along `axis` (its hole axis).
static func plate(parent: Node3D, kg: int, pos: Vector3, axis := "x") -> Node3D:
	var col: Color = P.PLATE_COLORS.get(kg, P.STEEL)
	var p := B.cylinder(parent, plate_radius(kg), plate_thickness(kg), pos, col, axis, {"collide": false, "segments": 20})
	# little steel hub so it reads as a plate, not a hockey puck
	B.cylinder(p, 0.05, plate_thickness(kg) + 0.01, Vector3.ZERO, P.STEEL, "y", {"collide": false, "outline": false, "metal": true, "rot": Vector3.ZERO})
	return p


## Barbell along local X, centred on `pos`. `plates` lists kg per side, inside-out.
static func barbell(parent: Node3D, pos: Vector3, plates: Array = []) -> Node3D:
	var root := B.group_node(parent, "Barbell", pos)
	root.add_to_group("barbell")
	B.cylinder(root, BAR_R, 2.2, Vector3.ZERO, P.STEEL, "x", {"collide": false, "metal": true, "outline": false})
	for side in [-1, 1]:
		B.cylinder(root, 0.045, 0.42, Vector3(side * 0.92, 0, 0), P.STEEL, "x", {"collide": false, "metal": true})
		B.cylinder(root, 0.07, 0.03, Vector3(side * 0.69, 0, 0), P.STEEL_DARK, "x", {"collide": false, "metal": true})
		var x := 0.72
		for kg in plates:
			var t := plate_thickness(kg)
			plate(root, kg, Vector3(side * (x + t / 2), 0, 0))
			x += t + 0.004
	return root


static func dumbbell(parent: Node3D, pos: Vector3, kg: int, axis := "x") -> Node3D:
	var root := B.group_node(parent, "Dumbbell%d" % kg, pos)
	var head_r := 0.05 + kg * 0.0025
	var handle := 0.14
	var head_len := 0.05 + kg * 0.002
	var rot := Vector3(0, 0, 90) if axis == "x" else Vector3(90, 0, 0)
	var dir := Vector3.RIGHT if axis == "x" else Vector3.BACK
	B.cylinder(root, 0.018, handle + head_len * 2, Vector3.ZERO, P.STEEL, axis, {"collide": false, "metal": true, "outline": false, "rot": rot})
	for side in [-1, 1]:
		B.cylinder(root, head_r, head_len, dir * side * (handle / 2 + head_len / 2), P.PAD_BLACK, axis, {"collide": false, "segments": 6, "rot": rot})
	return root


static func kettlebell(parent: Node3D, pos: Vector3, color: Color) -> Node3D:
	var root := B.group_node(parent, "Kettlebell", pos)
	B.sphere(root, 0.13, Vector3(0, 0.12, 0), color, {"collide": false})
	var t := TorusMesh.new()
	t.inner_radius = 0.07
	t.outer_radius = 0.095
	var h := MeshInstance3D.new()
	h.mesh = t
	h.material_override = P.mat(P.PAD_BLACK)
	h.position = Vector3(0, 0.28, 0)
	h.rotation_degrees = Vector3(90, 0, 0)
	root.add_child(h)
	return root


# ---------------------------------------------------------------- stations

static func squat_rack(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := _station(parent, "SquatRack", "squat", pos, rot_y, Vector3(0, 0, 0.2))
	var w := 1.25
	var d := 1.2
	var h := 2.35
	for x in [-w / 2, w / 2]:
		for z in [-d / 2, d / 2]:
			B.box(r, Vector3(0.09, h, 0.09), Vector3(x, h / 2, z), P.RACK_RED)
		B.box(r, Vector3(0.09, 0.09, d), Vector3(x, h - 0.05, 0), P.RACK_RED)
		B.box(r, Vector3(0.12, 0.06, d + 0.2), Vector3(x, 0.03, 0), P.RACK_RED)
		# J-hooks and safety arms
		B.box(r, Vector3(0.1, 0.08, 0.14), Vector3(x, 1.4, d / 2 + 0.06), P.STEEL_DARK, {"metal": true})
		B.box(r, Vector3(0.07, 0.07, d + 0.3), Vector3(x, 0.75, 0), P.STEEL, {"metal": true})
	B.box(r, Vector3(w, 0.09, 0.09), Vector3(0, h - 0.05, -d / 2), P.RACK_RED)
	# pull-up bar across the front top
	B.cylinder(r, 0.025, w + 0.25, Vector3(0, h + 0.02, d / 2 + 0.05), P.STEEL, "x", {"metal": true, "outline": false})
	barbell(r, Vector3(0, 1.47, d / 2 + 0.04), [20, 10])
	B.label(r, "SQUAT", Vector3(0, h + 0.3, -d / 2), Color.WHITE, 36)
	return r


static func flat_bench(parent: Node3D, pos: Vector3, rot_y := 0.0, incline := 0.0) -> Node3D:
	var root := B.group_node(parent, "Bench", pos, rot_y)
	B.box(root, Vector3(0.32, 0.08, 1.15), Vector3(0, 0.44, 0), P.BENCH_BLUE, {"rot": Vector3(incline, 0, 0)})
	B.box(root, Vector3(0.08, 0.4, 0.08), Vector3(0, 0.2, 0.45), P.STEEL_DARK, {"metal": true})
	B.box(root, Vector3(0.08, 0.4, 0.08), Vector3(0, 0.2, -0.45), P.STEEL_DARK, {"metal": true})
	B.box(root, Vector3(0.5, 0.05, 0.08), Vector3(0, 0.025, 0.45), P.STEEL_DARK, {"metal": true})
	B.box(root, Vector3(0.5, 0.05, 0.08), Vector3(0, 0.025, -0.45), P.STEEL_DARK, {"metal": true})
	B.box(root, Vector3(0.06, 0.06, 0.95), Vector3(0, 0.1, 0), P.STEEL_DARK, {"collide": false, "metal": true})
	return root


static func bench_press(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := _station(parent, "BenchPress", "bench", pos, rot_y, Vector3(0, 0, 0))
	flat_bench(r, Vector3(0, 0, 0.2))
	for x in [-0.6, 0.6]:
		B.box(r, Vector3(0.08, 1.15, 0.08), Vector3(x, 0.575, -0.35), P.RACK_RED)
		B.box(r, Vector3(0.12, 0.05, 0.5), Vector3(x, 0.025, -0.35), P.RACK_RED)
		B.box(r, Vector3(0.09, 0.08, 0.12), Vector3(x, 1.08, -0.28), P.STEEL_DARK, {"metal": true})
	barbell(r, Vector3(0, 1.15, -0.26), [20])
	B.label(r, "BENCH", Vector3(0, 1.55, -0.35), Color.WHITE, 36)
	return r


static func deadlift_platform(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := _station(parent, "DeadliftPlatform", "deadlift", pos, rot_y, Vector3(0, 0.05, 0.3))
	B.box(r, Vector3(1.2, 0.05, 2.4), Vector3(0, 0.025, 0), P.WOOD)
	for x in [-1.05, 1.05]:
		B.box(r, Vector3(0.9, 0.05, 2.4), Vector3(x, 0.025, 0), P.PAD_BLACK)
	barbell(r, Vector3(0, 0.05 + plate_radius(20), 0), [20, 20])
	return r


static func dumbbell_rack(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := _station(parent, "DumbbellRack", "dumbbell", pos, rot_y, Vector3(0, 0, 0.7))
	var length := 2.2
	B.box(r, Vector3(length, 0.06, 0.32), Vector3(0, 0.55, 0.05), P.STEEL_DARK, {"metal": true, "rot": Vector3(-12, 0, 0)})
	B.box(r, Vector3(length, 0.06, 0.32), Vector3(0, 0.85, -0.1), P.STEEL_DARK, {"metal": true, "rot": Vector3(-12, 0, 0)})
	for x in [-length / 2, 0.0, length / 2]:
		B.box(r, Vector3(0.07, 0.9, 0.5), Vector3(x, 0.45, 0), P.RACK_RED)
	var weights := [5, 7, 10, 12, 15, 17, 20, 22, 25, 30]
	for i in weights.size():
		var row := 0 if i < 5 else 1
		var x := -0.85 + (i % 5) * 0.42
		var y := 0.65 if row == 0 else 0.95
		var z := 0.07 if row == 0 else -0.08
		dumbbell(r, Vector3(x, y, z), weights[i], "x")
	return r


static func treadmill(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := _station(parent, "Treadmill", "treadmill", pos, rot_y, Vector3(0, 0.25, 0.2))
	B.box(r, Vector3(0.85, 0.22, 1.9), Vector3(0, 0.11, 0), P.TREAD_ORANGE)
	B.box(r, Vector3(0.6, 0.03, 1.7), Vector3(0, 0.235, 0.05), P.PAD_BLACK, {"collide": false})
	for x in [-0.38, 0.38]:
		B.box(r, Vector3(0.06, 1.2, 0.06), Vector3(x, 0.8, -0.85), P.STEEL_DARK, {"metal": true, "rot": Vector3(-10, 0, 0)})
		B.box(r, Vector3(0.05, 0.05, 0.5), Vector3(x, 1.05, -0.6), P.STEEL, {"metal": true})
	B.box(r, Vector3(0.8, 0.32, 0.12), Vector3(0, 1.4, -0.95), P.TREAD_ORANGE, {"rot": Vector3(-30, 0, 0)})
	B.box(r, Vector3(0.55, 0.18, 0.02), Vector3(0, 1.42, -0.88), P.NEON_CYAN, {"collide": false, "outline": false, "emission": 2.0, "rot": Vector3(-30, 0, 0)})
	return r


static func pullup_dip_station(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := _station(parent, "PullupStation", "pullup", pos, rot_y, Vector3(0, 0, 0.4))
	for x in [-0.55, 0.55]:
		B.box(r, Vector3(0.08, 2.3, 0.08), Vector3(x, 1.15, 0), P.BENCH_BLUE)
		B.box(r, Vector3(0.1, 0.05, 1.0), Vector3(x, 0.025, 0), P.BENCH_BLUE)
		B.box(r, Vector3(0.06, 0.06, 0.45), Vector3(x * 0.55, 1.25, 0.25), P.STEEL, {"metal": true})
	B.cylinder(r, 0.025, 1.3, Vector3(0, 2.25, 0.05), P.STEEL, "x", {"metal": true, "outline": false})
	B.box(r, Vector3(0.6, 0.06, 0.35), Vector3(0, 1.0, -0.15), P.PAD_BLACK)
	return r


static func plate_tree(parent: Node3D, pos: Vector3, rot_y := 0.0) -> Node3D:
	var r := B.group_node(parent, "PlateTree", pos, rot_y)
	B.box(r, Vector3(0.6, 0.05, 0.6), Vector3(0, 0.025, 0), P.STEEL_DARK, {"metal": true})
	B.box(r, Vector3(0.07, 1.3, 0.07), Vector3(0, 0.65, 0), P.STEEL_DARK, {"metal": true})
	var pegs := [[0.35, 25, 1], [0.35, 25, -1], [0.75, 20, 1], [0.75, 15, -1], [1.1, 10, 1], [1.1, 5, -1]]
	for p in pegs:
		B.cylinder(r, 0.022, 0.3, Vector3(0.15 * p[2], p[0], 0), P.STEEL, "x", {"collide": false, "metal": true, "outline": false})
		plate(r, p[1], Vector3(0.12 * p[2], p[0] + plate_radius(p[1]) - 0.06, 0), "x")
	return r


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
	B.label(r, "(and chicken)", Vector3(0.05, 1.38, 0.36), Color("2d7dd2"), 24)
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
	B.label(r, "LEG DAY\n(no skipping)", Vector3(0, 0.12, 0.03), Color("e63946"), 40)
	B.label(r, "PR: ???", Vector3(0, -0.28, 0.03), Color("1d70d6"), 32)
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
