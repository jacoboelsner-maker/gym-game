class_name GymPlayer
extends ChaosPlayer
## The local player. Movement, carrying, throwing and ragdolls come from
## ChaosPlayer (chaos-physics). This adds the CartoonBody look (body-morph),
## a third-person mouse camera, sounds, and set/pose locking.

const MOUSE_SENS := 0.004

var body: CartoonBody
var blender_char: Node3D       # optional Blender-made character (F2)
var using_blender := false
## True while the game has a station/fridge/mirror in front of us, so E
## goes to that instead of picking up a prop.
var interact_claimed := false
var cam_pivot: Node3D
var spring: SpringArm3D
var camera: Camera3D
var _yaw := 0.0
var _pitch := -0.25
var _last_stats := {}
var _was_air := false
var no_flop_until := 0   # msec; racking the bar uses the flop button by default
var _npc_scan := 0.0


func _ready() -> void:
	player_name = UiBus.local_name
	color = Color(1.0, 0.75, 0.55)
	add_to_group("player")
	_build_camera()
	camera_rig = cam_pivot
	super._ready()
	# Ragdoll should be as wide as the character looks.
	ragdolled.connect(func(_r): Audio.play(&"ragdoll_hit", global_position))
	if GymCharacterAnimator.saved_choice():
		toggle_blender_character.call_deferred()


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	body = CartoonBody.new()
	body.name = "Body"
	body.rotation.y = PI   # CartoonBody faces +Z, ChaosPlayer faces -Z
	_visual.add_child(body)
	LookDresser.dress(body, Looks.local_look)   # character creator look
	body.motion.footstep.connect(func(_side):
		if is_on_floor() and not is_ragdoll:
			Audio.play(&"footstep", global_position, {"volume_db": -10.0}))


func _build_camera() -> void:
	cam_pivot = Node3D.new()
	cam_pivot.name = "CameraRig"
	cam_pivot.top_level = true
	add_child(cam_pivot)
	spring = SpringArm3D.new()
	spring.spring_length = 3.2
	spring.margin = 0.2
	spring.collision_mask = Chaos.LAYER_WORLD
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
		get_viewport().set_input_as_handled()   # first click grabs the mouse, doesn't throw
	elif event is InputEventKey and event.is_action_pressed(&"ui_pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENS * float(Settings.get_value("mouse_sensitivity"))
		var flip := -1.0 if Settings.get_value("invert_y") else 1.0
		_yaw -= event.relative.x * sens
		_pitch = clampf(_pitch - event.relative.y * sens * flip, -1.2, 0.5)
		_apply_cam()


func _apply_cam() -> void:
	cam_pivot.rotation = Vector3(0, _yaw, 0)
	spring.rotation = Vector3(_pitch, 0, 0)


## Right-stick look from the Pad autoload (already scaled to radians).
func pad_look(v: Vector2) -> void:
	_yaw -= v.x
	_pitch = clampf(_pitch - v.y, -1.2, 0.5)
	_apply_cam()


## Gym NPCs sit on the world collision layer, so the camera's spring arm used
## to bump into them and zoom right into your head (the Rack Curler standing
## next to you at the squat rack). The camera now passes through people.
func _ignore_npcs_for_camera() -> void:
	for n in get_tree().get_nodes_in_group("gym_npc"):
		if n is CollisionObject3D:
			spring.add_excluded_object((n as CollisionObject3D).get_rid())


## Point the camera to look from behind at the given world yaw (+Z-forward convention).
func set_camera_yaw(yaw: float) -> void:
	_yaw = yaw + PI
	_apply_cam()


## E goes to the game's interaction when something is in front of us.
## Racking the bar (B / R) is also the flop button: don't faceplant right after.
func ragdoll(impulse: Vector3 = Vector3.ZERO, reason: StringName = &"hit", faceplant_dir: Vector3 = Vector3.ZERO) -> void:
	if reason == &"flop" and Time.get_ticks_msec() < no_flop_until:
		return
	var was := is_ragdoll
	super.ragdoll(impulse, reason, faceplant_dir)
	if is_ragdoll and not was and is_instance_valid(ragdoll_body):
		# Flop as yourself, not as a pile of grey ovals (game/ragdoll_skin.gd).
		_visual.visible = true
		if not using_blender:
			RagdollSkin.attach(body, ragdoll_body, _visual)


func _read_input() -> void:
	if interact_claimed and Input.is_action_just_pressed(&"interact"):
		move_input = Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")
		if Input.is_action_just_pressed(&"jump"):
			want_jump = true
		return
	var jumped := Input.is_action_just_pressed(&"jump") and is_on_floor()
	super._read_input()
	if jumped:
		body.kick_jiggle(Vector3(0, 1.0, 0))
		Audio.play(&"jump_boing", global_position)


func _process(delta: float) -> void:
	cam_pivot.global_position = get_focus_point() + Vector3(0, 0.1, 0)
	# Backed into a wall (or flopped against the fridge) the spring arm pulls
	# the camera into your own head. Fade the body out instead of filling the
	# screen with a giant close-up of skin.
	# Hide under 0.7 m, show again past 0.9 m: one cut-off made the body blink
	# on and off while the camera spring wobbled around it.
	var cam_d := camera.global_position.distance_to(cam_pivot.global_position)
	if not using_blender:
		if body.visible and cam_d < 0.7:
			body.visible = false
		elif not body.visible and cam_d > 0.9:
			body.visible = true
	_npc_scan -= delta
	if _npc_scan <= 0.0:
		_npc_scan = 1.0
		_ignore_npcs_for_camera()
	# Walk/run/jump animation lives in the body (body_motion.gd); just tell it
	# what it can't see for itself.
	body.grounded = 1 if is_on_floor() or is_ragdoll else 0
	body.carrying = held != null
	var air := not is_on_floor()
	if _was_air and not air:
		body.kick_jiggle(Vector3(0, -1.2, 0))
	_was_air = air


## Snap to a spot and face a direction (world yaw, +Z-forward) for a set or a pose.
func lock_to(pos: Vector3, facing_yaw: float) -> void:
	if held:
		drop()
	input_locked = true
	global_position = Vector3(pos.x, global_position.y, pos.z)
	velocity = Vector3.ZERO
	rotation.y = facing_yaw + PI


func unlock() -> void:
	input_locked = false
	body.play_pose("relaxed")
	anim_event(&"set_end")


## Swap between the cartoon body and the Blender-made model. Both are fully
## animated; the Blender one is animated from code by GymCharacterAnimator.
## The choice is remembered between runs.
func toggle_blender_character() -> void:
	if blender_char == null:
		var anim := GymCharacterAnimator.new()
		anim.rotation.y = PI   # the model faces +Z, ChaosPlayer faces -Z
		_visual.add_child(anim)
		anim.setup(self)
		blender_char = anim
	using_blender = not using_blender
	blender_char.visible = using_blender
	body.visible = not using_blender
	apply_blender_stats(_last_stats)
	if using_blender:
		blender_char.call("snap_stats")
	GymCharacterAnimator.save_choice(using_blender)


## Tell the Blender character what's happening: set_start(station), rep,
## rep_fail, set_end, eat, sleep. Harmless if it isn't in use.
func anim_event(kind: StringName, arg: Variant = "") -> void:
	if kind == &"set_start":
		body.begin_set(CartoonBodyPoses.STATION_LIFT.get(str(arg), "curl"))
	if blender_char:
		blender_char.call("event", kind, arg)


func apply_blender_stats(stats: Dictionary) -> void:
	_last_stats = stats
	# Wider body = wider ragdoll.
	var w := 1.0 + float(stats.get("fat", 0.0)) * 0.35 + float(stats.get("chest", 0.0)) * 0.2
	body_scale = Vector3(w, 1.0, w)
	if blender_char and using_blender:
		blender_char.call("apply_stats", stats)
