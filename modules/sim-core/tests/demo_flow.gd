extends SceneTree
## Drives the demo scene: fake crew on, go to bed, wait for the day to flip.
## Run: godot --headless --path . -s res://modules/sim-core/tests/demo_flow.gd
var main: Node
var frame := 0
func _init() -> void:
	main = load("res://modules/sim-core/demo/main.tscn").instantiate()
	root.add_child(main)
func _process(_d: float) -> bool:
	frame += 1
	if frame == 3:
		main.sim.reset_new_character()
		main._toggle_crew()
		main.sim.pass_time(13.0)  # 8 PM
		main._go_to_bed()
	if frame > 3 and main.sim.day == 2:
		print("DEMO FLOW OK: day flipped after crew went to bed (frame %d)" % frame)
		print(main.log_label.get_parsed_text().right(400))
		quit(0)
	if frame > 3000:
		print("DEMO FLOW FAILED: no flip")
		quit(1)
	return false
