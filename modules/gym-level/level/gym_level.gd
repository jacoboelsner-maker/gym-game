## Garage gym level. Builds itself from primitives in _ready(), so there are no
## binary assets to merge. Other modules find things through groups:
##   "player_spawn"      Marker3D x4 (driveway, facing the garage)
##   "upgrade_slot"      Marker3D, meta: slot_id, category, footprint (Vector2, metres), label
##   "exercise_station"  Node3D, meta: station ("squat", "bench", "deadlift", "dumbbell", "treadmill", "pullup")
##   "station_use_point" Marker3D child of a station (where the player stands), meta: station
##   "pose_spot"         Marker3D in front of the mirror
##   "mirror", "food_spot", "music_source", "whiteboard", "loose_prop" (RigidBody3D)
extends Node3D

const B := preload("res://modules/gym-level/level/builder.gd")
const P := preload("res://modules/gym-level/level/palette.gd")
const Props := preload("res://modules/gym-level/level/props.gd")
const Outside := preload("res://modules/gym-level/level/outside.gd")
const FlyCam := preload("res://modules/gym-level/level/fly_camera.gd")

# Garage interior: x -5..5, z -12..0 (door side), floor at y 0.
const GARAGE_W := 10.0
const GARAGE_D := 12.0
const GARAGE_H := 3.4
const DOOR_W := 7.0
const DOOR_H := 2.8

## Upgrade slots: id, category, position, rotation (deg), footprint (w x d metres), label.
## GUESS: ids are placeholders until the shop module publishes its item list.
const UPGRADE_SLOTS := [
	["cable_machine", "equipment", Vector3(2.2, 0, -4.6), 0.0, Vector2(2.0, 1.0), "Cable machine"],
	["leg_press", "equipment", Vector3(-3.3, 0, -8.0), 90.0, Vector2(1.2, 1.6), "Leg press"],
	["cardio_2", "cardio", Vector3(3.0, 0, -10.0), 0.0, Vector2(0.9, 1.9), "Second cardio machine"],
	["tanning_bed", "comedy", Vector3(-3.9, 0, -1.3), 0.0, Vector2(1.0, 2.0), "Tanning bed"],
	["wall_decor", "decor", Vector3(-4.9, 1.8, -4.6), 90.0, Vector2(1.6, 0.1), "Wall poster / flag"],
	["ceiling_lights", "decor", Vector3(0, 3.2, -6.0), 0.0, Vector2(4.0, 6.0), "Party lights"],
	["tire_flip", "outdoor", Vector3(-2.2, 0, 4.6), 0.0, Vector2(1.6, 1.6), "Giant tire"],
	["sled_lane", "outdoor", Vector3(2.4, 0, 4.0), 0.0, Vector2(1.2, 5.0), "Sled push lane"],
	["bbq_grill", "food", Vector3(-6.3, 0, 3.0), 90.0, Vector2(1.0, 1.0), "Chicken grill"],
	["hot_tub", "comedy", Vector3(6.4, 0, -3.5), 0.0, Vector2(2.2, 2.2), "Hot tub"],
]

var sun: DirectionalLight3D
var env: Environment
const StaticMerge := preload("res://modules/gym-level/level/static_merge.gd")
var roof_node: Node3D
var slots_root: Node3D
var camera: Camera3D
var help_label: Label
var _time := "day"
## Set false when the level is used inside the real game: no fly camera,
## no help text, no preview hotkeys.
@export var preview_mode := true


func _ready() -> void:
	_build_environment()
	_build_garage()
	_build_equipment()
	Outside.build(self)
	_build_markers()
	_build_upgrade_slots()
	# Speed: bake the ~750 static boxes into a few combined meshes (see static_merge.gd).
	StaticMerge.merge(self, [roof_node, slots_root])
	if preview_mode:
		_build_camera_and_ui()
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--shots="):
			_take_screenshots(a.trim_prefix("--shots="))


func _process(delta: float) -> void:
	for n in get_tree().get_nodes_in_group("spinner"):
		n.rotate_z(n.get_meta("spin_speed", 4.0) * delta)


# ------------------------------------------------------------------ public API

func get_player_spawns() -> Array[Node]:
	return get_tree().get_nodes_in_group("player_spawn")


func get_upgrade_slots() -> Array[Node]:
	return get_tree().get_nodes_in_group("upgrade_slot")


func get_upgrade_slot(slot_id: String) -> Marker3D:
	for s in get_upgrade_slots():
		if s.get_meta("slot_id") == slot_id:
			return s
	return null


## Put a purchased upgrade's scene into a slot. Returns false if the slot is unknown or taken.
func place_upgrade(slot_id: String, node: Node3D) -> bool:
	var s := get_upgrade_slot(slot_id)
	if s == null or s.get_meta("occupied", false):
		return false
	node.name = "Upgrade"
	s.add_child(node)
	s.set_meta("occupied", true)
	s.get_node("Pad").visible = false
	return true


func clear_upgrade(slot_id: String) -> void:
	var s := get_upgrade_slot(slot_id)
	if s and s.has_node("Upgrade"):
		s.get_node("Upgrade").queue_free()
		s.set_meta("occupied", false)
		s.get_node("Pad").visible = slots_root.visible


func set_upgrade_slots_visible(on: bool) -> void:
	slots_root.visible = on


func set_roof_visible(on: bool) -> void:
	roof_node.visible = on


## "day", "sunset" or "night"
func set_time_of_day(t: String) -> void:
	_time = t
	var sky_mat: ProceduralSkyMaterial = env.sky.sky_material
	var lamps := get_tree().get_nodes_in_group("night_light")
	match t:
		"sunset":
			sun.rotation_degrees = Vector3(-12, -60, 0)
			sun.light_color = Color("ffb38a")
			sun.light_energy = 1.1
			sky_mat.sky_top_color = Color("5b4b9a")
			sky_mat.sky_horizon_color = Color("ff9e6d")
			sky_mat.ground_horizon_color = Color("ff9e6d")
			sky_mat.ground_bottom_color = Color("4a5a3a")
			env.ambient_light_energy = 0.7
			for l in lamps: l.light_energy = 1.0
		"night":
			sun.rotation_degrees = Vector3(-55, 30, 0)
			sun.light_color = Color("7f8cff")
			sun.light_energy = 0.15
			sky_mat.sky_top_color = Color("0b1030")
			sky_mat.sky_horizon_color = Color("27305e")
			sky_mat.ground_horizon_color = Color("27305e")
			sky_mat.ground_bottom_color = Color("0b1020")
			env.ambient_light_energy = 0.35
			for l in lamps: l.light_energy = 2.5
		_:
			sun.rotation_degrees = Vector3(-52, -35, 0)
			sun.light_color = Color("fff4e0")
			sun.light_energy = 1.25
			sky_mat.sky_top_color = Color("3d8bff")
			sky_mat.sky_horizon_color = Color("bfe6ff")
			sky_mat.ground_horizon_color = Color("bfe6ff")
			sky_mat.ground_bottom_color = Color("6aa84f")
			env.ambient_light_energy = 0.9
			for l in lamps: l.light_energy = 0.0


# ------------------------------------------------------------------ building

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	env = Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.ground_bottom_color = Color("6aa84f")
	sky_mat.sun_angle_max = 20.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.6
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	# SSAO only exists on the Forward+ renderer (not on Compatibility / low-end).
	env.ssao_enabled = RenderingServer.get_current_rendering_method() == "forward_plus"
	env.ssao_intensity = 1.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	# Speed: 30 m covers the garage and the street; 60 m spent shadow detail (and
	# draw calls) on far-off houses.
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)
	set_time_of_day("day")


func _build_garage() -> void:
	var g := B.group_node(self, "Garage")
	var hw := GARAGE_W / 2
	var t := 0.2
	# Slab + rubber mat tiles
	B.box(g, Vector3(GARAGE_W + t * 2, 0.12, GARAGE_D + t), Vector3(0, -0.06, -GARAGE_D / 2), P.CONCRETE, {"outline": false, "name": "Slab"})
	var tiles := B.group_node(g, "FloorMats")
	for ix in int(GARAGE_W):
		for iz in int(GARAGE_D) - 1:
			var c := P.FLOOR_MAT if (ix + iz) % 2 == 0 else P.FLOOR_MAT_ALT
			B.box(tiles, Vector3(0.98, 0.02, 0.98), Vector3(-hw + 0.5 + ix, 0.01, -GARAGE_D + 0.5 + iz), c, {"collide": false, "outline": false})
	# Walls
	var walls := B.group_node(g, "Walls")
	B.box(walls, Vector3(GARAGE_W + t * 2, GARAGE_H, t), Vector3(0, GARAGE_H / 2, -GARAGE_D - t / 2), P.WALL, {"name": "BackWall"})
	B.box(walls, Vector3(t, GARAGE_H, GARAGE_D + t), Vector3(-hw - t / 2, GARAGE_H / 2, -GARAGE_D / 2 - t / 2), P.WALL, {"name": "LeftWall"})
	B.box(walls, Vector3(t, GARAGE_H, GARAGE_D + t), Vector3(hw + t / 2, GARAGE_H / 2, -GARAGE_D / 2 - t / 2), P.WALL, {"name": "RightWall"})
	var side_w := (GARAGE_W - DOOR_W) / 2 + t
	for s in [-1, 1]:
		B.box(walls, Vector3(side_w, GARAGE_H, t), Vector3(s * (DOOR_W / 2 + side_w / 2), GARAGE_H / 2, t / 2), P.WALL, {"name": "FrontWall"})
	B.box(walls, Vector3(DOOR_W, GARAGE_H - DOOR_H, t), Vector3(0, DOOR_H + (GARAGE_H - DOOR_H) / 2, t / 2), P.WALL, {"name": "Header"})
	# Trim: baseboard stripe and door frame
	for s in [-1, 1]:
		B.box(walls, Vector3(0.02, 0.25, GARAGE_D), Vector3(s * (hw - 0.01), 0.125, -GARAGE_D / 2), P.WALL_TRIM, {"collide": false, "outline": false})
		B.box(walls, Vector3(0.15, DOOR_H, 0.28), Vector3(s * (DOOR_W / 2 + 0.07), DOOR_H / 2, t / 2), P.WALL_TRIM)
	B.box(walls, Vector3(GARAGE_W, 0.25, 0.02), Vector3(0, 0.125, -GARAGE_D + 0.01), P.WALL_TRIM, {"collide": false, "outline": false})
	B.box(walls, Vector3(DOOR_W + 0.3, 0.15, 0.28), Vector3(0, DOOR_H + 0.07, t / 2), P.WALL_TRIM)
	# Exterior siding stripes so the outside doesn't look like a plain box
	for y in [0.9, 1.8, 2.7]:
		for s in [-1, 1]:
			B.box(walls, Vector3(0.02, 0.05, GARAGE_D + t), Vector3(s * (hw + t + 0.01), y, -GARAGE_D / 2), Color("f2d59a"), {"collide": false, "outline": false})
	# Rolled-up garage door
	B.cylinder(g, 0.28, DOOR_W, Vector3(0, DOOR_H + 0.2, -0.4), Color.WHITE, "x", {"collide": false})
	B.box(g, Vector3(DOOR_W, 0.08, 0.12), Vector3(0, DOOR_H - 0.02, 0.05), Color("dddddd"), {"collide": false})
	# Windows (fake, glowing) on both side walls
	for z in [-3.0, -9.0]:
		for s in [-1, 1]:
			B.box(walls, Vector3(0.1, 1.0, 1.6), Vector3(s * (hw - 0.02), 2.1, z), Color.WHITE, {"collide": false})
			B.box(walls, Vector3(0.12, 0.85, 1.45), Vector3(s * (hw - 0.02), 2.1, z), Color.WHITE, {"collide": false, "material": P.glass()})
	# Side door on the right wall
	B.box(walls, Vector3(0.08, 2.1, 0.95), Vector3(hw - 0.02, 1.05, -6.4), Color("3a86ff"))
	B.sphere(walls, 0.05, Vector3(hw - 0.08, 1.0, -6.05), Color("ffd23f"), {"collide": false})

	# Roof, rafters, lights
	roof_node = B.group_node(g, "Roof")
	B.box(roof_node, Vector3(GARAGE_W + 0.9, 0.15, GARAGE_D + 1.0), Vector3(0, GARAGE_H + 0.075, -GARAGE_D / 2 + 0.3), P.ROOF, {"name": "RoofSlab"})
	B.prism(roof_node, Vector3(GARAGE_W + 0.9, 1.3, GARAGE_D + 1.0), Vector3(0, GARAGE_H + 0.8, -GARAGE_D / 2 + 0.3), Color("b5523b"), {"name": "RoofGable"})
	for i in 6:
		var z := -1.0 - i * 2.0
		B.box(g, Vector3(GARAGE_W, 0.18, 0.12), Vector3(0, GARAGE_H - 0.09, z), P.RAFTER, {"collide": false, "name": "Rafter"})
	for z in [-2.5, -6.5, -10.5]:
		B.box(g, Vector3(0.25, 0.08, 2.2), Vector3(0, GARAGE_H - 0.28, z), Color("fffbe8"), {"collide": false, "outline": false, "emission": 4.0, "name": "StripLight"})
		B.box(g, Vector3(0.02, 0.2, 0.02), Vector3(0, GARAGE_H - 0.14, z - 0.9), P.STEEL_DARK, {"collide": false, "outline": false})
		B.box(g, Vector3(0.02, 0.2, 0.02), Vector3(0, GARAGE_H - 0.14, z + 0.9), P.STEEL_DARK, {"collide": false, "outline": false})
		var l := OmniLight3D.new()
		l.name = "StripOmni"
		l.position = Vector3(0, GARAGE_H - 0.45, z)
		l.omni_range = 7.0
		l.light_energy = 1.3
		l.light_color = Color("fff1d6")
		l.shadow_enabled = z == -6.5
		# Speed: two shadow passes instead of six (cube map). Softer edges, same look from the follow camera.
		l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
		g.add_child(l)


func _build_equipment() -> void:
	var gym := B.group_node(self, "Equipment")
	Props.squat_rack(gym, Vector3(-3.4, 0, -10.2))
	Props.bench_press(gym, Vector3(-3.3, 0, -5.8))
	Props.deadlift_platform(gym, Vector3(0, 0, -7.4))
	Props.dumbbell_rack(gym, Vector3(-4.6, 0, -3.4), 90.0)
	Props.flat_bench(gym, Vector3(-2.4, 0, -3.2), 90.0)
	Props.treadmill(gym, Vector3(4.2, 0, -10.0))
	Props.pullup_dip_station(gym, Vector3(4.2, 0, -7.0), -90.0)
	Props.plate_tree(gym, Vector3(4.4, 0, -4.6))
	Props.fridge(gym, Vector3(4.55, 0, -1.4), -90.0)
	# Shelf + boombox on the right wall
	B.box(gym, Vector3(0.4, 0.05, 1.4), Vector3(4.78, 1.45, -2.9), P.WOOD, {"name": "Shelf"})
	Props.boombox(gym, Vector3(4.75, 1.475, -2.9), -90.0)
	B.box(gym, Vector3(0.2, 0.25, 0.2), Vector3(4.8, 1.6, -3.45), Color("ffc93c"), {"name": "ChalkBucket"})
	Props.whiteboard(gym, Vector3(-4.97, 1.65, -6.7), 90.0)
	Props.mirror_wall(gym, Vector3(0, 0, -GARAGE_D + 0.05), 5.0, 2.2)
	# In front of the mirror frame (+0.09) and its ink outline, not in the glass plane (+0.06).
	B.label(gym, "PUMP", Vector3(0, 3.0, -GARAGE_D + 0.16), P.NEON_PINK, 140, {"outline_size": 24})
	var neon := OmniLight3D.new()
	neon.position = Vector3(0, 2.9, -GARAGE_D + 0.5)
	neon.light_color = P.NEON_PINK
	neon.omni_range = 3.5
	neon.light_energy = 1.5
	gym.add_child(neon)
	Props.big_fan(gym, Vector3(-4.3, 0, -0.9), 135.0)   # tucked in the front corner, out of the walkway
	for i in 3:
		Props.kettlebell(gym, Vector3(-2.55 + i * 0.42, 0, -11.55), [Color("e63946"), Color("ffc93c"), Color("3bb273")][i])
	# Rolled yoga mats + foam roller in the corner
	B.cylinder(gym, 0.08, 0.6, Vector3(3.6, 0.08, -11.6), Color("b23cff"), "x", {"name": "YogaMat"})
	B.cylinder(gym, 0.08, 0.6, Vector3(3.6, 0.24, -11.6), Color("06d6a0"), "x", {"name": "YogaMat"})
	B.cylinder(gym, 0.08, 0.5, Vector3(2.9, 0.08, -11.55), Color("ff9f1c"), "x", {"name": "FoamRoller"})
	# Loose physics props (for the chaos module), stacked tidily by the plate tree
	# and in the back corner instead of scattered across the floor.
	Props.loose_plate(gym, 20, Vector3(3.55, 0.1, -5.5))
	Props.loose_plate(gym, 10, Vector3(3.55, 0.22, -5.5))
	Props.medicine_ball(gym, Vector3(2.45, 0.2, -11.5))
	# Outside sign over the door. GUESS: "Iron District" is the GDD's draft working title.
	# z 0.34: the door-frame trim's front face is at z 0.24, and the ink outline
	# around it grows up to 4 cm with distance. A sign at exactly 0.24 fought the
	# trim for the same pixels, so letters blinked in and out as you walked up.
	B.label(self, "IRON DISTRICT", Vector3(0, 3.06, 0.34), Color("ffd23f"), 90, {"outline_size": 20}).name = "GymSign"


func _build_markers() -> void:
	var m := B.group_node(self, "Markers")
	for i in 4:
		B.marker(m, "PlayerSpawn%d" % (i + 1), Vector3(-1.5 + i, 0, 2.2), "player_spawn", {"index": i})
	B.marker(m, "PoseSpot", Vector3(0, 0, -10.6), "pose_spot", {}, 0.0)
	B.marker(m, "PoseSpot2", Vector3(-1.4, 0, -10.6), "pose_spot", {}, 0.0)
	B.marker(m, "PoseSpot3", Vector3(1.4, 0, -10.6), "pose_spot", {}, 0.0)


func _build_upgrade_slots() -> void:
	slots_root = B.group_node(self, "UpgradeSlots")
	for s in UPGRADE_SLOTS:
		var mk := B.marker(slots_root, "Slot_" + s[0], s[2], "upgrade_slot",
			{"slot_id": s[0], "category": s[1], "footprint": s[4], "label": s[5], "occupied": false}, s[3])
		var pad := Node3D.new()
		pad.name = "Pad"
		mk.add_child(pad)
		var fp: Vector2 = s[4]
		var on_wall: bool = s[0] == "wall_decor"
		var on_ceiling: bool = mk.position.y > 2.5
		if on_wall:
			B.quad(pad, Vector2(fp.x, 1.0), Vector3(0, 0, 0.06), P.upgrade_pad(), Vector3(0, 0, 0))
		elif not on_ceiling:
			B.quad(pad, fp, Vector3(0, 0.03, 0), P.upgrade_pad(), Vector3(-90, 0, 0))
		var label_y := 0.8 if not on_ceiling else -0.3
		B.label(pad, "+ " + s[5], Vector3(0, label_y, 0), P.UPGRADE_GLOW, 32, {"billboard": true, "pixel_size": 0.006, "outline_size": 8})


func _build_camera_and_ui() -> void:
	camera = FlyCam.new()
	camera.name = "FlyCamera"
	camera.fov = 65
	add_child(camera)
	camera.current = true
	_view(1)
	var ui := CanvasLayer.new()
	add_child(ui)
	help_label = Label.new()
	help_label.position = Vector2(14, 10)
	help_label.add_theme_color_override("font_outline_color", Color.BLACK)
	help_label.add_theme_constant_override("outline_size", 6)
	help_label.text = "Garage gym level preview\nRight-mouse: look   WASD: move   Q/E: down/up   Shift: fast\n1-5: camera spots   U: upgrade slots   R: roof   T: day/sunset/night   H: hide help"
	ui.add_child(help_label)


func _view(i: int) -> void:
	var views := {
		1: [Vector3(0, 3.0, 17), Vector3(0, 1.4, -5)],          # from the street
		2: [Vector3(0.5, 2.1, -0.6), Vector3(-0.5, 1.0, -10)],   # inside, from the door
		3: [Vector3(-2.0, 1.7, -9.5), Vector3(1.5, 1.4, -12)],   # mirror / posing corner
		4: [Vector3(0, 24, -4.5), Vector3(0, 0, -4.6)],          # top-down plan view
		5: [Vector3(16, 11, 15), Vector3(0, 1, -4)],             # drone shot of the block
	}
	var v: Array = views[i]
	camera.position = v[0]
	camera.look_at(v[1], Vector3.UP if i != 4 else Vector3.FORWARD)
	camera.sync_angles()
	set_roof_visible(i != 4 and i != 3)


func _unhandled_input(e: InputEvent) -> void:
	if not preview_mode:
		return
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	match e.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			_view(e.keycode - KEY_0)
		KEY_U:
			set_upgrade_slots_visible(not slots_root.visible)
		KEY_R:
			set_roof_visible(not roof_node.visible)
		KEY_T:
			set_time_of_day({"day": "sunset", "sunset": "night", "night": "day"}[_time])
		KEY_H:
			help_label.visible = not help_label.visible


## Dev helper: godot -- --shots=/some/dir  renders each view and quits.
func _take_screenshots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	help_label.visible = false
	var shots := [[1, "day"], [2, "day"], [3, "day"], [4, "day"], [5, "day"], [1, "sunset"], [2, "night"], [5, "night"]]
	for s in shots:
		_view(s[0])
		set_time_of_day(s[1])
		for f in 20:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/view%d_%s.png" % [dir, s[0], s[1]])
	get_tree().quit()
