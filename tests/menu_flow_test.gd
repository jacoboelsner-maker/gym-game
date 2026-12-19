extends Node
## Menus with keyboard and controller: main menu arrow-key navigation, pause
## open/close, settings over pause, shop exit without a faceplant.
## Run: godot --headless --path . res://tests/menu_flow_test.tscn

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func key(k: int) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame


func pad(b: int) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.device = 0
		ev.button_index = b
		ev.pressed = down
		Input.parse_input_event(ev)
		await get_tree().process_frame
		await get_tree().process_frame


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ready() -> void:
	await get_tree().process_frame
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://menu_flow_save.json"
	game.shop_save_path = "user://menu_flow_shop.json"
	for p in [game.save_path, game.shop_save_path, "user://menu_flow_save_events.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().root.add_child(game)
	await frames(20)
	var polish: GamePolish = game.get_node("Polish")

	# ---- main menu: arrow keys move, Enter clicks the focused button
	var title := PolishTitleScreen.new(polish)
	polish.top_layer.add_child(title)
	polish.title = title
	await frames(5)
	var f := get_viewport().gui_get_focus_owner()
	check(f is Button and title.is_ancestor_of(f), "main menu starts with a button highlighted")
	await key(KEY_DOWN)
	var f2 := get_viewport().gui_get_focus_owner()
	check(f2 != f and f2 is Button and title.is_ancestor_of(f2), "Down arrow moves the highlight")
	# Down to SETTINGS and press Enter: opens settings instead of starting the game.
	while get_viewport().gui_get_focus_owner() and not (get_viewport().gui_get_focus_owner() as Button).text.begins_with("SETTINGS"):
		await key(KEY_DOWN)
	await key(KEY_ENTER)
	await frames(3)
	var scr = title.find_children("*", "GameSettingsScreen", true, false)
	check(scr.size() == 1, "Enter on SETTINGS opens settings (not the game)")
	await key(KEY_ESCAPE)
	await frames(3)
	check(title.find_children("*", "GameSettingsScreen", true, false).is_empty() and title.visible, "Esc closes settings, back on the main menu")
	title.queue_free()
	polish.title = null
	polish.set_game_ui_visible(true)
	game.player.input_locked = false
	await frames(5)

	# ---- pause with the controller Menu button, settings on top, Menu closes only settings
	await pad(JOY_BUTTON_START)
	check(polish.pause_menu.visible, "Menu button pauses")
	check(get_viewport().gui_get_focus_owner() != null, "pause menu has a highlighted button")
	polish.pause_menu._open_settings("video")
	await frames(3)
	await pad(JOY_BUTTON_START)
	check(polish.pause_menu.visible and polish.pause_menu.find_children("*", "GameSettingsScreen", true, false).is_empty(), "Menu inside settings closes settings only")
	await pad(JOY_BUTTON_B)
	check(not polish.pause_menu.visible and not get_tree().paused, "B closes the pause menu")

	# ---- shop: Y opens, B leaves without flopping over
	await pad(JOY_BUTTON_Y)
	check(game.shop_ui != null, "Y opens the shop")
	await pad(JOY_BUTTON_B)
	await frames(10)
	check(game.shop_ui == null, "B leaves the shop")
	check(not game.player.is_ragdoll, "leaving the shop with B doesn't faceplant")

	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)
