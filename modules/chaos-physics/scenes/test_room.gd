## Test room: one of everything, built in code so it is easy to read and tweak.
## Open scenes/test_room.tscn and press F6 (or F5, it is the main scene).
extends Node3D

var player: ChaosPlayer
var dummies: Array[ChaosPlayer] = []
var heavy_rack: ChaosLiftStation
var light_rack: ChaosLiftStation
var treadmill: ChaosTreadmill
var treadmill2: ChaosTreadmill
var relay: ChaosBarCarryRelay
var relay_bar: ChaosBarbell
var camera_rig: ChaosFollowCam


func _ready() -> void:
	_build_environment()
	_build_floor()

	player = _spawn_player("You", Vector3(0, 0, 5), Color(0.2, 0.55, 1.0), true)
	camera_rig = ChaosFollowCam.new()
	camera_rig.target = player
	add_child(camera_rig)
	camera_rig.global_position = player.get_focus_point()
	player.camera_rig = camera_rig

	# Squat racks: one you can probably do, one you probably can't.
	var bar_heavy := _barbell("HeavyBar", Vector3(-5, 1.5, 0), [40.0, 20.0])   # 140 kg
	heavy_rack = _rack("HeavyRack", Vector3(-5, 0, 0), bar_heavy)
	var bar_light := _barbell("LightBar", Vector3(-8, 1.5, 0), [10.0])   # 40 kg
	light_rack = _rack("LightRack", Vector3(-8, 0, 0), bar_light)
	_sign("SQUAT RACKS (F)", Vector3(-6.5, 2.8, 0))

	# Treadmills. Dummy Dave is jogging on the second one; crank it with Up.
	treadmill = ChaosTreadmill.new()
	treadmill.name = "Treadmill"
	treadmill.position = Vector3(5, 0, 0)
	add_child(treadmill)
	treadmill2 = ChaosTreadmill.new()
	treadmill2.name = "Treadmill2"
	treadmill2.position = Vector3(7, 0, 0)
	treadmill2.speed = 3.0
	add_child(treadmill2)
	var dave := _spawn_player("Dummy Dave", Vector3(7, 0.3, 0), Color(0.9, 0.3, 0.8), false)
	dave.move_input = Vector2(0, -0.5)   # jogs at 3 m/s, forever
	dummies.append(dave)
	_sign("TREADMILLS (Up/Down)", Vector3(6, 2.8, 0))

	# Plate bowling: walk up the ramp, roll a plate down at the pins and Dan.
	_build_ramp()
	for i in 4:
		var p := _plate(20.0 if i % 2 == 0 else 25.0, Vector3(11.2 + i * 0.5, 1.45, 5.0))
		p.rotation_degrees = Vector3(0, 0, 90)   # on edge, rolls toward -Z
	for row in 3:
		for k in row + 1:
			_prop("Cone", Vector3(12 + (k - row * 0.5) * 0.5, 0.25, -5 - row * 0.5), ChaosProp.Shape.CYLINDER, Vector3(0.12, 0.5, 0), 1.0, Color(1, 0.5, 0))
	dummies.append(_spawn_player("Dummy Dan", Vector3(12, 0, -7.5), Color(0.3, 0.9, 0.4), false))
	_sign("PLATE BOWLING", Vector3(12, 3.2, 5))

	# Bar-carry relay.
	relay_bar = _barbell("RelayBar", Vector3(-12, 0.25, 8), [10.0, 5.0])   # 50 kg
	relay = ChaosBarCarryRelay.new()
	relay.name = "Relay"
	relay.position = Vector3(-12, 0, 8)
	add_child(relay)
	relay.barbell = relay_bar
	relay._start_xf = relay_bar.global_transform
	_sign("BAR-CARRY RELAY: grab the bar on START", Vector3(-12, 3.4, 8))

	# Clutter to knock over.
	for i in 5:
		_prop("WaterJug", Vector3(2 + i * 0.45, 0.25, -2), ChaosProp.Shape.CYLINDER, Vector3(0.15, 0.5, 0), 19.0, Color(0.5, 0.8, 1.0))
	for i in 4:
		_prop("Kettlebell", Vector3(-2 + i * 0.5, 0.2, -2), ChaosProp.Shape.SPHERE, Vector3(0.16, 0, 0), 16.0, Color(0.15, 0.15, 0.15))
	for y in 4:
		for x in 3:
			_prop("Crate", Vector3(2 + x * 0.52, 0.25 + y * 0.5, 3), ChaosProp.Shape.BOX, Vector3(0.5, 0.5, 0.5), 6.0, Color(0.8, 0.6, 0.3))
	for i in 3:
		_plate(10.0, Vector3(-2 + i * 0.6, 0.18, 2.5)).rotation_degrees = Vector3(0, 0, 90)
	dummies.append(_spawn_player("Dummy Deb", Vector3(0, 0, -5), Color(1.0, 0.85, 0.2), false))

	add_child(ChaosHUD.new())
	Chaos.gag.emit("Welcome to the chaos test room")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"reset_room"):
		get_tree().reload_current_scene()
	elif event.is_action_pressed(&"plate_rain"):
		plate_rain(player.global_position, 6)


## Drop `count` plates from the sky around `center`. Great for testing.
func plate_rain(center: Vector3, count: int) -> void:
	for i in count:
		var kg: float = [5.0, 10.0, 20.0, 25.0][Chaos.rng.randi() % 4]
		var p := _plate(kg, center + Vector3(Chaos.rng.randf_range(-3, 3), 7 + i * 0.6, Chaos.rng.randf_range(-3, 3)))
		p.rotation = Vector3(Chaos.rng.randf() * TAU, 0, Chaos.rng.randf() * TAU)
	Chaos.gag.emit("It's raining plates")


# ---- builders -----------------------------------------------------------------

func _spawn_player(n: String, pos: Vector3, c: Color, local: bool) -> ChaosPlayer:
	var p := ChaosPlayer.new()
	p.name = n.replace(" ", "")
	p.player_name = n
	p.color = c
	p.is_local = local
	p.position = pos
	add_child(p)
	return p


func _barbell(n: String, pos: Vector3, plates: Array) -> ChaosBarbell:
	var b := ChaosBarbell.new()
	b.name = n
	var typed: Array[float] = []
	for k in plates:
		typed.append(float(k))
	b.plates_per_side = typed
	b.position = pos
	add_child(b)
	return b


func _rack(n: String, pos: Vector3, bar: ChaosBarbell) -> ChaosLiftStation:
	var r := ChaosLiftStation.new()
	r.name = n
	r.position = pos
	add_child(r)
	r.barbell = bar
	r.rerack()
	return r


func _plate(kg: float, pos: Vector3) -> ChaosPlate:
	var p := ChaosPlate.new()
	p.weight_kg = kg
	p.position = pos
	add_child(p)
	return p


func _prop(n: String, pos: Vector3, shape: ChaosProp.Shape, size: Vector3, kg: float, c: Color) -> ChaosProp:
	var p := ChaosProp.new()
	p.name = n
	p.placeholder_shape = shape
	p.placeholder_size = size
	p.weight_kg = kg
	p.placeholder_color = c
	p.position = pos
	add_child(p)
	return p


func _sign(text: String, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 72
	l.outline_size = 16
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position = pos
	add_child(l)


func _static_box(size: Vector3, xf: Transform3D, c: Color) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Chaos.LAYER_WORLD
	body.transform = xf
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = size
	cs.shape = bs
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm
	mi.material_override = Chaos.toon(c)
	body.add_child(mi)
	add_child(body)


func _build_floor() -> void:
	_static_box(Vector3(44, 1, 44), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)), Color(0.32, 0.36, 0.45))
	for i in 4:
		var a := i * PI * 0.5
		var b := Basis(Vector3.UP, a)
		_static_box(Vector3(44, 1.2, 0.5), Transform3D(b, b * Vector3(0, 0.6, 22)), Color(0.9, 0.5, 0.4))


func _build_ramp() -> void:
	# Flat top (z 4..6, height 1.2) then a 6 m slope down toward -Z.
	_static_box(Vector3(3, 1.2, 2.2), Transform3D(Basis.IDENTITY, Vector3(12, 0.6, 5.1)), Color(0.4, 0.45, 0.6))
	var length := 6.2
	var ang := atan2(1.2, 6.0)
	var basis := Basis(Vector3.RIGHT, -ang)
	_static_box(Vector3(3, 0.2, length), Transform3D(basis, Vector3(12, 0.5, 1.0)), Color(0.4, 0.45, 0.6))
	# Little lip so plates wait at the top until pushed.
	_static_box(Vector3(3, 0.06, 0.06), Transform3D(Basis.IDENTITY, Vector3(12, 1.23, 4.1)), Color(1, 1, 1))


func _build_environment() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.45, 0.65, 1.0)
	sm.ground_bottom_color = Color(0.3, 0.3, 0.35)
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.4
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.0
	add_child(sun)
