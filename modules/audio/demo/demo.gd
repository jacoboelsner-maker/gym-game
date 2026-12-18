extends Node3D
## Sound board for trying every audio event. Press F5 / Run in the Godot editor.
## Built in code so the scene file stays tiny and merge-friendly.

var _status: Label


func _ready() -> void:
	var cam := Camera3D.new()  # the 3D listener sits on the active camera
	cam.position = Vector3(0, 1.6, 0)
	add_child(cam)

	var root := MarginContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		root.add_theme_constant_override("margin_" + side, 24)
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(root)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	root.add_child(col)

	var title := Label.new()
	title.text = "Gym Game audio test board"
	title.add_theme_font_size_override("font_size", 28)
	col.add_child(title)

	_status = Label.new()
	_status.text = "Generating sounds..."
	col.add_child(_status)

	# One button per event.
	var grid := GridContainer.new()
	grid.columns = 6
	col.add_child(grid)
	var names: Array = Audio.events.keys()
	names.sort()
	for ev in names:
		var b := Button.new()
		b.text = str(ev).replace("_", " ")
		b.custom_minimum_size = Vector2(190, 40)
		b.pressed.connect(func() -> void: Audio.play(ev))
		grid.add_child(b)

	# 3D panning test.
	var row3d := HBoxContainer.new()
	col.add_child(row3d)
	for spot in [["Ragdoll far left", Vector3(-12, 0, -3)], ["Plate drop right", Vector3(8, 0, -2)], ["Cheer behind", Vector3(0, 0, 10)]]:
		var b := Button.new()
		b.text = spot[0]
		var ev: StringName = &"ragdoll_hit" if spot[0].begins_with("Ragdoll") else (&"plate_drop" if spot[0].begins_with("Plate") else &"crowd_cheer")
		var pos: Vector3 = spot[1]
		b.pressed.connect(func() -> void: Audio.play(ev, pos))
		row3d.add_child(b)
	var chaos := Button.new()
	chaos.text = "CHAOS (20 random sounds)"
	chaos.pressed.connect(_chaos)
	row3d.add_child(chaos)

	# Music controls.
	var music_row := HBoxContainer.new()
	col.add_child(music_row)
	var music_btn := Button.new()
	music_btn.text = "Music on/off"
	music_btn.pressed.connect(func() -> void:
		if Audio.is_music_playing():
			Audio.stop_music()
		else:
			Audio.play_music())
	music_row.add_child(music_btn)
	music_row.add_child(_label("Hype layer"))
	var hype := HSlider.new()
	hype.min_value = 0.0
	hype.max_value = 1.0
	hype.step = 0.01
	hype.custom_minimum_size = Vector2(240, 0)
	hype.value_changed.connect(func(v: float) -> void: Audio.set_music_intensity(v, 0.3))
	music_row.add_child(hype)

	# Mixer sliders (what a settings menu would show).
	var mixer := GridContainer.new()
	mixer.columns = 2
	col.add_child(mixer)
	for bus in ["Master"] + Audio.BUSES:
		mixer.add_child(_label(bus))
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.01
		s.value = Audio.get_bus_volume(bus)
		s.custom_minimum_size = Vector2(300, 0)
		s.value_changed.connect(func(v: float) -> void:
			Audio.set_bus_volume(bus, v)
			Audio.save_settings())
		mixer.add_child(s)

	Audio.music_ready.connect(func() -> void: _status.text = "Ready. Click a sound, or turn the music on.")
	if Audio.is_music_ready:
		_status.text = "Ready. Click a sound, or turn the music on."
	Audio.play_music()


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(110, 0)
	return l


func _chaos() -> void:
	var names: Array = Audio.events.keys()
	for i in 20:
		var pos := Vector3(randf_range(-10, 10), 0, randf_range(-10, 5))
		Audio.play(names[randi() % names.size()], pos)
		await get_tree().create_timer(randf_range(0.03, 0.15)).timeout
