extends SceneTree
## Renders the Blender character in every library pose, for checking by eye.
## Run: xvfb-run godot --path . --rendering-driver opengl3 -s res://tests/blender_anim_gallery.gd -- out_dir [pose,pose...]

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://gallery"
	var poses: Array = GymCharacterPoses.POSES.keys()
	if args.size() > 1:
		poses = args[1].split(",")
	DirAccess.make_dir_recursive_absolute(out)
	var world := Node3D.new()
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.6, 0.68)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	world.add_child(sun)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(20, 20)
	floor.mesh = pm
	world.add_child(floor)
	var c := GymCharacterAnimator.new()
	world.add_child(c)
	c.apply_stats({"chest": 0.5, "arms": 0.5, "shoulders": 0.5, "back": 0.4, "quads": 0.4, "fat": 0.1, "core": 0.6})
	c.snap_stats()
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	root.size = Vector2i(900, 900)
	var views := {"front": Vector3(0.0, 1.0, 2.4), "side": Vector3(2.4, 1.0, 0.3)}
	for pose in poses:
		c.hold_pose(pose)
		for i in 40:
			await process_frame
		for v in views:
			var cp: Vector3 = views[v]
			if pose.begins_with("pullup"):
				cp.y += 0.9
			cam.position = cp
			cam.look_at(Vector3(0, cp.y - 0.1, 0) if not pose.begins_with("sleep") else Vector3(0, 0.3, 0))
			await process_frame
			await process_frame
			var img := root.get_texture().get_image()
			img.save_png(out.path_join("%s_%s.png" % [pose, v]))
	quit()
