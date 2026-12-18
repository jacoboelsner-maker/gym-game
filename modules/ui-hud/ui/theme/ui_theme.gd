## Loud cartoon theme, built in code so there are no binary assets to break.
## Use: `theme = UiTheme.get_theme()` on any root Control (const UiTheme = preload(...)).
extends RefCounted

const YELLOW := Color("ffd23f")
const PINK := Color("ff3f8e")
const CYAN := Color("3fd0ff")
const LIME := Color("7cff4f")
const ORANGE := Color("ff8a1f")
const PURPLE := Color("7a3cff")
const RED := Color("ff3b3b")
const INK := Color("1a1033")
const CREAM := Color("fff6e0")
const CORK := Color("c98b4f")

## One color per co-op seat (player 1-4).
const PLAYER_COLORS := [Color("ff3f8e"), Color("3fd0ff"), Color("7cff4f"), Color("ffd23f")]

static var _theme: Theme
static var _font: FontVariation


static func font() -> Font:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = ThemeDB.fallback_font
		_font.variation_embolden = 1.0
		_font.spacing_glyph = 1
	return _font


## A chunky, outlined, offset-shadow box: the core look of every panel and button.
static func box(bg: Color, border: Color = INK, border_w: int = 5, radius: int = 16, shadow: int = 6, pad: int = 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = INK
	sb.shadow_size = 1 if shadow > 0 else 0
	sb.shadow_offset = Vector2(shadow, shadow)
	sb.content_margin_left = pad + 4
	sb.content_margin_right = pad + 4
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.anti_aliasing = true
	return sb


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 22

	# Labels: cream text with a fat ink outline, readable over anything.
	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 8)

	# Buttons.
	t.set_stylebox("normal", "Button", box(YELLOW))
	t.set_stylebox("hover", "Button", box(Color("ffe270")))
	t.set_stylebox("pressed", "Button", box(ORANGE, INK, 5, 16, 1))
	t.set_stylebox("disabled", "Button", box(Color("8c8296"), Color("4a4060")))
	var focus := box(Color(0, 0, 0, 0), PINK, 5, 18, 0)
	focus.draw_center = false
	focus.expand_margin_left = 4
	focus.expand_margin_right = 4
	focus.expand_margin_top = 4
	focus.expand_margin_bottom = 4
	t.set_stylebox("focus", "Button", focus)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", INK)
	t.set_color("font_disabled_color", "Button", Color("3a3048"))
	t.set_font_size("font_size", "Button", 28)

	# Option buttons look like buttons, but cyan.
	t.set_stylebox("normal", "OptionButton", box(CYAN))
	t.set_stylebox("hover", "OptionButton", box(Color("7fe0ff")))
	t.set_stylebox("pressed", "OptionButton", box(Color("1fa8d8"), INK, 5, 16, 1))
	t.set_stylebox("focus", "OptionButton", focus)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "OptionButton", INK)
	t.set_font_size("font_size", "OptionButton", 22)

	# Check buttons (toggles): label text in cream.
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "CheckButton", CREAM)
	t.set_color("font_outline_color", "CheckButton", INK)
	t.set_constant("outline_size", "CheckButton", 6)
	var empty := StyleBoxEmpty.new()
	for s in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		t.set_stylebox(s, "CheckButton", empty)

	# Panels.
	t.set_stylebox("panel", "PanelContainer", box(PURPLE, INK, 6, 22, 8, 18))
	t.set_stylebox("panel", "Panel", box(PURPLE, INK, 6, 22, 8, 18))

	# Progress bars (stat bars).
	t.set_stylebox("background", "ProgressBar", box(Color("2c2150"), INK, 4, 10, 3, 0))
	t.set_stylebox("fill", "ProgressBar", box(LIME, INK, 4, 10, 0, 0))
	t.set_color("font_color", "ProgressBar", CREAM)
	t.set_color("font_outline_color", "ProgressBar", INK)
	t.set_constant("outline_size", "ProgressBar", 6)
	t.set_font_size("font_size", "ProgressBar", 16)

	# Sliders.
	var track := box(Color("2c2150"), INK, 4, 10, 0, 0)
	track.content_margin_top = 8
	track.content_margin_bottom = 8
	t.set_stylebox("slider", "HSlider", track)
	var fill := box(PINK, INK, 4, 10, 0, 0)
	fill.content_margin_top = 8
	fill.content_margin_bottom = 8
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	var knob := _knob_texture()
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", knob)
	t.set_icon("grabber_disabled", "HSlider", knob)

	# Text entry.
	t.set_stylebox("normal", "LineEdit", box(CREAM, INK, 5, 14, 4, 10))
	t.set_stylebox("focus", "LineEdit", box(CREAM, PINK, 5, 14, 4, 10))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(INK, 0.45))
	t.set_color("caret_color", "LineEdit", PINK)
	t.set_font_size("font_size", "LineEdit", 30)

	# Tooltips.
	t.set_stylebox("panel", "TooltipPanel", box(CREAM, INK, 3, 8, 3, 6))
	t.set_color("font_color", "TooltipLabel", INK)

	_theme = t
	return t


## Round grabber knob drawn into an image (no asset files needed).
static func _knob_texture() -> Texture2D:
	var s := 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var c := Vector2(s / 2.0, s / 2.0)
	for y in s:
		for x in s:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d <= 15.0:
				img.set_pixel(x, y, INK if d > 10.5 else CREAM)
	return ImageTexture.create_from_image(img)


## Big title label helper.
static func title_label(text: String, size: int = 64, color: Color = YELLOW) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", maxi(10, size / 4))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l
