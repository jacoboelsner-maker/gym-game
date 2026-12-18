extends SceneTree
## Saves screenshots of each screen. Needs a display (not --headless).
## godot --path . --script res://modules/mirror-posing/tests/screenshots.gd -- <out_dir>

const MirrorSolo = preload("res://modules/mirror-posing/posing/mirror_solo.gd")
const PoseOffScene = preload("res://modules/mirror-posing/posing/pose_off_scene.gd")


func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://"
	var menu: Node = load("res://modules/mirror-posing/demo/demo.tscn").instantiate()
	root.add_child(menu)
	for i in 50:
		await process_frame
	await _shot(out + "/menu.png")
	menu.queue_free()

	var solo := MirrorSolo.new()
	solo.seed_value = 5
	root.add_child(solo)
	await process_frame
	solo.set_process(false)
	var next := 0
	while solo.song_time < 14.0:
		solo.step(1.0 / 60.0)
		if next < solo.chart.notes.size() and solo.song_time >= float(solo.chart.notes[next]["time"]):
			if next % 7 != 3:
				solo.press(int(solo.chart.notes[next]["lane"]))
			next += 1
	for i in 6:
		await process_frame
	await _shot(out + "/solo.png")
	while solo.state == "play":
		solo.step(1.0 / 60.0)
		if next < solo.chart.notes.size() and solo.song_time >= float(solo.chart.notes[next]["time"]):
			solo.press(int(solo.chart.notes[next]["lane"]))
			next += 1
	for i in 40:
		await process_frame
	await _shot(out + "/solo_results.png")
	solo.queue_free()

	var off := PoseOffScene.new()
	root.add_child(off)
	await process_frame
	off.joined[0] = true
	off.joined[2] = true
	for i in 30:
		await process_frame
	await _shot(out + "/poseoff_lobby.png")
	off.start_match(77)
	off.set_process(false)
	next = 0
	while off.song_time < 16.0:
		off.step(1.0 / 60.0)
		var notes: Array = off.match_.chart.notes
		if next < notes.size() and off.song_time >= float(notes[next]["time"]):
			off.press(0, int(notes[next]["lane"]))
			off.press(2, (int(notes[next]["lane"]) + (1 if next % 3 == 0 else 0)) % 4)
			next += 1
	for i in 8:
		await process_frame
	await _shot(out + "/poseoff_play.png")
	while off.state == "play":
		off.step(1.0 / 60.0)
	for i in 40:
		await process_frame
	await _shot(out + "/poseoff_results.png")
	quit()


func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("saved ", path)
