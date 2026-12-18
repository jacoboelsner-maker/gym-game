extends Node
## Checks the code-driven animations of the Blender character inside the real gym,
## and (when given an output folder and a screen) saves screenshots of each one.
## Test:  godot --headless --path . res://tests/blender_anim_test.tscn
## Shots: xvfb-run godot --path . --rendering-driver opengl3 res://tests/blender_anim_test.tscn -- <out_dir>

var fails := 0
var out := ""
var game: Node
var player: Node
var anim: GymCharacterAnimator


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and DisplayServer.get_name() != "headless":
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://blender_anim_test_save.json"
	game.shop_save_path = "user://blender_anim_test_shop.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	get_tree().root.add_child(game)
	await _frames(20)
	player = game.player
	player.toggle_blender_character()
	anim = player.blender_char as GymCharacterAnimator
	check(anim != null and player.using_blender and anim.visible, "Blender character is in and visible")
	check(anim.skel != null and anim.mesh != null, "model has a skeleton and a mesh")

	# --- shape keys follow body stats (and grow smoothly)
	player.apply_blender_stats({"arms": 0.9, "chest": 0.8, "fat": 0.0, "core": 0.7})
	anim.snap_stats()
	await _frames(3)
	check(anim.get_shape("arms") > 0.85, "arms shape key follows stats (%.2f)" % anim.get_shape("arms"))
	check(anim.get_shape("core") > 0.5, "abs show when lean")
	player.apply_blender_stats({"fat": 0.8})
	await _frames(3)
	check(anim.get_shape("fat") < 0.2, "fat grows smoothly, not instantly")
	anim.snap_stats()
	await _frames(3)
	check(anim.get_shape("core") < 0.05, "abs hidden under fat")
	player.apply_blender_stats({"arms": 0.6, "chest": 0.5, "shoulders": 0.5, "back": 0.4, "fat": 0.12, "core": 0.5, "quads": 0.4})
	anim.snap_stats()

	# --- idle vs walking moves the legs
	var hip: int = anim.skel.find_bone("LeftUpperLeg")
	player.global_position = Vector3(0, 0.2, -1.0)
	player.set_camera_yaw(0.0)
	await _frames(30)
	var idle_q: Quaternion = anim.skel.get_bone_pose_rotation(hip)
	await _shot("1_idle")
	var t := 0.0
	var max_swing := 0.0
	while t < 0.8:
		player.velocity = Vector3(0, 0, -4.5)
		await get_tree().process_frame
		t += get_process_delta_time()
		max_swing = maxf(max_swing, anim.skel.get_bone_pose_rotation(hip).angle_to(idle_q))
	check(max_swing > 0.25, "walking swings the legs (%.2f rad)" % max_swing)
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(0, 0.2, -1.0)
	await _frames(30)

	# --- each station: a set with reps, holding the right prop
	for st in ["squat", "bench", "deadlift", "dumbbell", "pullup"]:
		var up: Node3D
		for n in get_tree().get_nodes_in_group("station_use_point"):
			if n.get_meta("station", "") == st:
				up = n
		if up == null:
			check(false, "station %s exists" % st)
			continue
		player.global_position = up.global_position + Vector3(0, 0.1, 0)
		await _frames(5)
		game._start_set(st, up)
		check(anim.state == "set" and anim.exercise != "", "%s: set pose starts (%s)" % [st, anim.exercise])
		if anim._prop_mode.begins_with("barbell"):
			check(anim._props["barbell"].visible, "%s: holds a barbell" % st)
			check(anim._hidden_bars.size() > 0, "%s: the gym's own bar is hidden meanwhile" % st)
		player.set_camera_yaw(up.global_rotation.y + (2.2 if st != "bench" else 1.6))
		player._pitch = -0.2
		player._apply_cam()
		await _frames(40)
		await _shot("2_%s_rest" % st)
		anim.rep()
		var a0: Quaternion = anim.skel.get_bone_pose_rotation(anim.skel.find_bone("LeftLowerArm"))
		var k0: Quaternion = anim.skel.get_bone_pose_rotation(anim.skel.find_bone("LeftLowerLeg"))
		await _secs(anim._rep_len * 0.47)
		await _shot("3_%s_mid_rep" % st)
		var moved: float = maxf(anim.skel.get_bone_pose_rotation(anim.skel.find_bone("LeftLowerArm")).angle_to(a0),
			anim.skel.get_bone_pose_rotation(anim.skel.find_bone("LeftLowerLeg")).angle_to(k0))
		check(moved > 0.3, "%s: a rep moves the limbs (%.2f rad)" % [st, moved])
		await _secs(anim._rep_len)
		check(not anim.is_busy(), "%s: rep finishes" % st)
		game._end_set()
		await _frames(2)
		check(anim.state == "free" and not anim._props["barbell"].visible, "%s: set ends, props put away" % st)
		check(anim._hidden_bars.is_empty(), "%s: gym bar back" % st)

	# --- flexing at the mirror (driven by the cartoon body's pose events)
	player.global_position = Vector3(0, 0.2, -1.0)
	player.set_camera_yaw(0.0)
	player._pitch = -0.1
	player._apply_cam()
	await _frames(20)
	var i := 0
	for pose in GymCharacterPoses.SHOWCASE:
		player.body.play_pose(pose)
		await _frames(2)
		check(anim.state == "flex" and anim.flex_pose == pose, "flex: %s" % pose)
		await _frames(35)
		if pose == "double_biceps":
			var bulge: float = anim.get_shape("arms") - float(anim._shown["arms"])
			check(bulge > 0.2, "flexing bulges the arms (+%.2f)" % bulge)
		if i < 3:
			await _shot("4_flex_%s" % pose)
		i += 1
	player.unlock()
	await _frames(2)
	check(anim.state == "free", "flex ends on unlock")

	# --- eating
	player.anim_event(&"eat")
	check(anim.state == "action" and anim._props["drumstick"].visible, "eating: drumstick in hand")
	await _secs(0.5)
	await _shot("5_eat")
	await _until_free(1.8)
	check(anim.state == "free" and not anim._props["drumstick"].visible, "eating finishes")

	# --- sleeping
	player.anim_event(&"sleep")
	await _secs(1.5)
	check(anim._shown.size() > 0 and anim.get_shape("face_blink") > 0.9, "asleep: eyes shut")
	await _shot("6_sleep")
	await _until_free(5.0)
	check(anim.state == "free", "wakes up and stands")

	# --- ragdoll hand-off: the model follows the chaos ragdoll, then gets up
	player.global_position = Vector3(0.5, 0.2, -0.5)
	player.set_camera_yaw(PI)
	player._pitch = -0.45
	player._apply_cam()
	await _frames(5)
	player.ragdoll(Vector3(0, 4, -3), &"flop")
	await _frames(2)
	check(anim.state == "ragdoll" and anim.is_visible_in_tree(), "ragdoll: Blender model stays visible and goes limp")
	var hips0: Vector3 = anim.skel.get_bone_pose_position(0)
	await _frames(25)
	await _shot("7_ragdoll")
	var hips1: Vector3 = anim.skel.get_bone_pose_position(0)
	check(hips0.distance_to(hips1) > 0.05, "ragdoll: the model moves with the physics bodies")
	player.recover()
	await _frames(2)
	check(anim.state == "action" and not anim.top_level, "ragdoll over: getting back up")
	await _secs(0.5)
	await _shot("8_get_up")
	await _until_free(1.5)
	check(anim.state == "free", "back on its feet")

	# --- swap back
	player.toggle_blender_character()
	check(not player.using_blender and player.body.visible and not anim.visible, "F2 swaps back to the cartoon body")
	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Waits for an animation to end. Slow software rendering (screenshot runs)
## plays animations slower than real time, so allow extra time there.
func _until_free(s: float) -> void:
	var limit := s * (6.0 if out != "" else 1.2)
	var t := 0.0
	while anim.state != "free" and t < limit:
		await get_tree().process_frame
		t += get_process_delta_time()


func _secs(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(name: String) -> void:
	if out == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
