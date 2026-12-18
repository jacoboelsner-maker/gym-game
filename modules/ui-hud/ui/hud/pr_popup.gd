## The big cartoon "PR!" flash. Call show_pr(); extra calls queue up.
extends Control

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const UiFx = preload("res://modules/ui-hud/ui/theme/ui_fx.gd")

const SHOUTS := ["LIGHT WEIGHT, BABY!", "YEAH BUDDY!", "ABSOLUTE UNIT!", "BEAST MODE!", "NEW YOU, WHO DIS?", "THE MIRROR IS SHAKING"]

var _queue: Array = []
var _busy := false
var _flash: ColorRect
var _holder: Control
var _burst: Control
var _pr_label: Label
var _lift_label: Label
var _weight_label: Label
var _who_label: Label
var _shout_label: Label

## For tests: how many popups have finished showing.
var shown_count := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)

	_holder = Control.new()
	_holder.name = "Holder"
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.size = Vector2(560, 400)
	_holder.pivot_offset = _holder.size / 2
	_holder.visible = false
	add_child(_holder)

	_burst = _Burst.new()
	_burst.size = _holder.size
	_holder.add_child(_burst)

	var v := VBoxContainer.new()
	v.size = _holder.size
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.add_child(v)
	_who_label = UiTheme.title_label("", 24, UiTheme.CREAM)
	_pr_label = UiTheme.title_label("PR!", 140, UiTheme.YELLOW)
	_pr_label.name = "PRLabel"
	_pr_label.add_theme_constant_override("outline_size", 30)
	_lift_label = UiTheme.title_label("", 36, UiTheme.CREAM)
	_weight_label = UiTheme.title_label("", 52, UiTheme.LIME)
	_shout_label = UiTheme.title_label("", 22, UiTheme.YELLOW)
	for l in [_who_label, _pr_label, _lift_label, _weight_label, _shout_label]:
		v.add_child(l)


func show_pr(player_name: String, lift: String, weight: float, unit := "LB") -> void:
	if not Settings.get_value("pr_popups"):
		return
	_queue.append([player_name, lift, weight, unit])
	if not _busy:
		_play_next()


func is_showing() -> bool:
	return _busy


func _play_next() -> void:
	if _queue.is_empty():
		_busy = false
		return
	_busy = true
	var item: Array = _queue.pop_front()
	var weight: float = item[2]
	_who_label.text = ("%s just hit a" % item[0]).to_upper()
	_lift_label.text = String(item[1]).to_upper()
	_weight_label.text = ("%s %s" % [str(weight) if fmod(weight, 1.0) != 0.0 else str(int(weight)), item[3]])
	_shout_label.text = SHOUTS.pick_random()
	_burst.hue_shift = randf()

	_holder.position = (size - _holder.size) / 2 + Vector2(0, -40)
	_holder.visible = true
	_holder.scale = Vector2(0.05, 0.05)
	_holder.rotation = deg_to_rad(-25)
	_holder.modulate.a = 1.0
	UiBus.ui_sound.emit("pr")

	if not Settings.get_value("reduce_flashing"):
		var f := create_tween()
		f.tween_property(_flash, "color:a", 0.55, 0.05)
		f.tween_property(_flash, "color:a", 0.0, 0.35)

	var tw := create_tween()
	tw.tween_property(_holder, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_holder, "rotation", deg_to_rad(-6), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Wobble while holding
	for i in 3:
		tw.tween_property(_holder, "rotation", deg_to_rad(5), 0.22).set_trans(Tween.TRANS_SINE)
		tw.tween_property(_holder, "rotation", deg_to_rad(-5), 0.22).set_trans(Tween.TRANS_SINE)
	# Zoom off
	tw.tween_property(_holder, "scale", Vector2(1.8, 1.8), 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_holder, "modulate:a", 0.0, 0.25)
	tw.tween_callback(func():
		_holder.visible = false
		shown_count += 1
		_play_next())
	_pr_label.pivot_offset = _pr_label.size / 2
	var pulse := create_tween().set_loops(6)
	pulse.tween_property(_pr_label, "scale", Vector2(1.1, 1.1), 0.11)
	pulse.tween_property(_pr_label, "scale", Vector2.ONE, 0.11)
	UiFx.shake.call_deferred(_holder, 12.0, 0.35)


## Spiky comic starburst behind the text.
class _Burst extends Control:
	var hue_shift := 0.0
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(_d: float) -> void:
		queue_redraw()
	func _star(c: Vector2, outer: Vector2, inner: Vector2, spikes: int, rot: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in spikes * 2:
			var a := rot + i * PI / spikes
			var r := outer if i % 2 == 0 else inner
			pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
		return pts
	func _draw() -> void:
		var c := size / 2
		var t := Time.get_ticks_msec() / 1000.0
		var base := Color.from_hsv(fmod(0.95 + hue_shift * 0.15, 1.0), 0.8, 1.0)
		var outer := _star(c, size * 0.52, size * 0.36, 16, t * 0.6)
		var mid := _star(c, size * 0.44, size * 0.31, 16, -t * 0.4)
		draw_colored_polygon(_star(c + Vector2(10, 12), size * 0.52, size * 0.36, 16, t * 0.6), Color("1a1033"))
		draw_colored_polygon(outer, base)
		outer.append(outer[0])
		draw_polyline(outer, Color("1a1033"), 7, true)
		draw_colored_polygon(mid, Color("7a3cff"))
		mid.append(mid[0])
		draw_polyline(mid, Color("1a1033"), 5, true)
