## Headless smoke test: godot --headless --path . -s res://modules/body-morph/tests/smoke_test.gd
extends SceneTree

func _initialize() -> void:
	_run()

func _run() -> void:
	var fails := 0
	var body := CartoonBody.new()
	root.add_child(body)
	await process_frame
	# Stats round trip (what the network layer would send)
	var d := CartoonBodyStats.PRESETS["bodybuilder"].duplicate()
	body.apply_stats_dict(d, true)
	var back := body.get_stats_dict()
	for k in d:
		if absf(back[k] - d[k]) > 0.0001:
			fails += 1; print("FAIL round trip ", k)
	# Clamping
	body.set_stat("arms", 5.0)
	if body.get_stat("arms") != 1.0:
		fails += 1; print("FAIL clamp")
	# Train grows the right muscles
	body.apply_preset("skinny", true)
	var before := body.get_stat("quads")
	body.train("squat", 0.1)
	if body.get_stat("quads") <= before:
		fails += 1; print("FAIL train")
	# Poses and reps run without errors
	for p in body.pose_names():
		body.play_pose(p)
		for i in 5: await process_frame
	await body.do_rep("curl", 0.01)
	await body.do_rep("squat")
	await body.do_rep("press")
	print("SMOKE TEST ", "PASSED" if fails == 0 else "FAILED (%d)" % fails)
	quit(fails)
