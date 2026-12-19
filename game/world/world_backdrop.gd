class_name WorldBackdrop
extends Node3D
## Everything past the little block the gym-level module builds: the street keeps
## going into the haze, more houses line it, tree lines and hills fill the
## distance, a tiny town skyline and water tower sit on the horizon, and puffy
## clouds drift overhead.
##
## Frame cost: far things are MultiMeshes (one draw call per kind), have no ink
## outline, no collision and cast no shadows. Only the houses next to the block
## get outlines and collision.

const B := preload("res://modules/gym-level/level/builder.gd")
const P := preload("res://modules/gym-level/level/palette.gd")

const STREET_Z := 15.0          # matches the gym-level street
const NEAR_X := 60.0            # houses closer than this get ink outlines + collision
const HOUSE_WALLS := ["8ecae6", "ffb4a2", "caffbf", "fdffb6", "bde0fe", "ffd6a5", "e4c1f9", "a0e7e5", "f1c0e8", "ffc6ff"]
const HOUSE_ROOFS := ["e76f51", "6d597a", "3a86ff", "ef476f", "457b9d", "8d6e63", "2a9d8f", "b5523b"]

var clouds: MultiMeshInstance3D
var cloud_mat: StandardMaterial3D
var cloud_speed := 0.004        # radians per second the cloud field turns around the gym
## Shared by every house window: WorldLight makes it glow warm at night.
var window_mat: StandardMaterial3D
var porch_mat: StandardMaterial3D
## Positions on the ground where a lamp would pool light at night (for WorldLight).
var lamp_spots: Array[Vector3] = []
var porch_spots: Array[Vector3] = []


func _ready() -> void:
	name = "Backdrop"
	window_mat = StandardMaterial3D.new()
	window_mat.albedo_color = Color("9fd3ff")
	window_mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	window_mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
	window_mat.roughness = 0.2
	window_mat.emission_enabled = true
	window_mat.emission = Color("ffd27a")
	window_mat.emission_energy_multiplier = 0.0
	porch_mat = P.mat(Color("fff3b0"), false, 0.0).duplicate()
	porch_mat.emission_enabled = true
	porch_mat.emission = Color("ffe0a0")
	_ground()
	_street()
	_houses()
	_power_lines()
	_tree_lines()
	_hills()
	_town()
	_clouds()


func _process(delta: float) -> void:
	if clouds:
		clouds.rotate_y(cloud_speed * delta)


# ------------------------------------------------------------------ ground + street

func _ground() -> void:
	# A big ground plane under the gym-level's 240 m lawn so the edge never shows.
	var plane := PlaneMesh.new()
	plane.size = Vector2(1800, 1800)
	var mi := MeshInstance3D.new()
	mi.name = "FarGround"
	mi.mesh = plane
	mi.material_override = P.mat(P.GRASS, false)
	mi.position.y = -0.14
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _street() -> void:
	var s := B.group_node(self, "FarStreet")
	var opts := {"collide": false, "outline": false, "no_shadow": true}
	for side in [-1, 1]:
		var cx: float = side * (45.0 + 380.0)
		B.box(s, Vector3(760, 0.1, 10), Vector3(cx, -0.07, STREET_Z), P.ASPHALT, opts)
		B.box(s, Vector3(760, 0.14, 2), Vector3(cx, -0.03, 9), P.CONCRETE, opts)
		B.box(s, Vector3(760, 0.14, 2), Vector3(cx, -0.03, 21), P.CONCRETE, opts)
	# Lane dashes all the way out (one MultiMesh).
	var xs: Array[float] = []
	var x := 48.0
	while x < 420.0:
		xs.append(x)
		xs.append(-x)
		x += 4.0
	var dash := BoxMesh.new()
	dash.size = Vector3(2, 0.005, 0.18)
	var mm := _multimesh(dash, xs.size(), P.mat(P.LANE, false))
	for i in xs.size():
		mm.multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(xs[i], -0.018, STREET_Z)))
	mm.name = "LaneDashes"
	s.add_child(mm)
	# A cross street on each side so the block reads as a neighbourhood.
	for side in [-1, 1]:
		var cx: float = side * 70.0
		B.box(s, Vector3(10, 0.1, 400), Vector3(cx, -0.075, STREET_Z), P.ASPHALT, opts)
		B.box(s, Vector3(12.5, 0.12, 4), Vector3(cx, -0.06, STREET_Z), P.ASPHALT, opts)


# ------------------------------------------------------------------ houses

func _houses() -> void:
	var h := B.group_node(self, "FarHouses")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	# Back row (same side as the garage) faces the street; front row faces back.
	var x := 27.0
	while x < 190.0:
		for side in [-1, 1]:
			for row in [0, 1]:
				var px: float = side * (x + rng.randf_range(-1.0, 1.0))
				if absf(absf(px) - 70.0) < 9.0:
					continue   # the cross street
				# Across the street the gym-level already has houses at +-9.
				if row == 1 and absf(px) < 15.0:
					continue
				var z := -4.0 if row == 0 else 28.0
				var rot := 0.0 if row == 0 else 180.0
				var wall := Color(HOUSE_WALLS[rng.randi() % HOUSE_WALLS.size()])
				var roof := Color(HOUSE_ROOFS[rng.randi() % HOUSE_ROOFS.size()])
				_house(h, Vector3(px, 0, z + rng.randf_range(-1.5, 1.0)), rot, wall, roof, rng)
		x += rng.randf_range(11.5, 13.5)
	# Across the street, fill in the gap the gym-level left at +-21.
	_house(h, Vector3(21, 0, 28), 180.0, Color("bde0fe"), Color("b5523b"), rng)
	_house(h, Vector3(-21, 0, 28), 180.0, Color("ffd6a5"), Color("457b9d"), rng)


func _house(parent: Node3D, pos: Vector3, rot_y: float, wall: Color, roof: Color, rng: RandomNumberGenerator) -> void:
	var near := absf(pos.x) < NEAR_X
	var o := {"collide": near, "outline": near, "no_shadow": not near}
	var d := {"collide": false, "outline": false, "no_shadow": true}
	var n := B.group_node(parent, "House", pos, rot_y)
	var w := rng.randf_range(8.0, 10.0)
	var ht := 4.0 if rng.randf() < 0.75 else 6.6     # some two-storey houses
	B.box(n, Vector3(w, ht, 8), Vector3(0, ht / 2, 0), wall, o)
	B.prism(n, Vector3(w + 0.8, 2.4, 8.8), Vector3(0, ht + 1.2, 0), roof, o.merged({"rot": Vector3(0, 90, 0)}))
	B.box(n, Vector3(1.1, 2.1, 0.1), Vector3(-w * 0.15, 1.05, 4.02), Color("8d5524"), d)
	for wx in [-w * 0.33, w * 0.2]:
		for wy in ([2.3] if ht < 5.0 else [1.9, 4.6]):
			B.box(n, Vector3(1.5, 1.1, 0.08), Vector3(wx, wy, 4.02), Color.WHITE, d)
			B.box(n, Vector3(1.3, 0.9, 0.06), Vector3(wx, wy, 4.05), Color.WHITE, d.merged({"material": window_mat}))
	if rng.randf() < 0.7:
		B.box(n, Vector3(0.7, 1.4, 0.7), Vector3(w * 0.3, ht + 1.4, -1.5), Color("9c6644"), d)
	# Porch light next to the door (glows at night; WorldLight fakes its light pool).
	B.box(n, Vector3(0.18, 0.26, 0.12), Vector3(-w * 0.15 + 0.8, 2.3, 4.08), Color.WHITE, d.merged({"material": porch_mat}))
	porch_spots.append(pos + Basis(Vector3.UP, deg_to_rad(rot_y)) * Vector3(-w * 0.15 + 0.6, 0.0, 5.0))
	# A little hedge or fence out front for variety.
	if rng.randf() < 0.5:
		B.box(n, Vector3(w * 0.8, 0.7, 0.6), Vector3(0, 0.35, 6.5), Color("40916c"), d)


# ------------------------------------------------------------------ power lines

func _power_lines() -> void:
	var g := B.group_node(self, "PowerLines")
	var z := 21.7
	var xs: Array[float] = []
	var x := -228.0
	while x <= 228.0:
		xs.append(x)
		x += 24.0
	var pole := CylinderMesh.new()
	pole.top_radius = 0.1
	pole.bottom_radius = 0.14
	pole.height = 7.5
	pole.radial_segments = 8
	var bar := BoxMesh.new()
	bar.size = Vector3(0.12, 0.12, 1.8)
	var wood := P.mat(Color("7a5236"), false)
	var poles := _multimesh(pole, xs.size(), wood)
	var bars := _multimesh(bar, xs.size(), wood)
	for i in xs.size():
		poles.multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(xs[i], 3.75, z)))
		bars.multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(xs[i], 7.0, z)))
	g.add_child(poles)
	g.add_child(bars)
	# Two long wires (straight is fine at cartoon scale).
	for wz in [z - 0.7, z + 0.7]:
		B.box(g, Vector3(456, 0.03, 0.03), Vector3(0, 7.08, wz), P.INK, {"collide": false, "outline": false, "no_shadow": true})


# ------------------------------------------------------------------ trees

func _tree_lines() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var spots: Array[Vector3] = []
	# Back yards behind the house rows and a thick belt further out.
	for i in 260:
		var x := rng.randf_range(-260, 260)
		var z := rng.randf_range(-90, -16) if i % 2 == 0 else rng.randf_range(38, 110)
		if absf(x) < 12.0 and z > -20.0:
			continue
		if absf(absf(x) - 70.0) < 7.0:
			continue
		spots.append(Vector3(x, 0, z))
	# A few street trees along the far sidewalks.
	var sx := 30.0
	while sx < 200.0:
		for side in [-1, 1]:
			spots.append(Vector3(side * (sx + rng.randf_range(-2, 2)), 0, 7.4))
			spots.append(Vector3(side * (sx + 6 + rng.randf_range(-2, 2)), 0, 23.0))
		sx += rng.randf_range(16, 22)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.22
	trunk.bottom_radius = 0.32
	trunk.height = 2.4
	trunk.radial_segments = 8
	var crown := SphereMesh.new()
	crown.radius = 1.0
	crown.height = 2.0
	crown.radial_segments = 12
	crown.rings = 6
	var crown_mat: StandardMaterial3D = P.mat(Color.WHITE, false).duplicate()
	crown_mat.vertex_color_use_as_albedo = true
	var trunks := _multimesh(trunk, spots.size(), P.mat(Color("8d5a3b"), false))
	var crowns := _multimesh(crown, spots.size() * 3, crown_mat, true)
	var greens := [Color("52b788"), Color("74c69d"), Color("40916c"), Color("2d6a4f"), Color("95d5b2")]
	for i in spots.size():
		var p := spots[i]
		var s := rng.randf_range(0.8, 1.6)
		trunks.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s, s)), p + Vector3(0, 1.2 * s, 0)))
		var offs := [Vector3(0, 3.2, 0), Vector3(0.8, 3.9, 0.3), Vector3(-0.7, 3.8, -0.4)]
		var rads := [1.4, 1.0, 0.9]
		for k in 3:
			var r: float = rads[k] * s * rng.randf_range(0.9, 1.15)
			var t := Transform3D(Basis().scaled(Vector3(r, r * 0.92, r)), p + offs[k] * s)
			crowns.multimesh.set_instance_transform(i * 3 + k, t)
			crowns.multimesh.set_instance_color(i * 3 + k, greens[rng.randi() % greens.size()])
	trunks.name = "TreeTrunks"
	crowns.name = "TreeCrowns"
	add_child(trunks)
	add_child(crowns)


# ------------------------------------------------------------------ hills + town

func _hills() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var hill := SphereMesh.new()
	hill.radius = 1.0
	hill.height = 2.0
	hill.radial_segments = 24
	hill.rings = 10
	var mat: StandardMaterial3D = P.mat(Color.WHITE, false).duplicate()
	mat.vertex_color_use_as_albedo = true
	var count := 30
	var mm := _multimesh(hill, count, mat, true)
	var tones := [Color("5fb845"), Color("6aa84f"), Color("4f9a3e"), Color("7bc35a")]
	for i in count:
		var a := TAU * float(i) / count + rng.randf_range(-0.08, 0.08)
		var dist := rng.randf_range(230, 420)
		var r := rng.randf_range(60, 130)
		var h := r * rng.randf_range(0.22, 0.4)
		var p := Vector3(cos(a) * dist, -h * 0.25, sin(a) * dist)
		mm.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(r, h, r * 0.8)), p))
		mm.multimesh.set_instance_color(i, tones[i % tones.size()])
	mm.name = "Hills"
	add_child(mm)


func _town() -> void:
	# A tiny skyline far down the street, softened by the haze.
	var t := B.group_node(self, "Town", Vector3(-330, 0, -150))
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var d := {"collide": false, "outline": false, "no_shadow": true}
	var tones := [Color("8aa1c1"), Color("a3b5d1"), Color("7d93b5"), Color("b7c4da")]
	for i in 14:
		var w := rng.randf_range(10, 22)
		var h := rng.randf_range(18, 70)
		B.box(t, Vector3(w, h, w), Vector3(rng.randf_range(-70, 70), h / 2, rng.randf_range(-40, 40)), tones[i % tones.size()], d)
	# Neighbourhood water tower on the hill behind the garage.
	var wt := B.group_node(self, "WaterTower", Vector3(48, 0, -78))
	for lx in [-2.5, 2.5]:
		for lz in [-2.5, 2.5]:
			B.box(wt, Vector3(0.4, 16, 0.4), Vector3(lx, 8, lz), Color("9aa7b8"), d)
	B.cylinder(wt, 5.0, 6.0, Vector3(0, 19, 0), Color("dbe7f2"), "y", d.merged({"segments": 24}))
	B.cylinder(wt, 5.4, 1.6, Vector3(0, 22.8, 0), Color("ef476f"), "y", d.merged({"bottom_radius": 5.2, "segments": 24}))
	# GUESS: town name is a placeholder joke, easy to change.
	var lbl := B.label(wt, "GAINSVILLE", Vector3(0, 19, 5.05), Color("ef476f"), 300, {"outline_size": 0, "pixel_size": 0.012})
	lbl.double_sided = false


func _clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var puff := SphereMesh.new()
	puff.radius = 1.0
	puff.height = 2.0
	puff.radial_segments = 12
	puff.rings = 6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1)
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mat.emission_enabled = true
	mat.emission = Color("dde8ff")
	mat.emission_energy_multiplier = 0.35
	mat.disable_fog = true
	cloud_mat = mat
	var n_clouds := 16
	var per := 6
	clouds = _multimesh(puff, n_clouds * per, mat)
	clouds.name = "Clouds"
	for c in n_clouds:
		var a := TAU * float(c) / n_clouds + rng.randf_range(-0.15, 0.15)
		var dist := rng.randf_range(140, 320)
		var center := Vector3(cos(a) * dist, rng.randf_range(55, 95), sin(a) * dist)
		var size := rng.randf_range(7, 14)
		for k in per:
			var off := Vector3(rng.randf_range(-1.6, 1.6) * size, rng.randf_range(-0.2, 0.5) * size, rng.randf_range(-0.8, 0.8) * size)
			var r := size * rng.randf_range(0.6, 1.0)
			# Flat bottoms: squash vertically.
			var t := Transform3D(Basis().scaled(Vector3(r * 1.2, r * 0.6, r)), center + off)
			clouds.multimesh.set_instance_transform(c * per + k, t)
	add_child(clouds)


# ------------------------------------------------------------------ helpers

func _multimesh(mesh: Mesh, count: int, mat: Material, colors := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = count
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
