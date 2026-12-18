## One chunky stat bar: icon-letter badge, label, tweened fill, low-value panic wobble.
extends HBoxContainer

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")

var stat_id := ""
var color := Color.WHITE
var warn_below := -1.0   # fraction; e.g. 0.2 makes the bar shake when under 20%

var _bar: ProgressBar
var _value_label: Label
var _badge: Label
var _shown := 0.0
var _tween: Tween


func setup(id: String, label_text: String, c: Color, warn := -1.0) -> void:
	stat_id = id
	color = c
	warn_below = warn
	name = "Stat_" + id
	add_theme_constant_override("separation", 8)
	_badge = Label.new()
	_badge.text = label_text
	_badge.custom_minimum_size.x = 118
	_badge.add_theme_font_size_override("font_size", 18)
	_badge.add_theme_color_override("font_color", c.lightened(0.3))
	add_child(_badge)
	_bar = ProgressBar.new()
	_bar.name = "Bar"
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(170, 26)
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bar.max_value = 100
	_bar.add_theme_stylebox_override("fill", UiTheme.box(c, UiTheme.INK, 4, 10, 0, 0))
	add_child(_bar)
	_value_label = Label.new()
	_value_label.custom_minimum_size.x = 52
	_value_label.add_theme_font_size_override("font_size", 18)
	add_child(_value_label)


func set_value(v: float, max_v: float) -> void:
	_bar.max_value = maxf(max_v, 0.001)
	var gained := v > _bar.value + 0.5
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_bar, "value", v, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_value_label.text = str(roundi(v))
	if gained:
		_badge.pivot_offset = _badge.size / 2
		var t := create_tween()
		t.tween_property(_badge, "scale", Vector2(1.25, 1.25), 0.08)
		t.tween_property(_badge, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func get_value() -> float:
	return _bar.value


func _process(_delta: float) -> void:
	if warn_below < 0 or _bar == null:
		return
	var low := _bar.value / _bar.max_value < warn_below
	if low:
		var t := Time.get_ticks_msec() / 1000.0
		_bar.rotation = sin(t * 30.0) * 0.03 * Settings.get_value("screen_shake")
		_badge.add_theme_color_override("font_color", UiTheme.RED if int(t * 4) % 2 == 0 else UiTheme.CREAM)
	else:
		_bar.rotation = 0
		_badge.add_theme_color_override("font_color", color.lightened(0.3))
