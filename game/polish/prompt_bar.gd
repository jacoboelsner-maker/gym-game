class_name PolishPromptBar
extends Control
## Turns the HUD's plain "[E] BENCH PRESS  [UP/DOWN] weight" text into key-cap
## chips at the bottom of the screen, adds hints for carrying props and lifting,
## and owns the F1 controls card.

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")

## The F1 card. Tokens are default key names, turned into the player's real binds
## (FlatBurrito Custom Keybinds) by Keybinds.token_label. "walk"/"lift" = which screen.
const CONTROLS := [
	["WASD", "walk", "walk"], ["SHIFT", "", "run"], ["SPACE", "walk", "jump"],
	["MOUSE", "", "look (click to grab)"],
	["E", "walk", "use station / fridge / mirror, pick up"], ["LMB", "walk", "throw what you hold"],
	["UP/DOWN", "walk", "change weight"], ["SPACE", "lift", "in a set: MASH to push, HOLD to lower"],
	["Q", "lift", "curls and rows: alternate left / right"], ["R", "lift", "rack the bar"],
	["R", "walk", "flop over"], ["B", "walk", "shop (1 hour)"],
	["N", "walk", "done for today (sleep)"], ["F2", "", "swap character"],
	["ESC", "walk", "pause (settings and keybinds live here)"],
]
const PAD_ONLY := {"MOUSE": "R-STICK", "SHIFT": "L3"}

var polish: GamePolish
var bar: HBoxContainer
var help: PanelContainer
var help_hint: Control
var _shown := "~"
var _help_pad := false


func _init(p: GamePolish = null) -> void:
	polish = p
	name = "PromptBar"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.get_theme()
	bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation", 22)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	add_child(bar)
	_build_help()
	help_hint = _chip_row(Keybinds.label("controls_card"), "controls", 18)
	help_hint.position = Vector2(24, 270)
	help_hint.modulate.a = 0.85
	add_child(help_hint)
	Keybinds.binds_changed.connect(_rebuild_for_device)


## The controls card. While it's open, the first-day tips (same F1 key) step aside.
func show_help(on: bool) -> void:
	help.visible = on
	var tut = polish.game.get("tutorial")
	if tut and tut.active:
		tut.visible = not on


func _unhandled_input(event: InputEvent) -> void:
	if Keybinds.pressed(event, &"controls_card"):
		show_help(not help.visible)
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var hud := polish.hud()
	var text := ""
	if hud and "_prompt" in hud and hud._prompt:
		text = hud._prompt.text
		hud._prompt.visible = false
	var pl := polish.player()
	var sim := polish.sim()
	if polish.is_busy():
		text = ""
	elif sim and sim.is_set_active():
		var alt: bool = TapLift.style_for(str(polish.game.get("_set_lift"))) == TapLift.Style.ALTERNATE
		text = "[Q] [E] left, right    [SPACE] hold to lower    [R] finish set" if alt else "[SPACE] mash it up, then hold to lower    [R] finish set"
		if TapLift.hold_to_mash:
			text = "[SPACE] HOLD to push it up, keep holding to lower    [R] finish set"
		if polish.game.get("_rep_ready"):
			text = "[SPACE] another rep    [R] finish set"
		elif polish.game.get("_howto"):
			text = "[SPACE] got it    [R] finish set"
		text = Keybinds.translate(text, "lift")
	elif pl and pl.get("held") != null:
		text = "[LMB] THROW    [E] DROP"
	elif text == "" and pl and pl.has_method("_nearest_prop") and not pl.get("is_ragdoll") and pl._nearest_prop(1.7) != null:
		text = "[E] PICK UP"
	visible = not (polish.title and polish.title.visible)
	help_hint.visible = polish.game.get("mirror") == null   # it sat on the flex-off's pose list
	if not (sim and sim.is_set_active()):
		text = Pad.translate(text)
	if Pad.using_pad != _help_pad:
		_rebuild_for_device()
	if text != _shown:
		_set_text(text)


func _set_text(text: String) -> void:
	_shown = text
	for c in bar.get_children():
		c.queue_free()
	if text == "":
		return
	var re := RegEx.create_from_string("\\[([^\\]]+)\\]\\s*([^\\[]*)")
	for m in re.search_all(text):
		bar.add_child(_chip_row(m.get_string(1), m.get_string(2).strip_edges(), 26))
	await get_tree().process_frame
	if not is_instance_valid(bar):
		return
	bar.reset_size()
	bar.position = Vector2((size.x - bar.size.x) * 0.5, size.y - 150)
	bar.pivot_offset = bar.size * 0.5
	bar.scale = Vector2(0.85, 0.85)
	bar.create_tween().tween_property(bar, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A key cap followed by a label: [E] BENCH PRESS
func _chip_row(key: String, label: String, font_size: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	row.add_child(keycap(key, font_size))
	if label != "":
		var l := Label.new()
		l.text = label.to_upper()
		l.add_theme_font_size_override("font_size", font_size)
		l.add_theme_color_override("font_color", UiTheme.CREAM)
		l.add_theme_color_override("font_outline_color", UiTheme.INK)
		l.add_theme_constant_override("outline_size", maxi(8, font_size / 3))
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(l)
	return row


static func keycap(key: String, font_size := 26) -> PanelContainer:
	if Pad.using_pad:
		return Pad.pad_cap(key, font_size)
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiTheme.box(UiTheme.CREAM, UiTheme.INK, 3, 8, 4, 0)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = key
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", UiTheme.INK)
	l.add_theme_constant_override("outline_size", 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = font_size * 0.9
	p.add_child(l)
	return p


func _build_help() -> void:
	help = PanelContainer.new()
	help.name = "ControlsCard"
	help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help.add_theme_stylebox_override("panel", UiTheme.box(Color(0.1, 0.06, 0.18, 0.92), UiTheme.INK, 5, 16, 6, 18))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	help.add_child(v)
	var t := UiTheme.title_label("CONTROLS", 34, UiTheme.YELLOW)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(t)
	for c in CONTROLS:
		var key: String = c[0]
		if c[1] != "":
			key = Keybinds.token_label(key, c[1])
		elif Pad.using_pad:
			key = PAD_ONLY.get(key, key)
		if key == "--":
			continue    # unbound in the keybinds menu
		v.add_child(_chip_row(key, c[2], 18))
	var foot := Label.new()
	foot.text = Keybinds.label("controls_card") + " hides this. Progress saves after every set and every night."
	foot.add_theme_font_size_override("font_size", 15)
	foot.add_theme_color_override("font_color", Color(0.8, 0.8, 0.9))
	v.add_child(foot)
	help.visible = false
	add_child(help)
	help.position = Vector2(24, 316)


## Controller picked up or put down: swap every key cap for Xbox buttons (or back).
func _rebuild_for_device() -> void:
	_help_pad = Pad.using_pad
	var was_open := help.visible
	help.queue_free()
	_build_help()
	help.visible = was_open
	help_hint.queue_free()
	help_hint = _chip_row(Keybinds.label("controls_card"), "controls", 18)
	help_hint.position = Vector2(24, 270)
	help_hint.modulate.a = 0.85
	add_child(help_hint)
	_shown = "~"
