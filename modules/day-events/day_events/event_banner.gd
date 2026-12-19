class_name DayEventBanner
extends Control
## Cartoon "something happened" card that drops in at the top of the screen.
## show_event(title, text). Extra calls queue up.

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const UiFx = preload("res://modules/ui-hud/ui/theme/ui_fx.gd")
const HOLD_SEC := 6.0

var _queue: Array = []
var _busy := false
var _card: PanelContainer
var _title: Label
var _text: Label
var shown_count := 0  # for tests


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.YELLOW, UiTheme.INK, 5, 16, 8, 16))
	_card.custom_minimum_size = Vector2(560, 0)
	add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_card.add_child(v)
	_title = UiTheme.title_label("EVENT", 34, UiTheme.PINK)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_title)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.custom_minimum_size.x = 520
	_text.add_theme_color_override("font_color", UiTheme.INK)
	_text.add_theme_constant_override("outline_size", 0)
	_text.add_theme_font_size_override("font_size", 20)
	v.add_child(_text)
	_card.visible = false


func show_event(title: String, text: String) -> void:
	_queue.append([title, text])
	if not _busy:
		_next()


func _next() -> void:
	if _queue.is_empty():
		_busy = false
		return
	_busy = true
	var item: Array = _queue.pop_front()
	_title.text = item[0]
	_text.text = item[1]
	_card.visible = true
	_card.reset_size()
	await get_tree().process_frame
	if not is_inside_tree():
		return
	var w := get_viewport_rect().size.x
	# Below the first-day tips box at the top, so the two never pile up.
	var end_y := maxf(170.0, get_viewport_rect().size.y * 0.24)
	_card.position = Vector2((w - _card.size.x) / 2.0, -_card.size.y - 20.0)
	_card.rotation = deg_to_rad(-2.0)
	_card.pivot_offset = _card.size / 2.0
	var tw := create_tween()
	tw.tween_property(_card, "position:y", end_y, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): UiFx.shake(_card, 6.0, 0.25))
	tw.tween_interval(HOLD_SEC)
	tw.tween_property(_card, "position:y", -_card.size.y - 20.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		_card.visible = false
		shown_count += 1
		_next())
