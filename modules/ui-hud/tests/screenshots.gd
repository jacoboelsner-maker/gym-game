## Captures PNGs of each screen (needs a real display, e.g. xvfb-run).
## godot --path . res://modules/ui-hud/tests/screenshots.tscn -- /output/dir
extends Node

var out := "user://shots"


func snap(file: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out.path_join(file))
	print("saved ", file)


func wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	UiBus.local_name = "Jacob"
	var menu: Control = load("res://modules/ui-hud/ui/menus/main_menu.tscn").instantiate()
	add_child(menu)
	await wait(1.2)
	await snap("1_main_menu.png")
	menu._on_join()
	await wait(0.9)
	await snap("2_join.png")
	menu.queue_free()
	UiBus.is_host = true
	UiBus.lobby_code = "SWOLE7"
	var lobby: Control = load("res://modules/ui-hud/ui/lobby/lobby.tscn").instantiate()
	add_child(lobby)
	await wait(7.5)
	await snap("3_lobby.png")
	lobby.queue_free()
	var game: Node = load("res://modules/ui-hud/demo/game_demo.tscn").instantiate()
	add_child(game)
	await wait(3.0)
	game.get_node("FakeGame")._progress("bench")
	game.get_node("FakeGame")._progress("eat")
	await wait(1.5)
	await snap("4_hud.png")
	game.hud.find_child("DoneForDayButton", true, false).emit_signal("pressed")
	await wait(1.6)
	await snap("8_done_for_day.png")
	game.get_node("FakeGame").do_rep_and_pr()
	await wait(0.7)
	await snap("5_pr_popup.png")
	await wait(2.5)
	game.pause.open()
	await wait(0.8)
	await snap("6_pause.png")
	game.pause._open_settings()
	await wait(0.8)
	await snap("7_settings.png")
	get_tree().quit()
