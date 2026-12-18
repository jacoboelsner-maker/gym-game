class_name GymPlayer
extends CharacterBody3D
## The local player: walks around with WASD, third-person mouse camera,
## and shows a CartoonBody (body-morph module) that grows from the sim.

const WALK_SPEED := 4.5
const RUN_SPEED := 7.5
const JUMP_SPEED := 5.0
const GRAVITY := 14.0
const MOUSE_SENS := 0.004

var body: CartoonBody
var cam_pivot: Node3D
var spring: SpringArm3D
var camera: Camera3D
var blender_char: Node3D       # optional Blender-made character (F2)
var using_blender := false
var _last_stats := {}
var frozen := false          # true while doing a set or posing
var _yaw := 0.0
var _pitch := -0.25
var _step_t := 0.0


func _ready() -> void:
	add_to_group("player")
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)

	body = CartoonBody.new()
	body.name = "Body"
	add_child(body)

	cam_pivot = Node3D.new()
	cam_pivot.position.y = 1.5
	add_child(cam_pivot)
	spring = SpringArm3D.new()
	spring.spring_length = 3.2
	spring.margin = 0.2
	spring.add_excluded_object(get_rid())
	var probe := SphereShape3D.new()
	probe.radius = 0.25
	spring.shape = probe
	cam_pivot.add_child(spring)
	camera = Camera3D.new()
	camera.fov = 70
	spring.add_child(camera)
	camera.current = true
	_apply_cam()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * MOUSE_SENS
		_pitch = clampf(_pitch - event.relative.y * MOUSE_SENS, -1.2, 0.5)
		_apply_cam()


func _apply_cam() -> void:
	cam_pivot.rotation = Vector3(0, _yaw, 0)
	spring.rotation = Vector3(_pitch, 0, 0)


## Point the camera to look at the player from the given world yaw.
func set_camera_yaw(yaw: float) -> void:
	_yaw = yaw
	_apply_cam()


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if not frozen:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (Basis(Vector3.UP, _yaw) * Vector3(input.x, 0, input.y))
	var speed := RUN_SPEED if Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if is_on_floor():
		if not frozen and Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_SPEED
			body.kick_jiggle(Vector3(0, 1.0, 0))
			Audio.play(&"jump_boing", global_position)
	else:
		velocity.y -= GRAVITY * delta
	var was_air := not is_on_floor()
	move_and_slide()
	if was_air and is_on_floor():
		body.kick_jiggle(Vector3(0, -1.2, 0))
	if dir.length() > 0.1:
		var target := atan2(dir.x, dir.z)
		body.rotation.y = lerp_angle(body.rotation.y, target, minf(1.0, delta * 12.0))
		_step_t += delta * speed
		if _step_t > 1.6 and is_on_floor():
			_step_t = 0.0
			Audio.play(&"footstep", global_position, {"volume_db": -10.0})
		# Little cartoon bounce while walking.
		body.position.y = absf(sin(Time.get_ticks_msec() * 0.012)) * 0.06
	else:
		body.position.y = lerpf(body.position.y, 0.0, minf(1.0, delta * 10.0))


## Snap to a spot and face a direction (world yaw, radians) for a set.
func lock_to(pos: Vector3, facing_yaw: float) -> void:
	frozen = true
	global_position = Vector3(pos.x, global_position.y, pos.z)
	velocity = Vector3.ZERO
	body.rotation.y = facing_yaw


func unlock() -> void:
	frozen = false
	body.play_pose("relaxed")


## Swap between the animated cartoon body and the Blender-made model.
## The Blender model has the same body-stat shape keys but no animations yet.
func toggle_blender_character() -> void:
	if blender_char == null:
		blender_char = ArtProps.make_character()
		if blender_char == null:
			return
		add_child(blender_char)
		# Its rest pose is a T-pose; drop the arms to the sides.
		var sk := blender_char.find_child("Skeleton3D", true, false) as Skeleton3D
		if sk:
			for side in [["LeftUpperArm", 1.0], ["RightUpperArm", -1.0]]:
				var i := sk.find_bone(side[0])
				if i != -1:
					sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(Vector3(0, 0, 1), side[1] * 1.35))
	using_blender = not using_blender
	blender_char.visible = using_blender
	body.visible = not using_blender
	apply_blender_stats(_last_stats)


func apply_blender_stats(stats: Dictionary) -> void:
	_last_stats = stats
	if blender_char and using_blender:
		blender_char.rotation.y = body.rotation.y
		blender_char.call("apply_stats", stats)


func _process(_d: float) -> void:
	if blender_char and using_blender:
		blender_char.rotation.y = body.rotation.y
