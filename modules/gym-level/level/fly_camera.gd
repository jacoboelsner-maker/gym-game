## Simple free-fly preview camera. Hold right mouse to look, WASD to move.
extends Camera3D

@export var speed := 5.0
var _yaw := 0.0
var _pitch := 0.0
var _looking := false


func sync_angles() -> void:
	_yaw = rotation.y
	_pitch = rotation.x


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT:
		_looking = e.pressed
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _looking else Input.MOUSE_MODE_VISIBLE
	elif e is InputEventMouseMotion and _looking:
		_yaw -= e.relative.x * 0.003
		_pitch = clamp(_pitch - e.relative.y * 0.003, -1.55, 1.55)
		rotation = Vector3(_pitch, _yaw, 0)


func _process(delta: float) -> void:
	var d := Vector3.ZERO
	var b := global_transform.basis
	if Input.is_key_pressed(KEY_W): d -= b.z
	if Input.is_key_pressed(KEY_S): d += b.z
	if Input.is_key_pressed(KEY_A): d -= b.x
	if Input.is_key_pressed(KEY_D): d += b.x
	if Input.is_key_pressed(KEY_E): d += Vector3.UP
	if Input.is_key_pressed(KEY_Q): d -= Vector3.UP
	if d != Vector3.ZERO:
		var mult := 3.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0
		position += d.normalized() * speed * mult * delta
