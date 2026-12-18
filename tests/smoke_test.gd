extends SceneTree
## Headless check that the main scene loads and runs a few frames.
## Run: godot --headless --path . -s res://tests/smoke_test.gd

func _initialize() -> void:
	var packed: PackedScene = load("res://game/main.tscn")
	if packed == null:
		push_error("FAIL: main scene did not load")
		quit(1)
		return
	var main := packed.instantiate()
	root.add_child(main)
	for i in 30:
		await process_frame
	var ok := main.get_node_or_null("Player") != null
	print("PASS: main scene runs" if ok else "FAIL: no Player node")
	quit(0 if ok else 1)
