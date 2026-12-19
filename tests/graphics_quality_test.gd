extends Node
## Checks the Lighting effects setting and the FPS counter.
## Run: godot --headless --path . res://tests/graphics_quality_test.tscn
var fails := 0

func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://gq_test_save.json"
	game.shop_save_path = "user://gq_test_shop.json"
	get_tree().root.add_child(game)
	for i in 10:
		await get_tree().process_frame
	var gq = game.get_node_or_null("GraphicsQuality")
	check(gq != null, "graphics quality node exists")
	var env: Environment = game.level.env
	var lamps: Array = game.level.find_children("*", "OmniLight3D", true, false).filter(func(l): return l.shadow_enabled)
	check(lamps.size() >= 1, "a lamp casts a shadow on High")
	var glow_high := env.glow_enabled
	Settings.set_value("effects", "low")
	check(not env.ssao_enabled and not env.glow_enabled and not env.fog_enabled, "Low turns off AO, glow and fog")
	check(lamps.all(func(l): return not l.shadow_enabled), "Low turns off the lamp shadow")
	Settings.set_value("effects", "medium")
	check(not env.ssao_enabled and env.glow_enabled == glow_high, "Medium: no AO, glow back")
	Settings.set_value("effects", "high")
	check(lamps.all(func(l): return l.shadow_enabled), "High: lamp shadow back")
	Settings.set_value("show_fps", true)
	for i in 40:
		await get_tree().process_frame
	check(gq._fps_label != null and gq._fps_label.text.contains("FPS"), "FPS counter shows")
	Settings.set_value("show_fps", false)
	check(not gq._fps_layer.visible, "FPS counter hides")
	print("graphics_quality_test: %d failed" % fails)
	get_tree().quit(fails)
