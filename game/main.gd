extends Node3D
## Placeholder main scene. Builds a tiny test room in code so the project
## runs before any modules are imported. Modules get wired in here later.

const MOVE_SPEED := 5.0
const JUMP_SPEED := 5.5

var player: CharacterBody3D


func _ready() -> void:
	_build_room()
	_build_player()
	_build_label()


func _build_room() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.75, 0.95)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.9)
	e.ambient_light_energy = 0.6
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)

	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 20)
	shape.shape = box
	floor_body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mesh.mesh = bm
	mesh.material_override = _mat(Color(0.35, 0.35, 0.4))
	floor_body.add_child(mesh)
	floor_body.position.y = -0.5
	add_child(floor_body)

	# A cartoon "dumbbell" so there's something gym-shaped to look at.
	var bell := Node3D.new()
	bell.position = Vector3(2, 0.25, -2)
	for x in [-0.35, 0.35]:
		var plate := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.25
		cyl.bottom_radius = 0.25
		cyl.height = 0.12
		plate.mesh = cyl
		plate.rotation_degrees.z = 90
		plate.position.x = x
		plate.material_override = _mat(Color(0.9, 0.2, 0.2))
		bell.add_child(plate)
	var bar := MeshInstance3D.new()
	var bar_mesh := CylinderMesh.new()
	bar_mesh.top_radius = 0.04
	bar_mesh.bottom_radius = 0.04
	bar_mesh.height = 0.9
	bar.mesh = bar_mesh
	bar.rotation_degrees.z = 90
	bar.material_override = _mat(Color(0.8, 0.8, 0.8))
	bell.add_child(bar)
	add_child(bell)


func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.add_to_group("player")
	player.position = Vector3(0, 1, 0)
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	player.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = CapsuleMesh.new()
	mesh.material_override = _mat(Color(1.0, 0.75, 0.55))
	player.add_child(mesh)
	add_child(player)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 4, 7)
	cam.rotation_degrees.x = -25
	add_child(cam)


func _build_label() -> void:
	var layer := CanvasLayer.new()
	var label := Label.new()
	label.text = "GYM GAME - skeleton build\nWASD to move, Space to jump"
	label.position = Vector2(24, 24)
	label.add_theme_font_size_override("font_size", 28)
	layer.add_child(label)
	add_child(layer)


func _physics_process(delta: float) -> void:
	if player == null:
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	player.velocity.x = input.x * MOVE_SPEED
	player.velocity.z = input.y * MOVE_SPEED
	if player.is_on_floor():
		if Input.is_action_just_pressed("jump"):
			player.velocity.y = JUMP_SPEED
	else:
		player.velocity.y -= 9.8 * delta
	player.move_and_slide()


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m
