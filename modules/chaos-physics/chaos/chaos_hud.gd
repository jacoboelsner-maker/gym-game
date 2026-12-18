## ChaosHUD — chaos slider, lift meter, relay timer, treadmill speed and a
## kill-feed of gags. Pure code, no theme needed. Drop it in any scene.
class_name ChaosHUD
extends CanvasLayer

@export var show_help: bool = true

var _slider: HSlider
var _chaos_label: Label
var _feed: VBoxContainer
var _lift_box: VBoxContainer
var _lift_progress: ProgressBar
var _lift_balance: ProgressBar
var _lift_label: Label
var _relay_label: Label


func _ready() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	var title := Label.new()
	title.text = "CHAOS"
	title.add_theme_font_size_override(&"font_size", 22)
	v.add_child(title)
	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = 1.0
	_slider.step = 0.01
	_slider.custom_minimum_size = Vector2(260, 24)
	_slider.value = Chaos.level
	_slider.focus_mode = Control.FOCUS_NONE
	_slider.value_changed.connect(func(x: float) -> void: Chaos.level = x)
	v.add_child(_slider)
	_chaos_label = Label.new()
	v.add_child(_chaos_label)
	Chaos.chaos_changed.connect(_on_chaos)
	_on_chaos(Chaos.level)
	if show_help:
		var help := Label.new()
		help.text = "WASD move  Space jump  Mouse look\nE grab/drop  LMB throw  R flop\nF at squat rack: hold F, A/D balance\nUp/Down near treadmill: speed\nG plate rain  -/= chaos  Backspace reset"
		help.add_theme_font_size_override(&"font_size", 13)
		v.add_child(help)
	_relay_label = Label.new()
	_relay_label.add_theme_font_size_override(&"font_size", 28)
	_relay_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_relay_label.offset_left = -200; _relay_label.offset_right = 200; _relay_label.offset_top = 16
	_relay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_relay_label)
	_feed = VBoxContainer.new()
	_feed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_feed.offset_left = -470; _feed.offset_right = -16; _feed.offset_top = 16
	add_child(_feed)
	Chaos.gag.connect(_on_gag)
	_lift_box = VBoxContainer.new()
	_lift_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_lift_box.offset_left = -200; _lift_box.offset_right = 200; _lift_box.offset_top = -150; _lift_box.offset_bottom = -30
	add_child(_lift_box)
	_lift_label = Label.new()
	_lift_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lift_box.add_child(_lift_label)
	_lift_balance = ProgressBar.new()
	_lift_balance.min_value = -1.0; _lift_balance.max_value = 1.0
	_lift_balance.show_percentage = false
	_lift_balance.custom_minimum_size = Vector2(400, 22)
	_lift_box.add_child(_lift_balance)
	_lift_progress = ProgressBar.new()
	_lift_progress.min_value = 0.0; _lift_progress.max_value = 1.0
	_lift_progress.show_percentage = false
	_lift_progress.custom_minimum_size = Vector2(400, 16)
	_lift_box.add_child(_lift_progress)
	_lift_box.visible = false


func _on_chaos(lvl: float) -> void:
	if not is_equal_approx(_slider.value, lvl):
		_slider.set_value_no_signal(lvl)
	var mood := "gym bro" if lvl < 0.25 else ("normal gym" if lvl < 0.5 else ("sketchy gym" if lvl < 0.8 else "FULL CHAOS"))
	_chaos_label.text = "%d%%  -  %s" % [int(lvl * 100), mood]


func _on_gag(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", 18)
	l.add_theme_color_override(&"font_outline_color", Color.BLACK)
	l.add_theme_constant_override(&"outline_size", 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feed.add_child(l)
	while _feed.get_child_count() > 7:
		_feed.get_child(0).free()
	var tw := l.create_tween()
	tw.tween_interval(5.0)
	tw.tween_property(l, "modulate:a", 0.0, 1.0)
	tw.tween_callback(l.queue_free)


func _process(_delta: float) -> void:
	var active: ChaosLiftStation = null
	for s in get_tree().get_nodes_in_group(&"chaos_lift_stations"):
		if s.lifter and s.lifter.is_local:
			active = s
	_lift_box.visible = active != null
	if active:
		_lift_balance.value = active.balance
		_lift_progress.value = active.progress
		_lift_label.text = "%d kg   rep %d / %d   (hold F, A/D to balance)" % [int(active.barbell.total_kg()), active.reps + 1, active.reps_needed]
		_lift_balance.modulate = Color.GREEN.lerp(Color.RED, absf(active.balance))
	var relay_text := ""
	for r in get_tree().get_nodes_in_group(&"chaos_relays"):
		if r.running:
			relay_text = "RELAY  leg %d/%d   %.1fs" % [r.leg + 1, r.legs, r.elapsed]
	_relay_label.text = relay_text
