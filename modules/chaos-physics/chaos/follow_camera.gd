## ChaosFollowCam — simple third-person mouse-look camera that keeps following
## the player even while they are a ragdoll.
class_name ChaosFollowCam
extends Node3D

@export var target: ChaosPlayer
@export var distance: float = 5.0
@export var mouse_sensitivity: float = 0.003

var _pitch: float = -0.35
var _arm: SpringArm3D
var camera: Camera3D


func _ready() -> void:
	_arm = SpringArm3D.new()
	_arm.spring_length = distance
	_arm.collision_mask = Chaos.LAYER_WORLD
	_arm.margin = 0.2
	add_child(_arm)
	camera = Camera3D.new()
	camera.fov = 70
	_arm.add_child(camera)
	camera.current = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y -= event.relative.x * mouse_sensitivity
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity, -1.2, 0.5)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed(&"release_mouse"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if target == null:
		return
	global_position = global_position.lerp(target.get_focus_point(), clampf(12.0 * delta, 0, 1))
	_arm.rotation.x = _pitch
