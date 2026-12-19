class_name GraphicsQuality
extends Node
## Two video settings that help slower PCs:
##  - "effects" (high / medium / low): how much fancy lighting the gym uses.
##      high   = everything (ambient occlusion, glow, fog, lamp shadow, soft sun shadow)
##      medium = no ambient occlusion (the soft dark corners); the rest stays
##      low    = also no glow, no fog, no lamp shadow, simpler sun shadow
##  - "show_fps": a small frames-per-second counter in the top-right corner.
## Added by gym_game._ready; reads the level's Environment and lights, changes no rules.

var game: Node
var _defaults := {}
var _fps_layer: CanvasLayer
var _fps_label: Label
var _fps_t := 0.0


func _init(g: Node = null) -> void:
	game = g
	name = "GraphicsQuality"


func _ready() -> void:
	# Wait one frame so the polish layer has finished tweaking the lights first.
	await get_tree().process_frame
	_remember_defaults()
	apply_effects(str(Settings.get_value("effects")))
	_set_fps_visible(bool(Settings.get_value("show_fps")))
	Settings.changed.connect(_on_setting)


func _on_setting(key: String, value) -> void:
	if key == "effects":
		apply_effects(str(value))
	elif key == "show_fps":
		_set_fps_visible(bool(value))


func _level():
	return game.get("level") if game else null


func _remember_defaults() -> void:
	var level = _level()
	if level == null or not ("env" in level):
		return
	var env: Environment = level.env
	_defaults = {"ssao": env.ssao_enabled, "glow": env.glow_enabled, "fog": env.fog_enabled, "lamps": [],
		"sun_mode": level.sun.directional_shadow_mode if level.sun else 0}
	for l in level.find_children("*", "OmniLight3D", true, false):
		if l.shadow_enabled:
			_defaults["lamps"].append(l)


func apply_effects(level_name: String) -> void:
	var level = _level()
	if level == null or _defaults.is_empty():
		return
	var env: Environment = level.env
	var high := level_name == "high"
	var low := level_name == "low"
	env.ssao_enabled = _defaults["ssao"] and high
	env.glow_enabled = _defaults["glow"] and not low
	env.fog_enabled = _defaults["fog"] and not low
	for l in _defaults["lamps"]:
		if is_instance_valid(l):
			l.shadow_enabled = not low
	if level.sun:
		level.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if low else _defaults["sun_mode"]


func _set_fps_visible(on: bool) -> void:
	if on and _fps_layer == null:
		_fps_layer = CanvasLayer.new()
		_fps_layer.layer = 120
		add_child(_fps_layer)
		_fps_label = Label.new()
		_fps_label.add_theme_font_size_override("font_size", 22)
		_fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_fps_label.add_theme_constant_override("outline_size", 6)
		_fps_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_fps_label.offset_left = -260
		_fps_label.offset_right = -12
		_fps_label.offset_top = 4
		_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fps_layer.add_child(_fps_label)
	if _fps_layer:
		_fps_layer.visible = on
	set_process(on)


func _process(delta: float) -> void:
	_fps_t -= delta
	if _fps_t > 0.0 or _fps_label == null:
		return
	_fps_t = 0.5
	var fps := Engine.get_frames_per_second()
	_fps_label.text = "%d FPS\n%d draw calls" % [fps, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)]
	_fps_label.modulate = Color("7cff4f") if fps >= 55 else (Color("ffd23f") if fps >= 30 else Color("ff5a5a"))
