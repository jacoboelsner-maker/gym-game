extends Node2D
## Demo menu for the mirror posing module.

const PoserRig = preload("res://modules/mirror-posing/posing/poser_rig.gd")
const PoseLibrary = preload("res://modules/mirror-posing/posing/pose_library.gd")
const MirrorSolo = preload("res://modules/mirror-posing/posing/mirror_solo.gd")
const PoseOffScene = preload("res://modules/mirror-posing/posing/pose_off_scene.gd")
const InputSetup = preload("res://modules/mirror-posing/posing/input_setup.gd")

var _menu: Node2D
var _game: Node = null
var _rig: PoserRig
var _t := 0.0
var _pose_i := 0


func _ready() -> void:
	InputSetup.ensure()
	_menu = Node2D.new()
	add_child(_menu)
	_rig = PoserRig.new()
	_rig.position = Vector2(640, 400)
	_rig.scale = Vector2(1.3, 1.3)
	_rig.muscle = 0.8
	_rig.oil = 1.0
	_menu.add_child(_rig)
	var box := VBoxContainer.new()
	box.position = Vector2(440, 600)
	box.custom_minimum_size = Vector2(400, 0)
	_menu.add_child(box)
	var solo := Button.new()
	solo.text = "Solo: Mirror Routine   [1]"
	solo.pressed.connect(start_solo)
	box.add_child(solo)
	var off := Button.new()
	off.text = "Pose-Off: up to 4 players   [2]"
	off.pressed.connect(start_pose_off)
	box.add_child(off)
	solo.grab_focus()


func _process(delta: float) -> void:
	_t += delta
	if _menu.visible and _t > 0.9:
		_t = 0.0
		_pose_i = (_pose_i + 1) % 4
		_rig.set_pose(PoseLibrary.lane_pose_id(_pose_i))
		_rig.punch(0.8)
		_rig.mood = 1.0
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if _game != null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_1:
				start_solo()
			KEY_2:
				start_pose_off()
			KEY_ESCAPE:
				get_tree().quit()


func start_solo() -> void:
	_open(MirrorSolo.new())


func start_pose_off() -> void:
	_open(PoseOffScene.new())


func _open(game: Node) -> void:
	_menu.visible = false
	_game = game
	add_child(game)
	game.finished.connect(_on_finished)


func _on_finished(_result) -> void:
	_game.queue_free()
	_game = null
	_menu.visible = true
	get_viewport().set_input_as_handled()


func _draw() -> void:
	if _game != null:
		return
	draw_rect(Rect2(0, 0, 1280, 720), Color("2b2d42"))
	var font := ThemeDB.fallback_font
	MirrorSolo._text(self, font, Vector2(640, 90), "MIRROR TIME", 72, Color("ffd166"), true)
	MirrorSolo._text(self, font, Vector2(640, 140), "posing minigame prototype", 22, Color.WHITE, true)
