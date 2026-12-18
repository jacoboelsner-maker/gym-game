class_name PolishCameraFx
extends Node
## Third-person camera feel on top of the player's own rig:
## smooth follow (a little lag, more lag vertically so jumps don't jolt),
## zoom in during a set, wider FOV when sprinting, trauma-based shake.

const FOLLOW_XZ := 14.0
const FOLLOW_Y := 7.0
const SNAP_DIST := 4.0
const BASE_FOV := 70.0
const BASE_ARM := 3.2
const SET_ARM := 2.5

var polish: GamePolish
var trauma := 0.0           # 0..1, shake strength = trauma^2
var _fov_kick := 0.0
var _smooth := Vector3.ZERO
var _has_smooth := false
var _t := 0.0
var _noise := FastNoiseLite.new()


func _init(p: GamePolish = null) -> void:
	polish = p
	name = "CameraFx"
	process_priority = 100   # after the player has placed its rig


func _ready() -> void:
	_noise.frequency = 2.2
	_noise.seed = 7


## Add camera shake. 0.2 = bump, 0.5 = dropped bar, 0.8 = PR / ragdoll.
func shake(amount: float) -> void:
	trauma = clampf(trauma + amount * float(Settings.get_value("screen_shake")), 0.0, 1.0)


## Quick zoom-out punch (degrees).
func fov_kick(deg: float) -> void:
	_fov_kick = maxf(_fov_kick, deg)


func _process(delta: float) -> void:
	var pl := polish.player()
	if pl == null or not ("cam_pivot" in pl):
		return
	var pivot: Node3D = pl.cam_pivot
	var spring: SpringArm3D = pl.spring
	var cam: Camera3D = pl.camera
	if pivot == null or cam == null:
		return
	_t += delta
	# 1) Smooth follow. The player's _process just put the rig on the player.
	var target := pivot.global_position
	if not _has_smooth or _smooth.distance_to(target) > SNAP_DIST:
		_smooth = target
		_has_smooth = true
	else:
		var kx := 1.0 - exp(-FOLLOW_XZ * delta)
		var ky := 1.0 - exp(-FOLLOW_Y * delta)
		_smooth = Vector3(lerpf(_smooth.x, target.x, kx), lerpf(_smooth.y, target.y, ky), lerpf(_smooth.z, target.z, kx))
	pivot.global_position = _smooth

	# 2) Arm length + FOV.
	var sim := polish.sim()
	var in_set := sim != null and sim.is_set_active()
	var arm_target := SET_ARM if in_set else BASE_ARM
	spring.spring_length = lerpf(spring.spring_length, arm_target, 1.0 - exp(-4.0 * delta))
	var speed := Vector2(pl.velocity.x, pl.velocity.z).length() if "velocity" in pl else 0.0
	var fov_target := BASE_FOV + clampf((speed - 5.0) * 2.0, 0.0, 7.0) + _fov_kick
	cam.fov = lerpf(cam.fov, fov_target, 1.0 - exp(-6.0 * delta))
	_fov_kick = maxf(0.0, _fov_kick - delta * 18.0)

	# 3) Shake.
	trauma = maxf(0.0, trauma - delta * 1.4)
	var s := trauma * trauma
	cam.h_offset = _noise.get_noise_2d(_t * 40.0, 0.0) * 0.18 * s
	cam.v_offset = _noise.get_noise_2d(0.0, _t * 40.0) * 0.18 * s
	cam.rotation.z = _noise.get_noise_2d(_t * 40.0, 100.0) * 0.06 * s
