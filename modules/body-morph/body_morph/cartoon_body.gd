## A procedural cartoon gym character whose body visibly changes with its stats.
##
## Drop a CartoonBody node in a scene (or CartoonBody.new()), give it a
## CartoonBodyStats resource (or leave empty for "average"), then:
##   body.set_stat("arms", 0.8)            # grows smoothly toward the new value
##   body.apply_stats_dict(net_dict)       # e.g. from the network
##   body.play_pose("double_biceps")      # springy cartoon pose blend
##   await body.do_rep("curl")            # one rep with squash and stretch
##   body.add_pump(1.0); body.oil = 0.8   # temporary swell / body oil shine
## Everything is built in code: no imported models, rigs or textures.
## Character faces +Z. Origin is between the feet.
class_name CartoonBody
extends Node3D

signal rep_finished(exercise: String)
signal pose_changed(pose_name: String)
## Emitted when the displayed body shape has been rebuilt.
signal body_rebuilt

const TOON_SHADER := preload("shaders/toon.gdshader")
## Skin gets softer, three-tone shading with warm shadows and a light sheen
## so muscle shapes read from a distance.
const SKIN_SHADING := {"bands": 3.0, "band_softness": 0.2, "shadow_tint": Color(0.92, 0.52, 0.5),
	"shadow_fill": 0.34, "terminator": 0.55, "gloss": 0.35}
const OUTLINE_SHADER := preload("shaders/outline.gdshader")
## Render layer 11: every character mesh is on it (as well as layer 1), so a
## light can brighten characters only (the night "character fill").
const CHARACTER_LAYER := 1 << 10

const UPPER_ARM := 0.30
const FOREARM := 0.27
const THIGH := 0.42
const SHIN := 0.40
const ANKLE_H := 0.075
const HIP_DROP := 0.04
const HIPS_Y := ANKLE_H + SHIN + THIGH + HIP_DROP
const TORSO_BOTTOM := -0.13
const TORSO_LEN := 0.76

@export var stats: CartoonBodyStats:
	set(v):
		if stats and stats.changed.is_connected(_on_stats_changed):
			stats.changed.disconnect(_on_stats_changed)
		stats = v
		if stats:
			stats.changed.connect(_on_stats_changed)
@export var skin_color := Color(0.98, 0.74, 0.58)
@export var shorts_color := Color(0.16, 0.42, 0.95)
@export var shoe_color := Color(0.95, 0.95, 0.97)
@export var band_color := Color(0.95, 0.2, 0.25)
@export var hair_color := Color(0.25, 0.15, 0.1)
## How fast the visible body catches up with the stats (higher = faster).
@export var growth_speed := 1.5
## Wobble of fat and pecs. Scales with fat automatically.
@export var jiggle_strength := 1.0
@export var outline_width := 0.0045
## Cartoon head size (1 = realistic). Bigger heads read better from the game
## camera and make faces funnier. The creator's head shapes multiply this.
@export var head_size := 1.28
## Cartoon hand / shoe size (1 = realistic).
@export var hand_size := 1.35
@export var shoe_size := 1.2
## Walk/run/jump/idle animation worked out from how the body moves in the world
## (see body_motion.gd). Turn off for bodies that should stand still as statues.
@export var auto_motion := true

## Optional help for the motion layer: -1 = guess, 0 = in the air, 1 = on the floor.
var grounded := -1
## True while holding a prop: arms reach forward.
var carrying := false
## The walk / run / jump / idle layer. Its footstep and landed signals are public.
var motion := CartoonBodyMotion.new()

## Temporary muscle swell after training, decays to 0 over ~20 s.
var pump := 0.0
## Face/skin turns red while straining. Decays on its own.
var redness := 0.0
## Body oil shine (0..1). Purely cosmetic.
var oil := 0.0:
	set(v):
		oil = clampf(v, 0.0, 1.0)
		if _mat_skin:
			_mat_skin.set_shader_parameter("oil", oil)

var current_pose := "relaxed"

# --- internals ---
var _d := {}            # displayed stats (lerp toward stats)
var _dirty := true
var _rebuild_cd := 0.0
var _built_pump := 0.0          # pump the current meshes were built with
var _busy := false
var _pose_target := {}
var _springs := {}      # joint name -> {node, cur, vel}
var _hips_off := Vector3.ZERO
var _hips_off_vel := Vector3.ZERO
var _yaw := 0.0
var _yaw_vel := 0.0
var _yaw_base := 0.0
var _flare := 0.0
var _squash := 0.0
var _squash_vel := 0.0
var _bicep_pop := 0.0
var _brow := 0.0
var _mouth := 0.0
var _tremble := 0.0
var _time := 0.0
var _blink_t := 2.0
var _jigglers: Array = []
var _active_prop := ""
var _stiff := 1.0
var _free := 1.0        # 1 = arms free to swing (not posing or lifting)
var _lift := ""         # exercise whose set pose we're holding ("" = none)
var _pose_gen := 0      # bumps on every play_pose, so an old rep stops itself
var _blend_from := {}
var _blend_to := {}
var _blend_t := 0.0
var _blend_dur := 0.0
var _blend_grind := false
var _body_rot := Vector3.ZERO     # degrees, springs toward the pose's body_rot
var _body_rot_vel := Vector3.ZERO
var _body_pos := Vector3.ZERO
var _body_pos_vel := Vector3.ZERO
var _feet := Vector3.ZERO
var _feet_wide := 0.0
var _hang := 0.0
var _barbell: Node3D
var _hidden_bars: Array = []
var _plant_xf := Transform3D.IDENTITY
## During a station set: the station's use point. If whatever carries the body
## (a physics capsule) got pushed up onto the equipment, e.g. stands on the
## bench pad, the pose is lowered so it still lines up with the real floor.
var _set_spot: Node3D
var _floor_drop := 0.0

var _pivot: Node3D
var _hips: Node3D
var _spine: Node3D
var _chest: Node3D
var _neck: Node3D
var _head: Node3D
var _j := {}            # side joints: "shoulder_l", "elbow_l", "wrist_l", "hip_l", "knee_l", "ankle_l" ...
var _m := {}            # mesh instances by name
var _unit_sphere: SphereMesh
var _small_sphere: SphereMesh     # fewer triangles, for small face bits and abs
var _mat_skin: ShaderMaterial
var _mats := {}


func _ready() -> void:
	if stats == null:
		stats = CartoonBodyStats.from_preset("average")
	for n in CartoonBodyStats.NAMES:
		_d[n] = stats.get_stat(n)
	_build_rig()
	_pose_target = CartoonBodyPoses.resolve("relaxed")
	_rebuild()
	tag_render_layers()


## Put every mesh of this character (also hats, shirts, props added later by
## other code) on CHARACTER_LAYER. Call again after adding meshes.
func tag_render_layers() -> void:
	for gi in find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).layers |= CHARACTER_LAYER


# ============================================================ public API

## Set one stat (0..1). instant=true skips the smooth growth.
func set_stat(stat_name: String, value: float, instant := false) -> void:
	stats.set_stat(stat_name, value)
	if instant:
		_d[stat_name] = stats.get_stat(stat_name)
		_dirty = true


func get_stat(stat_name: String) -> float:
	return stats.get_stat(stat_name)


func get_stats_dict() -> Dictionary:
	return stats.to_dict()


func apply_stats_dict(d: Dictionary, instant := false) -> void:
	stats.from_dict(d)
	if instant:
		snap_to_stats()


## Jump the visible body straight to the current stats (no growth animation).
func snap_to_stats() -> void:
	for n in CartoonBodyStats.NAMES:
		_d[n] = stats.get_stat(n)
	_dirty = true


func apply_preset(preset_name: String, instant := false) -> void:
	apply_stats_dict(CartoonBodyStats.PRESETS.get(preset_name, {}), instant)


## Grow stats as a workout would: amount is spread over the exercise's muscles.
func train(exercise: String, amount := 0.02) -> void:
	var targets: Dictionary = CartoonBodyPoses.EXERCISES.get(exercise, {})
	for k in targets:
		stats.add_stat(k, amount * float(targets[k]))
	stats.add_stat("fat", -amount * 0.25)


func pose_names() -> Array:
	return CartoonBodyPoses.SHOWCASE.duplicate()


func play_pose(pose_name: String) -> void:
	current_pose = pose_name
	_pose_gen += 1
	_busy = false
	_lift = ""
	_blend_dur = 0.0
	_pose_target = CartoonBodyPoses.resolve(pose_name)
	_set_prop(str(_pose_target.get("prop", "")))
	if pose_name in CartoonBodyPoses.SHOWCASE:
		add_pump(0.25)
		kick_jiggle(Vector3(0, -0.6, 0))
		_squash_vel -= 2.0
	pose_changed.emit(pose_name)


func is_busy() -> bool:
	return _busy


## Get into position for a set: lie on the bench, grab the bar, hang from
## the pull-up bar... exercise is a key of CartoonBodyPoses.LIFTS: "curl",
## "press", "squat", "bench", "deadlift" or "pullup". play_pose("relaxed")
## (or end_set) gets back up.
func begin_set(exercise: String) -> void:
	var lift: Dictionary = CartoonBodyPoses.LIFTS.get(exercise, {})
	if lift.is_empty():
		return
	_pose_gen += 1
	_busy = false
	_lift = exercise
	_set_spot = _find_set_spot()
	current_pose = str(lift["rest"])
	_blend_pose(CartoonBodyPoses.resolve(current_pose), 0.35)
	_set_prop(str(_blend_to.get("prop", "")))


## The nearest "station_use_point" right under (or near) the body, if any.
func _find_set_spot() -> Node3D:
	if not is_inside_tree():
		return null
	var best: Node3D = null
	var best_d := 0.6
	var p := global_position
	for n in get_tree().get_nodes_in_group("station_use_point"):
		var q: Vector3 = (n as Node3D).global_position
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d < best_d and q.y < p.y + 0.1:
			best_d = d
			best = n
	return best


func end_set() -> void:
	play_pose("relaxed")


## The exercise whose set position we're in, or "".
func current_lift() -> String:
	return _lift


## One rep of any lift in CartoonBodyPoses.LIFTS. Awaitable. Ignored while
## another rep runs. Gets into the set position first if needed.
func do_rep(exercise := "curl", grow := 0.0) -> void:
	if _busy:
		return
	if not CartoonBodyPoses.LIFTS.has(exercise):
		exercise = "curl"
	var lift: Dictionary = CartoonBodyPoses.LIFTS[exercise]
	if _lift != exercise:
		begin_set(exercise)
		await _wait(0.35)
	_busy = true
	var gen := _pose_gen
	var rest := CartoonBodyPoses.resolve(str(lift["rest"]))
	var work := CartoonBodyPoses.resolve(str(lift["work"]))
	var lift_go: bool = lift["lift"] == "go"
	# A little dip before moving (anticipation).
	_squash_vel -= 1.2
	kick_jiggle(Vector3(0, -0.4, 0))
	# There...
	_blend_pose(work, float(lift["go"]), lift_go)
	await _wait(float(lift["go"]))
	if gen != _pose_gen:
		return
	if lift_go:
		_lockout(exercise)
	else:
		_squash_vel -= 2.5              # bottom of a squat / bar touches the chest
		kick_jiggle(Vector3(0, -1.0, 0))
	await _wait(float(lift["hold"]))
	if gen != _pose_gen:
		return
	# ...and back again.
	_blend_pose(rest, float(lift["back"]), not lift_go)
	await _wait(float(lift["back"]))
	if gen != _pose_gen:
		return
	if not lift_go:
		_lockout(exercise)
	redness = minf(redness + 0.12, 1.0)
	add_pump(0.06)
	if grow > 0.0:
		train(exercise, grow)
	_busy = false
	rep_finished.emit(exercise)


## Top of the lift: stretch up, pop the muscles, wobble the fat.
func _lockout(exercise: String) -> void:
	_squash_vel += 3.0
	_bicep_pop = 1.0 if exercise in ["curl", "pullup"] else 0.5
	kick_jiggle(Vector3(0, -0.8, 0.2))


## Move the pose target smoothly to `to` over `dur` seconds (springs still
## add a cartoon overshoot on top). ease_in = slow start, like a heavy grind.
func _blend_pose(to: Dictionary, dur: float, grind := false) -> void:
	_blend_from = _pose_target.duplicate()
	_blend_to = to
	_blend_t = 0.0
	_blend_dur = maxf(dur, 0.01)
	_blend_grind = grind


func add_pump(amount: float) -> void:
	pump = clampf(pump + amount, 0.0, 1.0)


## Shove the jiggly bits (belly, pecs, glutes). Direction is in body space.
func kick_jiggle(impulse: Vector3) -> void:
	for jg in _jigglers:
		jg.vel += impulse * jiggle_strength * jg.amount


## Turn the whole body to face a yaw angle (degrees), e.g. 180 to face a mirror behind.
func face_yaw(deg: float) -> void:
	_yaw_base = deg


func set_colors(skin: Color, shorts: Color) -> void:
	skin_color = skin
	shorts_color = shorts
	_mat_skin.set_shader_parameter("albedo", skin)
	_mats["shorts"].set_shader_parameter("albedo", shorts)


# ============================================================ internals

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, false).timeout


func _on_stats_changed() -> void:
	pass # displayed stats follow in _process


func _process(delta: float) -> void:
	delta = minf(delta, 0.1)
	_time += delta
	# Smooth growth of displayed stats.
	var w := 1.0 - exp(-growth_speed * delta)
	for n in CartoonBodyStats.NAMES:
		var target := stats.get_stat(n)
		if absf(_d[n] - target) > 0.0005:
			_d[n] = lerpf(_d[n], target, w) if absf(_d[n] - target) > 0.002 else target
			_dirty = true
	pump = maxf(pump - delta / 20.0, 0.0)
	# A rebuild costs ~5 ms. The pump fades slowly, so only rebuild once it has
	# visibly changed (3% pump = about 0.5% muscle size), not 20 times a second.
	if absf(pump - _built_pump) > 0.03:
		_dirty = true
	redness = maxf(redness - delta * 0.05, 0.0)
	_mat_skin.set_shader_parameter("redness", redness)
	_rebuild_cd -= delta
	if _dirty and _rebuild_cd <= 0.0:
		_rebuild()
		_rebuild_cd = 0.05
	if _blend_dur > 0.0:
		_blend_t = minf(_blend_t + delta / _blend_dur, 1.0)
		var u := _blend_t
		# Heavy part: slow out of the hole, speeds up past the sticking point.
		u = u * u * (3.0 - 2.0 * u) if not _blend_grind else pow(u, 1.6) * (1.0 - u) + (u * u * (3.0 - 2.0 * u)) * u
		_pose_target = CartoonBodyPoses.mix(_blend_from, _blend_to, u)
		if _blend_t >= 1.0:
			_blend_dur = 0.0
	# Walk / run / jump / idle layer (additive on top of the pose).
	var free_target := 1.0 if (current_pose == "relaxed" and not _busy) else 0.0
	_free = move_toward(_free, free_target, delta * 4.0)
	if auto_motion:
		var muscle: float = (_d.chest + _d.shoulders + _d.back + _d.arms + _d.quads) / 5.0
		motion.update(self, delta, grounded, carrying, _free, muscle, _d.fat)
		_squash_vel += motion.take_squash()
	# Physics-ish springs in fixed substeps (stable even at low frame rates).
	var steps := int(ceil(delta / (1.0 / 120.0)))
	var h := delta / float(steps)
	for i in steps:
		_step_springs(h)
	_apply_pose()
	_update_face(delta)
	_update_jiggle(delta, steps, h)


func _step_springs(h: float) -> void:
	var k := 260.0
	var c := 2.0 * sqrt(k) * 0.42   # under-damped = cartoon overshoot
	for name in _springs:
		var s: Dictionary = _springs[name]
		var tgt: Vector3 = _pose_target.get(name, Vector3.ZERO) * (PI / 180.0)
		if auto_motion:
			tgt += motion.add.get(name, Vector3.ZERO)
		if name.begins_with("shoulder"):
			# keep big lats / bellies from swallowing the arms
			var out: float = (maxf(_d.back, _d.fat) * 14.0 + _d.shoulders * 4.0) * (PI / 180.0)
			tgt.z += out if name.ends_with("_l") else -out
		s.vel += ((tgt - s.cur) * k - s.vel * c) * h
		s.cur += s.vel * h
	var ht: Vector3 = _pose_target.get("hips_offset", Vector3.ZERO)
	_hips_off_vel += ((ht - _hips_off) * 160.0 - _hips_off_vel * 2.0 * sqrt(160.0) * 0.55) * h
	_hips_off += _hips_off_vel * h
	var brt: Vector3 = _pose_target.get("body_rot", Vector3.ZERO)
	_body_rot_vel += ((brt - _body_rot) * 120.0 - _body_rot_vel * 2.0 * sqrt(120.0) * 0.7) * h
	_body_rot += _body_rot_vel * h
	var bpt: Vector3 = _pose_target.get("body_pos", Vector3.ZERO)
	_body_pos_vel += ((bpt - _body_pos) * 140.0 - _body_pos_vel * 2.0 * sqrt(140.0) * 0.6) * h
	_body_pos += _body_pos_vel * h
	_feet = _feet.lerp(_pose_target.get("feet", Vector3.ZERO), 12.0 * h)
	_feet_wide = lerpf(_feet_wide, float(_pose_target.get("feet_wide", 0.0)), 12.0 * h)
	_hang = lerpf(_hang, float(_pose_target.get("hang", 0.0)), 12.0 * h)
	var yt: float = float(_pose_target.get("yaw", 0.0)) + _yaw_base
	_yaw_vel += ((yt - _yaw) * 90.0 - _yaw_vel * 2.0 * sqrt(90.0) * 0.5) * h
	_yaw += _yaw_vel * h
	_squash_vel += (-_squash * 300.0 - _squash_vel * 2.0 * sqrt(300.0) * 0.25) * h
	_squash += _squash_vel * h
	_squash = clampf(_squash, -0.35, 0.35)
	_flare = lerpf(_flare, float(_pose_target.get("flare", 0.0)), 8.0 * h)
	_brow = lerpf(_brow, float(_pose_target.get("brow", 0.0)), 10.0 * h)
	_mouth = lerpf(_mouth, float(_pose_target.get("mouth", 0.0)), 10.0 * h)
	_tremble = lerpf(_tremble, float(_pose_target.get("tremble", 0.0)), 4.0 * h)
	_bicep_pop = maxf(_bicep_pop - h * 2.5, 0.0)
	var drop := 0.0
	if _lift != "" and is_instance_valid(_set_spot) and is_inside_tree():
		var dy := global_position.y - _set_spot.global_position.y
		if dy > 0.08:
			drop = dy / maxf(global_basis.get_scale().y, 0.01)
	_floor_drop = lerpf(_floor_drop, drop, minf(1.0, 14.0 * h))


func _apply_pose() -> void:
	for name in _springs:
		var s: Dictionary = _springs[name]
		var rot: Vector3 = s.cur
		if _tremble > 0.01 and (name.begins_with("shoulder") or name.begins_with("elbow") or name == "chest"):
			var f := 0.035 * _tremble
			rot += Vector3(sin(_time * 61.0 + rot.x), sin(_time * 53.0), sin(_time * 47.0 + rot.z)) * f
		s.node.rotation = rot
	# Squash & stretch with volume preservation.
	var sy := 1.0 + _squash
	var sxz := 1.0 / sqrt(maxf(sy, 0.3))
	var breathe := sin(_time * 2.2) * 0.012
	# Whole-body placement (lying on a bench, hanging from a bar), then the
	# turn/lean, then squash & stretch.
	var place := Basis.from_euler(_body_rot * (PI / 180.0))
	var turn := Basis.from_euler(Vector3(0.0, deg_to_rad(_yaw), motion.lean.z if auto_motion else 0.0))
	var squash := Basis.from_scale(Vector3(sxz, sy, sxz))
	var bpos := _body_pos - Vector3(0.0, _floor_drop, 0.0)
	_pivot.transform = Transform3D(place * turn * squash, bpos)
	# Same without the turn: what the feet are planted against.
	_plant_xf = Transform3D(place * Basis.from_euler(Vector3(0.0, 0.0, motion.lean.z if auto_motion else 0.0)) * squash, bpos)
	_hips.position = Vector3(0, HIPS_Y, 0) + _hips_off + (motion.hips if auto_motion else Vector3.ZERO)
	_m.torso.scale = Vector3(1.0 + _flare * 0.16 + breathe, 1.0, 1.0 + breathe * 0.6)
	var pop := 1.0 + _bicep_pop * 0.22
	for side in ["l", "r"]:
		_m["upper_arm_" + side].scale = Vector3(pop, 1.0, pop)
	_solve_legs()
	_place_barbell()


## Planar two-bone IK so the feet stay planted whatever the hips do.
func _solve_legs() -> void:
	for side in ["l", "r"]:
		var hip: Node3D = _j["hip_" + side]
		var knee: Node3D = _j["knee_" + side]
		var ankle: Node3D = _j["ankle_" + side]
		var hip_pos := _hips.position + _hips.basis * hip.position
		var foot := Vector3(hip.position.x, ANKLE_H, 0.0)
		var toe := 0.0
		if auto_motion:
			foot += motion.foot[side]
			toe = motion.foot_pitch[side]
		# Feet stay planted on the floor (character root space) whatever the
		# body does: lean, squash, lie down. Hanging legs just dangle.
		foot.x += _feet_wide if side == "l" else -_feet_wide
		var planted := _plant_xf.affine_inverse() * (foot + _feet - Vector3(0.0, _floor_drop, 0.0))
		foot = planted.lerp(foot + _feet, _hang)
		toe += _body_rot.x * (PI / 180.0) * (1.0 - _hang)
		var dy := foot.y - hip_pos.y
		var dz := foot.z - hip_pos.z
		var dist := clampf(sqrt(dy * dy + dz * dz), 0.1, THIGH + SHIN - 0.0005)
		var phi := atan2(dz, -dy)
		var a1 := acos(clampf((THIGH * THIGH + dist * dist - SHIN * SHIN) / (2.0 * THIGH * dist), -1.0, 1.0))
		var a2 := acos(clampf((THIGH * THIGH + SHIN * SHIN - dist * dist) / (2.0 * THIGH * SHIN), -1.0, 1.0))
		var thigh_x := -(phi + a1) - _hips.rotation.x
		var knee_x := PI - a2
		var spread: float = 0.04 + _d.quads * 0.05 + _d.fat * 0.05
		hip.rotation = Vector3(thigh_x, 0.0, spread if side == "l" else -spread)
		knee.rotation = Vector3(knee_x, 0.0, 0.0)
		ankle.rotation = Vector3(-(thigh_x + knee_x) - _hips.rotation.x - toe, 0.0, -hip.rotation.z)


func _update_face(delta: float) -> void:
	_blink_t -= delta
	var eye_y := 1.0
	if _blink_t < 0.0:
		eye_y = 0.1
		if _blink_t < -0.12:
			_blink_t = randf_range(1.8, 4.5)
	for side in ["l", "r"]:
		var sgn := 1.0 if side == "l" else -1.0
		# Straining squints the eyes a bit (angry effort face).
		var squint := 1.0 - 0.35 * clampf(_brow, 0.0, 1.0)
		_m["eye_" + side].scale = Vector3(0.1, 0.122 * eye_y * squint, 0.06)
		var brow: MeshInstance3D = _m["brow_" + side]
		brow.rotation = Vector3(0, 0, sgn * deg_to_rad(26.0 * _brow - 7.0))
		brow.position.y = 0.098 - 0.022 * _brow
		var cheek: MeshInstance3D = _m["cheek_" + side]
		var glow := clampf(0.35 + _mouth * 0.4 + redness, 0.0, 1.4)
		cheek.scale = Vector3(0.062, 0.034, 0.02) * (0.8 + glow * 0.35)
	# Mouth: a little smile at rest, a wide open grimace with gritted teeth
	# when straining, a round "O" in between.
	var open := clampf((_mouth - 0.2) / 0.8, 0.0, 1.0)
	var mouth: MeshInstance3D = _m.mouth
	mouth.visible = open > 0.02
	mouth.scale = Vector3(0.05 + 0.07 * open, 0.012 + 0.05 * open, 0.03)
	_m.teeth.visible = open > 0.55
	_m.teeth.scale = Vector3(0.84, clampf((open - 0.55) * 2.4, 0.2, 0.7), 0.45)
	_m.smile.visible = open < 0.35
	_m.smile.scale = Vector3.ONE * (1.0 - open)


func _update_jiggle(_delta: float, steps: int, h: float) -> void:
	for jg in _jigglers:
		var node: Node3D = jg.node
		var parent: Node3D = node.get_parent()
		var gp := parent.global_position
		var dt := h * steps
		var v: Vector3 = (gp - jg.prev_pos) / maxf(dt, 0.0001)
		var acc: Vector3 = (v - jg.prev_vel) / maxf(dt, 0.0001)
		if jg.fresh:
			acc = Vector3.ZERO
			v = Vector3.ZERO
			jg.fresh = false
		jg.prev_pos = gp
		jg.prev_vel = v
		var local_acc: Vector3 = parent.global_basis.inverse() * acc
		local_acc = local_acc.limit_length(60.0)
		for i in steps:
			jg.vel += (-jg.off * jg.k - jg.vel * jg.c - local_acc * 0.0025 * jg.amount * jiggle_strength) * h
			jg.off += jg.vel * h
		jg.off = jg.off.limit_length(0.045)
		node.position = jg.rest + jg.off


# ------------------------------------------------------------ building

func _toon(color: Color, outline := true, extra := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON_SHADER
	m.set_shader_parameter("albedo", color)
	for k in extra:
		m.set_shader_parameter(k, extra[k])
	if outline:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE_SHADER
		o.set_shader_parameter("width", outline_width)
		m.next_pass = o
	return m


func _joint(parent: Node3D, jname: String, pos: Vector3, spring := true) -> Node3D:
	var n := Node3D.new()
	n.name = jname
	n.position = pos
	parent.add_child(n)
	if spring:
		_springs[jname] = {"node": n, "cur": Vector3.ZERO, "vel": Vector3.ZERO}
	return n


## Small bits that sit inside the body's outline. Their shadow is hidden by the
## torso's anyway, so skipping it saves draw calls (each shadow pass draws every caster).
const NO_SHADOW_PARTS := ["ab_", "nose", "mouth", "eye_", "pupil_", "brow_", "ear_", "thumb_",
	"sole_", "chin", "trap_", "pec_", "glute_", "headband", "cheek_", "teeth", "smile"]


func _part(parent: Node3D, pname: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = pname
	mi.mesh = mesh
	mi.material_override = mat
	for p in NO_SHADOW_PARTS:
		if pname.begins_with(p):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			break
	parent.add_child(mi)
	_m[pname] = mi
	return mi


## A part that wobbles on a spring relative to its parent (fat, pecs, glutes).
func _jiggly(parent: Node3D, pname: String, mat: Material, k := 260.0, damp := 0.18) -> MeshInstance3D:
	var anchor := Node3D.new()
	anchor.name = pname + "_jiggle"
	parent.add_child(anchor)
	var mi := _part(anchor, pname, _unit_sphere, mat)
	_jigglers.append({"node": anchor, "rest": Vector3.ZERO, "off": Vector3.ZERO, "vel": Vector3.ZERO,
		"k": k, "c": 2.0 * sqrt(k) * damp, "amount": 1.0, "prev_pos": Vector3.ZERO,
		"prev_vel": Vector3.ZERO, "fresh": true, "mesh": mi})
	return mi


func _jiggler_for(mi: MeshInstance3D) -> Dictionary:
	for jg in _jigglers:
		if jg.mesh == mi:
			return jg
	return {}


func _build_rig() -> void:
	_unit_sphere = SphereMesh.new()
	_unit_sphere.radius = 0.5
	_unit_sphere.height = 1.0
	_unit_sphere.radial_segments = 32
	_unit_sphere.rings = 16
	_small_sphere = SphereMesh.new()
	_small_sphere.radius = 0.5
	_small_sphere.height = 1.0
	_small_sphere.radial_segments = 16
	_small_sphere.rings = 8
	_mat_skin = _toon(skin_color, true, SKIN_SHADING)
	_mat_skin.set_shader_parameter("oil", oil)
	_mats["shorts"] = _toon(shorts_color)
	_mats["shoe"] = _toon(shoe_color)
	_mats["band"] = _toon(band_color)
	_mats["hair"] = _toon(hair_color)
	_mats["white"] = _toon(Color(1, 1, 1), false, {"rim_amount": 0.0, "unlit": 0.35})
	_mats["black"] = _toon(Color(0.05, 0.04, 0.06), false, {"rim_amount": 0.0})
	_mats["mouth"] = _toon(Color(0.36, 0.06, 0.1), false, {"rim_amount": 0.0})
	_mats["shine"] = _toon(Color(1, 1, 1), false, {"rim_amount": 0.0, "unlit": 1.0})
	_mats["blush"] = _toon(Color(1.0, 0.45, 0.5), false, {"rim_amount": 0.0, "unlit": 0.25})
	_mats["metal"] = _toon(Color(0.35, 0.36, 0.42))
	_mats["sole"] = _toon(Color(0.2, 0.2, 0.25))

	_pivot = _joint(self, "Pivot", Vector3.ZERO, false)
	_hips = _joint(_pivot, "hips", Vector3(0, HIPS_Y, 0))
	_spine = _joint(_hips, "spine", Vector3.ZERO)
	_chest = _joint(_spine, "chest", Vector3(0, 0.38, 0))
	_neck = _joint(_chest, "neck", Vector3(0, 0.2, 0))
	_head = _joint(_neck, "head", Vector3(0, 0.14, 0))
	_head.scale = Vector3.ONE * head_size

	_part(_spine, "torso", null, _mat_skin).position.y = TORSO_BOTTOM
	_part(_spine, "shorts", null, _mats.shorts).position.y = TORSO_BOTTOM
	_part(_neck, "neck_mesh", null, _mat_skin).position.y = -0.08
	for side in ["l", "r"]:
		_jiggly(_chest, "pec_" + side, _mat_skin, 300.0, 0.16)
		_jiggly(_spine, "glute_" + side, _mats.shorts, 240.0, 0.2)
		_part(_chest, "trap_" + side, _unit_sphere, _mat_skin)
	_jiggly(_spine, "belly", _mat_skin, 150.0, 0.14)
	_jiggly(_neck, "chin", _mat_skin, 220.0, 0.2)
	for i in 6:
		_part(_spine, "ab_%d" % i, _small_sphere, _mat_skin)

	# Head
	var head_mesh := _part(_head, "head_mesh", _unit_sphere, _mat_skin)
	head_mesh.position = Vector3(0, 0.1, 0)
	head_mesh.scale = Vector3(0.32, 0.33, 0.31)
	var face := Node3D.new()
	face.name = "face"
	_head.add_child(face)
	face.position = Vector3(0, 0.1, 0)
	var hair := _part(face, "hair", _unit_sphere, _mats.hair)
	# Tilted back so the hairline cuts the forehead cleanly (no jagged edge).
	hair.position = Vector3(0, 0.058, -0.03)
	hair.rotation = Vector3(deg_to_rad(-16.0), 0, 0)
	hair.scale = Vector3(0.33, 0.25, 0.31)
	var band := TorusMesh.new()
	band.inner_radius = 0.145
	band.outer_radius = 0.18
	var band_mi := _part(face, "headband", band, _mats.band)
	band_mi.position = Vector3(0, 0.07, 0)
	band_mi.rotation = Vector3(deg_to_rad(-8), 0, 0)
	band_mi.scale = Vector3(1.0, 0.8, 0.98)
	var nose := _part(face, "nose", _unit_sphere, _mat_skin)
	nose.position = Vector3(0, -0.01, 0.16)
	nose.scale = Vector3(0.06, 0.055, 0.06)
	var mouth := _part(face, "mouth", _unit_sphere, _mats.mouth)
	mouth.position = Vector3(0, -0.078, 0.136)
	var teeth := _part(mouth, "teeth", _small_sphere, _mats.white)
	teeth.position = Vector3(0, 0.0, 0.3)
	var gap := _part(teeth, "teeth_gap", BoxMesh.new(), _mats.mouth)
	gap.position = Vector3(0, 0, 0.42)
	gap.scale = Vector3(0.9, 0.07, 0.2)
	var smile := _part(face, "smile", _arc_mesh(0.05, 0.008, 2.1), _mats.mouth)
	smile.position = Vector3(0, -0.088, 0.142)
	smile.rotation = Vector3(deg_to_rad(-28.0), 0, 0)
	# Arched, tapered brow about 1 x 1 x 1 so it scales like the old box.
	var brow_mesh := _arc_mesh(0.62 / sin(0.6), 0.6, 1.2, -1.0)
	for side in ["l", "r"]:
		var sgn := 1.0 if side == "l" else -1.0
		var eye := _part(face, "eye_" + side, _unit_sphere, _mats.white)
		eye.position = Vector3(0.058 * sgn, 0.028, 0.124)
		var pupil := _part(eye, "pupil_" + side, _small_sphere, _mats.black)
		pupil.position = Vector3(-0.07 * sgn, -0.04, 0.4)
		pupil.scale = Vector3(0.5, 0.5, 0.32)
		var shine := _part(pupil, "eye_shine_" + side, _small_sphere, _mats.shine)
		shine.position = Vector3(0.18, 0.22, 0.45)
		shine.scale = Vector3(0.34, 0.34, 0.2)
		var brow := _part(face, "brow_" + side, brow_mesh, _mats.hair)
		brow.position = Vector3(0.058 * sgn, 0.098, 0.142)
		brow.scale = Vector3(0.07, 0.016, 0.02)
		var cheek := _part(face, "cheek_" + side, _small_sphere, _mats.blush)
		cheek.position = Vector3(0.098 * sgn, -0.038, 0.118)
		cheek.rotation = Vector3(0, sgn * deg_to_rad(38.0), 0)
		var ear := _part(face, "ear_" + side, _small_sphere, _mat_skin)
		ear.position = Vector3(0.155 * sgn, 0.0, 0.0)
		ear.scale = Vector3(0.04, 0.07, 0.055)

	# Arms
	for side in ["l", "r"]:
		var sh := _joint(_chest, "shoulder_" + side, Vector3.ZERO)
		_j["shoulder_" + side] = sh
		_part(sh, "delt_" + side, _unit_sphere, _mat_skin)
		_part(sh, "upper_arm_" + side, null, _mat_skin)
		var el := _joint(sh, "elbow_" + side, Vector3(0, -UPPER_ARM, 0))
		_j["elbow_" + side] = el
		_part(el, "forearm_" + side, null, _mat_skin)
		var wr := _joint(el, "wrist_" + side, Vector3(0, -FOREARM, 0))
		_j["wrist_" + side] = wr
		var hand := _part(wr, "hand_" + side, _unit_sphere, _mat_skin)
		hand.position = Vector3(0, -0.06, 0.0)
		hand.scale = Vector3(0.1, 0.12, 0.09) * hand_size
		var thumb := _part(wr, "thumb_" + side, _small_sphere, _mat_skin)
		thumb.position = Vector3(0, -0.04, 0.055) * hand_size
		thumb.scale = Vector3(0.04, 0.055, 0.045) * hand_size
		# Dumbbell prop (hidden until needed)
		var db := Node3D.new()
		db.name = "dumbbell_" + side
		db.position = Vector3(0, -0.055, 0.0)
		db.visible = false
		wr.add_child(db)
		var bar := CylinderMesh.new()
		bar.top_radius = 0.016
		bar.bottom_radius = 0.016
		bar.height = 0.3
		var bar_mi := _part(db, "bar_" + side, bar, _mats.metal)
		bar_mi.rotation = Vector3(0, 0, PI / 2)
		for e in [-1.0, 1.0]:
			var plate := CylinderMesh.new()
			plate.top_radius = 0.06
			plate.bottom_radius = 0.06
			plate.height = 0.05
			var pm := MeshInstance3D.new()
			pm.mesh = plate
			pm.material_override = _mats.metal
			pm.rotation = Vector3(0, 0, PI / 2)
			pm.position = Vector3(0.12 * e, 0, 0)
			db.add_child(pm)
		_j["dumbbell_" + side] = db

	# Legs (driven by IK, not pose springs)
	for side in ["l", "r"]:
		var hp := _joint(_hips, "hip_" + side, Vector3.ZERO, false)
		_j["hip_" + side] = hp
		_part(hp, "thigh_" + side, null, _mat_skin)
		_part(hp, "short_leg_" + side, null, _mats.shorts)
		var kn := _joint(hp, "knee_" + side, Vector3(0, -THIGH, 0), false)
		_j["knee_" + side] = kn
		_part(kn, "shin_" + side, null, _mat_skin)
		var an := _joint(kn, "ankle_" + side, Vector3(0, -SHIN, 0), false)
		_j["ankle_" + side] = an
		var shoe := _part(an, "shoe_" + side, _unit_sphere, _mats.shoe)
		shoe.position = Vector3(0, -0.025, 0.065 * shoe_size)
		shoe.scale = Vector3(0.13 * shoe_size, 0.11, 0.26 * shoe_size)
		var sole := _part(an, "sole_" + side, _unit_sphere, _mats.sole)
		sole.position = Vector3(0, -0.062, 0.065 * shoe_size)
		sole.scale = Vector3(0.135 * shoe_size, 0.032, 0.27 * shoe_size)


## A curved tube (smile line): an arc of `angle` radians bending upward at the ends.
func _arc_mesh(radius: float, tube: float, angle: float, bend := 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 12
	var ring := 6
	for i in segs + 1:
		var a := -angle * 0.5 + angle * i / float(segs)
		var c := Vector3(sin(a) * radius, (radius - cos(a) * radius) * bend, 0.0)
		var tangent := Vector3(cos(a), sin(a) * bend, 0.0).normalized()
		var n1 := tangent.cross(Vector3.BACK).normalized()
		# thicker in the middle, round tips
		var w := tube * (0.55 + 0.45 * cos(a / angle * PI))
		for j in ring:
			var b := TAU * j / float(ring)
			var n := (n1 * cos(b) + Vector3.BACK * sin(b)).normalized()
			st.set_normal(n)
			st.add_vertex(c + n * w)
	for i in segs:
		for j in ring:
			var a0 := i * ring + j
			var a1 := i * ring + (j + 1) % ring
			var b0 := a0 + ring
			var b1 := a1 + ring
			st.add_index(a0); st.add_index(b0); st.add_index(a1)
			st.add_index(a1); st.add_index(b0); st.add_index(b1)
	return st.commit()


func _set_prop(prop: String) -> void:
	_active_prop = prop
	for side in ["l", "r"]:
		_j["dumbbell_" + side].visible = prop == "dumbbell"
	if prop == "barbell" and _barbell == null:
		_barbell = _build_barbell()
		tag_render_layers()
	if _barbell:
		_barbell.visible = prop == "barbell"
	_hide_level_bars(prop == "barbell")


func _build_barbell() -> Node3D:
	var root := Node3D.new()
	root.name = "barbell"
	_pivot.add_child(root)
	var bar := CylinderMesh.new()
	bar.top_radius = 0.018
	bar.bottom_radius = 0.018
	bar.height = 1.7
	bar.radial_segments = 12
	var bar_mi := MeshInstance3D.new()
	bar_mi.mesh = bar
	bar_mi.material_override = _mats.metal
	bar_mi.rotation = Vector3(0, 0, PI / 2)
	root.add_child(bar_mi)
	var colors := [Color(0.2, 0.45, 0.95), Color(0.95, 0.85, 0.2)]
	for e in [-1.0, 1.0]:
		for i in 2:
			var plate := CylinderMesh.new()
			plate.top_radius = 0.225 - i * 0.06
			plate.bottom_radius = plate.top_radius
			plate.height = 0.05
			plate.radial_segments = 24
			var pm := MeshInstance3D.new()
			pm.mesh = plate
			pm.material_override = _toon(colors[i])
			pm.rotation = Vector3(0, 0, PI / 2)
			pm.position = Vector3((0.62 + i * 0.055) * e, 0, 0)
			root.add_child(pm)
		var collar := CylinderMesh.new()
		collar.top_radius = 0.035
		collar.bottom_radius = 0.035
		collar.height = 0.04
		var cm := MeshInstance3D.new()
		cm.mesh = collar
		cm.material_override = _mats.metal
		cm.rotation = Vector3(0, 0, PI / 2)
		cm.position = Vector3(0.58 * e, 0, 0)
		root.add_child(cm)
	return root


## Keep the barbell in both hands: centred between them, along the grip.
func _place_barbell() -> void:
	if _barbell == null or not _barbell.visible:
		return
	var gl: Vector3 = _pivot.to_local(_j.wrist_l.global_transform * Vector3(0, -0.055, 0))
	var gr: Vector3 = _pivot.to_local(_j.wrist_r.global_transform * Vector3(0, -0.055, 0))
	var x := (gl - gr)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	var up := Vector3.UP if absf(x.dot(Vector3.UP)) < 0.9 else Vector3.BACK
	var z := x.cross(up).normalized()
	var y := z.cross(x).normalized()
	_barbell.transform = Transform3D(Basis(x, y, z), (gl + gr) * 0.5)


## Hide the gym's own barbell while we hold ours, so there aren't two.
func _hide_level_bars(hide: bool) -> void:
	for n in _hidden_bars:
		if is_instance_valid(n):
			n.visible = true
	_hidden_bars.clear()
	if not hide or not is_inside_tree() or not is_visible_in_tree():
		return
	for n in get_tree().get_nodes_in_group("barbell"):
		if n is Node3D and n != _barbell and (n as Node3D).visible \
				and (n as Node3D).global_position.distance_to(global_position) < 1.8:
			(n as Node3D).visible = false
			_hidden_bars.append(n)


## Muscle value including the temporary pump (can exceed 1 slightly).
func _mu(stat_name: String) -> float:
	return float(_d[stat_name]) * (1.0 + 0.18 * pump)


func _rebuild() -> void:
	_dirty = false
	_built_pump = pump
	var f: float = _d.fat
	var ch := _mu("chest")
	var shd := _mu("shoulders")
	var bk := _mu("back")
	var ar := _mu("arms")
	var fa := _mu("forearms")
	var co := _mu("core")
	var gl := _mu("glutes")
	var qu := _mu("quads")
	var ca := _mu("calves")
	var nk := _mu("neck")

	# ---------- torso (t: 0 crotch .. 1 shoulder top)
	var torso := [
		{"t": 0.0, "rx": 0.14 + 0.03 * f, "rzf": 0.1 + 0.03 * f, "rzb": 0.1 + 0.03 * gl},
		{"t": 0.17, "rx": 0.165 + 0.06 * f + 0.015 * gl, "rzf": 0.115 + 0.07 * f, "rzb": 0.115 + 0.03 * gl + 0.03 * f},
		{"t": 0.42, "rx": 0.145 + 0.12 * f - 0.01 * bk, "rzf": 0.105 + 0.19 * f, "rzb": 0.1 + 0.035 * f, "cz": 0.02 * f},
		{"t": 0.63, "rx": 0.16 + 0.11 * bk + 0.07 * f, "rzf": 0.115 + 0.04 * ch + 0.09 * f, "rzb": 0.105 + 0.05 * bk + 0.03 * f},
		{"t": 0.82, "rx": 0.18 + 0.07 * bk + 0.05 * ch + 0.05 * f, "rzf": 0.12 + 0.07 * ch + 0.05 * f, "rzb": 0.11 + 0.06 * bk + 0.02 * f},
		{"t": 1.0, "rx": 0.14 + 0.05 * shd + 0.05 * nk + 0.03 * f, "rzf": 0.09 + 0.02 * ch, "rzb": 0.1 + 0.03 * bk},
	]
	_m.torso.mesh = CartoonLoftMesh.build(TORSO_LEN, torso, false, 24, 24, 0.0, 1.0, 1.0, true, true, 0.55)
	_m.shorts.mesh = CartoonLoftMesh.build(TORSO_LEN, torso, false, 8, 24, 0.0, 0.26, 1.035, true, false, 0.55)
	var _torso_at := func(y_spine: float) -> Dictionary:
		return CartoonLoftMesh.sample(torso, (y_spine - TORSO_BOTTOM) / TORSO_LEN)

	# Shoulder / hip anchors move with size so limbs sit on the surface.
	var chest_ring: Dictionary = _torso_at.call(0.38 + 0.13)
	var sw: float = chest_ring.rx * 0.93 + 0.02 + 0.02 * shd
	for side in ["l", "r"]:
		var sgn := 1.0 if side == "l" else -1.0
		_j["shoulder_" + side].position = Vector3(sw * sgn, 0.15 + 0.01 * shd, -0.01)
		_j["hip_" + side].position = Vector3((0.09 + 0.04 * f + 0.012 * gl + 0.015 * qu) * sgn, -HIP_DROP, 0.0)

	# ---------- neck
	var nr := 0.06 + 0.045 * nk + 0.05 * f
	var neck_p := [
		{"t": 0.0, "rx": nr + 0.03, "rzf": nr, "rzb": nr + 0.01},
		{"t": 0.6, "rx": nr, "rzf": nr * 0.9, "rzb": nr},
		{"t": 1.0, "rx": nr * 0.95, "rzf": nr * 0.9, "rzb": nr},
	]
	_m.neck_mesh.mesh = CartoonLoftMesh.build(0.24, neck_p, false, 6, 16, 0.0, 1.0, 1.0, false, false)

	# ---------- pecs, belly, glutes, traps, abs, chin
	var pec_ring: Dictionary = _torso_at.call(0.38 + 0.02)
	var pec_size := 0.03 + 0.11 * ch + 0.08 * f
	for side in ["l", "r"]:
		var sgn := 1.0 if side == "l" else -1.0
		var pec: MeshInstance3D = _m["pec_" + side]
		var jg := _jiggler_for(pec)
		# Muscle pecs are wide, flat slabs that sweep up toward the armpit;
		# fat makes them rounder and lets them sag (the "moobs" gag).
		jg.rest = Vector3((0.075 + 0.03 * ch + 0.02 * f) * sgn, 0.045 + 0.01 * ch - 0.075 * f, pec_ring.rzf * 0.74 + pec_ring.cz)
		jg.amount = 0.25 + f * 1.6 + ch * 0.3
		var flat := lerpf(0.62, 0.85, f)
		pec.scale = Vector3(pec_size * 1.45 + 0.045, pec_size * 0.72 + 0.03 + 0.05 * f, (pec_size * 0.75 + 0.03) * flat)
		pec.rotation = Vector3(deg_to_rad(-8.0 * (1.0 - f)), sgn * deg_to_rad(10.0), sgn * deg_to_rad(16.0 - 4.0 * f))
		var glute: MeshInstance3D = _m["glute_" + side]
		var gjg := _jiggler_for(glute)
		var gring: Dictionary = _torso_at.call(-0.02)
		gjg.rest = Vector3(0.07 * sgn, -0.03, -(gring.rzb * 0.72))
		gjg.amount = 0.3 + f * 1.4
		var gs := 0.1 + 0.06 * gl + 0.06 * f
		glute.scale = Vector3(gs * 1.2, gs * 1.1, gs)
		var trap: MeshInstance3D = _m["trap_" + side]
		trap.position = Vector3((0.07 + 0.03 * nk) * sgn, 0.19, -0.02)
		trap.rotation = Vector3(0, 0, sgn * deg_to_rad(-35))
		var ts := 0.04 + 0.1 * nk + 0.04 * shd
		trap.scale = Vector3(ts * 1.6, ts * 0.8, ts * 1.2)
		trap.visible = nk > 0.08
	var belly: MeshInstance3D = _m.belly
	var bjg := _jiggler_for(belly)
	var bring: Dictionary = _torso_at.call(0.17)
	bjg.rest = Vector3(0, 0.16, bring.rzf * 0.55 + bring.cz)
	bjg.amount = 0.6 + f * 2.0
	var bs := 0.05 + 0.32 * f
	belly.scale = Vector3(bs * 1.15, bs, bs * 0.95)
	belly.visible = f > 0.12
	var chin: MeshInstance3D = _m.chin
	var cjg := _jiggler_for(chin)
	cjg.rest = Vector3(0, 0.15 - 0.02 * f, 0.07)
	cjg.amount = 0.3 + f
	var cs := 0.08 + 0.09 * f
	chin.scale = Vector3(cs * 1.6, cs * 0.9, cs * 1.1)
	chin.visible = f > 0.45
	var ab_vis := clampf(co * 1.2 - f * 1.6, 0.0, 1.0)
	for i in 6:
		var ab: MeshInstance3D = _m["ab_%d" % i]
		var row := i / 2
		var sgn := 1.0 if i % 2 == 0 else -1.0
		var y := 0.24 - row * 0.085
		var ring: Dictionary = _torso_at.call(y)
		ab.position = Vector3(0.04 * sgn, y, ring.rzf * 0.93 + ring.cz)
		var s := 0.055 + 0.015 * co
		ab.scale = Vector3(s, s * 0.85, s * 0.35 * ab_vis + 0.001)
		ab.visible = ab_vis > 0.05

	# ---------- arms
	var delt_r := 0.065 + 0.075 * shd + 0.035 * f
	var ua := [
		{"t": 0.0, "rx": 0.058 + 0.02 * ar + 0.03 * f, "rzf": 0.058 + 0.02 * ar + 0.03 * f, "rzb": 0.06 + 0.02 * ar + 0.035 * f},
		{"t": 0.48, "rx": 0.055 + 0.035 * ar + 0.03 * f, "rzf": 0.055 + 0.085 * ar + 0.025 * f, "rzb": 0.058 + 0.045 * ar + 0.05 * f},
		{"t": 0.85, "rx": 0.048 + 0.015 * ar + 0.015 * f, "rzf": 0.05 + 0.02 * ar + 0.01 * f, "rzb": 0.05 + 0.015 * ar + 0.015 * f},
		{"t": 1.0, "rx": 0.045 + 0.01 * ar, "rzf": 0.045 + 0.01 * ar, "rzb": 0.045 + 0.01 * ar},
	]
	var ua_mesh := CartoonLoftMesh.build(UPPER_ARM, ua, true, 16, 18)
	var fr := 0.045 + 0.025 * fa + 0.012 * f
	var fa_p := [
		{"t": 0.0, "rx": fr, "rzf": fr, "rzb": fr},
		{"t": 0.28, "rx": fr + 0.03 * fa + 0.01, "rzf": fr + 0.02 * fa + 0.005, "rzb": fr + 0.025 * fa},
		{"t": 1.0, "rx": 0.034 + 0.012 * fa, "rzf": 0.03 + 0.01 * fa, "rzb": 0.03 + 0.01 * fa},
	]
	var fa_mesh := CartoonLoftMesh.build(FOREARM, fa_p, true, 14, 16)
	for side in ["l", "r"]:
		var sgn := 1.0 if side == "l" else -1.0
		var delt: MeshInstance3D = _m["delt_" + side]
		delt.scale = Vector3(delt_r * 2.2, delt_r * 2.1, delt_r * 2.1)
		delt.position = Vector3(0.012 * sgn, -0.01, 0)
		_m["upper_arm_" + side].mesh = ua_mesh
		_m["forearm_" + side].mesh = fa_mesh
		var hs := 1.0 + 0.25 * fa
		_m["hand_" + side].scale = Vector3(0.1, 0.12, 0.09) * hs * hand_size

	# ---------- legs
	var th := [
		{"t": 0.0, "rx": 0.085 + 0.04 * qu + 0.06 * f, "rzf": 0.085 + 0.05 * qu + 0.05 * f, "rzb": 0.09 + 0.03 * qu + 0.04 * f},
		{"t": 0.4, "rx": 0.082 + 0.055 * qu + 0.05 * f, "rzf": 0.082 + 0.06 * qu + 0.04 * f, "rzb": 0.08 + 0.035 * qu + 0.035 * f},
		{"t": 0.82, "rx": 0.062 + 0.045 * qu + 0.025 * f, "rzf": 0.062 + 0.065 * qu + 0.02 * f, "rzb": 0.058 + 0.015 * qu + 0.02 * f},
		{"t": 1.0, "rx": 0.055 + 0.01 * qu, "rzf": 0.055 + 0.015 * qu, "rzb": 0.05 + 0.01 * qu},
	]
	var th_mesh := CartoonLoftMesh.build(THIGH, th, true, 16, 18)
	var short_leg := CartoonLoftMesh.build(THIGH, th, true, 6, 18, 0.0, 0.3, 1.06, true, false)
	var sh_p := [
		{"t": 0.0, "rx": 0.052 + 0.01 * ca + 0.012 * f, "rzf": 0.05 + 0.01 * f, "rzb": 0.05 + 0.01 * ca},
		{"t": 0.28, "rx": 0.055 + 0.03 * ca + 0.02 * f, "rzf": 0.05 + 0.005 * ca + 0.012 * f, "rzb": 0.06 + 0.075 * ca + 0.02 * f},
		{"t": 0.65, "rx": 0.042 + 0.01 * ca + 0.01 * f, "rzf": 0.042 + 0.005 * f, "rzb": 0.042 + 0.015 * ca + 0.01 * f},
		{"t": 1.0, "rx": 0.036, "rzf": 0.036, "rzb": 0.036},
	]
	var sh_mesh := CartoonLoftMesh.build(SHIN, sh_p, true, 14, 16)
	for side in ["l", "r"]:
		_m["thigh_" + side].mesh = th_mesh
		_m["short_leg_" + side].mesh = short_leg
		_m["shin_" + side].mesh = sh_mesh
	body_rebuilt.emit()
