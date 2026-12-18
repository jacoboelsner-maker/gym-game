extends Node
## Autoload "Pad": Xbox-style controller support for the whole game.
##
## How it works (so the rest of the game stays keyboard-shaped):
##   * Left stick walks (added to the move_* actions), right stick looks,
##     right trigger throws.
##   * Face buttons are turned into the keys the game already listens for:
##       A = SPACE (jump / mash / hold to lower)   X = E (use, pick up)
##       B = R (rack the bar, flop)                Y = B (shop)
##       LB = Q, RB = E (alternate-tap curls and rows)
##       D-pad up/down = weight, left = J (work), right = F1 (controls card)
##       View = N (done for today)                 Menu = Esc (pause)
##   * When a menu is open (title, pause, shop) the stick / D-pad moves a focus
##     highlight, A clicks, B or Menu backs out.
##   * using_pad flips to whichever device you touched last, and
##     device_changed tells the prompts to swap key caps for Xbox buttons.
##   * rumble() shakes every connected controller.

signal device_changed(using_pad: bool)

const SYNTH_DEVICE := 77          # marks the key events we fake, so they don't count as "keyboard"
const LOOK_SPEED := 2.8           # radians per second at full right stick
const STICK_DEADZONE := 0.2

const BUTTON_TO_KEY := {
	JOY_BUTTON_A: KEY_SPACE, JOY_BUTTON_X: KEY_E, JOY_BUTTON_B: KEY_R, JOY_BUTTON_Y: KEY_B,
	JOY_BUTTON_LEFT_SHOULDER: KEY_Q, JOY_BUTTON_RIGHT_SHOULDER: KEY_E,
	JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN,
	JOY_BUTTON_DPAD_LEFT: KEY_J, JOY_BUTTON_DPAD_RIGHT: KEY_F1,
	JOY_BUTTON_BACK: KEY_N, JOY_BUTTON_START: KEY_ESCAPE,
}

## Keyboard name -> Xbox name, for prompts. "E" means X except during an
## alternate-tap lift, where it's RB (see translate()).
const PAD_NAMES := {
	"SPACE": "A", "E": "X", "R": "B", "B": "Y", "Q": "LB",
	"UP/DOWN": "D-PAD", "UP": "D-PAD", "DOWN": "D-PAD", "J": "D-PAD ◀", "F1": "D-PAD ▶",
	"N": "VIEW", "ESC": "MENU", "LMB": "RT", "WASD": "L-STICK", "MOUSE": "R-STICK",
}
const BUTTON_COLORS := {
	"A": Color("3cb83c"), "B": Color("e8412f"), "X": Color("2f7be8"), "Y": Color("f2c12e"),
}

const PAD_CONTROLS := [
	["L-STICK", "walk"], ["R-STICK", "look"], ["A", "jump"],
	["X", "use station / fridge / mirror, pick up"], ["RT", "throw what you hold"],
	["D-PAD", "change weight (up/down)"], ["A", "in a set: MASH to push, HOLD to lower"],
	["LB", "curls and rows: alternate LB / RB"], ["B", "rack the bar (or flop over)"],
	["D-PAD ◀", "work a shift ($)"], ["Y", "shop"], ["VIEW", "done for today (sleep)"],
	["D-PAD ▶", "this card"], ["MENU", "pause"],
]

var using_pad := false
var _polish: Node = null
var _scan_cooldown := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Chaos adds move/throw actions in its own _ready; add our pad events after.
	_add_pad_events.call_deferred()
	Input.joy_connection_changed.connect(func(_dev, connected):
		if connected:
			_set_pad(true))


func _add_pad_events() -> void:
	var axes := {
		&"move_left": [JOY_AXIS_LEFT_X, -1.0], &"move_right": [JOY_AXIS_LEFT_X, 1.0],
		&"move_forward": [JOY_AXIS_LEFT_Y, -1.0], &"move_back": [JOY_AXIS_LEFT_Y, 1.0],
		&"throw": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
	}
	for action in axes:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var already := InputMap.action_get_events(action).any(func(e): return e is InputEventJoypadMotion)
		if already:
			continue
		var ev := InputEventJoypadMotion.new()
		ev.device = -1
		ev.axis = axes[action][0]
		ev.axis_value = axes[action][1]
		InputMap.action_add_event(action, ev)
	# Godot's menus click on ui_accept, which has no pad button by default.
	for pair in [[&"ui_accept", JOY_BUTTON_A], [&"ui_cancel", JOY_BUTTON_B]]:
		if InputMap.action_get_events(pair[0]).any(func(e): return e is InputEventJoypadButton):
			continue
		var jb := InputEventJoypadButton.new()
		jb.device = -1
		jb.button_index = pair[1]
		InputMap.action_add_event(pair[0], jb)


# ------------------------------------------------------------------ input

func _input(event: InputEvent) -> void:
	if event.device == SYNTH_DEVICE:
		return
	if event is InputEventKey or event is InputEventMouseButton:
		_set_pad(false)
		return
	if event is InputEventMouseMotion:
		if event.relative.length() > 4.0:
			_set_pad(false)
		return
	if event is InputEventJoypadMotion:
		if absf(event.axis_value) > 0.5:
			_set_pad(true)
			if _menu() != null:
				_focus_menu()
		return
	if not (event is InputEventJoypadButton):
		return
	_set_pad(true)
	var b: int = event.button_index
	var menu := _menu()
	if menu != null:
		# Menus: A / D-pad go through Godot's ui_accept / ui_up etc. on the focused button.
		_focus_menu()
		if b in [JOY_BUTTON_B, JOY_BUTTON_START] and event.pressed:
			_send_key(KEY_ESCAPE, true)
			_send_key(KEY_ESCAPE, false)
		return
	if _game() and _game().get("_mirror_layer") != null:
		return   # the posing game reads the pad itself
	if BUTTON_TO_KEY.has(b):
		_send_key(BUTTON_TO_KEY[b], event.pressed)


func _send_key(k: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.device = SYNTH_DEVICE
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _set_pad(on: bool) -> void:
	if on == using_pad:
		return
	using_pad = on
	device_changed.emit(on)


func _process(delta: float) -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return
	var v := Vector2(Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_X), Input.get_joy_axis(pads[0], JOY_AXIS_RIGHT_Y))
	if v.length() < STICK_DEADZONE:
		return
	_set_pad(true)
	var g := _game()
	if g == null or get_tree().paused:
		return
	var pl = g.get("player")
	if pl and pl.has_method("pad_look"):
		# Square the stick for fine aim near the centre.
		pl.pad_look(v * v.length() * LOOK_SPEED * delta)


## Shake every connected controller. weak/strong 0..1, seconds.
func rumble(weak: float, strong: float, seconds: float) -> void:
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), seconds)


func stop_rumble() -> void:
	for d in Input.get_connected_joypads():
		Input.stop_joy_vibration(d)


# ------------------------------------------------------------------ prompts

## "[E] BENCH  [UP/DOWN] weight" -> "[X] BENCH  [D-PAD] weight" while on a pad.
## alt_lift: in a curl/row set E is the right-hand tap (RB), not X.
func translate(text: String, alt_lift := false) -> String:
	if not using_pad or text == "":
		return text
	var re := RegEx.create_from_string("\\[([^\\]]+)\\]")
	var out := ""
	var last := 0
	for m in re.search_all(text):
		out += text.substr(last, m.get_start() - last)
		var key := m.get_string(1)
		var name: String = "RB" if (alt_lift and key == "E") else PAD_NAMES.get(key, key)
		out += "[" + name + "]"
		last = m.get_end()
	return out + text.substr(last)


## Name to show for a keyboard key on the current device.
func key_name(key: String, alt_lift := false) -> String:
	if not using_pad:
		return key
	if alt_lift and key == "E":
		return "RB"
	return PAD_NAMES.get(key, key)


func is_face_button(name: String) -> bool:
	return BUTTON_COLORS.has(name)


## A round Xbox face button (A B X Y) or a dark pill (LB, D-PAD, VIEW...) as a Control.
func pad_cap(name: String, font_size := 26) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	var face := is_face_button(name)
	sb.bg_color = Color("26232b") if not face else Color("1c1a20")
	sb.border_color = BUTTON_COLORS.get(name, Color("d8d4e0"))
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(int(font_size) if face else 8)
	sb.content_margin_left = 8 if face else 10
	sb.content_margin_right = 8 if face else 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 4
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = name
	l.add_theme_font_size_override("font_size", font_size if face or name.length() <= 2 else int(font_size * 0.75))
	l.add_theme_color_override("font_color", BUTTON_COLORS.get(name, Color("f0eef5")))
	l.add_theme_constant_override("outline_size", 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(font_size * 0.9, font_size * 1.1) if face else Vector2(font_size * 0.9, 0)
	p.add_child(l)
	return p


## Draw a prompt glyph straight onto a CanvasItem (used by the rep meter).
## Returns the width drawn. pos is the top-left corner.
func draw_glyph(ci: CanvasItem, key: String, pos: Vector2, h: float, pressed := false, alt_lift := false) -> float:
	var name := key_name(key, alt_lift)
	var f: Font = ThemeDB.fallback_font
	var fs := int(h * 0.55)
	var push := Vector2(0, 3) if pressed else Vector2.ZERO
	if using_pad and is_face_button(name):
		var c: Color = BUTTON_COLORS[name]
		var r := h * 0.5
		var centre := pos + Vector2(r, r)
		ci.draw_circle(centre + Vector2(0, 4), r, Color(0, 0, 0, 0.45))
		ci.draw_circle(centre + push, r, c.darkened(0.55) if not pressed else c.darkened(0.2))
		ci.draw_arc(centre + push, r - 1.5, 0, TAU, 32, c, 3.0, true)
		var tw := f.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		ci.draw_string(f, centre + push + Vector2(-tw * 0.5, fs * 0.36), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		return h
	var label := name
	var tw2 := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w := maxf(h, tw2 + h * 0.6)
	var bg := Color("fff6e0") if not using_pad else Color("26232b")
	var ink := Color("1a1033") if not using_pad else Color("f0eef5")
	ci.draw_rect(Rect2(pos + Vector2(0, 5), Vector2(w, h)), Color(0, 0, 0, 0.45))
	ci.draw_rect(Rect2(pos + push, Vector2(w, h)), bg.darkened(0.15) if pressed else bg)
	ci.draw_rect(Rect2(pos + push, Vector2(w, h)), Color("1a1033") if not using_pad else Color("d8d4e0"), false, 3.0)
	ci.draw_string(f, pos + push + Vector2((w - tw2) * 0.5, h * 0.5 + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	return w


# ------------------------------------------------------------------ menus

func _game() -> Node:
	var p := _find_polish()
	return p.get("game") if p else null


func _find_polish() -> Node:
	if is_instance_valid(_polish):
		return _polish
	_scan_cooldown -= 1
	if _scan_cooldown > 0:
		return null
	_scan_cooldown = 30
	for n in get_tree().root.find_children("Polish", "GamePolish", true, false):
		_polish = n
		return n
	return null


## The menu that owns the screen right now (title, pause, shop), or null.
func _menu() -> Control:
	var p := _find_polish()
	if p == null:
		return null
	for key in ["pause_menu", "title"]:
		var m = p.get(key)
		if m and is_instance_valid(m) and m.visible:
			return m
	var g = p.get("game")
	if g:
		var shop = g.get("shop_ui")
		if shop and is_instance_valid(shop):
			return shop
	return null


## Make sure something inside the open menu has the focus highlight.
func _focus_menu() -> void:
	var menu := _menu()
	if menu == null:
		return
	var owner := get_viewport().gui_get_focus_owner()
	if owner and menu.is_ancestor_of(owner) and owner.is_visible_in_tree():
		return
	var b := _first_focusable(menu)
	if b:
		b.grab_focus()


func _first_focusable(n: Node) -> Control:
	for c in n.get_children():
		if c is BaseButton and c.is_visible_in_tree() and c.focus_mode != Control.FOCUS_NONE and not c.disabled:
			return c
		var deeper := _first_focusable(c)
		if deeper:
			return deeper
	return null
