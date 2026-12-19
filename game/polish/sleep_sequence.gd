class_name PolishSleepSequence
extends Control
## The "go to bed" moment: screen fades to night, Zzz, an overnight report card
## (what grew), then sunrise and a big DAY N while you wake up at the spawn point.
## Purely presentation: the sim has already flipped the day when this starts.

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const MUSCLE_NAMES := {
	"chest": "Chest", "shoulders": "Shoulders", "back": "Back", "arms": "Arms", "core": "Core",
	"glutes": "Glutes", "quads": "Quads", "hamstrings": "Hamstrings", "calves": "Calves",
}

var polish: GamePolish
var running := false
var _shade: ColorRect
var _content: VBoxContainer
var _report: Dictionary = {}
var _skip := false


func _init(p: GamePolish = null) -> void:
	polish = p
	name = "SleepSequence"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	_shade = ColorRect.new()
	_shade.color = Color(0.03, 0.03, 0.1, 0.0)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shade)
	_content = VBoxContainer.new()
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_theme_constant_override("separation", 10)
	add_child(_content)
	visible = false
	polish.sim().day_started.connect(func(_d, r): _report = r)
	UiBus.day_flipped.connect(play)
	# We show our own DAY N after the night card; the HUD's would land first.
	var h := polish.hud()
	if h and "big_day_banner" in h and DisplayServer.get_name() != "headless":
		h.big_day_banner = false


func _input(event: InputEvent) -> void:
	if not running:
		return
	var pad_ev := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) and event.is_pressed():
		_skip = true
	if event is InputEventKey or event is InputEventMouseButton or pad_ev:
		get_viewport().set_input_as_handled()


func play(day: int) -> void:
	# Headless runs (smoke test, robot playtest) skip the show: it only blocks input.
	if running or DisplayServer.get_name() == "headless":
		return
	running = true
	_skip = false
	visible = true
	var report := _report.duplicate(true)
	var pl := polish.player()
	if pl and "input_locked" in pl:
		pl.input_locked = true
	Audio.stop_music(1.2)
	# 1) Night falls.
	var dn := polish.day_night
	dn.forced_hour = maxf(dn.shown_hour, 22.0)
	var tw := create_tween()
	tw.tween_property(dn, "forced_hour", 26.0, 1.0)
	tw.parallel().tween_property(_shade, "color:a", 1.0, 1.0)
	await tw.finished
	polish.set_game_ui_visible(false)
	# 2) Zzz + overnight report.
	_clear()
	var z := UiTheme.title_label("z z Z", 90, Color("9ab0ff"))
	_content.add_child(z)
	_content.add_child(_report_card(day, report))
	var hint := Label.new()
	hint.text = "press any key"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(0.7, 0.7, 0.85))
	_content.add_child(hint)
	_content.modulate.a = 0.0
	create_tween().tween_property(_content, "modulate:a", 1.0, 0.4)
	_skip = false
	var t := 0.0
	var next_snore := 0.5
	while t < 5.0 and not (_skip and t > 0.6):
		await get_tree().process_frame
		t += get_process_delta_time()
		if t >= next_snore:
			next_snore += 2.0
			Audio.play(&"snore")
		z.pivot_offset = z.size * 0.5
		z.scale = Vector2.ONE * (1.0 + 0.06 * sin(t * 3.0))
	# 3) While it's dark: wake up at the spawn point, sun comes up.
	var fade := create_tween()
	fade.tween_property(_content, "modulate:a", 0.0, 0.3)
	await fade.finished
	_wake_player(pl)
	dn.forced_hour = -1.0
	dn.shown_hour = 5.0
	dn.follow_speed = 1.5
	_clear()
	var title := UiTheme.title_label("DAY %d" % day, 140, UiTheme.YELLOW)
	var sub := UiTheme.title_label("rise and grind", 34, UiTheme.CREAM)
	_content.add_child(title)
	_content.add_child(sub)
	_content.modulate.a = 1.0
	title.pivot_offset = Vector2(400, 80)
	_content.scale = Vector2.ONE
	polish.set_game_ui_visible(true)
	Audio.play_music(2.0)
	Audio.play(&"rep_complete")
	var up := create_tween()
	up.tween_property(_shade, "color:a", 0.0, 1.4).set_ease(Tween.EASE_IN)
	up.tween_interval(0.6)
	up.tween_property(_content, "modulate:a", 0.0, 0.5)
	await up.finished
	dn.follow_speed = 0.6
	if pl and "input_locked" in pl:
		pl.input_locked = false
	_clear()
	visible = false
	running = false


func _wake_player(pl: Node3D) -> void:
	if pl == null:
		return
	var level = polish.game.get("level")
	if level and level.has_method("get_player_spawns"):
		var spawns: Array = level.get_player_spawns()
		if spawns.size() > 0:
			var s: Node3D = spawns[0]
			if pl.get("is_ragdoll") and pl.has_method("recover"):
				pl.recover()
			pl.global_position = s.global_position + Vector3(0, 0.1, 0)
			pl.velocity = Vector3.ZERO
			if pl.has_method("set_camera_yaw"):
				pl.set_camera_yaw(s.global_rotation.y + PI)
	var grew := not _grown(_report).is_empty()
	if grew and pl.body:
		pl.body.play_pose("double_biceps")
		get_tree().create_timer(2.5).timeout.connect(func():
			if is_instance_valid(pl) and not polish.sim().is_set_active():
				pl.body.play_pose("relaxed"))
		get_tree().create_timer(1.2).timeout.connect(func():
			if is_instance_valid(pl):
				Audio.play(&"pose_flex")
				polish.juice.float_text("GAINS!", pl.global_position + Vector3(0, 2.6, 0), UiTheme.LIME, 1.6))


func _grown(report: Dictionary) -> Array:
	var out := []
	var g: Dictionary = report.get("growth", {})
	for k in g:
		if float(g[k]) > 0.002:
			out.append([k, float(g[k])])
	out.sort_custom(func(a, b): return a[1] > b[1])
	return out


func _report_card(day: int, report: Dictionary) -> Control:
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiTheme.box(Color(0.12, 0.08, 0.25, 0.95), UiTheme.INK, 5, 18, 8, 26))
	card.custom_minimum_size.x = 560
	center.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var head := UiTheme.title_label("NIGHT %d  ·  OVERNIGHT GAINS" % (day - 1), 30, UiTheme.YELLOW)
	v.add_child(head)
	var grown := _grown(report)
	if grown.is_empty():
		v.add_child(_line("Nothing grew tonight.", UiTheme.CREAM))
		v.add_child(_line("Train hard, eat protein, sleep.", Color(0.75, 0.75, 0.9)))
	for g in grown.slice(0, 6):
		var pips := clampi(ceili(g[1] / 0.004), 1, 5)
		v.add_child(_line("%s  %s" % [MUSCLE_NAMES.get(g[0], str(g[0]).capitalize()), "▲".repeat(pips)], UiTheme.LIME))
	var fat := float(report.get("fat_change_kg", 0.0))
	if absf(fat) >= 0.05:
		v.add_child(_line("Body fat %s%.1f kg" % ["+" if fat > 0 else "", fat], UiTheme.ORANGE if fat > 0 else UiTheme.CYAN))
	if report.get("passed_out", false):
		v.add_child(_line("You passed out on the gym floor. Bad sleep.", UiTheme.ORANGE))
	return center


func _line(text: String, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", color)
	return l


func _clear() -> void:
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
