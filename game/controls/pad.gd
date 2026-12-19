extends Node
## Autoload "Pad": Xbox-style controller support for the whole game.
##
## How it works:
##   * Every button and stick direction is a real bind on a named action, owned
##     by the Keybinds autoload (game/controls/keybinds.gd) and rebindable in the
##     FlatBurrito Custom Keybinds menu. Defaults:
##       A = jump / mash / hold to lower   X = use, pick up   B = rack the bar, flop
##       Y = shop   LB / RB = alternate-tap curls and rows   RT = throw
##       D-pad up/down = weight, left = work, right = controls card
##       View = done for today   Menu = pause   left stick walks
##   * The right stick looks around (speed and invert in Settings).
##   * When a menu is open (title, pause, shop, settings) the stick / D-pad moves
##     a focus highlight, A clicks (ui_accept), B backs out (ui_cancel).
##   * using_pad flips to whichever device you touched last, and
##     device_changed tells the prompts to swap key caps for Xbox buttons.
##   * rumble() shakes every connected controller.

signal device_changed(using_pad: bool)

const LOOK_SPEED := 2.8           # radians per second at full right stick
const STICK_DEADZONE := 0.2

const BUTTON_COLORS := {
	"A": Color("3cb83c"), "B": Color("e8412f"), "X": Color("2f7be8"), "Y": Color("f2c12e"),
}
## Colorblind-friendly prompts (Settings "colorblind_prompts"): Okabe-Ito colours
## that stay apart for red/green colour blindness. The letter is always drawn too.
const BUTTON_COLORS_CB := {
	"A": Color("56b4e9"), "B": Color("e69f00"), "X": Color("cc79a7"), "Y": Color("f0e442"),
}

var using_pad := false
var _polish: Node = null
var _scan_cooldown := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_add_menu_events()
	Input.joy_connection_changed.connect(_on_joy_connection)
	for d in Input.get_connected_joypads():
		print("Pad: found #%d %s" % [d, describe(d)])


## "Xbox Series Controller (guid 0300..., xinput)" for the log.
func describe(device: int) -> String:
	var info := Input.get_joy_info(device)
	return "%s (guid %s%s)" % [Input.get_joy_name(device), Input.get_joy_guid(device),
		", " + str(info) if not info.is_empty() else ""]


func _on_joy_connection(device: int, connected: bool) -> void:
	print("Pad: %s #%d %s" % ["connected" if connected else "disconnected", device, describe(device) if connected else ""])
	if connected:
		_set_pad(true)
		if is_inside_tree() and get_tree().get_frame() > 60:   # not the boot-time scan
			UiBus.feed_message.emit("Controller connected: %s" % Input.get_joy_name(device), Color.WHITE)
		if _steam_on:
			_steam_tip()


# ------------------------------------------------------------------ Steam

var _steam_on := false
var _steam_tip_shown := false


## CoopSession calls this when co-op starts Steam. While the game runs as the
## Steam test app 480 ("Spacewar"), Steam Input can take the controller over
## and hand the game a virtual pad that sends nothing.
func steam_started() -> void:
	_steam_on = true
	for d in Input.get_connected_joypads():
		print("Pad: with Steam on: #%d %s" % [d, describe(d)])
	if not Input.get_connected_joypads().is_empty():
		_steam_tip()


func _steam_tip() -> void:
	if _steam_tip_shown:
		return
	_steam_tip_shown = true
	UiBus.feed_message.emit("Controller dead in co-op? Steam grabbed it: in Steam, turn OFF Steam Input for \"Spacewar\" (see README).", Color("ffd23f"))


# ------------------------------------------------------------------ stuck inputs

## A move or throw that stays "held" with nothing held down is a stuck input
## (a controller that stopped reporting, a release we never got). Touching the
## keyboard or mouse clears every action that no key or mouse button is
## actually holding. A stick that really is held sends a new value the moment
## it moves and walks again.
func release_stuck_actions() -> void:
	for a in Keybinds.binds:
		var action := StringName(a)
		if not InputMap.has_action(action) or not Input.is_action_pressed(action):
			continue
		var held := false
		for code in Keybinds.get_binds(a, "kb") + Keybinds.get_binds(a, "pad"):
			if _code_held(code):
				held = true
				break
		if not held:
			Input.action_release(action)


func _code_held(code: String) -> bool:
	var p := code.split(":")
	match p[0]:
		"key":
			return Input.is_physical_key_pressed(int(p[1]))
		"mouse":
			return Input.is_mouse_button_pressed(int(p[1]))
		"joy":
			for d in Input.get_connected_joypads():
				if Input.is_joy_button_pressed(d, int(p[1])):
					return true
	return false   # sticks / triggers: let the next real stick event re-press it


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release_stuck_actions()


func _add_menu_events() -> void:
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
	saw(event)


## Device switching + menu focus for one event. Screens that swallow input
## before it gets here (the title screen) call this themselves.
func saw(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouseButton:
		_set_pad(false)
		if event.is_pressed():
			release_stuck_actions()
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
	if event is InputEventJoypadButton:
		_set_pad(true)
		# Menus: A / D-pad / B go through Godot's ui_accept / ui_up / ui_cancel.
		if _menu() != null:
			_focus_menu()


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
		var sens := float(Settings.get_value("pad_look_sensitivity"))
		if Settings.get_value("invert_y"):
			v.y = -v.y
		pl.pad_look(v * v.length() * LOOK_SPEED * sens * delta)


## Shake every connected controller. weak/strong 0..1, seconds.
func rumble(weak: float, strong: float, seconds: float) -> void:
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), seconds)


func stop_rumble() -> void:
	for d in Input.get_connected_joypads():
		Input.stop_joy_vibration(d)


# ------------------------------------------------------------------ prompts

## "[E] BENCH  [UP/DOWN] weight" -> the player's real binds on the device in
## use ("[X] BENCH  [D-PAD] weight" on a pad with default binds).
## alt_lift: lifting prompts, where E is the right-hand tap (RB), not use (X).
func translate(text: String, alt_lift := false) -> String:
	return Keybinds.translate(text, "lift" if alt_lift else "walk")


## Name to show for a default key name ("E") or "@action" on the current device.
func key_name(key: String, alt_lift := false) -> String:
	return Keybinds.token_label(key, "lift" if alt_lift else "walk")


func face_color(name: String) -> Color:
	var table: Dictionary = BUTTON_COLORS_CB if Settings.get_value("colorblind_prompts") else BUTTON_COLORS
	return table.get(name, Color("d8d4e0"))


func is_face_button(name: String) -> bool:
	return BUTTON_COLORS.has(name)


## A round Xbox face button (A B X Y) or a dark pill (LB, D-PAD, VIEW...) as a Control.
func pad_cap(name: String, font_size := 26) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	var face := is_face_button(name)
	sb.bg_color = Color("26232b") if not face else Color("1c1a20")
	sb.border_color = face_color(name)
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
	l.add_theme_color_override("font_color", face_color(name) if face else Color("f0eef5"))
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
		var c: Color = face_color(name)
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


## The menu that owns the screen right now (settings, title, pause, shop), or null.
func _menu() -> Control:
	var top := get_tree().get_first_node_in_group(&"pad_menu")
	if top is Control and top.is_visible_in_tree():
		return top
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
