## In-game HUD. Drop hud.tscn into any game scene (under a CanvasLayer is best).
## It listens to UiBus, so the sim just emits UiBus.stat_changed / pr_hit / etc.
## You can also call the methods directly: set_stat, show_pr, set_chaos, set_goals...
extends Control

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const UiFx = preload("res://modules/ui-hud/ui/theme/ui_fx.gd")
const StatBar = preload("res://modules/ui-hud/ui/hud/stat_bar.gd")
const PrPopup = preload("res://modules/ui-hud/ui/hud/pr_popup.gd")
const GoalsBoard = preload("res://modules/ui-hud/ui/hud/goals_board.gd")

## id, label, color, warn-below fraction. Guess at the stat list; the sim module owns the truth.
const STATS := [
	["strength", "STRENGTH", Color("ff3f8e"), -1.0],
	["energy", "ENERGY", Color("ffd23f"), 0.2],
	["hunger", "FUEL", Color("ff8a1f"), 0.2],
	["pump", "PUMP", Color("7cff4f"), -1.0],
]

var _stat_bars := {}
var _money_label: Label
var _clock_label: Label
var _name_label: Label
var _chaos_slider: HSlider
var _chaos_label: Label
var _chaos_panel: PanelContainer
var _goals: PanelContainer
var _feed: VBoxContainer
var _crew: VBoxContainer
var _prompt: Label
var _done_btn: Button
var _crew_status: Label
var _local_done := false
var pr_popup: Control
var _money := 0
var _money_shown := 0.0


func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_player_panel()
	_build_chaos()
	_build_goals()
	_build_feed()
	_build_crew()
	_build_prompt()
	pr_popup = PrPopup.new()
	pr_popup.name = "PRPopup"
	add_child(pr_popup)

	UiBus.stat_changed.connect(set_stat)
	UiBus.pr_hit.connect(show_pr)
	UiBus.chaos_changed.connect(set_chaos)
	UiBus.goals_changed.connect(set_goals)
	UiBus.money_changed.connect(set_money)
	UiBus.clock_changed.connect(set_clock)
	UiBus.crew_changed.connect(set_crew)
	UiBus.day_flipped.connect(show_new_day)
	UiBus.feed_message.connect(add_feed)
	for id in UiBus.stats:
		set_stat(id, UiBus.stats[id][0], UiBus.stats[id][1])
	set_chaos(UiBus.chaos)


# ---------------------------------------------------------------- public API
func set_stat(id: String, value: float, max_value: float = 100.0) -> void:
	if _stat_bars.has(id):
		_stat_bars[id].set_value(value, max_value)


func show_pr(player_name: String, lift: String, weight: float, unit := "LB") -> void:
	pr_popup.show_pr(player_name, lift, weight, unit)
	add_feed("%s hit a %s PR!" % [player_name, lift.to_lower()], UiTheme.YELLOW)


func set_chaos(v: float) -> void:
	_chaos_slider.set_value_no_signal(v)
	_update_chaos_label(v)


## Show or hide the CHAOS slider (the game hides it to keep the screen clean).
func set_chaos_visible(on: bool) -> void:
	if _chaos_panel:
		_chaos_panel.get_parent().visible = on


func set_goals(goals: Array) -> void:
	_goals.set_goals(goals)


func set_money(amount: int) -> void:
	var gained := amount > _money
	_money = amount
	var tw := create_tween()
	tw.tween_property(self, "_money_shown", float(amount), 0.6)
	if gained:
		_money_label.pivot_offset = _money_label.size / 2
		var t := create_tween()
		t.tween_property(_money_label, "scale", Vector2(1.3, 1.3), 0.08)
		t.tween_property(_money_label, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func set_clock(day: int, hour: int, minute: int) -> void:
	var h12 := hour % 12
	if h12 == 0:
		h12 = 12
	_clock_label.text = "DAY %d   %d:%02d %s" % [day, h12, minute, "AM" if hour < 12 else "PM"]


## players: Array of {name, color_index, pump (0..1), is_host, done_for_day, is_local}
## Co-op rule (Jacob): the day only flips once EVERY player is done for the day.
func set_crew(players: Array) -> void:
	for c in _crew.get_children():
		c.queue_free()
	var done_count := 0
	for p in players:
		var done: bool = p.get("done_for_day", false)
		if done:
			done_count += 1
		if p.get("is_local", false) and done != _local_done:
			_set_local_done(done, false)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(18, 18)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = UiTheme.PLAYER_COLORS[int(p.get("color_index", 0)) % 4]
		h.add_child(dot)
		var l := Label.new()
		l.text = p.get("name", "?") + ("  (host)" if p.get("is_host", false) else "")
		l.add_theme_font_size_override("font_size", 18)
		l.custom_minimum_size.x = 160
		if done:
			l.modulate = Color(1, 1, 1, 0.6)
		h.add_child(l)
		var tag := Label.new()
		tag.name = "Status"
		tag.text = "DONE" if done else "LIFTING"
		tag.custom_minimum_size.x = 80
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag.add_theme_font_size_override("font_size", 16)
		tag.add_theme_color_override("font_color", UiTheme.LIME if done else UiTheme.YELLOW)
		h.add_child(tag)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(60, 16)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = 1.0
		bar.value = p.get("pump", 0.0)
		h.add_child(bar)
		_crew.add_child(h)
	var left := players.size() - done_count
	if players.size() <= 1:
		_crew_status.text = ""
	elif left == 0:
		_crew_status.text = "Everyone's done. New day!"
	elif _local_done:
		_crew_status.text = "Waiting on %d %s..." % [left, "bro" if left == 1 else "bros"]
	else:
		_crew_status.text = "Crew done: %d/%d" % [done_count, players.size()]


func is_local_done() -> bool:
	return _local_done


## Off when something else (the polish sleep sequence) shows its own DAY N,
## so the banner doesn't pop up over the night fade before the zZz card.
var big_day_banner := true


## Big "DAY 2" banner when the day flips. Resets the done button.
func show_new_day(day: int) -> void:
	_set_local_done(false, false)
	if not big_day_banner:
		return
	var l := UiTheme.title_label("DAY %d" % day, 120, UiTheme.YELLOW)
	l.name = "DayBanner"
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	var sub := UiTheme.title_label("rise and grind", 30, UiTheme.CREAM)
	l.add_child(sub)
	await get_tree().process_frame
	l.position = (size - l.size) / 2 + Vector2(0, -60)
	sub.position = Vector2((l.size.x - sub.size.x) / 2, l.size.y - 10)
	l.pivot_offset = l.size / 2
	l.scale = Vector2(0.1, 0.1)
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.4)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)
	UiBus.ui_sound.emit("goal")


func _set_local_done(done: bool, notify: bool) -> void:
	_local_done = done
	_done_btn.text = "WAIT, ONE MORE SET" if done else "I'M DONE FOR TODAY"
	_done_btn.add_theme_stylebox_override("normal", UiTheme.box(Color("ff9aa8") if done else UiTheme.LIME, UiTheme.INK, 4, 12, 4, 6))
	_done_btn.add_theme_stylebox_override("hover", UiTheme.box((Color("ff9aa8") if done else UiTheme.LIME).lightened(0.25), UiTheme.INK, 4, 12, 4, 6))
	if notify:
		UiBus.day_done_requested.emit(done)


func add_feed(text: String, color: Color = UiTheme.CREAM) -> void:
	if not Settings.get_value("feed_messages"):
		return
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", color)
	_feed.add_child(l)
	l.modulate.a = 0
	var tw := l.create_tween()
	tw.tween_property(l, "modulate:a", 1.0, 0.15)
	tw.tween_interval(5.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)
	while _feed.get_child_count() > 5:
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()


## Context prompt at the bottom ("[E] BENCH PRESS"). Empty string hides it.
func set_prompt(text: String) -> void:
	_prompt.text = text
	_prompt.visible = text != ""


# ---------------------------------------------------------------- building
func _corner(preset: int, pos: Vector2) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_preset(preset)
	c.position = pos
	add_child(c)
	return c


func _build_player_panel() -> void:
	var p := PanelContainer.new()
	p.name = "PlayerPanel"
	p.position = Vector2(16, 16)
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.PURPLE, 0.92), UiTheme.INK, 5, 18, 6, 10))
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	v.add_child(top)
	_name_label = Label.new()
	_name_label.text = UiBus.local_name.to_upper()
	_name_label.add_theme_font_size_override("font_size", 24)
	_name_label.add_theme_color_override("font_color", UiTheme.YELLOW)
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_name_label)
	_money_label = Label.new()
	_money_label.name = "Money"
	_money_label.text = "$0"
	_money_label.add_theme_font_size_override("font_size", 24)
	_money_label.add_theme_color_override("font_color", UiTheme.LIME)
	top.add_child(_money_label)
	_clock_label = Label.new()
	_clock_label.text = "DAY 1   6:00 AM"
	_clock_label.add_theme_font_size_override("font_size", 16)
	v.add_child(_clock_label)
	for s in STATS:
		var bar := StatBar.new()
		v.add_child(bar)
		bar.setup(s[0], s[1], s[2], s[3])
		_stat_bars[s[0]] = bar


func _build_chaos() -> void:
	var holder := _corner(Control.PRESET_CENTER_TOP, Vector2(-190, 14))
	_chaos_panel = PanelContainer.new()
	_chaos_panel.name = "ChaosMeter"
	_chaos_panel.custom_minimum_size.x = 380
	_chaos_panel.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.INK, 0.85), UiTheme.CREAM, 4, 18, 0, 8))
	holder.add_child(_chaos_panel)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	_chaos_panel.add_child(h)
	var l := Label.new()
	l.text = "CHAOS"
	l.add_theme_font_size_override("font_size", 20)
	h.add_child(l)
	_chaos_slider = HSlider.new()
	_chaos_slider.name = "ChaosSlider"
	_chaos_slider.min_value = 0
	_chaos_slider.max_value = 1
	_chaos_slider.step = 0.01
	_chaos_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chaos_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_chaos_slider.editable = UiBus.is_host
	_chaos_slider.focus_mode = Control.FOCUS_NONE
	_chaos_slider.tooltip_text = "Host only: how much physics nonsense is allowed right now."
	_chaos_slider.value_changed.connect(func(v):
		_update_chaos_label(v)
		UiBus.chaos = v
		UiBus.chaos_requested.emit(v))
	h.add_child(_chaos_slider)
	_chaos_label = Label.new()
	_chaos_label.custom_minimum_size.x = 120
	_chaos_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chaos_label.add_theme_font_size_override("font_size", 20)
	h.add_child(_chaos_label)


func _update_chaos_label(v: float) -> void:
	var before := _chaos_label.text
	_chaos_label.text = UiBus.chaos_label(v)
	_chaos_label.add_theme_color_override("font_color", UiBus.chaos_color(v))
	var fill := UiTheme.box(UiBus.chaos_color(v), UiTheme.INK, 4, 10, 0, 0)
	fill.content_margin_top = 8
	fill.content_margin_bottom = 8
	_chaos_slider.add_theme_stylebox_override("grabber_area", fill)
	_chaos_slider.add_theme_stylebox_override("grabber_area_highlight", fill)
	if before != "" and before != _chaos_label.text and is_inside_tree():
		_chaos_label.pivot_offset = _chaos_label.size / 2
		var t := create_tween()
		t.tween_property(_chaos_label, "scale", Vector2(1.4, 1.4), 0.06)
		t.tween_property(_chaos_label, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _build_goals() -> void:
	var holder := _corner(Control.PRESET_TOP_RIGHT, Vector2(-350, 16))
	_goals = GoalsBoard.new()
	holder.add_child(_goals)


func _build_feed() -> void:
	var holder := _corner(Control.PRESET_BOTTOM_LEFT, Vector2(18, -200))
	_feed = VBoxContainer.new()
	_feed.name = "Feed"
	_feed.alignment = BoxContainer.ALIGNMENT_END
	_feed.custom_minimum_size = Vector2(520, 180)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_feed)


func _build_crew() -> void:
	var holder := _corner(Control.PRESET_BOTTOM_RIGHT, Vector2(-400, -262))
	var p := PanelContainer.new()
	p.name = "Crew"
	p.custom_minimum_size.x = 380
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.INK, 0.8), UiTheme.CREAM, 3, 14, 0, 8))
	holder.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	var t := Label.new()
	t.text = "THE CREW"
	t.add_theme_font_size_override("font_size", 18)
	t.add_theme_color_override("font_color", UiTheme.CYAN)
	v.add_child(t)
	_crew = VBoxContainer.new()
	v.add_child(_crew)
	_crew_status = Label.new()
	_crew_status.name = "CrewStatus"
	_crew_status.add_theme_font_size_override("font_size", 16)
	_crew_status.add_theme_color_override("font_color", UiTheme.CYAN)
	v.add_child(_crew_status)
	_done_btn = Button.new()
	_done_btn.name = "DoneForDayButton"
	_done_btn.focus_mode = Control.FOCUS_NONE
	_done_btn.add_theme_font_size_override("font_size", 18)
	_done_btn.tooltip_text = "The day only ends when the whole crew is done. Hotkey: N"
	_done_btn.pressed.connect(func(): _set_local_done(not _local_done, true))
	UiFx.juice_button(_done_btn)
	v.add_child(_done_btn)
	_set_local_done(false, false)


func _build_prompt() -> void:
	var holder := _corner(Control.PRESET_CENTER_BOTTOM, Vector2(-200, -90))
	_prompt = UiTheme.title_label("", 30, UiTheme.CREAM)
	_prompt.name = "Prompt"
	_prompt.custom_minimum_size.x = 400
	_prompt.visible = false
	holder.add_child(_prompt)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"end_day") if InputMap.has_action(&"end_day") else (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_N):
		_set_local_done(not _local_done, true)


func _process(_delta: float) -> void:
	_money_label.text = "$%d" % roundi(_money_shown)
