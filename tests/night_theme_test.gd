extends SceneTree
## Tonight's posedown theme (game/night_theme.gd), no scene needed.
## Run: godot --headless --path . -s res://tests/night_theme_test.gd

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		fails += 1


func _init() -> void:
	# Same day -> same theme (so co-op players agree without sending anything).
	check(NightTheme.for_day(5)["id"] == NightTheme.for_day(5)["id"], "theme is fixed per day")
	var seen := {}
	for d in range(1, 9):
		seen[NightTheme.for_day(d)["id"]] = true
	check(seen.size() == NightTheme.THEMES.size(), "first 8 days use all 8 themes (%d)" % seen.size())

	var path := "user://night_theme_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var t := NightTheme.new(path)
	# Find a leg night and do the goal.
	var d := 1
	while NightTheme.for_day(d)["id"] != "legs":
		d += 1
	t.reset(d)
	check(t.board_goal()["text"].begins_with("LEG NIGHT"), "board note names the theme")
	check(not t.on_set({"lift_id": "bench", "reps": 8}), "bench doesn't count on leg night")
	check(not t.on_set({"lift_id": "squat", "reps": 0}), "a failed set doesn't count")
	for i in 3:
		t.on_set({"lift_id": "squat", "reps": 6})
	check(t.done() and is_equal_approx(t.score(), 1.0), "3 squat sets finish leg night")
	check(not t.on_set({"lift_id": "squat", "reps": 6}), "no progress past the goal")
	# Quit and come back the same day: progress kept.
	var t2 := NightTheme.new(path)
	t2.load_for(d)
	check(t2.progress == 3, "progress survives a reload")
	# The day flips before the posedown: yesterday's score must still be there.
	t2.reset(d + 1)
	check(is_equal_approx(t2.score_for(d), 1.0), "posedown can read yesterday's score after the flip")
	check(t2.score_for(d + 1) == 0.0, "new day starts at 0")
	t2.reset(d + 3)
	check(not t2.last_scores.has(str(d)), "old scores get trimmed")

	# Other kinds.
	var k := NightTheme.new()
	k.day = 1
	k.theme = {id = "heavy", kind = "heavy", target = 2}
	check(not k.on_set({"lift_id": "bench", "reps": 8, "relative_intensity": 0.9}), "8 reps isn't heavy")
	check(k.on_set({"lift_id": "bench", "reps": 3, "relative_intensity": 0.85}), "3 reps at 85% is heavy")
	k.theme = {id = "pr", kind = "pr", target = 1}
	k.progress = 0
	check(k.on_set({"lift_id": "bench", "reps": 3, "prs": [{"kind": "weight", "value": 60.0}]}), "a weight PR counts on PR night")
	k.theme = {id = "chicken", kind = "meals", target = 4}
	k.progress = 0
	check(k.on_protein_meal() and not NightTheme.new().on_protein_meal(), "protein meals count only on chicken night")

	# The vote: a theme bonus raises the jacked score; reasons can mention the theme.
	var v := PosedownVote.new(42, d)
	v.theme_id = "legs"
	var stats := {"chest": 0.3, "quads": 0.3, "fat": 0.2}
	v.add_contestant("a", "A", true, stats, 0.0, 0.0, NightTheme.BONUS)
	v.add_contestant("b", "B", true, stats, 0.0, 0.0, 0.0)
	check(v.jacked(v.contestants[0]) > v.jacked(v.contestants[1]), "theme bonus raises the jacked score")
	check(PosedownVote.from_dict(v.to_dict()).theme_id == "legs", "theme id travels to co-op clients")

	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
