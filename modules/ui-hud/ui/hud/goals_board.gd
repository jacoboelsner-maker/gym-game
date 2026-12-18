## Cork-board of sticky-note goals. set_goals([{id, text, progress, target, done}]).
extends PanelContainer

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const UiFx = preload("res://modules/ui-hud/ui/theme/ui_fx.gd")

const NOTE_COLORS := [Color("fff27a"), Color("ffb3d1"), Color("b3f0ff"), Color("c8ffb0")]

var _list: VBoxContainer
var _done_ids := {}
var _notes := {}


func _ready() -> void:
	name = "GoalsBoard"
	custom_minimum_size.x = 330
	add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CORK, UiTheme.INK, 6, 14, 8, 12))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	var t := UiTheme.title_label("TODAY'S GOALS", 26, UiTheme.CREAM)
	v.add_child(t)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	v.add_child(_list)


func set_goals(goals: Array) -> void:
	var seen := {}
	var i := 0
	for g in goals:
		var id: String = str(g.get("id", g.get("text", str(i))))
		seen[id] = true
		var note: Control = _notes.get(id)
		if note == null:
			note = _make_note(i)
			_notes[id] = note
			_list.add_child(note)
			UiFx.pop_in.call_deferred(note, 0.05 * i)
		_fill_note(note, g)
		var done: bool = g.get("done", false) or (g.get("target", 0) > 0 and g.get("progress", 0) >= g.get("target", 0))
		if done and not _done_ids.has(id):
			_done_ids[id] = true
			_stamp(note)
		i += 1
	for id in _notes.keys():
		if not seen.has(id):
			_notes[id].queue_free()
			_notes.erase(id)
			_done_ids.erase(id)


func _make_note(i: int) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(NOTE_COLORS[i % NOTE_COLORS.size()], UiTheme.INK, 3, 4, 4, 8))
	p.rotation = deg_to_rad(randf_range(-2.0, 2.0))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	var check := _Check.new()
	check.name = "Check"
	check.custom_minimum_size = Vector2(28, 28)
	check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(check)
	var l := Label.new()
	l.name = "Text"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size.x = 180
	l.add_theme_color_override("font_color", UiTheme.INK)
	l.add_theme_constant_override("outline_size", 0)
	l.add_theme_font_size_override("font_size", 18)
	h.add_child(l)
	var prog := Label.new()
	prog.name = "Progress"
	prog.add_theme_color_override("font_color", UiTheme.INK)
	prog.add_theme_constant_override("outline_size", 0)
	prog.add_theme_font_size_override("font_size", 18)
	h.add_child(prog)
	return p


func _fill_note(note: Control, g: Dictionary) -> void:
	var h := note.get_child(0)
	var target: int = g.get("target", 0)
	var progress: int = g.get("progress", 0)
	var done: bool = g.get("done", false) or (target > 0 and progress >= target)
	h.get_node("Text").text = g.get("text", "???")
	h.get_node("Progress").text = ("%d/%d" % [mini(progress, target), target]) if target > 0 else ""
	h.get_node("Check").checked = done
	h.get_node("Check").queue_redraw()
	note.modulate = Color(1, 1, 1, 0.75) if done else Color.WHITE


func _stamp(note: Control) -> void:
	UiBus.ui_sound.emit("goal")
	var s := UiTheme.title_label("DONE!", 34, UiTheme.RED)
	s.add_theme_color_override("font_outline_color", UiTheme.CREAM)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	s.top_level = true
	add_child(s)
	await get_tree().process_frame
	if not is_instance_valid(note):
		s.queue_free()
		return
	s.global_position = note.global_position + note.size / 2 - s.size / 2
	s.pivot_offset = s.size / 2
	s.rotation = deg_to_rad(-14)
	s.scale = Vector2(3, 3)
	var tw := s.create_tween()
	tw.tween_property(s, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.2)
	tw.tween_property(s, "modulate:a", 0.0, 0.4)
	tw.tween_callback(s.queue_free)
	UiFx.shake(note, 8.0, 0.25)


class _Check extends Control:
	var checked := false
	func _draw() -> void:
		var r := Rect2(Vector2(2, 2), size - Vector2(4, 4))
		draw_rect(r, Color("fff6e0"))
		draw_rect(r, Color("1a1033"), false, 3)
		if checked:
			var pts := PackedVector2Array([Vector2(r.position.x + 4, r.get_center().y), Vector2(r.get_center().x - 1, r.end.y - 4), Vector2(r.end.x + 4, r.position.y - 4)])
			draw_polyline(pts, Color("ff3b3b"), 5, true)
