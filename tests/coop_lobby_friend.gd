extends Node
## The friend half of tests/coop_lobby_test.sh: joins from the menu by typing LOCAL.

func _ready() -> void:
	# Stay alive across scene changes: hand "current scene" to a throwaway node.
	await get_tree().process_frame
	var dummy := Node.new()
	get_tree().root.add_child(dummy)
	get_tree().current_scene = dummy
	get_tree().change_scene_to_file("res://game/coop/start.tscn")
	for i in 20: await get_tree().process_frame
	(get_tree().current_scene.find_child("NameEdit", true, false) as LineEdit).text = "Friend"
	(get_tree().current_scene.find_child("JoinButton", true, false) as Button).pressed.emit()
	for i in 5: await get_tree().process_frame
	var code := get_tree().current_scene.find_child("CodeEdit", true, false) as LineEdit
	code.text = "LOCAL"
	code.text_submitted.emit("LOCAL")
	for i in 60: await get_tree().process_frame
	var lobby := get_tree().current_scene
	print(("PASS" if lobby.scene_file_path == UiBus.SCENES["lobby"] and lobby.get("players").size() == 2 else "FAIL") + "  friend sees 2 seats in the locker room")
	(lobby.find_child("ReadyButton", true, false) as Button).button_pressed = true
	var t := 0
	while (get_tree().current_scene == null or get_tree().current_scene.scene_file_path != "res://game/gym_game.tscn") and t < 900:
		await get_tree().process_frame
		t += 1
	await get_tree().create_timer(2.0).timeout
	var glue := get_tree().current_scene.get_node_or_null("CoopGame")
	print(("PASS" if glue != null and glue.remotes.size() == 1 else "FAIL") + "  friend followed the host into the gym and sees them")
	await get_tree().create_timer(4.0).timeout
	CoopNet.leave()
	get_tree().quit()
