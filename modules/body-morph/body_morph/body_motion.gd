## Procedural "life" layer for CartoonBody: walk / run cycles, jumping and
## falling, landing squash, leaning into turns, carrying, and an idle that
## breathes, shifts its weight and looks around.
##
## It needs no input from the game: every frame it looks at how the body moved
## in the world and works out the rest. So the local player, co-op friends,
## swole mate bots and NPCs all get it for free. The game can still help:
##   body.grounded = is_on_floor()   # sharper jump/land timing (optional)
##   body.carrying = held != null    # arms reach forward to hold a prop
##
## Output is additive: joint rotations (radians) that CartoonBody adds on top
## of the current pose, foot offsets for the leg IK, and a hips offset.
class_name CartoonBodyMotion
extends RefCounted

## Fired on each footfall (side "l" or "r"), for footstep sounds or dust.
signal footstep(side: String)
## Fired when the body lands after being in the air. speed = fall speed (m/s).
signal landed(speed: float)

const WALK_SPEED := 2.0     # m/s where the walk is "full"
const RUN_SPEED := 5.0      # m/s where the run is "full"
const D2R := PI / 180.0

# --- outputs read by CartoonBody
var add := {}                     # joint name -> Vector3 (radians), added to the pose
var foot := {"l": Vector3.ZERO, "r": Vector3.ZERO}   # body-space offset of each foot
var foot_pitch := {"l": 0.0, "r": 0.0}               # toe up (+) / down (-), radians
var hips := Vector3.ZERO          # hips offset (metres)
var lean := Vector3.ZERO          # whole-body tilt (radians): z = lean into turns
var squash_kick := 0.0            # one-shot squash impulse for CartoonBody to consume

# --- state (public so tests and screenshots can read it)
var speed := 0.0                  # smoothed ground speed (m/s)
var gait := 0.0                   # 0 standing .. 1 moving
var run := 0.0                    # 0 walk .. 1 run
var air := 0.0                    # 0 grounded .. 1 in the air
var phase := 0.0                  # walk cycle angle (radians)
var vertical_speed := 0.0

var _prev_pos := Vector3.ZERO
var _prev_yaw := 0.0
var _fresh := true
# Time since the body last moved, and the speed measured then. Players move
# in physics ticks (60 a second) but we draw at the screen's rate (144, 240,
# or uncapped), so most drawn frames see no movement and a few see a big
# jump. We measure over the real time between moves instead of per frame.
var _since_move := 0.0
var _held_v := Vector3.ZERO
var _held_dyaw := 0.0
const HOLD_TIME := 0.1   # no move for this long = really standing still
var _vel := Vector3.ZERO          # smoothed, body space
var _turn := 0.0                  # smoothed yaw rate (rad/s)
var _accel := 0.0                 # smoothed forward acceleration
var _prev_fwd := 0.0
var _air_hold := 0.0
var _was_air := false
var _min_vy := 0.0
var _carry := 0.0
var _t := 0.0
var _look := 0.0
var _look_target := 0.0
var _look_timer := 2.5
var _fidget := 0.0
var _fidget_timer := 6.0
var _step_sign := 1.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	_look_timer = _rng.randf_range(1.5, 4.0)


## Forget the last position (after a teleport, e.g. snapping to a station).
func reset() -> void:
	_fresh = true


## grounded: -1 = guess from motion, 0 = in the air, 1 = on the floor.
## free: 0..1, how much the arms/spine are free to swing (0 while posing or lifting).
## muscle: 0..1 how big the body is (bigger = wider, heavier stride).
func update(node: Node3D, delta: float, grounded: int, carrying: bool, free: float, muscle: float, fat: float) -> void:
	if delta <= 0.0:
		return
	_t += delta
	var xf := node.global_transform
	var basis := xf.basis.orthonormalized()
	var pos := xf.origin
	var yaw := atan2(basis.z.x, basis.z.z)
	if _fresh:
		_prev_pos = pos
		_prev_yaw = yaw
		_fresh = false
		_since_move = 0.0
		_held_v = Vector3.ZERO
		_held_dyaw = 0.0
	_since_move += delta
	var step := pos - _prev_pos
	var dturn := wrapf(yaw - _prev_yaw, -PI, PI)
	var moved := step.length_squared() > 1e-10 or absf(dturn) > 1e-6
	if moved or _since_move >= HOLD_TIME:
		_held_v = step / _since_move
		_held_dyaw = dturn / _since_move
		_prev_pos = pos
		_prev_yaw = yaw
		_since_move = 0.0
		if _held_v.length() > 15.0:          # teleport, not movement
			_held_v = Vector3.ZERO
			_held_dyaw = 0.0
	var v := _held_v
	var dyaw := _held_dyaw
	var local := basis.inverse() * v
	var k := 1.0 - exp(-12.0 * delta)
	_vel = _vel.lerp(Vector3(local.x, 0.0, local.z), k)
	vertical_speed = lerpf(vertical_speed, local.y, 1.0 - exp(-25.0 * delta))
	_turn = lerpf(_turn, clampf(dyaw, -12.0, 12.0), 1.0 - exp(-8.0 * delta))
	var fwd := _vel.z
	_accel = lerpf(_accel, (fwd - _prev_fwd) / delta, 1.0 - exp(-6.0 * delta))
	_prev_fwd = fwd
	speed = Vector2(_vel.x, _vel.z).length()

	# ---- air / ground
	var in_air: bool
	if grounded >= 0:
		in_air = grounded == 0
	else:
		if absf(local.y) > 1.3:
			_air_hold = 0.28
		_air_hold -= delta
		in_air = _air_hold > 0.0
	if in_air:
		_min_vy = minf(_min_vy, local.y)
	elif _was_air:
		var fall := -_min_vy
		if fall > 1.5:
			squash_kick -= clampf(fall * 0.55, 1.0, 5.0)
			landed.emit(fall)
		_min_vy = 0.0
	_was_air = in_air
	air = move_toward(air, 1.0 if in_air else 0.0, delta * (7.0 if in_air else 12.0))

	var g_target := smoothstep(0.25, 1.1, speed) * (1.0 - air)
	gait = move_toward(gait, g_target, delta * 5.0)
	run = move_toward(run, clampf((speed - WALK_SPEED) / (RUN_SPEED - WALK_SPEED), 0.0, 1.0), delta * 3.0)
	_carry = move_toward(_carry, 1.0 if carrying else 0.0, delta * 5.0)

	# ---- walk cycle phase. One cycle = two steps.
	var stride := lerpf(0.85, 1.7, run) * (1.0 - 0.15 * fat)
	var dir := signf(fwd) if absf(fwd) > 0.2 else 1.0
	if gait > 0.01:
		phase = fmod(phase + TAU * speed / stride * delta, TAU)
	var s := sin(phase)
	var c := cos(phase)
	# footstep events at each heel strike (cos crosses its max/min)
	var sign_now := signf(sin(phase - PI * 0.5) + 0.0001)
	if gait > 0.4 and sign_now != _step_sign:
		footstep.emit("l" if sign_now > 0.0 else "r")
	_step_sign = sign_now

	add.clear()
	var amp := minf(lerpf(0.16, 0.3, run), stride * 0.25) * gait
	var lift := lerpf(0.09, 0.2, run) * gait
	for side in ["l", "r"]:
		var p := phase if side == "l" else phase + PI
		var fz := cos(p) * amp * dir
		var up := maxf(-sin(p), 0.0)
		var fy := pow(up, 1.4) * lift
		foot[side] = Vector3(0.0, fy, fz)
		# toe: heel strike = toe up, push off = toe down
		foot_pitch[side] = (-sin(p) * 0.25 * gait * (0.6 + 0.6 * run)) * (1.0 if up > 0.0 else 0.35)

	# ---- hips: drop into the stride, bounce twice per cycle, sway side to side
	var bounce := absf(c)               # 1 at heel strike, 0 at passing
	var drop := gait * (0.035 + 0.06 * run)
	var bob := gait * lerpf(0.025, 0.06, run)
	hips = Vector3(
		s * gait * (0.025 - 0.015 * run) * (1.0 + fat),
		-drop - bob * bounce + (1.0 - bounce) * bob * 0.4 * run,
		-0.02 * run * gait)

	# ---- whole body lean: into the turn, forward with speed and acceleration
	var turn_lean := clampf(-_turn * speed * 0.03, -0.25, 0.25)
	var fwd_lean := gait * (0.04 + 0.14 * run) + clampf(_accel * 0.015, -0.12, 0.12)
	lean = Vector3(0.0, 0.0, turn_lean)

	# ---- torso twist with the stride (hips one way, chest the other)
	var twist := gait * lerpf(7.0, 12.0, run) * D2R
	_add("hips", Vector3(0, c * twist, s * 3.0 * D2R * gait))
	_add("chest", Vector3(0, -c * twist * 1.4 * free, 0))
	_add("spine", Vector3(fwd_lean * (1.0 - air) + bounce * 4.0 * D2R * run * gait, 0, 0))
	_add("head", Vector3(-fwd_lean * 0.7 - bounce * 3.0 * D2R * run * gait, c * twist * 0.5, 0))

	# ---- arms swing opposite the legs, elbows bend more as you run
	var swing := gait * lerpf(26.0, 55.0, run) * D2R * free * (1.0 - _carry)
	var elbow := gait * lerpf(-14.0, -80.0, run) * D2R * free * (1.0 - _carry)
	var flare := (muscle * 10.0 + fat * 6.0) * D2R
	_add("shoulder_l", Vector3(c * swing * dir, 0, flare * gait))
	_add("shoulder_r", Vector3(-c * swing * dir, 0, -flare * gait))
	_add("elbow_l", Vector3(elbow + minf(c, 0.0) * 18.0 * D2R * gait * run, 0, 0))
	_add("elbow_r", Vector3(elbow + minf(-c, 0.0) * 18.0 * D2R * gait * run, 0, 0))

	# ---- carrying something: arms reach forward and hug it
	if _carry > 0.001:
		var w := _carry * free
		_add("shoulder_l", Vector3(-72.0 * D2R * w, 0, 12.0 * D2R * w))
		_add("shoulder_r", Vector3(-72.0 * D2R * w, 0, -12.0 * D2R * w))
		_add("elbow_l", Vector3(-38.0 * D2R * w, 0, -10.0 * D2R * w))
		_add("elbow_r", Vector3(-38.0 * D2R * w, 0, 10.0 * D2R * w))
		_add("spine", Vector3(-6.0 * D2R * w, 0, 0))   # lean back against the weight

	# ---- jump / fall: knees up, arms out, flail when falling fast
	if air > 0.001:
		var falling := clampf(-vertical_speed / 6.0, 0.0, 1.0)
		var flail := sin(_t * 17.0) * 22.0 * D2R * falling
		foot["l"] += Vector3(0, 0.26, 0.12) * air
		foot["r"] += Vector3(0, 0.12, -0.08) * air
		foot_pitch["l"] += -0.3 * air
		foot_pitch["r"] += 0.2 * air
		_add("shoulder_l", Vector3((-25.0 * D2R + flail) * air * free, 0, (50.0 + 30.0 * falling) * D2R * air * free))
		_add("shoulder_r", Vector3((-25.0 * D2R - flail) * air * free, 0, -(50.0 + 30.0 * falling) * D2R * air * free))
		_add("elbow_l", Vector3(-35.0 * D2R * air * free, 0, 0))
		_add("elbow_r", Vector3(-35.0 * D2R * air * free, 0, 0))
		_add("spine", Vector3(-8.0 * D2R * air, 0, 0))
		_add("head", Vector3(-10.0 * D2R * air * (1.0 - falling) + 15.0 * D2R * falling * air, 0, 0))

	# ---- idle: breathe, shift weight, look around, the odd stretch
	var idle := (1.0 - gait) * (1.0 - air) * free
	if idle > 0.001:
		var breath := sin(_t * 2.2)
		var sway := sin(_t * 0.55)
		_add("chest", Vector3(-breath * 2.0 * D2R * idle, 0, 0))
		_add("shoulder_l", Vector3(0, 0, (breath * 2.0 + 1.5) * D2R * idle))
		_add("shoulder_r", Vector3(0, 0, -(breath * 2.0 + 1.5) * D2R * idle))
		_add("hips", Vector3(0, 0, sway * 2.5 * D2R * idle))
		_add("spine", Vector3(0, 0, -sway * 2.0 * D2R * idle))
		hips += Vector3(sway * 0.018 * idle, -absf(sway) * 0.008 * idle, 0)
		_look_timer -= delta
		if _look_timer <= 0.0:
			_look_timer = _rng.randf_range(2.0, 5.5)
			_look_target = 0.0 if _rng.randf() < 0.4 else _rng.randf_range(-38.0, 38.0) * D2R
		_look = lerpf(_look, _look_target, 1.0 - exp(-4.0 * delta))
		_add("neck", Vector3(0, _look * 0.4 * idle, 0))
		_add("head", Vector3(0, _look * 0.6 * idle, -_look * 0.12 * idle))
		# Every so often roll the shoulders / crack the neck.
		_fidget_timer -= delta
		if _fidget_timer <= 0.0:
			_fidget_timer = _rng.randf_range(7.0, 14.0)
			_fidget = 1.0
		if _fidget > 0.0:
			_fidget = maxf(_fidget - delta * 0.8, 0.0)
			var f := sin(_fidget * PI) * idle
			_add("shoulder_l", Vector3(sin(_fidget * TAU * 2.0) * 12.0 * D2R * f, 0, 10.0 * D2R * f))
			_add("shoulder_r", Vector3(-sin(_fidget * TAU * 2.0) * 12.0 * D2R * f, 0, -10.0 * D2R * f))
			_add("head", Vector3(0, 0, sin(_fidget * TAU) * 14.0 * D2R * f))
	else:
		_look = lerpf(_look, 0.0, 1.0 - exp(-6.0 * delta))


## Squash impulse since last call (CartoonBody adds it to its squash spring).
func take_squash() -> float:
	var q := squash_kick
	squash_kick = 0.0
	return q


func _add(joint: String, v: Vector3) -> void:
	add[joint] = add.get(joint, Vector3.ZERO) + v
