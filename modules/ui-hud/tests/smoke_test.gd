## Headless smoke test. Run:  godot --headless --path . res://modules/ui-hud/tests/smoke_test.tscn
## Loads every screen, pokes the main flows, exits 0 on pass / 1 on fail.
extends Node

var failures: Array[String] = []


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		failures.append(what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	await frames(2)
	print("== main menu")
	var menu: Control = load("res://modules/ui-hud/ui/menus/main_menu.tscn").instantiate()
	add_child(menu)
	await frames(5)
	check(menu.find_child("HostButton", true, false) != null, "host button exists")
	check(menu.find_child("JoinButton", true, false) != null, "join button exists")
	menu._on_settings()
	await frames(3)
	var settings := menu.find_child("BackButton", true, false)
	check(settings != null, "settings opens from main menu")
	var row := menu.find_child("Row_master_volume", true, false)
	check(row != null, "settings has master volume")
	if row:
		row.get_node("Slider").value = 0.5
		check(is_equal_approx(Settings.get_value("master_volume"), 0.5), "volume slider updates Settings")
	if settings:
		settings.emit_signal("pressed")
	await frames(2)
	menu._on_join()
	await frames(3)
	check(menu.find_child("JoinPopup", true, false) != null, "join popup opens")
	menu.queue_free()
	await frames(2)

	print("== lobby")
	UiBus.is_host = true
	UiBus.local_name = "Tester"
	UiBus.lobby_code = "SWOLE7"
	var lobby: Control = load("res://modules/ui-hud/ui/lobby/lobby.tscn").instantiate()
	lobby.use_fake_backend = false
	add_child(lobby)
	await frames(3)
	check(lobby.find_child("Seat4", true, false) != null, "lobby has 4 seats")
	check(lobby.find_child("StartButton", true, false).disabled, "start disabled until ready")
	lobby.set_players([
		{"name": "Tester", "ready": true, "is_host": true, "is_local": true},
		{"name": "Big Dave", "ready": true, "is_host": false},
	])
	await frames(2)
	check(not lobby.find_child("StartButton", true, false).disabled, "start enabled when all ready")
	var started := [false]
	UiBus.start_requested.connect(func(_d): started[0] = true, CONNECT_ONE_SHOT)
	lobby.find_child("ChaosSlider", true, false).value = 0.95
	check(UiBus.chaos > 0.9, "lobby chaos slider sets UiBus.chaos")
	lobby.queue_free()
	await frames(2)

	print("== HUD + pause")
	var game: Node = load("res://modules/ui-hud/demo/game_demo.tscn").instantiate()
	game.use_fake_game = false
	add_child(game)
	await frames(3)
	var hud: Control = game.hud
	UiBus.stat_changed.emit("strength", 55.0, 100.0)
	UiBus.money_changed.emit(500)
	UiBus.goals_changed.emit([{"id": "a", "text": "Bench 3 sets", "progress": 3, "target": 3}, {"id": "b", "text": "Eat", "progress": 0, "target": 1}])
	UiBus.chaos_changed.emit(0.1)
	UiBus.clock_changed.emit(2, 13, 5)
	UiBus.crew_changed.emit([{"name": "A", "color_index": 0, "pump": 0.5, "is_host": true}])
	UiBus.feed_message.emit("hello", Color.WHITE)
	UiBus.report_pr("Tester", "Deadlift", 315.0)
	await frames(3)
	check(hud.pr_popup.is_showing(), "PR popup is showing")
	await get_tree().create_timer(2.6).timeout
	check(hud.pr_popup.shown_count == 1, "PR popup finished")
	check(is_equal_approx(hud.find_child("Stat_strength", true, false).get_value(), 55.0), "strength bar tweened to 55")
	check(hud.find_child("Money", true, false).text == "$500", "money label shows $500")
	check(hud.find_child("ChaosSlider", true, false).value < 0.2, "HUD chaos follows host")
	check(hud.find_child("GoalsBoard", true, false) != null, "goals board exists")
	print("== done for the day")
	var asked := [false]
	UiBus.day_done_requested.connect(func(d): asked[0] = d, CONNECT_ONE_SHOT)
	hud.find_child("DoneForDayButton", true, false).emit_signal("pressed")
	check(asked[0] and hud.is_local_done(), "done button asks to end the day")
	UiBus.crew_changed.emit([
		{"name": "Tester", "color_index": 0, "is_local": true, "done_for_day": true},
		{"name": "Dave", "color_index": 1, "done_for_day": false},
	])
	await frames(2)
	check(hud.find_child("CrewStatus", true, false).text.begins_with("Waiting on 1"), "crew status shows who is still going")
	UiBus.day_flipped.emit(3)
	await frames(2)
	check(not hud.is_local_done(), "new day resets done button")
	check(hud.find_child("DayBanner", true, false) != null, "day banner shows")
	game.pause.open()
	await frames(2)
	check(game.pause.visible, "pause opens")
	game.pause.resume()
	check(not game.pause.visible, "pause closes")
	game.queue_free()
	await frames(2)

	print("")
	if failures.is_empty():
		print("ALL UI SMOKE TESTS PASSED")
		get_tree().quit(0)
	else:
		print("%d FAILED: %s" % [failures.size(), ", ".join(failures)])
		get_tree().quit(1)
