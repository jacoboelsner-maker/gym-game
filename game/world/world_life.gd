class_name WorldLife
extends Node3D
## Small signs of life around the garage. All cosmetic and local to each player
## (in co-op, everyone sees their own birds and cars; nothing affects the game).
##
##   birds      little flocks circling over the block by day, wings flapping
##   cars       a car or van drives down the street every so often; it brakes
##              and honks if someone is standing in its lane
##   dust       dust motes floating in the garage light
##   fireflies  a few glowing bugs over the lawns at night
##   trees      the near trees sway a touch in the breeze
##   sound      bird chirps by day, crickets at night, a soft breeze, engines

const B := preload("res://modules/gym-level/level/builder.gd")
const P := preload("res://modules/gym-level/level/palette.gd")
const POOL_SHADER := preload("res://game/world/light_pool.gdshader")

const LANES := [14.1, 15.9]                  # z of the two driving lanes (+x, -x)
const STREET_END := 170.0
const CAR_SPEED := 10.0
const CAR_COLORS := ["ef476f", "3a86ff", "ffd166", "06d6a0", "f1f1f1", "8338ec", "fb5607", "264653"]
## Garage interior (for muffling outdoor sounds while you're inside).
const GARAGE_MIN := Vector3(-5.3, -1.0, -12.3)
const GARAGE_MAX := Vector3(5.3, 4.0, 0.3)

var world: GameWorld
var rng := RandomNumberGenerator.new()
var time := 0.0

var flocks: Array = []          # [{center, radius, height, speed, angle, birds:[{node, wings, off, flap}]}]
var car: Node3D
var car_dir := 1.0
var car_speed := 0.0
var car_wheels: Array[Node3D] = []
var car_lights: StandardMaterial3D
var car_pool: ShaderMaterial
var car_engine: AudioStreamPlayer3D
var car_honk: AudioStreamPlayer3D
var _next_car := 6.0
var _honk_cd := 0.0
var dust: GPUParticles3D
var fireflies: GPUParticles3D
var trees: Array[Node3D] = []

var _chirps: Array[AudioStreamWAV] = []
var _chirp_players: Array[AudioStreamPlayer3D] = []
var _next_chirp := 2.0
var _breeze: AudioStreamPlayer
var _crickets: AudioStreamPlayer


func _init(w: GameWorld = null) -> void:
	world = w
	name = "WorldLife"


func _ready() -> void:
	rng.randomize()
	for i in 3:
		_add_flock(i)
	_build_car()
	_build_dust()
	_build_fireflies()
	_find_trees()
	if not _headless():
		_build_sounds()


func _headless() -> bool:
	return DisplayServer.get_name() == "headless"


func _process(delta: float) -> void:
	time += delta
	var night := world.night_amount()
	_update_birds(delta, night)
	_update_car(delta, night)
	_update_trees()
	dust.amount_ratio = lerpf(1.0, 0.5, night)
	if fireflies.emitting != (night > 0.5):
		fireflies.emitting = night > 0.5
	_update_sounds(delta, night)


# ------------------------------------------------------------------ birds

func _add_flock(i: int) -> void:
	var f := {
		"center": Vector3(rng.randf_range(-30, 30), 0, rng.randf_range(-20, 20)),
		"radius": rng.randf_range(25, 55),
		"height": rng.randf_range(16, 28),
		"speed": rng.randf_range(0.12, 0.2) * (1.0 if i % 2 == 0 else -1.0),
		"angle": rng.randf() * TAU,
		"birds": [],
	}
	var root := B.group_node(self, "Flock%d" % i)
	f["root"] = root
	var ink := P.mat(Color("2b2233"), false)
	for b in rng.randi_range(3, 6):
		var bird := B.group_node(root, "Bird")
		bird.scale = Vector3.ONE * 1.6
		var body := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.09
		cap.height = 0.42
		cap.radial_segments = 6
		cap.rings = 2
		body.mesh = cap
		body.rotation_degrees.x = 90
		body.material_override = ink
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bird.add_child(body)
		var wings: Array[Node3D] = []
		for side in [-1, 1]:
			var pivot := Node3D.new()
			bird.add_child(pivot)
			var wing := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.5, 0.02, 0.2)
			wing.mesh = bm
			wing.position.x = side * 0.25
			wing.material_override = ink
			wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(wing)
			pivot.set_meta("side", side)
			wings.append(pivot)
		f["birds"].append({
			"node": bird, "wings": wings,
			"off": Vector3(rng.randf_range(-3, 3), rng.randf_range(-1.2, 1.2), rng.randf_range(-3, 3)),
			"flap": rng.randf_range(9.0, 13.0), "phase": rng.randf() * TAU,
		})
	flocks.append(f)


func _update_birds(delta: float, night: float) -> void:
	for f in flocks:
		f["root"].visible = night < 0.6
		if not f["root"].visible:
			continue
		f["angle"] += f["speed"] * delta
		var a: float = f["angle"]
		var r: float = f["radius"]
		var c: Vector3 = f["center"]
		var pos := c + Vector3(cos(a) * r, f["height"], sin(a) * r)
		var tangent := Vector3(-sin(a), 0, cos(a)) * signf(f["speed"])
		for b in f["birds"]:
			var node: Node3D = b["node"]
			var bob := sin(time * 1.3 + b["phase"]) * 0.4
			node.position = pos + b["off"] + Vector3(0, bob, 0)
			node.look_at(node.position + tangent, Vector3.UP)
			node.scale = Vector3.ONE * 1.6
			# Flap, then glide for a moment, like real small birds.
			var cycle := fposmod(time * 0.5 + b["phase"], 1.0)
			var flap := sin(time * b["flap"] + b["phase"]) * 40.0 if cycle < 0.6 else 8.0
			for w in b["wings"]:
				w.rotation_degrees.z = flap * float(w.get_meta("side"))


# ------------------------------------------------------------------ car

func _build_car() -> void:
	car = Node3D.new()
	car.name = "PassingCar"
	car.visible = false
	add_child(car)
	car_lights = P.mat(Color("fff3b0"), false).duplicate()
	car_lights.emission_enabled = true
	car_lights.emission = Color("fff3b0")
	car_pool = ShaderMaterial.new()
	car_pool.shader = POOL_SHADER
	car_pool.set_shader_parameter("tint", Color("fff0c8"))
	var pool := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2, 2)
	pool.mesh = pm
	pool.material_override = car_pool
	pool.position = Vector3(5.5, 0.06, 0)
	pool.scale = Vector3(3.5, 1, 1.8)
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	car.add_child(pool)
	if not _headless():
		car_engine = AudioStreamPlayer3D.new()
		car_engine.stream = WorldSounds.engine()
		car_engine.bus = "Ambience"
		car_engine.unit_size = 6.0
		car_engine.max_distance = 70.0
		car_engine.volume_db = -6.0
		car.add_child(car_engine)
		car_honk = AudioStreamPlayer3D.new()
		car_honk.stream = WorldSounds.honk()
		car_honk.bus = "Ambience"
		car_honk.unit_size = 10.0
		car.add_child(car_honk)


## Rebuilds the car's body with a fresh colour and shape (sedan or van).
func _dress_car() -> void:
	for c in car.get_children():
		if c.has_meta("body"):
			c.queue_free()
	car_wheels.clear()
	var body := Node3D.new()
	body.set_meta("body", true)
	car.add_child(body)
	var color := Color(CAR_COLORS[rng.randi() % CAR_COLORS.size()])
	var o := {"collide": false}
	var van := rng.randf() < 0.3
	if van:
		B.box(body, Vector3(4.6, 1.9, 1.9), Vector3(-0.2, 1.3, 0), color, o)
		B.box(body, Vector3(0.06, 0.8, 1.7), Vector3(2.12, 1.6, 0), Color.WHITE, o.merged({"material": P.glass()}))
	else:
		B.box(body, Vector3(4.0, 0.8, 1.8), Vector3(0, 0.75, 0), color, o)
		B.box(body, Vector3(2.2, 0.7, 1.6), Vector3(-0.2, 1.5, 0), color, o)
		B.box(body, Vector3(2.0, 0.55, 1.62), Vector3(-0.2, 1.5, 0), Color.WHITE, o.merged({"material": P.glass(), "outline": false}))
	var front := 2.1 if van else 2.0
	for z in [-0.55, 0.55]:
		B.box(body, Vector3(0.05, 0.2, 0.4), Vector3(front, 0.85, z), Color.WHITE, o.merged({"material": car_lights, "outline": false}))
		B.box(body, Vector3(0.05, 0.18, 0.3), Vector3(-front - (0.3 if van else 0.0), 0.85, z), Color("e63946"), o.merged({"emission": 1.5, "outline": false}))
	for x in [-1.3, 1.3]:
		for z in [-0.85, 0.85]:
			var w := B.cylinder(body, 0.38, 0.28, Vector3(x, 0.38, z), P.PAD_BLACK, "z", o)
			car_wheels.append(w)


func _start_car() -> void:
	_dress_car()
	car_dir = 1.0 if rng.randf() < 0.5 else -1.0
	var lane: float = LANES[0] if car_dir > 0.0 else LANES[1]
	car.position = Vector3(-STREET_END * car_dir, 0, lane)
	car.rotation_degrees.y = 0.0 if car_dir > 0.0 else 180.0
	car.visible = true
	car_speed = CAR_SPEED * rng.randf_range(0.8, 1.25)
	if car_engine:
		car_engine.play()


func _update_car(delta: float, night: float) -> void:
	_honk_cd -= delta
	car_lights.emission_energy_multiplier = lerpf(0.4, 4.0, night)
	car_pool.set_shader_parameter("strength", 0.8 * night)
	if not car.visible:
		_next_car -= delta
		if _next_car <= 0.0:
			_start_car()
		return
	# Brake for anyone standing in the lane ahead, and honk at them.
	var target := CAR_SPEED
	var blocked := false
	for p in get_tree().get_nodes_in_group("player"):
		if not (p is Node3D):
			continue
		var d: Vector3 = p.global_position - car.position
		var ahead := d.x * car_dir
		if absf(d.z) < 1.7 and ahead > 0.0 and ahead < 11.0:
			blocked = true
			target = 0.0 if ahead < 6.5 else 3.0
	if blocked and _honk_cd <= 0.0 and car_honk:
		car_honk.play()
		_honk_cd = 2.5
	car_speed = move_toward(car_speed, target, (14.0 if target < car_speed else 4.0) * delta)
	car.position.x += car_speed * car_dir * delta
	for w in car_wheels:
		w.rotate_object_local(Vector3.UP, -car_speed * delta / 0.38)
	if car_engine:
		car_engine.pitch_scale = 0.7 + car_speed / CAR_SPEED * 0.5
	if car.position.x * car_dir > STREET_END:
		car.visible = false
		if car_engine:
			car_engine.stop()
		_next_car = rng.randf_range(10.0, 30.0)


# ------------------------------------------------------------------ dust + fireflies

func _build_dust() -> void:
	dust = GPUParticles3D.new()
	dust.name = "DustMotes"
	dust.amount = 110
	dust.lifetime = 9.0
	dust.preprocess = 9.0
	dust.position = Vector3(0, 1.8, -6.2)
	dust.visibility_aabb = AABB(Vector3(-6, -2, -7), Vector3(12, 4, 14))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(4.6, 1.4, 6.0)
	pm.gravity = Vector3(0, -0.01, 0)
	pm.direction = Vector3(0.3, 1, 0.1)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.02
	pm.initial_velocity_max = 0.08
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	pm.color_ramp = gt
	dust.process_material = pm
	dust.draw_pass_1 = _speck_mesh(0.04, Color(1.0, 0.92, 0.75, 0.7), 1.2)
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dust)


func _build_fireflies() -> void:
	fireflies = GPUParticles3D.new()
	fireflies.name = "Fireflies"
	fireflies.amount = 60
	fireflies.lifetime = 6.0
	fireflies.emitting = false
	fireflies.position = Vector3(0, 1.0, 1.0)
	fireflies.visibility_aabb = AABB(Vector3(-25, -2, -20), Vector3(50, 6, 40))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(20, 0.8, 14)
	pm.gravity = Vector3.ZERO
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.3
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.5
	pm.turbulence_noise_scale = 3.0
	var blink := Gradient.new()
	blink.set_color(0, Color(1, 1, 1, 0))
	blink.add_point(0.3, Color(1, 1, 1, 1))
	blink.add_point(0.45, Color(1, 1, 1, 0.1))
	blink.add_point(0.6, Color(1, 1, 1, 1))
	blink.set_color(blink.get_point_count() - 1, Color(1, 1, 1, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = blink
	pm.color_ramp = gt
	fireflies.process_material = pm
	fireflies.draw_pass_1 = _speck_mesh(0.14, Color(0.85, 1.0, 0.4, 1.0), 5.0)
	fireflies.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fireflies)


func _speck_mesh(size: float, color: Color, glow: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.albedo_color = color
	m.albedo_texture = _dot_texture()
	m.emission_enabled = true
	m.emission = Color(color, 1.0)
	m.emission_energy_multiplier = glow
	m.disable_receive_shadows = true
	q.material = m
	return q


static var _dot: GradientTexture2D

static func _dot_texture() -> GradientTexture2D:
	if _dot == null:
		_dot = GradientTexture2D.new()
		_dot.width = 32
		_dot.height = 32
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_dot.gradient = g
	return _dot


# ------------------------------------------------------------------ trees

func _find_trees() -> void:
	var level = world.game.get("level")
	if level == null:
		return
	var outside: Node = level.get_node_or_null("Outside")
	if outside == null:
		return
	for c in outside.get_children():
		if c is Node3D and String(c.name).contains("Tree"):
			c.set_meta("sway_phase", rng.randf() * TAU)
			trees.append(c)


func _update_trees() -> void:
	for t in trees:
		var ph: float = t.get_meta("sway_phase")
		t.rotation.x = sin(time * 0.9 + ph) * 0.012
		t.rotation.z = sin(time * 0.7 + ph * 1.7) * 0.016


# ------------------------------------------------------------------ sound

func _build_sounds() -> void:
	for i in 8:
		_chirps.append(WorldSounds.chirp(100 + i))
	for i in 3:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Ambience"
		p.unit_size = 8.0
		p.max_distance = 60.0
		p.volume_db = -10.0
		add_child(p)
		_chirp_players.append(p)
	_breeze = AudioStreamPlayer.new()
	_breeze.stream = WorldSounds.breeze()
	_breeze.bus = "Ambience"
	_breeze.volume_db = -60.0
	add_child(_breeze)
	_breeze.play()
	_crickets = AudioStreamPlayer.new()
	_crickets.stream = WorldSounds.crickets()
	_crickets.bus = "Ambience"
	_crickets.volume_db = -60.0
	add_child(_crickets)
	_crickets.play()


func _update_sounds(delta: float, night: float) -> void:
	if _breeze == null:
		return
	var cam := get_viewport().get_camera_3d()
	var ear := cam.global_position if cam else Vector3.ZERO
	var inside := _in_garage(ear)
	var muffle := -7.0 if inside else 0.0
	_breeze.volume_db = linear_to_db(lerpf(0.22, 0.12, night)) + muffle
	_crickets.volume_db = linear_to_db(maxf(0.0001, night * 0.35)) + muffle
	_next_chirp -= delta * (1.0 - night)
	if _next_chirp <= 0.0:
		_next_chirp = rng.randf_range(1.2, 5.0)
		var p: AudioStreamPlayer3D = null
		for c in _chirp_players:
			if not c.playing:
				p = c
		if p:
			p.stream = _chirps[rng.randi() % _chirps.size()]
			p.pitch_scale = rng.randf_range(0.9, 1.15)
			p.position = _outdoor_spot(ear)
			p.play()


func _outdoor_spot(around: Vector3) -> Vector3:
	for i in 6:
		var a := rng.randf() * TAU
		var d := rng.randf_range(8.0, 22.0)
		var p := Vector3(around.x + cos(a) * d, rng.randf_range(3.0, 6.0), around.z + sin(a) * d)
		if not _in_garage(p):
			return p
	return Vector3(around.x, 5.0, around.z + 12.0)


func _in_garage(p: Vector3) -> bool:
	return p.x > GARAGE_MIN.x and p.x < GARAGE_MAX.x and p.z > GARAGE_MIN.z and p.z < GARAGE_MAX.z and p.y < GARAGE_MAX.y
