extends Node
## Autoload "Keybinds": every rebindable control in the game, for keyboard/mouse
## and Xbox controller separately. The menu for it is "FlatBurrito Custom Keybinds"
## (game/settings/settings_screen.gd).
##
## How it works:
##   * ACTIONS below lists each control: its name in the menu, which screen it is
##     used on (context), and its default keys and controller buttons.
##   * At startup the saved binds (user://keybinds.cfg) or the defaults are written
##     into Godot's InputMap, so game code just asks Input / event.is_action_*.
##   * Each action can have up to MAX_BINDS keys AND up to MAX_BINDS pad inputs.
##   * Two actions only "conflict" if they share a context (walking around, lifting,
##     posing, voting) and the same input. SPACE for jump and for "mash" is fine,
##     because you can't do both at once.
##   * label(action) gives the current bind's name for prompts ("E", or "X" on a pad).
##     translate("[E] BENCH") swaps the default key names in prompt text for the
##     player's real binds.

signal binds_changed

const PATH := "user://keybinds.cfg"
const MAX_BINDS := 3
const AXIS_DEADZONE := 0.35

## Contexts (when an action is listened to): walk, lift, pose, vote, vote_show.
## Conflicts are only checked inside one context.

## [id, menu name, category, contexts, default keys, default pad]
## Keys: KEY_* (physical) or "mouse:N". Pad: JOY_BUTTON_* or "axis:N:+/-".
const ACTIONS := [
	# --- moving around
	["move_forward", "Walk forward", "MOVING AROUND", ["walk"], [KEY_W], ["axis:1:-"]],
	["move_back", "Walk back", "MOVING AROUND", ["walk"], [KEY_S], ["axis:1:+"]],
	["move_left", "Walk left", "MOVING AROUND", ["walk"], [KEY_A], ["axis:0:-"]],
	["move_right", "Walk right", "MOVING AROUND", ["walk"], [KEY_D], ["axis:0:+"]],
	["jump", "Jump", "MOVING AROUND", ["walk"], [KEY_SPACE], [JOY_BUTTON_A]],
	["flop", "Flop over (ragdoll)", "MOVING AROUND", ["walk"], [KEY_R], [JOY_BUTTON_B]],
	# --- gym stuff
	["interact", "Use station / fridge / mirror, pick up", "GYM STUFF", ["walk"], [KEY_E], [JOY_BUTTON_X]],
	["throw", "Throw what you hold", "GYM STUFF", ["walk"], ["mouse:1"], ["axis:5:+"]],
	["weight_up", "Weight up / next food", "GYM STUFF", ["walk"], [KEY_UP], [JOY_BUTTON_DPAD_UP]],
	["weight_down", "Weight down / previous food", "GYM STUFF", ["walk"], [KEY_DOWN], [JOY_BUTTON_DPAD_DOWN]],
	["open_shop", "Shop", "GYM STUFF", ["walk"], [KEY_B], [JOY_BUTTON_Y]],
	["work_shift", "Work a shift ($)", "GYM STUFF", ["walk"], [KEY_J], [JOY_BUTTON_DPAD_LEFT]],
	["end_day", "Done for today (sleep)", "GYM STUFF", ["walk"], [KEY_N], [JOY_BUTTON_BACK]],
	["chaos_up", "More chaos", "GYM STUFF", ["walk"], [KEY_EQUAL], []],
	["chaos_down", "Less chaos", "GYM STUFF", ["walk"], [KEY_MINUS], []],
	["voice_talk", "Hold to talk (co-op voice chat)", "GYM STUFF", ["walk", "lift"], [KEY_T], [JOY_BUTTON_LEFT_STICK]],
	# --- lifting a set
	["lift_push", "MASH to push up, HOLD to lower", "LIFTING A SET", ["lift"], [KEY_SPACE], [JOY_BUTTON_A]],
	["lift_left", "Left hand tap (curls, rows)", "LIFTING A SET", ["lift"], [KEY_Q], [JOY_BUTTON_LEFT_SHOULDER]],
	["lift_right", "Right hand tap (curls, rows)", "LIFTING A SET", ["lift"], [KEY_E], [JOY_BUTTON_RIGHT_SHOULDER]],
	["lift_rack", "Finish the set (rack the bar)", "LIFTING A SET", ["lift"], [KEY_R], [JOY_BUTTON_B]],
	# --- mirror posing
	["solo_pose_0", "Pose lane 1", "MIRROR POSING", ["pose"], [KEY_D, KEY_LEFT, KEY_1], [JOY_BUTTON_X]],
	["solo_pose_1", "Pose lane 2", "MIRROR POSING", ["pose"], [KEY_F, KEY_DOWN, KEY_2], [JOY_BUTTON_A]],
	["solo_pose_2", "Pose lane 3", "MIRROR POSING", ["pose"], [KEY_J, KEY_UP, KEY_3], [JOY_BUTTON_Y]],
	["solo_pose_3", "Pose lane 4", "MIRROR POSING", ["pose"], [KEY_K, KEY_RIGHT, KEY_4], [JOY_BUTTON_B]],
	["posing_start", "Start the routine", "MIRROR POSING", ["pose"], [KEY_ENTER, KEY_KP_ENTER], [JOY_BUTTON_START]],
	["posing_back", "Leave the mirror", "MIRROR POSING", ["pose"], [KEY_ESCAPE], [JOY_BUTTON_BACK]],
	["posing_reroll", "New routine", "MIRROR POSING", ["pose"], [KEY_B], []],
	["posing_oil", "Baby oil", "MIRROR POSING", ["pose"], [KEY_O], []],
	# --- nightly swolelord vote
	["vote_prev", "Previous lifter", "SWOLELORD VOTE", ["vote"], [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT, "axis:0:-"]],
	["vote_next", "Next lifter", "SWOLELORD VOTE", ["vote"], [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT, "axis:0:+"]],
	["vote_confirm", "Cast your vote / continue", "SWOLELORD VOTE", ["vote"], [KEY_ENTER, KEY_SPACE, KEY_E], [JOY_BUTTON_A]],
	["vote_skip", "Skip ahead (intro, reveal)", "SWOLELORD VOTE", ["vote_show"], [KEY_ENTER, KEY_KP_ENTER], [JOY_BUTTON_START]],
	["vote_back", "Close the results", "SWOLELORD VOTE", ["vote"], [KEY_ESCAPE], [JOY_BUTTON_B]],
	["vote_pick_1", "Vote for lifter 1", "SWOLELORD VOTE", ["vote"], [KEY_1], []],
	["vote_pick_2", "Vote for lifter 2", "SWOLELORD VOTE", ["vote"], [KEY_2], []],
	["vote_pick_3", "Vote for lifter 3", "SWOLELORD VOTE", ["vote"], [KEY_3], []],
	["vote_pick_4", "Vote for lifter 4", "SWOLELORD VOTE", ["vote"], [KEY_4], []],
	# --- menus and screens
	["controls_card", "Show the controls card", "MENUS", ["walk", "lift"], [KEY_F1], [JOY_BUTTON_DPAD_RIGHT]],
	["ui_pause", "Pause", "MENUS", ["walk", "lift"], [KEY_ESCAPE], [JOY_BUTTON_START]],
]

## Default-key names used in prompt text -> action, per context.
const TOKENS := {
	"walk": {
		"E": "interact", "SPACE": "jump", "R": "flop", "B": "open_shop", "J": "work_shift",
		"N": "end_day", "F1": "controls_card", "ESC": "ui_pause", "LMB": "throw",
		"UP": "weight_up", "DOWN": "weight_down", "UP/DOWN": "weight_up/weight_down",
		"WASD": "move_forward/move_left/move_back/move_right", "+": "chaos_up", "-": "chaos_down",
		"+/-": "chaos_up/chaos_down",
	},
	"lift": {
		"SPACE": "lift_push", "Q": "lift_left", "E": "lift_right", "R": "lift_rack",
		"F1": "controls_card", "ESC": "ui_pause",
	},
	"pose": {
		"D": "solo_pose_0", "F": "solo_pose_1", "J": "solo_pose_2", "K": "solo_pose_3",
		"ENTER": "posing_start", "ESC": "posing_back", "B": "posing_reroll", "O": "posing_oil",
	},
	"vote": {
		"A": "vote_prev", "D": "vote_next", "ENTER": "vote_confirm", "ESC": "vote_back",
	},
}

const PAD_BUTTON_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_BACK: "VIEW", JOY_BUTTON_START: "MENU", JOY_BUTTON_GUIDE: "XBOX",
	JOY_BUTTON_DPAD_UP: "D-PAD ▲", JOY_BUTTON_DPAD_DOWN: "D-PAD ▼",
	JOY_BUTTON_DPAD_LEFT: "D-PAD ◀", JOY_BUTTON_DPAD_RIGHT: "D-PAD ▶",
	JOY_BUTTON_MISC1: "SHARE",
}
const AXIS_NAMES := {
	"0:-": "L-STICK ◀", "0:+": "L-STICK ▶", "1:-": "L-STICK ▲", "1:+": "L-STICK ▼",
	"2:-": "R-STICK ◀", "2:+": "R-STICK ▶", "3:-": "R-STICK ▲", "3:+": "R-STICK ▼",
	"4:+": "LT", "5:+": "RT",
}
const KEY_NAMES := {
	"Escape": "ESC", "Space": "SPACE", "Enter": "ENTER", "Kp Enter": "NUM ENTER",
	"Equal": "+", "Minus": "-", "Left": "LEFT", "Right": "RIGHT", "Up": "UP", "Down": "DOWN",
	"Backspace": "BKSP", "Comma": ",", "Period": ".", "Slash": "/", "Semicolon": ";",
	"Apostrophe": "'", "Bracketleft": "[", "Bracketright": "]", "Backslash": "\\",
	"Quoteleft": "`", "Ctrl": "CTRL", "Shift": "SHIFT", "Alt": "ALT", "Tab": "TAB",
	"Capslock": "CAPS",
}
const MOUSE_NAMES := {1: "LMB", 2: "RMB", 3: "MMB", 4: "WHEEL ▲", 5: "WHEEL ▼", 8: "MOUSE 4", 9: "MOUSE 5"}

## id -> {"kb": Array of codes, "pad": Array of codes}. Codes are strings like
## "key:69", "mouse:1", "joy:0", "axis:5:+" so they save cleanly.
var binds := {}
var path := PATH    # tests point this somewhere else
var _info := {}     # id -> ACTIONS row


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for row in ACTIONS:
		_info[row[0]] = row
	reset_all(false)
	load_binds()
	apply_all()
	_couch_pose_actions()


## The couch pose-off (4 players on one keyboard / 4 pads) keeps its fixed keys.
## The mirror module's InputSetup.ensure() skips everything once posing_start
## exists (we make that one), so make its per-player actions here.
func _couch_pose_actions() -> void:
	const SETUP := "res://modules/mirror-posing/posing/input_setup.gd"
	if not ResourceLoader.exists(SETUP):
		return
	var setup: GDScript = load(SETUP)
	if not ("PLAYER_KEYS" in setup.get_script_constant_map()):
		return
	var keys: Array = setup.PLAYER_KEYS
	var pads: Array = setup.PAD_BUTTONS
	for p in 4:
		for lane in 4:
			var a := "p%d_pose_%d" % [p, lane]
			if InputMap.has_action(a):
				continue
			InputMap.add_action(a)
			var ke := InputEventKey.new()
			ke.physical_keycode = keys[p][lane]
			InputMap.action_add_event(a, ke)
			var pe := InputEventJoypadButton.new()
			pe.device = p
			pe.button_index = pads[lane]
			InputMap.action_add_event(a, pe)


# ------------------------------------------------------------------ queries

func has(action: String) -> bool:
	return _info.has(action)


func action_name(action: String) -> String:
	return _info[action][1] if _info.has(action) else action


func category(action: String) -> String:
	return _info[action][2] if _info.has(action) else ""


func contexts(action: String) -> Array:
	return _info[action][3] if _info.has(action) else []


## Actions in menu order, grouped: [[category, [ids...]], ...]
func categories() -> Array:
	var out: Array = []
	for row in ACTIONS:
		if out.is_empty() or out[-1][0] != row[2]:
			out.append([row[2], []])
		out[-1][1].append(row[0])
	return out


func get_binds(action: String, kind: String) -> Array:
	return binds.get(action, {}).get(kind, [])


func default_binds(action: String, kind: String) -> Array:
	var row: Array = _info[action]
	var out: Array = []
	for d in (row[4] if kind == "kb" else row[5]):
		out.append(_default_code(d, kind))
	return out


func is_default(action: String) -> bool:
	return get_binds(action, "kb") == default_binds(action, "kb") and get_binds(action, "pad") == default_binds(action, "pad")


## Other actions that already use this input in a shared context.
func conflicts(action: String, code: String) -> Array:
	var out: Array = []
	var kind := kind_of(code)
	var mine := contexts(action)
	for other in binds:
		if other == action or not (code in get_binds(other, kind)):
			continue
		for c in contexts(other):
			if c in mine:
				out.append(other)
				break
	return out


## Every conflict in the current setup: [[action_a, action_b, code], ...]
func all_conflicts() -> Array:
	var out: Array = []
	var seen := {}
	for a in binds:
		for kind in ["kb", "pad"]:
			for code in get_binds(a, kind):
				for b in conflicts(a, code):
					var key := ([a, b] if a < b else [b, a]) + [code]
					if seen.has(str(key)):
						continue
					seen[str(key)] = true
					out.append(key)
	return out


## Like event.is_action_pressed(action), but a stick or trigger bind only counts
## once when it crosses the deadzone, not on every tiny movement after that.
static func pressed(event: InputEvent, action: StringName) -> bool:
	if not InputMap.has_action(action) or not event.is_action_pressed(action):
		return false
	if event is InputEventJoypadMotion:
		return Input.is_action_just_pressed(action)
	return true


# ------------------------------------------------------------------ changes

## Add a bind. Returns false if the action already has MAX_BINDS of that kind.
func add_bind(action: String, code: String, save := true) -> bool:
	if not has(action) or code == "":
		return false
	var kind := kind_of(code)
	var list: Array = binds[action][kind]
	if code in list:
		return true
	if list.size() >= MAX_BINDS:
		return false
	list.append(code)
	_changed(action, save)
	return true


## Replace bind slot `index` (or add if index is past the end).
func set_bind(action: String, kind: String, index: int, code: String, save := true) -> void:
	var list: Array = binds[action][kind]
	if code in list:
		return
	if index >= 0 and index < list.size():
		list[index] = code
	elif list.size() < MAX_BINDS:
		list.append(code)
	_changed(action, save)


func remove_bind(action: String, kind: String, index: int, save := true) -> void:
	var list: Array = binds[action][kind]
	if index >= 0 and index < list.size():
		list.remove_at(index)
		_changed(action, save)


## Take this input off every other action that shares a context (the "steal it" button).
func steal(action: String, code: String, save := true) -> void:
	var kind := kind_of(code)
	for other in conflicts(action, code):
		binds[other][kind].erase(code)
		_apply(other)
	if save:
		save_binds()
	binds_changed.emit()


func reset_action(action: String, save := true) -> void:
	binds[action] = {"kb": default_binds(action, "kb"), "pad": default_binds(action, "pad")}
	_changed(action, save)


func reset_all(save := true) -> void:
	for row in ACTIONS:
		binds[row[0]] = {"kb": default_binds(row[0], "kb"), "pad": default_binds(row[0], "pad")}
	if is_inside_tree():
		apply_all()
	if save:
		save_binds()
	binds_changed.emit()


func _changed(action: String, save: bool) -> void:
	_apply(action)
	if save:
		save_binds()
	binds_changed.emit()


# ------------------------------------------------------------------ InputMap

func apply_all() -> void:
	for a in binds:
		_apply(a)


func _apply(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.5)
	InputMap.action_set_deadzone(action, AXIS_DEADZONE if action.begins_with("move_") or action == "throw" else 0.5)
	InputMap.action_erase_events(action)
	for kind in ["kb", "pad"]:
		for code in get_binds(action, kind):
			var ev := event_from_code(code)
			if ev:
				InputMap.action_add_event(action, ev)


## Turn a raw input into a bind code, or "" if it can't be bound
## (mouse movement, releases, tiny stick wiggles).
static func code_from_event(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var k: int = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
		return "key:%d" % k if k != 0 else ""
	if ev is InputEventMouseButton:
		return "mouse:%d" % ev.button_index
	if ev is InputEventJoypadButton:
		return "joy:%d" % ev.button_index
	if ev is InputEventJoypadMotion:
		if absf(ev.axis_value) < 0.6:
			return ""
		var axis: int = ev.axis
		# Triggers only go one way.
		if axis == JOY_AXIS_TRIGGER_LEFT or axis == JOY_AXIS_TRIGGER_RIGHT:
			return "axis:%d:+" % axis
		return "axis:%d:%s" % [axis, "+" if ev.axis_value > 0 else "-"]
	return ""


static func event_from_code(code: String) -> InputEvent:
	var p := code.split(":")
	match p[0]:
		"key":
			var e := InputEventKey.new()
			e.physical_keycode = int(p[1])
			return e
		"mouse":
			var m := InputEventMouseButton.new()
			m.button_index = int(p[1])
			return m
		"joy":
			var j := InputEventJoypadButton.new()
			j.device = -1
			j.button_index = int(p[1])
			return j
		"axis":
			var a := InputEventJoypadMotion.new()
			a.device = -1
			a.axis = int(p[1])
			a.axis_value = 1.0 if p.size() < 3 or p[2] == "+" else -1.0
			return a
	return null


static func kind_of(code: String) -> String:
	return "pad" if code.begins_with("joy:") or code.begins_with("axis:") else "kb"


static func _default_code(d, kind: String) -> String:
	if d is String:
		return d    # already a code: "mouse:1", "axis:5:+"
	return ("key:%d" if kind == "kb" else "joy:%d") % int(d)


# ------------------------------------------------------------------ names

## Short name for a bind code: "E", "SPACE", "LMB", "A", "D-PAD ▲", "RT".
static func code_name(code: String) -> String:
	var p := code.split(":")
	match p[0]:
		"key":
			var k := int(p[1])
			if DisplayServer.get_name() != "headless":
				var local := DisplayServer.keyboard_get_keycode_from_physical(k)
				if local != KEY_NONE:
					k = local
			var s := OS.get_keycode_string(k)
			return KEY_NAMES.get(s, s.to_upper())
		"mouse":
			return MOUSE_NAMES.get(int(p[1]), "MOUSE %s" % p[1])
		"joy":
			return PAD_BUTTON_NAMES.get(int(p[1]), "BUTTON %s" % p[1])
		"axis":
			var key := "%s:%s" % [p[1], p[2] if p.size() > 2 else "+"]
			return AXIS_NAMES.get(key, "AXIS " + key)
	return "?"


## Name of the action's first bind on the device in use right now
## (or on `kind`: "kb" / "pad"). "--" if nothing is bound.
func label(action: String, kind := "") -> String:
	if kind == "":
		kind = "pad" if _using_pad() else "kb"
	var list := get_binds(action, kind)
	return code_name(list[0]) if not list.is_empty() else "--"


## Prompt token -> what to show. Token is a default key name ("E", "UP/DOWN")
## or "@action". Unknown tokens come back as they are.
func token_label(token: String, context := "walk", kind := "") -> String:
	var action := ""
	if token.begins_with("@"):
		action = token.substr(1)
	else:
		action = TOKENS.get(context, {}).get(token, "")
	if action == "":
		return token
	if "/" in action:
		return _combo_label(action.split("/"), kind)
	return label(action, kind)


func _combo_label(acts: PackedStringArray, kind: String) -> String:
	var names: Array = []
	for a in acts:
		names.append(label(a, kind))
	# Friendly short names for the usual combos.
	if names.all(func(n): return n.begins_with("D-PAD")):
		return "D-PAD"
	if names.all(func(n): return n.begins_with("L-STICK")):
		return "L-STICK"
	if names == ["W", "A", "S", "D"]:
		return "WASD"
	var sep := "/" if names.size() == 2 else ""
	return sep.join(names) if sep != "" else "".join(names)


## "[E] BENCH  [UP/DOWN] weight" -> the player's real binds, on the current device.
func translate(text: String, context := "walk") -> String:
	if text == "" or not "[" in text:
		return text
	var re := RegEx.create_from_string("\\[([^\\]]+)\\]")
	var out := ""
	var last := 0
	for m in re.search_all(text):
		out += text.substr(last, m.get_start() - last)
		out += "[" + token_label(m.get_string(1), context) + "]"
		last = m.get_end()
	return out + text.substr(last)


func _using_pad() -> bool:
	var pad := get_node_or_null("/root/Pad")
	return pad != null and pad.using_pad


# ------------------------------------------------------------------ disk

func save_binds() -> void:
	var cfg := ConfigFile.new()
	for a in binds:
		if is_default(a):
			continue    # only store what the player changed, so new defaults still arrive
		cfg.set_value("kb", a, binds[a]["kb"])
		cfg.set_value("pad", a, binds[a]["pad"])
	cfg.save(path)


func load_binds() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for kind in ["kb", "pad"]:
		if not cfg.has_section(kind):
			continue
		for a in cfg.get_section_keys(kind):
			if not binds.has(a):
				continue
			var list: Array = []
			for code in cfg.get_value(kind, a, []):
				if code is String and kind_of(code) == kind and event_from_code(code) != null and list.size() < MAX_BINDS:
					list.append(code)
			binds[a][kind] = list
