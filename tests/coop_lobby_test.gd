extends Node
## Menu path check: host from the main menu, a friend joins, both show up in
## the locker room, the host starts, and both end up in the gym together.
## Run with tests/coop_test.sh's friend:  see tests/coop_lobby_test.sh
## Optional: -- --shot=<png path> saves a picture of the lobby (needs a display).

var fails := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	# Stay alive across scene changes: hand "current scene" to a throwaway node.
	await get_tree().process_frame
	var dummy := Node.new()
	get_tree().root.add_child(dummy)
	get_tree().current_scene = dummy
	get_tree().change_scene_to_file("res://game/coop/start.tscn")
	await _frames(20)
	check(get_tree().current_scene != null and get_tree().current_scene.scene_file_path == UiBus.SCENES["main_menu"], "start scene opens the main menu")
	check(get_tree().current_scene.find_child("SoloButton", true, false) != null, "main menu has TRAIN SOLO")
	(get_tree().current_scene.find_child("NameEdit", true, false) as LineEdit).text = "Jacob"
	(get_tree().current_scene.find_child("HostButton", true, false) as Button).pressed.emit()
	await _frames(20)
	check(get_tree().current_scene.scene_file_path == UiBus.SCENES["lobby"], "HOST goes to the locker room")
	check(CoopNet.is_host(), "hosting")
	print("HOSTING")
	# Wait for the friend (other process) to join.
	var t := 0
	while CoopNet.get_players().size() < 2 and t < 600:
		await get_tree().process_frame
		t += 1
	await _frames(30)
	check(CoopNet.get_players().size() == 2, "friend joined")
	var lobby := get_tree().current_scene
	check(lobby.get("players").size() == 2, "lobby shows 2 seats filled (%d)" % lobby.get("players").size())
	(lobby.find_child("ReadyButton", true, false) as Button).button_pressed = true
	t = 0
	while not lobby.find_child("StartButton", true, false).disabled == false and t < 600:
		await get_tree().process_frame
		t += 1
	check(not lobby.find_child("StartButton", true, false).disabled, "start unlocks when both are ready")
	var shot := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.substr(7)
	if shot != "" and DisplayServer.get_name() != "headless":
		await _frames(30)
		get_tree().root.get_texture().get_image().save_png(shot)
	(lobby.find_child("StartButton", true, false) as Button).pressed.emit()
	await get_tree().create_timer(2.0).timeout
	check(get_tree().current_scene.scene_file_path == "res://game/gym_game.tscn", "host is in the gym")
	var glue := get_tree().current_scene.get_node_or_null("CoopGame")
	check(glue != null and glue.remotes.size() == 1, "host sees the friend in the gym")
	await _frames(120)
	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	CoopNet.leave()
	get_tree().quit(0 if fails == 0 else 1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
