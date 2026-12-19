extends Node
## Frame-time profiler for the real gym scene. Loads the game with swole mate bots,
## walks the player around, and prints frame times plus which scripts cost the most.
## Run headless (CPU only):  godot --headless --path . res://tests/perf_probe.tscn -- --bots=3
## Run with rendering:       xvfb-run godot --path . --rendering-driver opengl3 res://tests/perf_probe.tscn -- --bots=3 --no-title
## Add --no-blame to skip the per-script breakdown (faster).

const SAMPLE_FRAMES := 300
const BLAME_FRAMES := 120
var game


func _ready() -> void:
	await get_tree().process_frame
	var bots := 3
	var blame := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bots="):
			bots = int(a.trim_prefix("--bots="))
		elif a == "--no-blame":
			blame = false
	# Uncapped so we measure real cost, not the vsync wait.
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	OS.low_processor_usage_mode_sleep_usec = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://perf_probe_save.json"
	game.shop_save_path = "user://perf_probe_shop.json"
	for p in [game.save_path, game.shop_save_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var t0 := Time.get_ticks_msec()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	print("PERF load_ms=%d" % (Time.get_ticks_msec() - t0))
	if bots > 0 and game.get("mates"):
		game.mates.set_count(bots)
	for i in 120:
		await get_tree().process_frame
	if "--hitch" in OS.get_cmdline_user_args():
		await _hitches()
		get_tree().quit(0)
		return
	var render := "--render" in OS.get_cmdline_user_args()
	if render:
		# Stand still at a fixed spot so every run sees the same view.
		game.player.global_position = Vector3(0, 0.1, -4.0)
		for i in 30:
			await get_tree().process_frame
	else:
		Input.action_press("move_forward")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			await _shots(a.trim_prefix("--shot="))
			get_tree().quit(0)
			return
	var base := await _sample(30 if render else SAMPLE_FRAMES, "baseline (walking, %d bots)" % bots)
	_scene_stats()
	if "--census" in OS.get_cmdline_user_args():
		_census()
	if "--render" in OS.get_cmdline_user_args():
		await _render_blame()
	if blame:
		await _blame(base)
	Input.action_release("move_forward")
	get_tree().quit(0)


func _sample(frames: int, label: String) -> Dictionary:
	var times := PackedFloat64Array()
	var proc := 0.0
	var phys := 0.0
	var draws := 0.0
	var prims := 0.0
	var gpu := 0.0
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var prev := Time.get_ticks_usec()
	for i in frames:
		# Turn every so often so the player walks in circles, not into a wall.
		if i % 60 == 0 and not "--render" in OS.get_cmdline_user_args():
			Input.action_press("move_left" if (i / 60) % 2 == 0 else "move_right")
			Input.action_release("move_right" if (i / 60) % 2 == 0 else "move_left")
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - prev) / 1000.0)
		prev = now
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var sorted := times.duplicate()
	sorted.sort()
	var total := 0.0
	for t in times:
		total += t
	var r := {
		"med": sorted[frames / 2], "avg": total / frames, "p95": sorted[int(frames * 0.95)], "max": sorted[frames - 1],
		"proc": proc / frames, "phys": phys / frames, "draws": draws / frames, "prims": prims / frames, "gpu": gpu / frames,
	}
	print("PERF %-34s frame med %.2f avg %.2f ms (%.0f fps)  p95 %.2f  max %.2f | process %.2f ms  physics %.2f ms | draw calls %.0f  tris %.0fk  gpu %.2f ms" % [
		label, r.med, r.avg, 1000.0 / r.avg, r.p95, r.max, r.proc, r.phys, r.draws, r.prims / 1000.0, r.gpu])
	return r


func _scene_stats() -> void:
	var counts := {}
	for n in _all(get_tree().root):
		var k: String = n.get_class()
		if n is MeshInstance3D or n is Light3D or n is RigidBody3D or n is CollisionObject3D or n is GPUParticles3D or n is CPUParticles3D or n is Label3D:
			counts[k] = counts.get(k, 0) + 1
	print("PERF nodes=%d objects=%d meshes/lights: %s" % [
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT), counts])
	var shadows := 0
	for n in _all(get_tree().root):
		if n is Light3D and n.shadow_enabled and n.visible:
			shadows += 1
	print("PERF shadow-casting lights=%d" % shadows)


## Turn off one script's _process/_physics_process at a time and see how much faster
## the frame gets. Rough (noisy) but points at the big spenders.
func _blame(base: Dictionary) -> void:
	var groups := {}
	for n in _all(game):
		var s = n.get_script()
		if s == null:
			continue
		if not (n.is_processing() or n.is_physics_processing()):
			continue
		var key: String = (s as Script).resource_path.get_file()
		if not groups.has(key):
			groups[key] = []
		groups[key].append(n)
	var rows := []
	var ref := await _sample(BLAME_FRAMES, "reference")
	for key in groups:
		var nodes: Array = groups[key]
		var states := []
		for n in nodes:
			states.append([n.is_processing(), n.is_physics_processing()])
			n.set_process(false)
			n.set_physics_process(false)
		var r := await _sample(BLAME_FRAMES, "without %s x%d" % [key, nodes.size()])
		for i in nodes.size():
			if is_instance_valid(nodes[i]):
				nodes[i].set_process(states[i][0])
				nodes[i].set_physics_process(states[i][1])
		rows.append([ref.med - r.med, key, nodes.size()])
		ref = await _sample(BLAME_FRAMES, "reference")
	rows.sort_custom(func(a, b): return a[0] > b[0])
	print("PERF --- script cost (median frame ms saved when turned off) ---")
	for row in rows:
		print("PERF   %6.2f ms  %s x%d" % row)


## Saves a few fixed camera views (for before/after comparisons).
func _shots(prefix: String) -> void:
	var views := [["center", Vector3(0, 0.1, -4.0)], ["back", Vector3(-2.0, 0.1, -9.0)], ["door", Vector3(1.5, 0.1, 1.5)]]
	for v in views:
		game.player.global_position = v[1]
		for i in 40:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%s.png" % [prefix, v[0]])
		print("PERF shot %s_%s.png" % [prefix, v[0]])


var _phase := ""
var _spikes := []


## Plays through the moments that might stutter (a set, the mirror, ending the
## day, the posedown, the day flip) and lists every frame slower than 40 ms.
func _hitches() -> void:
	_watch()
	var player = game.player
	for st in ["bench", "squat"]:
		for n in get_tree().get_nodes_in_group("station_use_point"):
			if n.get_meta("station", "") == st:
				player.global_position = n.global_position + Vector3(0, 0.1, 0)
		_phase = "walk to " + st
		await _frames(10)
		_phase = "start set " + st
		await _key(KEY_E)
		await _frames(120)
		_phase = "after set " + st
		await _key(KEY_E)
		await _frames(120)
	var spot: Node3D = get_tree().get_first_node_in_group("pose_spot")
	if spot:
		player.global_position = spot.global_position + Vector3(0, 0.1, 0)
		_phase = "open mirror"
		await _frames(5)
		await _key(KEY_E)
		await _frames(120)
		_phase = "close mirror"
		if game.mirror and game.mirror.has_method("close"):
			game.mirror.close()
		await _frames(60)
	for d in 2:
		var day: int = game.sim.day
		_phase = "N: end day %d" % day
		await _key(KEY_N)
		var guard := 0
		while game.sim.day == day and guard < 1500:
			guard += 1
			if guard % 30 == 0:
				_phase = "posedown/sleep day %d" % day
				await _key(KEY_SPACE)
				await _key(KEY_ENTER)
			await get_tree().process_frame
		_phase = "new day %d" % game.sim.day
		await _frames(180)
	_phase = ""
	print("PERF --- frames slower than 40 ms: %d ---" % _spikes.size())
	for sp in _spikes:
		print("PERF   %7.1f ms  %s" % sp)


func _watch() -> void:
	var prev := Time.get_ticks_usec()
	while true:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - prev) / 1000.0
		prev = now
		if ms > 40.0 and _phase != "":
			_spikes.append([ms, _phase])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _key(k: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = pressed
		get_viewport().push_input(ev)
		await get_tree().process_frame


## Triangle and mesh count per kind of thing (by script, or by the node's group parent).
func _census() -> void:
	var by := {}
	var total_tris := 0
	var shadow_tris := 0
	for n in _all(get_tree().root):
		if not (n is MeshInstance3D) or n.mesh == null or not n.is_visible_in_tree():
			continue
		var tris := 0
		for si in n.mesh.get_surface_count():
			var a: Array = n.mesh.surface_get_arrays(si)
			var idx = a[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null and idx.size() > 0 else a[Mesh.ARRAY_VERTEX].size()) / 3
		var owner_name := _owner_label(n)
		var row: Array = by.get(owner_name, [0, 0, 0])
		row[0] += 1
		row[1] += tris
		var outl: bool = (n.material_override is BaseMaterial3D and n.material_override.next_pass != null)
		if outl:
			row[2] += 1
		by[owner_name] = row
		total_tris += tris
		if n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadow_tris += tris
	var keys := by.keys()
	keys.sort_custom(func(a, b): return by[a][1] > by[b][1])
	print("PERF --- census: %d visible tris, %d of them cast shadows ---" % [total_tris, shadow_tris])
	for k in keys.slice(0, 25):
		print("PERF   %-40s meshes %4d  tris %7d  outlined %d" % [k, by[k][0], by[k][1], by[k][2]])
	var prim := {}
	for n in _all(get_tree().root):
		if n is MeshInstance3D and n.mesh is PrimitiveMesh:
			var c: String = n.mesh.get_class()
			prim[c] = prim.get(c, 0) + 1
	print("PERF primitive meshes: %s" % prim)


func _owner_label(n: Node) -> String:
	var p := n
	while p != null and p != game:
		var s = p.get_script()
		if s != null and p != n:
			return (s as Script).resource_path.get_file()
		p = p.get_parent()
	# Level geometry: name by the group under the level ("Garage/FloorMats", "Equipment/SquatRack").
	var path := str(game.get_path_to(n)).split("/")
	return "/".join(path.slice(0, min(3, path.size() - 1)))


## Turn rendering features off one at a time (then back on) to see what the GPU pays for.
func _render_blame() -> void:
	var env: Environment = game.level.env
	var lights := []
	for n in _all(get_tree().root):
		if n is Light3D and n.shadow_enabled:
			lights.append(n)
	var outlined := []
	for n in _all(get_tree().root):
		if n is GeometryInstance3D:
			var m = n.material_override
			if m is BaseMaterial3D and m.next_pass != null:
				outlined.append(m)
	var mats := {}
	for m in outlined:
		mats[m] = m.next_pass
	var omni := lights.filter(func(l): return l is OmniLight3D)
	var suns := lights.filter(func(l): return l is DirectionalLight3D)
	var body_parts := []
	for n in _all(get_tree().root):
		if n is MeshInstance3D and n.get_parent() != null and _owner_label(n) == "cartoon_body.gd":
			body_parts.append(n)
	var tests := [
		["shadows off", func(on): for l in lights: l.shadow_enabled = on],
		["lamp (omni) shadow off", func(on): for l in omni: l.shadow_enabled = on],
		["sun shadow off", func(on): for l in suns: l.shadow_enabled = on],
		["bodies cast no shadow", func(on): for b in body_parts: b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF],
		["bodies hidden", func(on): for b in body_parts: b.visible = on],
		["ssao off", func(on): env.ssao_enabled = on],
		["glow off", func(on): env.glow_enabled = on],
		["fog off", func(on): env.fog_enabled = on],
		["msaa off", func(on): get_viewport().msaa_3d = Viewport.MSAA_2X if on else Viewport.MSAA_DISABLED],
		["level outlines off", func(on): for m in mats: m.next_pass = mats[m] if on else null],
	]
	await _sample(25, "render reference")
	for t in tests:
		t[1].call(false)
		await _sample(25, t[0])
		t[1].call(true)


func _all(n: Node) -> Array:
	var out := [n]
	for c in n.get_children():
		out.append_array(_all(c))
	return out
