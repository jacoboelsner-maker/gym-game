extends Node3D
## Quick character look check without loading the whole game: four crew members
## in a lit studio, plus a face close-up and a strain face.
## Run: xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver vulkan res://tests/character_lineup.tscn -- <out_dir>

var out := "/tmp/lineup"
var bodies: Array[CartoonBody] = []
var cam: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	get_window().size = Vector2i(1280, 720)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("3d8bff")
	sm.sky_horizon_color = Color("bfe6ff")
	sm.ground_horizon_color = Color("bfe6ff")
	sm.ground_bottom_color = Color("6aa84f")
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.6
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.15
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_color = Color("fff4e0")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.22
	fill.light_color = Color("b8c8ff")
	fill.light_specular = 0.0
	fill.rotation_degrees = Vector3(-25, 150, 0)
	add_child(fill)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("3a4f8a")
	floor_mi.material_override = fm
	add_child(floor_mi)
	var presets := ["skinny", "average", "gym_bro", "dad_bod"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in presets.size():
		var b := CartoonBody.new()
		b.stats = CartoonBodyStats.from_preset(presets[i])
		b.position = Vector3(-2.1 + i * 1.4, 0, 0)
		b.auto_motion = false
		add_child(b)
		bodies.append(b)
		var look := CharacterLook.default_look() if i < 2 else CharacterLook.random_look(rng)
		if i == 1:
			look["acc"] = []
			look["skin"] = 3
			look["hair"] = "mullet"
		LookDresser.dress(b, look)
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	await _wait(1.0)
	_look(Vector3(0.8, 1.6, 6.2), Vector3(0, 1.05, 0))
	await _wait(0.8)
	await _shot("c1_lineup.png")
	var b0: CartoonBody = bodies[1]
	var hp: Vector3 = b0._m.head_mesh.global_position
	_look(hp + Vector3(0.25, 0.05, 0.85), hp)
	await _wait(0.5)
	await _shot("c2_face.png")
	b0.play_pose("most_muscular")
	await _wait(1.2)
	hp = b0._m.head_mesh.global_position
	_look(hp + Vector3(-0.25, 0.0, 0.85), hp)
	await _shot("c3_strain_face.png")
	for b in bodies:
		b.play_pose("double_biceps")
	_look(Vector3(-0.8, 1.5, 6.0), Vector3(0, 1.1, 0))
	await _wait(1.5)
	await _shot("c4_double_biceps.png")
	get_tree().quit()


func _look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at)
	cam.make_current()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(file: String) -> void:
	await RenderingServer.frame_post_draw
	get_tree().root.get_texture().get_image().save_png(out + "/" + file)
	print("saved ", file)
