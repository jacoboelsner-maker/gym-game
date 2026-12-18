extends SceneTree
## Run with: godot --headless --path . --script res://modules/mirror-posing/tests/run_tests.gd

const RhythmChart = preload("res://modules/mirror-posing/posing/rhythm_chart.gd")
const PoseScorer = preload("res://modules/mirror-posing/posing/pose_scorer.gd")
const PoseOffMatch = preload("res://modules/mirror-posing/posing/pose_off_match.gd")
const MirrorSolo = preload("res://modules/mirror-posing/posing/mirror_solo.gd")
const PoseOffScene = preload("res://modules/mirror-posing/posing/pose_off_scene.gd")

var _fails := 0
var _passes := 0


func check(cond: bool, what: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		printerr("FAIL: ", what)


func _initialize() -> void:
	test_chart()
	test_scorer()
	test_match()
	await test_scenes()
	print("%d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func test_chart() -> void:
	var a := RhythmChart.new()
	a.generate(42, 100.0, 16)
	var b := RhythmChart.new()
	b.generate(42, 100.0, 16)
	check(a.notes == b.notes, "same seed gives same chart")
	check(a.notes.size() >= 32, "at least one pose every 2 beats (%d)" % a.notes.size())
	var ok := true
	for i in range(1, a.notes.size()):
		if float(a.notes[i]["time"]) - float(a.notes[i - 1]["time"]) < a.beat_length() - 0.001:
			ok = false
		if a.notes[i]["lane"] == a.notes[i - 1]["lane"]:
			ok = false
	check(ok, "notes at least a beat apart and never the same pose twice in a row")


func test_scorer() -> void:
	var c := RhythmChart.new()
	c.generate(7, 100.0, 8)
	var s := PoseScorer.new(c)
	var n0: Dictionary = c.notes[0]
	var r := s.press(int(n0["lane"]), float(n0["time"]) + 0.02)
	check(r["judgement"] == "perfect", "on-beat press is perfect")
	var n1: Dictionary = c.notes[1]
	r = s.press(int(n1["lane"]), float(n1["time"]) - 0.12)
	check(r["judgement"] == "good", "slightly early press is good")
	check(s.combo == 2, "combo counts up")
	var n2: Dictionary = c.notes[2]
	r = s.press((int(n2["lane"]) + 1) % 4, float(n2["time"]))
	check(r["judgement"] == "wrong", "wrong pose is judged wrong")
	check(s.combo == 0, "wrong pose breaks combo")
	r = s.press(0, float(n2["time"]) + 0.4)
	check(r["judgement"] == "none", "free posing between beats costs nothing")
	var missed := s.update(float(c.notes[4]["time"]) + 0.5)
	check(missed.size() == 2, "two untouched notes are missed (%d)" % missed.size())
	check(s.counts["miss"] == 2, "miss count")
	check(s.score == 300 + 100, "score is 300 + 100 (%d)" % s.score)
	var s2 := PoseScorer.new(c, 1.5)
	s2.press(int(n0["lane"]), float(n0["time"]))
	check(s2.score == 450, "body multiplier scales points")


func test_match() -> void:
	var m := PoseOffMatch.new(1234)
	m.add_player("Human", false)
	m.add_player("Pro bot", true, 1.0)
	m.add_player("Bad bot", true, 0.0)
	m.add_player("Mid bot", true, 0.5)
	var t := 0.0
	var events := 0
	while not m.is_finished(t):
		t += 1.0 / 60.0
		events += m.update(t).size()
	check(events > 0, "match produced events")
	var res := m.results()
	check(res.size() == 4, "4 results")
	check(res[0]["score"] >= res[1]["score"], "results sorted by score")
	check(res[0]["title"] == "Mirror Champion", "winner gets champion title")
	check(m.scorer(0).score == 0, "idle human scores nothing")
	check(m.scorer(1).score > m.scorer(2).score, "skilled bot beats unskilled bot")
	# Determinism: replay with different frame steps gives identical scores
	var m2 := PoseOffMatch.new(1234)
	m2.add_player("Human", false)
	m2.add_player("Pro bot", true, 1.0)
	m2.add_player("Bad bot", true, 0.0)
	m2.add_player("Mid bot", true, 0.5)
	t = 0.0
	while not m2.is_finished(t):
		t += 1.0 / 23.0
		m2.update(t)
	var same := true
	for i in 4:
		if m.scorer(i).score != m2.scorer(i).score:
			same = false
	check(same, "same seed gives same scores at any frame rate")


func test_scenes() -> void:
	# Solo: play a whole routine with perfect presses.
	var solo := MirrorSolo.new()
	solo.seed_value = 99
	root.add_child(solo)
	await process_frame
	var dt := 1.0 / 60.0
	var next := 0
	while solo.state == "play":
		solo.step(dt)
		if next < solo.chart.notes.size() and solo.song_time >= float(solo.chart.notes[next]["time"]):
			solo.press(int(solo.chart.notes[next]["lane"]))
			next += 1
	check(solo.scorer.grade() == "S", "auto-played solo gets S (%s)" % solo.scorer.grade())
	check(solo.scorer.counts["miss"] == 0, "no misses in auto-play")
	await process_frame
	solo.queue_free()

	# Pose-off: one human who presses everything on beat, three bots.
	var off := PoseOffScene.new()
	root.add_child(off)
	await process_frame
	off.joined[0] = true
	for r in off.rigs:
		r.muscle = 0.5
		r.oil = 0.0
	off.start_match(555)
	next = 0
	while off.state == "play":
		off.step(dt)
		var notes: Array = off.match_.chart.notes
		if next < notes.size() and off.song_time >= float(notes[next]["time"]):
			off.press(0, int(notes[next]["lane"]))
			next += 1
	check(off.state == "results", "pose-off reached results")
	check(off.final_results[0]["index"] == 0, "perfect human wins the pose-off")
	for i in 30:
		off.step(dt)
		await process_frame
	off.queue_free()
	await process_frame
