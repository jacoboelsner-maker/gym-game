class_name GameSettingsScreen
extends Control
## The settings screen: VIDEO, AUDIO, GAMEPLAY, ACCESSIBILITY and the
## FLATBURRITO CUSTOM KEYBINDS page. Opened from the title screen, the pause
## menu and the co-op main menu. Emits `closed` when you back out.
##
##   * Values live in the Settings autoload (user://settings.cfg); volumes in the
##     Audio autoload. Both save when you leave this screen.
##   * Keybinds live in the Keybinds autoload (user://keybinds.cfg) and save on
##     every change.
##   * Works with mouse, keyboard and Xbox pad: D-pad / stick moves, A picks,
##     B or Esc goes back.

signal closed

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const KEYBINDS_TITLE := "FLATBURRITO CUSTOM KEYBINDS"   # inside joke, keep the name exactly
const TABS := [
	["video", "VIDEO"], ["audio", "AUDIO"], ["gameplay", "GAMEPLAY"],
	["access", "ACCESSIBILITY"], ["keybinds", KEYBINDS_TITLE],
]
const VOLUMES := [["Master", "Everything"], ["Music", "Music"], ["SFX", "Sound effects"], ["Voice", "Grunts and yells"]]
const LISTEN_GUARD := 0.18     # ignore the click / A press that started listening
const PAD_LISTEN_SEC := 6.0
## Actions you really can't play without. Warned about if left with no bind.
const MUST_HAVE := ["interact", "lift_push", "ui_pause", "move_forward", "move_back", "move_left", "move_right"]

var tab := "video"
var kb_kind := "kb"            # which device the keybinds page is editing: "kb" / "pad"

var _panel: PanelContainer
var _tabs: HBoxContainer
var _list: VBoxContainer
var _scroll: ScrollContainer
var _hint: Label
var _overlay: Control
var _overlay_text: Label
var _overlay_buttons: HBoxContainer
var _listen := {}              # {"action", "kind", "index", "t"} while waiting for a key
var _focus_key := ""           # rebuilds put the focus back on this node name


func _init(start_tab := "video") -> void:
	tab = start_tab
	name = "SettingsScreen"


func _ready() -> void:
	add_to_group(&"pad_menu")
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiTheme.get_theme()
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.02, 0.1, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(1560, 920)
	_panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.12, 0.08, 0.25, 0.98), UiTheme.INK, 6, 22, 10, 26))
	center.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_panel.add_child(v)
	v.add_child(UiTheme.title_label("SETTINGS", 56, UiTheme.YELLOW))
	_tabs = HBoxContainer.new()
	_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_tabs.add_theme_constant_override("separation", 10)
	v.add_child(_tabs)
	for t in TABS:
		var b := _button(t[1], UiTheme.PINK if t[0] == "keybinds" else UiTheme.CYAN, _show_tab.bind(t[0]), 22)
		b.name = "Tab_" + t[0]
		_tabs.add_child(b)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	v.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	_scroll.add_child(_list)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 20)
	v.add_child(foot)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_hint)
	var reset := _button("RESET THIS PAGE", UiTheme.ORANGE, _reset_page, 22)
	reset.name = "ResetPage"
	foot.add_child(reset)
	var back := _button("BACK", UiTheme.LIME, close, 22)
	back.name = "Back"
	foot.add_child(back)
	_build_overlay()
	Keybinds.binds_changed.connect(_on_binds_changed)
	_show_tab(tab)


# ------------------------------------------------------------------ tabs

func _show_tab(t: String) -> void:
	tab = t
	for b in _tabs.get_children():
		var on: bool = b.name == "Tab_" + t
		b.modulate = Color.WHITE if on else Color(1, 1, 1, 0.72)
	_rebuild()
	if _focus_key == "":
		var tb := _tabs.get_node_or_null("Tab_" + t)
		if tb and is_inside_tree():
			_focus_later(tb)


func _rebuild() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	match tab:
		"video":
			_build_video()
		"audio":
			_build_audio()
		"gameplay":
			_build_gameplay()
		"access":
			_build_access()
		"keybinds":
			_build_keybinds()
	_hint.text = "B / Esc goes back.  Changes save when you leave." if tab != "keybinds" else \
		"Click a bind to change it, ✕ removes it, + adds another (up to %d). Binds save right away." % Keybinds.MAX_BINDS
	if _focus_key != "":
		var n := _list.find_child(_focus_key, true, false)
		_focus_key = ""
		if n is Control:
			_focus_later(n)


func _build_video() -> void:
	_section("WINDOW")
	_choice("Window mode", "window_mode", [["windowed", "Windowed"], ["borderless", "Borderless fullscreen"], ["fullscreen", "Exclusive fullscreen"]])
	var res: Array = []
	for r in Settings.RESOLUTIONS:
		res.append([r, r.replace("x", " × ")])
	_choice("Window size", "resolution", res)
	_toggle("VSync (no tearing)", "vsync")
	_choice("FPS cap", "fps_cap", [[0, "No cap"], [30, "30"], [60, "60"], [90, "90"], [120, "120"], [144, "144"], [165, "165"], [240, "240"]])
	_section("QUALITY")
	_slider("Render scale (lower = faster)", "render_scale", 0.5, 1.0, 0.05, "%d%%", 100.0)
	_choice("Anti-aliasing", "msaa", [[0, "Off"], [2, "2x"], [4, "4x"], [8, "8x"]])
	_choice("Lighting effects", "effects", [["high", "High"], ["medium", "Medium (faster)"], ["low", "Low (fastest)"]])
	_toggle("Show FPS counter", "show_fps")
	_slider("UI size", "ui_scale", 0.75, 1.5, 0.05, "%d%%", 100.0)


func _build_audio() -> void:
	_section("VOLUME")
	for vol in VOLUMES:
		_volume(vol[0], vol[1])


func _build_gameplay() -> void:
	_section("LIFTING")
	_choice("Mash difficulty", "mash_difficulty", [["chill", "Chill (easier mashing)"], ["normal", "Normal"], ["hard", "Hard"], ["gigachad", "GIGACHAD"]])
	_section("CAMERA")
	_slider("Mouse sensitivity", "mouse_sensitivity", 0.2, 3.0, 0.1, "%.1fx")
	_slider("Controller look speed", "pad_look_sensitivity", 0.2, 3.0, 0.1, "%.1fx")
	_toggle("Invert Y (up looks down)", "invert_y")
	_slider("Screen shake", "screen_shake", 0.0, 1.5, 0.1, "%d%%", 100.0)
	_section("ON SCREEN")
	_toggle("Feed messages (what's happening, on the left)", "feed_messages")
	_toggle("PR! popups", "pr_popups")


func _build_access() -> void:
	_section("ACCESSIBILITY")
	_toggle("Reduce flashing", "reduce_flashing")
	_toggle("Colorblind-friendly button colours", "colorblind_prompts")
	_toggle("Hold to mash (no fast tapping needed)", "hold_to_mash")
	_slider("UI size", "ui_scale", 0.75, 1.5, 0.05, "%d%%", 100.0)
	_note("Colorblind mode swaps the Xbox A/B/X/Y colours for ones that stay apart with red-green colour blindness. The letters always show.")
	_note("Hold to mash: hold the push button and it taps for you at a steady pace. On curls and rows it alternates hands for you.")


func _reset_page() -> void:
	Audio.play(&"ui_click")
	match tab:
		"video":
			for k in ["window_mode", "resolution", "vsync", "fps_cap", "render_scale", "msaa", "effects", "show_fps", "ui_scale"]:
				Settings.set_value(k, Settings.DEFAULTS[k])
		"audio":
			for vol in VOLUMES:
				Audio.set_bus_volume(vol[0], 1.0 if vol[0] != "Music" else 0.8)
		"gameplay":
			for k in ["mash_difficulty", "mouse_sensitivity", "pad_look_sensitivity", "invert_y", "screen_shake", "feed_messages", "pr_popups"]:
				Settings.set_value(k, Settings.DEFAULTS[k])
		"access":
			for k in ["reduce_flashing", "colorblind_prompts", "hold_to_mash", "ui_scale"]:
				Settings.set_value(k, Settings.DEFAULTS[k])
		"keybinds":
			_confirm("Put EVERY bind back to default?\n(keyboard and controller)", [
				["YES, RESET ALL", UiTheme.ORANGE, func(): Keybinds.reset_all()],
				["NO", UiTheme.LIME, Callable()],
			])
			return
	_rebuild()


# ------------------------------------------------------------------ rows

func _section(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 28)
	l.add_theme_color_override("font_color", UiTheme.LIME)
	if _list.get_child_count() > 0:
		var gap := Control.new()
		gap.custom_minimum_size.y = 6
		_list.add_child(gap)
	_list.add_child(l)


func _note(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	_list.add_child(l)


func _row(label_text: String, key: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.name = "Row_" + key
	h.add_theme_constant_override("separation", 16)
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size.x = 620
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", UiTheme.CREAM)
	h.add_child(l)
	_list.add_child(h)
	return h


## ◀ value ▶. The middle button steps forward, the arrows step either way.
func _choice(label_text: String, key: String, options: Array) -> void:
	var h := _row(label_text, key)
	var idx := 0
	for i in options.size():
		if str(options[i][0]) == str(Settings.get_value(key)):
			idx = i
	var val := _button(str(options[idx][1]), UiTheme.CREAM, Callable(), 20)
	val.name = "Value"
	val.custom_minimum_size.x = 420
	var step := func(d: int):
		idx = posmod(idx + d, options.size())
		val.text = str(options[idx][1])
		Settings.set_value(key, options[idx][0])
	var left := _button("◀", UiTheme.CYAN, step.bind(-1), 20)
	left.name = "Left"
	var right := _button("▶", UiTheme.CYAN, step.bind(1), 20)
	right.name = "Right"
	val.pressed.connect(step.bind(1))
	for b in [left, val, right]:
		h.add_child(b)


func _toggle(label_text: String, key: String) -> void:
	var h := _row(label_text, key)
	var on := bool(Settings.get_value(key))
	var b := _button("ON" if on else "OFF", UiTheme.LIME if on else Color("9a90b0"), Callable(), 20)
	b.name = "Toggle"
	b.custom_minimum_size.x = 160
	b.pressed.connect(func():
		var now := not bool(Settings.get_value(key))
		Settings.set_value(key, now)
		b.text = "ON" if now else "OFF"
		_paint(b, UiTheme.LIME if now else Color("9a90b0")))
	h.add_child(b)


func _slider(label_text: String, key: String, lo: float, hi: float, step: float, fmt: String, show_mult := 1.0) -> void:
	var h := _row(label_text, key)
	var s := HSlider.new()
	s.name = "Slider"
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(Settings.get_value(key))
	s.custom_minimum_size = Vector2(460, 36)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	var val := Label.new()
	val.custom_minimum_size.x = 110
	val.add_theme_font_size_override("font_size", 22)
	val.text = fmt % (s.value * show_mult)
	h.add_child(val)
	s.value_changed.connect(func(x: float):
		val.text = fmt % (x * show_mult)
		Settings.set_value(key, x))


func _volume(bus: String, label_text: String) -> void:
	var h := _row(label_text, "vol_" + bus)
	var s := HSlider.new()
	s.name = "Slider"
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = Audio.get_bus_volume(bus)
	s.custom_minimum_size = Vector2(460, 36)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(s)
	var val := Label.new()
	val.custom_minimum_size.x = 110
	val.add_theme_font_size_override("font_size", 22)
	val.text = "%d%%" % roundi(s.value * 100)
	h.add_child(val)
	s.value_changed.connect(func(x: float):
		val.text = "%d%%" % roundi(x * 100)
		Audio.set_bus_volume(bus, x)
		if bus != "Music":
			Audio.play(&"ui_click"))


# ------------------------------------------------------------------ FlatBurrito Custom Keybinds

func _build_keybinds() -> void:
	var head := UiTheme.title_label(KEYBINDS_TITLE, 40, UiTheme.PINK)
	head.name = "KeybindsTitle"
	_list.add_child(head)
	var tag := Label.new()
	tag.text = "Every control, your way. Keyboard and controller are set up separately."
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size", 18)
	tag.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	_list.add_child(tag)
	var dev := HBoxContainer.new()
	dev.alignment = BoxContainer.ALIGNMENT_CENTER
	dev.add_theme_constant_override("separation", 14)
	_list.add_child(dev)
	for d in [["kb", "KEYBOARD + MOUSE"], ["pad", "XBOX CONTROLLER"]]:
		var b := _button(d[1], UiTheme.YELLOW, _set_kind.bind(d[0]), 22)
		b.name = "Device_" + d[0]
		b.custom_minimum_size.x = 360
		b.modulate = Color.WHITE if kb_kind == d[0] else Color(1, 1, 1, 0.5)
		dev.add_child(b)
	# Conflicts and missing must-have binds, up top so you can't miss them.
	var warn: Array = []
	for c in Keybinds.all_conflicts():
		if Keybinds.kind_of(c[2]) == kb_kind:
			warn.append("%s is on both \"%s\" and \"%s\"" % [Keybinds.code_name(c[2]), Keybinds.action_name(c[0]), Keybinds.action_name(c[1])])
	for a in MUST_HAVE:
		if Keybinds.get_binds(a, kb_kind).is_empty():
			warn.append("\"%s\" has nothing bound" % Keybinds.action_name(a))
	var banner := Label.new()
	banner.name = "ConflictBanner"
	banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 20)
	if warn.is_empty():
		banner.text = "No conflicts. Clean binds, clean gains."
		banner.add_theme_color_override("font_color", UiTheme.LIME)
	else:
		banner.text = "HEADS UP: " + ".   ".join(warn) + "."
		banner.add_theme_color_override("font_color", UiTheme.ORANGE)
	_list.add_child(banner)

	for cat in Keybinds.categories():
		_section(cat[0])
		for a in cat[1]:
			_bind_row(a)


func _bind_row(action: String) -> void:
	var h := _row(Keybinds.action_name(action), action)
	(h.get_child(0) as Label).custom_minimum_size.x = 480
	var list := Keybinds.get_binds(action, kb_kind)
	for i in list.size():
		var code: String = list[i]
		var clash := Keybinds.conflicts(action, code)
		var slot := HBoxContainer.new()
		slot.add_theme_constant_override("separation", 0)
		var b := _button(Keybinds.code_name(code), UiTheme.ORANGE if not clash.is_empty() else UiTheme.CREAM, _start_listen.bind(action, kb_kind, i), 20)
		b.name = "Bind_%s_%d" % [action, i]
		b.custom_minimum_size.x = 170
		if not clash.is_empty():
			b.tooltip_text = "Also used by: " + ", ".join(clash.map(func(x): return Keybinds.action_name(x)))
		slot.add_child(b)
		var x := _button("✕", Color("ff9aa8"), _remove.bind(action, i), 18)
		x.name = "Remove_%s_%d" % [action, i]
		x.tooltip_text = "Remove this bind"
		slot.add_child(x)
		h.add_child(slot)
	if list.size() < Keybinds.MAX_BINDS:
		var add := _button("+", UiTheme.LIME, _start_listen.bind(action, kb_kind, list.size()), 20)
		add.name = "Add_" + action
		add.tooltip_text = "Add another bind"
		h.add_child(add)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(spacer)
	var rs := _button("↺", UiTheme.CYAN, func():
		_focus_key = "Reset_" + action
		Keybinds.reset_action(action), 20)
	rs.name = "Reset_" + action
	rs.tooltip_text = "Back to default"
	rs.disabled = Keybinds.is_default(action)
	h.add_child(rs)


func _set_kind(k: String) -> void:
	kb_kind = k
	_focus_key = "Device_" + k
	_rebuild()


func _remove(action: String, index: int) -> void:
	Audio.play(&"ui_click")
	var left := Keybinds.get_binds(action, kb_kind).size() - 1
	_focus_key = ("Remove_%s_%d" % [action, mini(index, left - 1)]) if left > 0 else ("Add_" + action)
	Keybinds.remove_bind(action, kb_kind, index)


func _on_binds_changed() -> void:
	if tab == "keybinds" and _listen.is_empty():
		_rebuild()


func _start_listen(action: String, kind: String, index: int) -> void:
	Audio.play(&"ui_click")
	_listen = {"action": action, "kind": kind, "index": index, "t": 0.0}
	var what := "PRESS A KEY OR MOUSE BUTTON" if kind == "kb" else "PRESS A BUTTON, TRIGGER OR STICK DIRECTION"
	var cancel := "Esc cancels" if kind == "kb" else "any keyboard key cancels (or wait %d s)" % int(PAD_LISTEN_SEC)
	_show_overlay("%s\nfor  \"%s\"\n\n%s" % [what, Keybinds.action_name(action), cancel], [])


func _process(delta: float) -> void:
	if _listen.is_empty():
		return
	_listen.t += delta
	if _listen.kind == "pad" and _listen.t > PAD_LISTEN_SEC:
		_cancel_listen()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not _listen.is_empty():
		get_viewport().set_input_as_handled()
		_listen_input(event)
		return
	if _overlay.visible:
		if Keybinds.pressed(event, &"ui_cancel"):
			get_viewport().set_input_as_handled()
			_hide_overlay()
		return
	if Keybinds.pressed(event, &"ui_cancel") or Keybinds.pressed(event, &"ui_pause") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		close()
	elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		# LB / RB flip through the tabs, like every console game ever.
		get_viewport().set_input_as_handled()
		var ids := TABS.map(func(t): return t[0])
		var i := posmod(ids.find(tab) + (1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1), ids.size())
		_show_tab(ids[i])


func _listen_input(event: InputEvent) -> void:
	if _listen.t < LISTEN_GUARD or not event.is_pressed() or event.is_echo():
		return
	var kind: String = _listen.kind
	if event is InputEventKey and event.physical_keycode == KEY_ESCAPE and kind == "kb":
		_cancel_listen()
		return
	if kind == "pad" and event is InputEventKey:
		_cancel_listen()
		return
	var code := Keybinds.code_from_event(event)
	if code == "" or Keybinds.kind_of(code) != kind:
		return
	var action: String = _listen.action
	var index: int = _listen.index
	_listen = {}
	var clash := Keybinds.conflicts(action, code)
	if clash.is_empty():
		_apply_bind(action, index, code)
		return
	var names := ", ".join(clash.map(func(x): return "\"%s\"" % Keybinds.action_name(x)))
	_confirm("%s is already used by %s\n(on the same screen, so they'd fight)." % [Keybinds.code_name(code), names], [
		["MOVE IT HERE", UiTheme.LIME, func():
			Keybinds.steal(action, code, false)
			_apply_bind(action, index, code)],
		["USE FOR BOTH", UiTheme.ORANGE, func(): _apply_bind(action, index, code)],
		["CANCEL", Color("ff9aa8"), Callable()],
	])


func _apply_bind(action: String, index: int, code: String) -> void:
	_focus_key = "Bind_%s_%d" % [action, mini(index, Keybinds.MAX_BINDS - 1)]
	_hide_overlay()
	Audio.play(&"ui_click")
	Keybinds.set_bind(action, Keybinds.kind_of(code), index, code)
	if tab == "keybinds":
		_rebuild()


func _cancel_listen() -> void:
	var a: String = _listen.get("action", "")
	_listen = {}
	_hide_overlay()
	if a != "":
		_focus_key = "Add_" + a if _list.find_child("Add_" + a, true, false) else "Reset_" + a
		_rebuild()


# ------------------------------------------------------------------ overlay

func _build_overlay() -> void:
	_overlay = Control.new()
	_overlay.name = "Overlay"
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.visible = false
	add_child(_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)
	var c := CenterContainer.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(c)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(820, 0)
	card.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.PURPLE, UiTheme.INK, 6, 22, 10, 30))
	c.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 20)
	card.add_child(v)
	_overlay_text = Label.new()
	_overlay_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay_text.add_theme_font_size_override("font_size", 28)
	_overlay_text.add_theme_color_override("font_color", UiTheme.CREAM)
	v.add_child(_overlay_text)
	_overlay_buttons = HBoxContainer.new()
	_overlay_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_overlay_buttons.add_theme_constant_override("separation", 16)
	v.add_child(_overlay_buttons)


func _show_overlay(text: String, buttons: Array) -> void:
	_overlay_text.text = text
	for b in _overlay_buttons.get_children():
		b.queue_free()
	var first: Button = null
	for spec in buttons:
		var cb: Callable = spec[2]
		var b := _button(spec[0], spec[1], func():
			_hide_overlay()
			if cb.is_valid():
				cb.call(), 22)
		_overlay_buttons.add_child(b)
		if first == null:
			first = b
	_overlay_buttons.visible = not buttons.is_empty()
	_overlay.visible = true
	if first:
		_focus_later(first)
	else:
		get_viewport().gui_release_focus()


func _confirm(text: String, buttons: Array) -> void:
	_show_overlay(text, buttons)


func _hide_overlay() -> void:
	_overlay.visible = false


# ------------------------------------------------------------------ misc

func _focus_later(c: Control) -> void:
	(func():
		if is_instance_valid(c) and c.is_inside_tree() and c.is_visible_in_tree():
			c.grab_focus()).call_deferred()


func _button(text: String, color: Color, cb: Callable, font_size := 22) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(56, 50)
	b.add_theme_font_size_override("font_size", font_size)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(st, UiTheme.INK)
	_paint(b, color)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


func _paint(b: Button, color: Color) -> void:
	b.add_theme_stylebox_override("normal", UiTheme.box(color, UiTheme.INK, 4, 12, 4, 6))
	b.add_theme_stylebox_override("hover", UiTheme.box(color.lightened(0.25), UiTheme.INK, 4, 12, 4, 6))
	b.add_theme_stylebox_override("pressed", UiTheme.box(color.darkened(0.15), UiTheme.INK, 4, 12, 1, 6))
	b.add_theme_stylebox_override("focus", UiTheme.box(color.lightened(0.3), UiTheme.YELLOW, 5, 12, 4, 6))
	b.add_theme_stylebox_override("disabled", UiTheme.box(color.darkened(0.45), UiTheme.INK, 4, 12, 0, 6))


func close() -> void:
	if _listen.size() > 0:
		return
	Settings.save()
	Audio.save_settings()
	Audio.play(&"ui_click")
	closed.emit()
	queue_free()
