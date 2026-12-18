class_name GymCharacterAnimator
extends Node3D
## Animates the Blender-made gym character entirely from code: no animation
## files, no downloads. It turns the model's Godot humanoid bones every frame.
##
## What it does:
##   idle (breathing, blinking, looking around), walk, run, jump/fall, carry,
##   squat, bench press, deadlift, curl, pull-up, overhead press, eating,
##   sleeping + waking up, the 5 mirror flexes, a ragdoll hand-off (the model
##   follows the chaos-physics ragdoll) and getting back up, plus cartoon
##   squash and stretch. Body stats drive the model's shape keys (muscles grow
##   smoothly, pump and flexing bulge them more, abs fade with fat).
##
## Usage:
##   var c := GymCharacterAnimator.new()
##   parent.add_child(c)          # faces +Z; rotate the node to turn it
##   c.setup(player)              # optional: a CharacterBody3D to read speed from
##   c.apply_stats(stats_dict)    # CartoonBodyStats names, 0..1
##   c.event(&"set_start", "squat") / event(&"rep") / event(&"rep_fail")
##   c.event(&"set_end") / event(&"eat") / event(&"sleep") / flex("double_biceps")
##   c.begin_ragdoll(chaos_ragdoll) / c.end_ragdoll()

const CHARACTER := "res://modules/art/output/character/gym_character.glb"
const EQUIP := "res://modules/art/output/equipment/"
const P := preload("res://modules/art/godot/gym_character_poses.gd")

const STAT_KEYS := ["fat", "chest", "shoulders", "back", "arms", "forearms", "core", "glutes", "quads", "calves", "neck"]
const BONE_KEY := {
	"Hips": "hips", "Spine": "spine", "Chest": "chest", "UpperChest": "upper_chest",
	"Neck": "neck", "Head": "head",
	"LeftShoulder": "clav_l", "LeftUpperArm": "shoulder_l", "LeftLowerArm": "elbow_l", "LeftHand": "wrist_l",
	"RightShoulder": "clav_r", "RightUpperArm": "shoulder_r", "RightLowerArm": "elbow_r", "RightHand": "wrist_r",
	"LeftUpperLeg": "hip_l", "LeftLowerLeg": "knee_l", "LeftFoot": "ankle_l", "LeftToes": "toes_l",
	"RightUpperLeg": "hip_r", "RightLowerLeg": "knee_r", "RightFoot": "ankle_r", "RightToes": "toes_r",
}
## Which chaos-physics ragdoll part each bone follows during a ragdoll.
## (The ragdoll is built facing -Z, so its "arm_l" is our right arm.)
const RAGDOLL_PART := {
	"Hips": &"pelvis", "Spine": &"torso", "Chest": &"torso", "UpperChest": &"torso",
	"Neck": &"head", "Head": &"head",
	"LeftUpperArm": &"arm_r", "LeftLowerArm": &"arm_r",
	"RightUpperArm": &"arm_l", "RightLowerArm": &"arm_l",
	"LeftUpperLeg": &"leg_r", "LeftLowerLeg": &"leg_r",
	"RightUpperLeg": &"leg_l", "RightLowerLeg": &"leg_l",
}

## How fast poses blend into each other (higher = snappier).
@export var blend_speed := 14.0
## How fast muscles grow toward new stats, in stat units per second.
@export var growth_speed := 0.5
## Squash and stretch spring: stiffness and how much it wobbles.
@export var squash_stiffness := 180.0
@export var squash_damping := 9.0

var model: Node3D
var skel: Skeleton3D
var mesh: MeshInstance3D
var player: Node            # optional CharacterBody3D (ChaosPlayer / GymPlayer)
var cartoon: Node           # optional CartoonBody (for pump + pose events)

## "free" (walking around), "set" (at a station), "flex", "action" (eat/sleep/get up), "ragdoll"
var state := "free"
var exercise := ""
var flex_pose := ""

var _pose_root: Node3D
var _model_xf := Transform3D.IDENTITY
var _n := 0
var _par := PackedInt32Array()
var _key: Array[String] = []
var _rest_local: Array[Transform3D] = []
var _rest_gpos: Array[Vector3] = []
var _N: Array[Quaternion] = []
var _Ninv: Array[Quaternion] = []
var _G: Array[Quaternion] = []
var _P: Array[Vector3] = []
var _bi := {}
var _len := {}               # bone name -> length to child joint

var _cur := {}
var _time := 0.0
var _gait := 0.0
var _speed := 0.0
var _was_air := false
var _squash := 0.0
var _squash_v := 0.0
var _rep_t := -1.0
var _rep_len := 1.2
var _reps_done := 0
var _fail_t := 0.0
var _flex_t := 0.0
var _action: Array = []
var _action_t := 0.0
var _action_end := ""
var _action_events: Array = []
var _stats := {}
var _shown := {}
var _belly := 0.0
var _blink := 0.0
var _blink_t := 2.0
var _look := Vector2.ZERO
var _look_target := Vector2.ZERO
var _look_t := 0.0
var _props := {}
var _prop_mode := ""
var _hidden_bars: Array = []
var _ragdoll: Node3D
var _rag_inv0 := {}
var _rag_hips_off := Vector3.ZERO
var _rag_pelvis0 := Vector3.ZERO
var _rag_basis := Quaternion.IDENTITY


func _init() -> void:
	name = "BlenderCharacter"


func _ready() -> void:
	_pose_root = Node3D.new()
	_pose_root.name = "Pose"
	add_child(_pose_root)
	var packed: PackedScene = load(CHARACTER)
	if packed == null:
		push_warning("GymCharacterAnimator: character model missing at " + CHARACTER)
		return
	model = packed.instantiate()
	_pose_root.add_child(model)
	skel = model.find_child("Skeleton3D", true, false) as Skeleton3D
	mesh = model.find_child("GymCharacter", true, false) as MeshInstance3D
	if skel == null:
		push_warning("GymCharacterAnimator: no Skeleton3D in the model")
		return
	_model_xf = _rel(_pose_root, skel)
	_read_skeleton()
	for k in STAT_KEYS:
		_shown[k] = float(_stats.get(k, 0.0))
	_cur = P.resolve("stand")
	_apply(_cur)
	_build_props()


## Optional: read movement from a CharacterBody3D and events from its CartoonBody.
func setup(p: Node) -> void:
	player = p
	if p == null:
		return
	var b = p.get("body")
	if b is Node:
		cartoon = b
		if cartoon.has_signal("pose_changed"):
			cartoon.pose_changed.connect(_on_cartoon_pose)
	if p.has_signal("ragdolled"):
		p.ragdolled.connect(func(_r): _on_player_ragdolled())
	if p.has_signal("recovered"):
		p.recovered.connect(end_ragdoll)


# =================================================================== public API

const CHOICE_FILE := "user://character_choice.cfg"


## Remembers which character the player picked (F2). Skipped in headless tests.
static func save_choice(use_blender: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var cf := ConfigFile.new()
	cf.set_value("character", "blender", use_blender)
	cf.save(CHOICE_FILE)


static func saved_choice() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var cf := ConfigFile.new()
	if cf.load(CHOICE_FILE) != OK:
		return false
	return bool(cf.get_value("character", "blender", false))


func apply_stats(stats: Dictionary) -> void:
	for k in STAT_KEYS:
		if stats.has(k):
			_stats[k] = float(stats[k])
	if _shown.is_empty():
		for k in STAT_KEYS:
			_shown[k] = float(_stats.get(k, 0.0))


## Jump the shape keys straight to the current stats (no growth animation).
func snap_stats() -> void:
	for k in STAT_KEYS:
		_shown[k] = float(_stats.get(k, 0.0))


func pose_names() -> Array:
	return P.SHOWCASE.duplicate()


## Game events: set_start(station), rep, rep_fail, set_end, eat, sleep, flex(pose), relax.
func event(kind: StringName, arg: Variant = "") -> void:
	match kind:
		&"set_start":
			start_set(str(arg))
		&"rep":
			rep()
		&"rep_fail":
			fail_rep()
		&"set_end":
			end_set()
		&"eat":
			eat()
		&"sleep":
			sleep()
		&"flex":
			flex(str(arg))
		&"relax":
			if state in ["flex", "set"]:
				end_set()


func start_set(station: String) -> void:
	var ex := P.exercise_for(station)
	if ex == "":
		return
	exercise = ex
	state = "set"
	_rep_t = -1.0
	_reps_done = 0
	_fail_t = 0.0
	_rep_len = float(P.EXERCISES[ex].get("len", 1.2))
	_set_props(str(P.EXERCISES[ex].get("prop", "")))
	_hide_level_bars(_prop_mode.begins_with("barbell"))


func rep() -> void:
	if state != "set":
		return
	_rep_t = 0.0
	_reps_done += 1


func fail_rep() -> void:
	if state != "set":
		return
	_rep_t = -1.0
	_fail_t = 1.4
	_squash_v -= 3.0


func end_set() -> void:
	if state == "ragdoll":
		return
	state = "free"
	exercise = ""
	flex_pose = ""
	_rep_t = -1.0
	_set_props("")
	_hide_level_bars(false)


func flex(pose_name: String) -> void:
	if state == "ragdoll":
		return
	if pose_name == "relaxed" or pose_name == "stand":
		if state == "flex":
			state = "free"
		return
	if not P.POSES.has(pose_name):
		return
	if state == "set":
		end_set()
	state = "flex"
	flex_pose = pose_name
	_flex_t = 0.0
	_squash_v -= 2.5


func eat() -> void:
	if state in ["ragdoll", "set"]:
		return
	_set_props("drumstick")
	_play_action([[0.0, "stand"], [0.25, "eat_chew"], [0.45, "eat_bite"], [0.65, "eat_chew"],
		[0.85, "eat_bite"], [1.05, "eat_chew"], [1.25, "eat_bite"], [1.45, "eat_chew"], [1.9, "stand"]],
		[[0.45, "chomp"], [0.85, "chomp"], [1.25, "chomp"], [1.9, "drop_props"]])


func sleep() -> void:
	if state == "ragdoll":
		return
	end_set()
	_play_action([[0.0, "stand"], [0.6, "sleep"], [3.6, "sleep"], [4.2, "get_up_kneel"], [4.8, "yawn"], [5.8, "stand"]],
		[[0.6, "thud"], [4.8, "stretch"]])


## Freeze in one pose from the library (for previews and tests).
func hold_pose(pose_name: String) -> void:
	state = "hold"
	flex_pose = pose_name
	var ex := ""
	for k in P.EXERCISES:
		if pose_name == P.EXERCISES[k]["rest"] or pose_name == P.EXERCISES[k]["other"]:
			ex = k
	_set_props(str(P.EXERCISES[ex].get("prop", "")) if ex != "" else ("drumstick" if pose_name.begins_with("eat") else ""))


func is_busy() -> bool:
	return state == "action" or _rep_t >= 0.0


# =================================================================== ragdoll hand-off

## Follow a ChaosRagdoll (chaos-physics) with the real model instead of its boxes.
func begin_ragdoll(ragdoll: Node3D) -> void:
	if skel == null or ragdoll == null or not ("parts" in ragdoll):
		return
	_ragdoll = ragdoll
	state = "ragdoll"
	_set_props("")
	_hide_level_bars(false)
	var parts: Dictionary = ragdoll.parts
	_rag_inv0.clear()
	for k in parts:
		var rb: Node3D = parts[k]
		_rag_inv0[k] = rb.global_basis.get_rotation_quaternion().inverse()
		for c in rb.get_children():
			if c is GeometryInstance3D:
				(c as GeometryInstance3D).visible = false
	var gx := global_transform
	top_level = true
	global_transform = gx
	_pose_root.transform = Transform3D.IDENTITY
	_rag_basis = gx.basis.get_rotation_quaternion()
	var pelvis: Node3D = parts.get(&"pelvis")
	_rag_pelvis0 = pelvis.global_position if pelvis else gx.origin
	_rag_hips_off = gx * (_model_xf * _rest_gpos[0]) - _rag_pelvis0
	# The player hides its whole visual while ragdolled; we stay visible.
	var vis := get_parent() as Node3D
	if vis:
		vis.visible = true
		for s in vis.get_children():
			if s != self and s is Node3D:
				(s as Node3D).visible = false


func end_ragdoll() -> void:
	if state != "ragdoll":
		return
	var face_down := false
	if is_instance_valid(_ragdoll) and _ragdoll.parts.has(&"torso"):
		var t: Node3D = _ragdoll.parts[&"torso"]
		var d: Quaternion = t.global_basis.get_rotation_quaternion() * _rag_inv0[&"torso"]
		face_down = (d * (_rag_basis * Vector3(0, 0, 1))).y < 0.0
	_ragdoll = null
	top_level = false
	transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) if player else Transform3D.IDENTITY
	state = "free"
	var sprawl: Dictionary = P.POSES["sprawl"].duplicate()
	if face_down:
		sprawl["body_rot"] = Vector3(88, 0, 0)
		sprawl["shoulder"] = Vector3(0, 0, 60)
	_cur = P.expand(sprawl)
	_play_action([[0.0, sprawl], [0.25, sprawl], [0.8, "get_up_kneel"], [1.4, "stand"]], [[1.4, "stretch"]])


func _on_player_ragdolled() -> void:
	if is_visible_in_tree() or (get_parent() and visible):
		var rb = player.get("ragdoll_body")
		if rb is Node3D and visible:
			begin_ragdoll(rb)


func _on_cartoon_pose(pose_name: String) -> void:
	if pose_name in P.SHOWCASE:
		flex(pose_name)
	elif pose_name == "relaxed" and state == "flex":
		state = "free"


# =================================================================== frame update

func _process(delta: float) -> void:
	if skel == null:
		return
	delta = minf(delta, 0.1)
	_time += delta
	if not is_visible_in_tree():
		_tick_timers(delta)
		return
	if state == "ragdoll":
		if is_instance_valid(_ragdoll):
			_follow_ragdoll()
		else:
			end_ragdoll()
		_update_shapes(delta, {})
		return
	var target := _target_pose(delta)
	_cur = P.mix(_cur, target, 1.0 - exp(-blend_speed * delta))
	_step_squash(delta)
	_apply(_cur)
	_update_props()
	_update_shapes(delta, _cur)


func _tick_timers(delta: float) -> void:
	if _rep_t >= 0.0:
		_rep_t += delta
		if _rep_t >= _rep_len:
			_rep_t = -1.0
	if state == "action":
		_action_t += delta
		if _action.is_empty() or _action_t > float(_action[-1][0]):
			_finish_action()


func _target_pose(delta: float) -> Dictionary:
	var moving := 0.0
	var on_floor := true
	var vy := 0.0
	var carrying := false
	if player is CharacterBody3D:
		var cb := player as CharacterBody3D
		var hv := Vector2(cb.velocity.x, cb.velocity.z).length()
		_speed = lerpf(_speed, hv, 1.0 - exp(-10.0 * delta))
		on_floor = cb.is_on_floor()
		vy = cb.velocity.y
		carrying = player.get("held") != null
	moving = _speed
	# Landing squash / takeoff stretch.
	if on_floor and _was_air:
		_squash_v -= 4.0
	elif not on_floor and not _was_air and vy > 1.0:
		_squash_v += 3.0
	_was_air = not on_floor

	match state:
		"hold":
			return P.resolve(flex_pose)
		"set":
			return _exercise_pose(delta)
		"flex":
			_flex_t += delta
			if moving > 0.8 or (_flex_t > 6.0 and not _locked()):
				state = "free"
			else:
				var fp := P.resolve(flex_pose)
				fp["hips_pos"] = fp.get("hips_pos", Vector3.ZERO) + Vector3(0, sin(_time * 3.0) * 0.006, 0)
				return fp
		"action":
			if moving > 1.0 and not _locked():
				_finish_action(true)
			else:
				return _action_pose(delta)
	# ---- free: idle / walk / run / air / carry
	var pose := _idle_pose(delta)
	if moving > 0.15:
		pose = P.mix(pose, _gait_pose(delta, moving), clampf(moving / 1.5, 0.0, 1.0))
	if not on_floor:
		pose = P.mix(pose, P.resolve("jump_up" if vy > 0.0 else "fall"), 0.85)
	if carrying:
		var c := P.resolve("carry")
		for k in c:
			if k.begins_with("arm_ik") or k.begins_with("hand") or k.begins_with("elbow_pole") or k in ["angry"]:
				pose[k] = c[k]
		pose["spine"] = pose.get("spine", Vector3.ZERO) + Vector3(-8, 0, 0)
	return pose


func _locked() -> bool:
	return player != null and bool(player.get("input_locked"))


func _idle_pose(delta: float) -> Dictionary:
	var p := P.resolve("stand")
	var breath := sin(_time * 2.1)
	# Big guys can't put their arms down: lats push them out.
	var wide := maxf(float(_shown.get("back", 0.0)), maxf(float(_shown.get("arms", 0.0)), float(_shown.get("fat", 0.0)))) * 18.0
	p["shoulder_l"] = Vector3(0, 0, 7 + wide + breath * 1.5)
	p["shoulder_r"] = Vector3(0, 0, -(7 + wide + breath * 1.5))
	p["chest"] = Vector3(-breath * 1.8, 0, 0)
	p["hips_pos"] = Vector3(sin(_time * 0.7) * 0.012, breath * 0.004, 0)
	p["foot_l"] = Vector3(0.02 + wide * 0.002, 0, 0)
	p["foot_r"] = Vector3(-0.02 - wide * 0.002, 0, 0)
	# Look around now and then.
	_look_t -= delta
	if _look_t <= 0.0:
		_look_t = randf_range(1.5, 4.5)
		_look_target = Vector2(randf_range(-30, 30), randf_range(-8, 6)) if randf() < 0.6 else Vector2.ZERO
	_look = _look.lerp(_look_target, 1.0 - exp(-4.0 * delta))
	p["head"] = Vector3(_look.y, _look.x * 0.7, 0)
	p["neck"] = Vector3(0, _look.x * 0.3, 0)
	return p


func _gait_pose(delta: float, speed: float) -> Dictionary:
	var run := clampf((speed - 4.6) / 2.0, 0.0, 1.0)
	var stride := lerpf(1.5, 2.3, run)
	_gait = fmod(_gait + TAU * speed / stride * delta, TAU)
	var s := sin(_gait)
	var c := cos(_gait)
	var amp := clampf(speed / 3.0, 0.4, 1.0)
	var hip_sw := lerpf(28.0, 42.0, run) * amp
	var knee_sw := lerpf(45.0, 85.0, run) * amp
	var arm_sw := lerpf(22.0, 50.0, run) * amp
	var p := {
		"hip_l": Vector3(-hip_sw * s, 0, 2), "hip_r": Vector3(hip_sw * s, 0, -2),
		"knee_l": Vector3(8 + knee_sw * maxf(0.0, c), 0, 0),
		"knee_r": Vector3(8 + knee_sw * maxf(0.0, -c), 0, 0),
		"ankle_l": Vector3(-8 * s, 0, 0), "ankle_r": Vector3(8 * s, 0, 0),
		"shoulder_l": Vector3(arm_sw * s, 0, 8), "shoulder_r": Vector3(-arm_sw * s, 0, -8),
		"elbow_l": Vector3(-20 - 55 * run, 0, 0), "elbow_r": Vector3(-20 - 55 * run, 0, 0),
		"spine": Vector3(4 + 12 * run, 8 * s * amp, 0), "hips": Vector3(0, -7 * s * amp, 0),
		"chest": Vector3(0, 4 * s * amp, 0), "head": Vector3(-4 - 10 * run, -6 * s * amp, 0),
		"hips_pos": Vector3(0, -0.035 * amp + 0.05 * amp * absf(c), 0),
		"leg_ik": 0.0, "angry": 0.4 * run,
	}
	return p


func _exercise_pose(delta: float) -> Dictionary:
	var ex: Dictionary = P.EXERCISES[exercise]
	var rest := P.resolve(ex["rest"])
	var other := P.resolve(ex["other"])
	var k := 0.0
	if _rep_t >= 0.0:
		var u0 := _rep_t / _rep_len
		_rep_t += delta
		var u := _rep_t / _rep_len
		if u0 < 0.4 and u >= 0.4:
			_squash_v -= 2.5
		if u >= 1.0:
			_rep_t = -1.0
			_squash_v += 3.5
		if u < 0.4:
			k = P.ease_io(u / 0.4)
		elif u < 0.55:
			k = 1.0
		else:
			k = 1.0 - P.ease_io((u - 0.55) / 0.45)
	if _fail_t > 0.0:
		_fail_t -= delta
		k = 0.55 + sin(_time * 30.0) * 0.04
	var p := P.mix(rest, other, k)
	# Gets shakier every rep.
	var fatigue := clampf(_reps_done / 8.0, 0.0, 1.0)
	p["tremble"] = maxf(float(p.get("tremble", 0.0)) * k, fatigue * 0.4 + (1.5 if _fail_t > 0.0 else 0.0))
	p["angry"] = maxf(float(p.get("angry", 0.0)), 1.0 if _fail_t > 0.0 else 0.0)
	var breath := sin(_time * (2.0 + fatigue * 2.5))
	p["chest"] = p.get("chest", Vector3.ZERO) + Vector3(-breath * 2.0, 0, 0)
	return p


func _play_action(keys: Array, events: Array = []) -> void:
	_action = keys
	_action_events = events.duplicate()
	_action_t = 0.0
	if state != "set":
		state = "action"


func _action_pose(delta: float) -> Dictionary:
	_action_t += delta
	while not _action_events.is_empty() and _action_t >= float(_action_events[0][0]):
		_action_event(str(_action_events.pop_front()[1]))
	if _action.is_empty():
		return P.resolve("stand")
	var last: float = _action[-1][0]
	if _action_t >= last:
		var end_pose := _as_pose(_action[-1][1])
		_finish_action()
		return end_pose
	for i in range(_action.size() - 1):
		var a: Array = _action[i]
		var b: Array = _action[i + 1]
		if _action_t < float(b[0]):
			var t := (_action_t - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0]))
			var p := P.mix(_as_pose(a[1]), _as_pose(b[1]), P.ease_io(t))
			if p.get("eyes_closed", 0.0) > 0.9:
				# Snoring: big slow belly breaths.
				p["chest"] = p.get("chest", Vector3.ZERO) + Vector3(sin(_time * 1.6) * 5.0, 0, 0)
				_belly = maxf(_belly, 0.1 + 0.1 * sin(_time * 1.6))
			return p
	return _as_pose(_action[-1][1])


func _as_pose(v: Variant) -> Dictionary:
	if v is Dictionary:
		return P.expand(v)
	return P.resolve(str(v))


func _action_event(what: String) -> void:
	match what:
		"chomp":
			_squash_v -= 2.0
			_belly = minf(_belly + 0.12, 0.4)
		"thud":
			_squash_v -= 5.0
		"stretch":
			_squash_v += 4.0
		"drop_props":
			_set_props("")


func _finish_action(interrupted := false) -> void:
	_action = []
	if interrupted:
		_set_props("")
	if state == "action":
		state = "free"
	if _prop_mode == "drumstick":
		_set_props("")


func _step_squash(delta: float) -> void:
	var steps := int(ceil(delta / (1.0 / 120.0)))
	var h := delta / float(steps)
	for i in steps:
		_squash_v += (-squash_stiffness * _squash - squash_damping * _squash_v) * h
		_squash += _squash_v * h
	_squash = clampf(_squash, -0.35, 0.35)


# =================================================================== posing the skeleton

func _read_skeleton() -> void:
	_n = skel.get_bone_count()
	_par.resize(_n)
	_key.resize(_n)
	_rest_local.resize(_n)
	_rest_gpos.resize(_n)
	_N.resize(_n)
	_Ninv.resize(_n)
	_G.resize(_n)
	_P.resize(_n)
	var grest: Array[Transform3D] = []
	grest.resize(_n)
	for i in _n:
		var bn := skel.get_bone_name(i)
		_bi[bn] = i
		_par[i] = skel.get_bone_parent(i)
		_key[i] = BONE_KEY.get(bn, "")
		_rest_local[i] = skel.get_bone_rest(i)
		grest[i] = skel.get_bone_global_rest(i)
		_rest_gpos[i] = grest[i].origin
	for i in _n:
		var p := _par[i]
		if p >= 0:
			var bn := skel.get_bone_name(p)
			var l := (grest[i].origin - grest[p].origin).length()
			if not _len.has(bn) or l > _len[bn]:
				_len[bn] = l
	# Neutral = arms hanging down instead of the T-pose the model is saved in.
	for i in _n:
		_N[i] = grest[i].basis.get_rotation_quaternion()
	for side in ["Left", "Right"]:
		var ua: int = _bi.get(side + "UpperArm", -1)
		if ua < 0:
			continue
		var from: Vector3 = grest[ua].basis.y.normalized()
		var down := Quaternion(from, Vector3(0.0, -1.0, 0.0))
		for bn in [side + "UpperArm", side + "LowerArm", side + "Hand"]:
			var i: int = _bi.get(bn, -1)
			if i >= 0:
				_N[i] = (down * _N[i]).normalized()
	for i in _n:
		_Ninv[i] = _N[i].inverse()


static func _q(v: Variant) -> Quaternion:
	if v is Vector3:
		var e: Vector3 = v
		if e == Vector3.ZERO:
			return Quaternion.IDENTITY
		return Quaternion.from_euler(e * (PI / 180.0))
	return Quaternion.IDENTITY


func _visual_xform(p: Dictionary) -> Transform3D:
	var pivot := _model_xf * _rest_gpos[0]
	var r := Basis.from_euler(Vector3(p.get("body_rot", Vector3.ZERO)) * (PI / 180.0))
	var off: Vector3 = p.get("body_pos", Vector3.ZERO)
	return Transform3D(r, pivot + off - r * pivot)


func _apply(p: Dictionary) -> void:
	var vt := _visual_xform(p)
	var sq := 1.0 + _squash
	var side := 1.0 / sqrt(maxf(sq, 0.2))
	_pose_root.transform = vt * Transform3D(Basis.from_scale(Vector3(side, sq, side)), Vector3.ZERO)
	var to_skel := (vt * _model_xf).affine_inverse()
	var vrot_inv := (vt * _model_xf).basis.get_rotation_quaternion().inverse()
	var trem := float(p.get("tremble", 0.0))
	# ---- forward kinematics
	for i in _n:
		var k := _key[i]
		var e: Vector3 = p.get(k, Vector3.ZERO) if k != "" else Vector3.ZERO
		if trem > 0.0 and k != "" and k != "hips" and not k.begins_with("hip") and not k.begins_with("knee") and not k.begins_with("ankle") and not k.begins_with("toes"):
			e += Vector3(sin(_time * 41.0 + i * 1.7), sin(_time * 37.0 + i * 2.3), sin(_time * 45.0 + i)) * trem * 2.2
		var d := _q(e)
		var par := _par[i]
		if par < 0:
			_G[i] = d * _N[i]
			_P[i] = _rest_local[i].origin + Vector3(p.get("hips_pos", Vector3.ZERO))
		else:
			_G[i] = _G[par] * _Ninv[par] * d * _N[i]
			_P[i] = _P[par] + _G[par] * _rest_local[i].origin
	# ---- legs: keep feet planted
	var lw := float(p.get("leg_ik", 0.0))
	if lw > 0.001:
		var bp: Vector3 = p.get("body_pos", Vector3.ZERO)
		for s in [["Left", "_l", 1.0], ["Right", "_r", -1.0]]:
			var ul: int = _bi.get(s[0] + "UpperLeg", -1)
			var ll: int = _bi.get(s[0] + "LowerLeg", -1)
			var ft: int = _bi.get(s[0] + "Foot", -1)
			if ul < 0 or ll < 0 or ft < 0:
				continue
			var target_w: Vector3 = _model_xf * _rest_gpos[ft] + Vector3(bp.x, 0, bp.z) + Vector3(p.get("foot" + s[1], Vector3.ZERO))
			var pole: Vector3 = _G[0] * _Ninv[0] * Vector3(0.18 * s[2], 0.0, 1.0)
			_solve_two_bone(ul, ll, to_skel * target_w, pole, lw)
			var fk := _G[ll] * _Ninv[ll] * _q(p.get("ankle" + s[1], Vector3.ZERO)) * _N[ft]
			var planted := vrot_inv * _q(p.get("ankle" + s[1], Vector3.ZERO)) * _N[ft]
			_G[ft] = fk.slerp(planted, lw)
			_fk_children(ft)
	# ---- arms: reach for targets
	var uc: int = _bi.get("UpperChest", -1)
	for s in [["Left", "_l"], ["Right", "_r"]]:
		var aw := float(p.get("arm_ik" + s[1], 0.0))
		if aw <= 0.001 or uc < 0:
			continue
		var ua: int = _bi.get(s[0] + "UpperArm", -1)
		var la: int = _bi.get(s[0] + "LowerArm", -1)
		if ua < 0 or la < 0:
			continue
		var hs := clampf(float(p.get("hand_space", 0.0)), 0.0, 1.0)
		var tgt: Vector3 = p.get("hand" + s[1], Vector3.ZERO)
		var pole: Vector3 = p.get("elbow_pole" + s[1], Vector3(0, -1, -1))
		var chest_d := _G[uc] * _Ninv[uc]
		var t_char := to_skel * tgt
		var t_chest := _P[uc] + chest_d * tgt
		var pole_skel := (to_skel.basis * pole).lerp(chest_d * pole, hs)
		_solve_two_bone(ua, la, t_char.lerp(t_chest, hs), pole_skel, aw)
		_fk_children(la)
	# ---- write bones
	for i in _n:
		var par := _par[i]
		var local := _G[i] if par < 0 else _G[par].inverse() * _G[i]
		skel.set_bone_pose_rotation(i, local.normalized())
	skel.set_bone_pose_position(0, _P[0])


## Two-bone IK on bones a (upper) and b (lower) so the end of b reaches `target`.
func _solve_two_bone(a: int, b: int, target: Vector3, pole: Vector3, weight: float) -> void:
	var end := -1
	for i in _n:
		if _par[i] == b:
			end = i
			break
	if end < 0:
		return
	var la := _rest_local[b].origin.length()
	var lb := _rest_local[end].origin.length()
	var root := _P[a]
	var dv := target - root
	var d := clampf(dv.length(), absf(la - lb) + 0.002, la + lb - 0.002)
	var dir := dv.normalized() if dv.length() > 0.0001 else Vector3.DOWN
	var cos_a := clampf((la * la + d * d - lb * lb) / (2.0 * la * d), -1.0, 1.0)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var pl := pole - dir * pole.dot(dir)
	if pl.length() < 0.0001:
		pl = dir.cross(Vector3.RIGHT)
	pl = pl.normalized()
	var mid := root + dir * la * cos_a + pl * la * sin_a
	var tip := root + dir * d
	var ga := _G[a]
	var cur_a := (ga * Vector3.UP).normalized()
	var new_a := Quaternion(cur_a, (mid - root).normalized()) * ga
	_G[a] = ga.slerp(new_a, weight)
	_P[b] = root + _G[a] * _rest_local[b].origin
	var gb := _G[a] * _Ninv[a] * _local_delta(b) * _N[b]
	var cur_b := (gb * Vector3.UP).normalized()
	var new_b := Quaternion(cur_b, (tip - _P[b]).normalized()) * gb
	_G[b] = gb.slerp(new_b, weight)
	_P[end] = _P[b] + _G[b] * _rest_local[end].origin


## The pose turn bone i was given this frame (relative to its parent).
func _local_delta(i: int) -> Quaternion:
	var e: Vector3 = _cur.get(_key[i], Vector3.ZERO) if _key[i] != "" else Vector3.ZERO
	return _q(e)


## Recompute all bones below i (after IK moved i).
func _fk_children(i: int) -> void:
	for c in _n:
		if _par[c] < 0 or c <= i:
			continue
		var anc := _par[c]
		var below := false
		while anc >= 0:
			if anc == i:
				below = true
				break
			anc = _par[anc]
		if not below:
			continue
		var par := _par[c]
		if par != i or true:
			_G[c] = _G[par] * _Ninv[par] * _local_delta(c) * _N[c]
			_P[c] = _P[par] + _G[par] * _rest_local[c].origin


func _follow_ragdoll() -> void:
	var parts: Dictionary = _ragdoll.parts
	var binv := _rag_basis.inverse()
	var deltas := {}
	for k in parts:
		var rb: Node3D = parts[k]
		if is_instance_valid(rb):
			deltas[k] = binv * (rb.global_basis.get_rotation_quaternion() * _rag_inv0[k]) * _rag_basis
	for i in _n:
		var bn := skel.get_bone_name(i)
		var part: StringName = RAGDOLL_PART.get(bn, &"")
		var par := _par[i]
		if part != &"" and deltas.has(part):
			_G[i] = deltas[part] * _N[i]
		elif par >= 0:
			_G[i] = _G[par] * _Ninv[par] * _N[i]
		else:
			_G[i] = _N[i]
	var pelvis: Node3D = parts.get(&"pelvis")
	if pelvis and is_instance_valid(pelvis):
		var dw: Quaternion = pelvis.global_basis.get_rotation_quaternion() * _rag_inv0[&"pelvis"]
		var hips_w := pelvis.global_position + dw * _rag_hips_off
		_P[0] = (global_transform * _model_xf).affine_inverse() * hips_w
	for i in _n:
		var par := _par[i]
		var local := _G[i] if par < 0 else _G[par].inverse() * _G[i]
		skel.set_bone_pose_rotation(i, local.normalized())
	skel.set_bone_pose_position(0, _P[0])


# =================================================================== shape keys

func _update_shapes(delta: float, p: Dictionary) -> void:
	if mesh == null:
		return
	for k in STAT_KEYS:
		_shown[k] = move_toward(float(_shown.get(k, 0.0)), float(_stats.get(k, 0.0)), growth_speed * delta)
	var pump := 0.0
	if cartoon and "pump" in cartoon:
		pump = float(cartoon.pump)
	var flx := float(p.get("flex", 0.0))
	var breath := (sin(_time * 2.1) * 0.5 + 0.5) * 0.04
	_belly = maxf(_belly - delta * 0.08, 0.0)
	var fat := float(_shown["fat"]) + _belly
	var v := {
		"fat": fat,
		"chest": float(_shown["chest"]) + pump * 0.1 + flx * 0.12 + breath,
		"shoulders": float(_shown["shoulders"]) + pump * 0.08 + flx * 0.12,
		"back": float(_shown["back"]) + pump * 0.06 + flx * 0.2,
		"arms": float(_shown["arms"]) + pump * 0.14 + flx * 0.3,
		"forearms": float(_shown["forearms"]) + pump * 0.06 + flx * 0.12,
		"core": (float(_shown["core"]) + flx * 0.3) * clampf(1.0 - fat * 2.0, 0.0, 1.0),
		"glutes": float(_shown["glutes"]),
		"quads": float(_shown["quads"]) + flx * 0.1,
		"calves": float(_shown["calves"]) + flx * 0.08,
		"neck": float(_shown["neck"]) + flx * 0.1,
	}
	for k in v:
		_set_shape(k, clampf(v[k], 0.0, 1.5))
	# Blinking.
	_blink_t -= delta
	if _blink_t <= 0.0:
		_blink_t = randf_range(2.0, 5.0)
		_blink = 1.0
	_blink = maxf(_blink - delta * 8.0, 0.0)
	var closed := float(p.get("eyes_closed", 0.0))
	_set_shape("face_blink", clampf(maxf(closed, 1.0 - absf(_blink * 2.0 - 1.0) if _blink > 0.0 else 0.0), 0.0, 1.0))
	_set_shape("face_angry", clampf(float(p.get("angry", 0.0)), 0.0, 1.0))


func _set_shape(key: String, value: float) -> void:
	var idx := mesh.find_blend_shape_by_name(key)
	if idx != -1:
		mesh.set_blend_shape_value(idx, value)


## Current value of a shape key (for tests).
func get_shape(key: String) -> float:
	if mesh == null:
		return 0.0
	var idx := mesh.find_blend_shape_by_name(key)
	return mesh.get_blend_shape_value(idx) if idx != -1 else 0.0


# =================================================================== held props

func _build_props() -> void:
	var bar := _equip("Barbell_20kg")
	if bar:
		for x in [-0.78, 0.78]:
			var plate := _equip("Plate_20kg")
			if plate:
				plate.position = Vector3(x, 0, 0)
				bar.add_child(plate)
		_props["barbell"] = bar
	for s in ["l", "r"]:
		var db := _equip("Dumbbell_10kg")
		if db:
			_props["dumbbell_" + s] = db
	var stick := Node3D.new()
	var bone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.012
	cm.bottom_radius = 0.012
	cm.height = 0.12
	bone.mesh = cm
	bone.material_override = _flat(Color(0.96, 0.93, 0.85))
	bone.position = Vector3(0, -0.04, 0)
	stick.add_child(bone)
	var meat := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.055
	sm.height = 0.15
	meat.mesh = sm
	meat.material_override = _flat(Color(0.78, 0.5, 0.25))
	meat.position = Vector3(0, 0.06, 0)
	stick.add_child(meat)
	_props["drumstick"] = stick
	for k in _props:
		var n: Node3D = _props[k]
		n.visible = false
		skel.add_child(n)
	_set_props(_prop_mode)


func _equip(item: String) -> Node3D:
	var packed: PackedScene = load(EQUIP + item + ".glb")
	if packed == null:
		return null
	var n: Node3D = packed.instantiate()
	# Held props must not collide with anything (especially the player capsule).
	for sb in n.find_children("*", "CollisionObject3D", true, false):
		sb.get_parent().remove_child(sb)
		sb.queue_free()
	return n


static func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m


func _set_props(mode: String) -> void:
	_prop_mode = mode
	for k in _props:
		(_props[k] as Node3D).visible = false
	match mode:
		"barbell", "barbell_back":
			if _props.has("barbell"):
				_props["barbell"].visible = true
		"dumbbells":
			for s in ["l", "r"]:
				if _props.has("dumbbell_" + s):
					_props["dumbbell_" + s].visible = true
		"drumstick":
			if _props.has("drumstick"):
				_props["drumstick"].visible = true


func _grip(hand: int) -> Vector3:
	return _P[hand] + _G[hand] * Vector3(0, 0.075, 0)


func _update_props() -> void:
	if _prop_mode == "":
		return
	var hl: int = _bi.get("LeftHand", -1)
	var hr: int = _bi.get("RightHand", -1)
	if hl < 0 or hr < 0:
		return
	match _prop_mode:
		"barbell", "barbell_back":
			var a := _grip(hl)
			var b := _grip(hr)
			var x := (a - b).normalized()
			var up := (_G[_bi.get("UpperChest", 0)] * _Ninv[_bi.get("UpperChest", 0)]) * Vector3.UP
			var z := x.cross(up).normalized()
			var y := z.cross(x).normalized()
			_props["barbell"].transform = Transform3D(Basis(x, y, z), (a + b) * 0.5)
		"dumbbells":
			for s in [["l", hl], ["r", hr]]:
				var h: int = s[1]
				_props["dumbbell_" + s[0]].transform = Transform3D(Basis(_G[h] * _Ninv[h]), _grip(h))
		"drumstick":
			_props["drumstick"].transform = Transform3D(Basis(_G[hr] * _Ninv[hr]) * Basis(Vector3.RIGHT, -0.9), _grip(hr))


## Hide the gym's own barbell while we hold ours, so there aren't two.
func _hide_level_bars(hide: bool) -> void:
	for n in _hidden_bars:
		if is_instance_valid(n):
			n.visible = true
	_hidden_bars.clear()
	if not hide or not is_inside_tree():
		return
	for n in get_tree().get_nodes_in_group("barbell"):
		if n is Node3D and (n as Node3D).visible and (n as Node3D).global_position.distance_to(global_position) < 1.8:
			(n as Node3D).visible = false
			_hidden_bars.append(n)


static func _rel(root: Node, n: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur := n
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t
