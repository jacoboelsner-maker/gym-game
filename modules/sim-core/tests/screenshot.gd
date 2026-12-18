extends SceneTree
## Renders the demo after some auto-training and saves PNGs to user://.
## Run (needs a display): godot --path . -s res://modules/sim-core/tests/screenshot.gd

var main: Node
var frame := 0

func _init() -> void:
	main = load("res://modules/sim-core/demo/main.tscn").instantiate()
	root.add_child(main)

func _process(_d: float) -> bool:
	frame += 1
	if frame == 5:
		main.sim.reset_new_character()
		main._refresh()
		_shot("user://shot_day1.png")
	if frame == 8:
		var s: GymSim = main.sim
		s.set_diet_phase("dirty_bulk")
		for d in range(40):
			for lid in ["bench", "row", "squat", "ohp", "curl", "deadlift"]:
				for k in range(2):
					s.auto_set(lid, maxf(20.0, snappedf(s.base_1rm(lid) * 0.72, 2.5)), 10, 0.75)
			for k in range(5):
				s.eat("boiled_chicken", 3)
				s.eat("oats_pb", 2)
			s.set_done_for_day(true)  # the demo's GSDayFlow flips the day
		for k in range(4):
			s.auto_set("bench", 40.0, 5, 0.75)
		s.eat("chicken_bucket", 1)
		main._suggest_weight()
		main._start_set()
		main.game.press()
		for i in range(80):
			main.game.update(0.01)
		main.game.release()
		for i in range(60):
			main.game.update(0.01)
		main._refresh()
	if frame == 12:
		_shot("user://shot_day41.png")
		quit()
	return false

func _shot(p: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(p)
	print("saved ", ProjectSettings.globalize_path(p))
