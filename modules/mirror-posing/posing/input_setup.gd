extends RefCounted
## Adds the minigame's input actions at runtime, so project.godot stays clean
## and the module drops into the main game without editing its input map.
##
## Solo: D F J K, or arrow keys, or 1 2 3 4, or gamepad X A Y B.
## Pose-off: P1 = 1 2 3 4, P2 = 7 8 9 0, P3 = Z X C V, P4 = N M , .
##           Gamepad N controls player N (buttons X A Y B).
## Start = Enter or gamepad Start. Back = Escape or gamepad Back.

const SOLO_KEYS := [[KEY_D, KEY_LEFT, KEY_1], [KEY_F, KEY_DOWN, KEY_2], [KEY_J, KEY_UP, KEY_3], [KEY_K, KEY_RIGHT, KEY_4]]
const PLAYER_KEYS := [
	[KEY_1, KEY_2, KEY_3, KEY_4],
	[KEY_7, KEY_8, KEY_9, KEY_0],
	[KEY_Z, KEY_X, KEY_C, KEY_V],
	[KEY_N, KEY_M, KEY_COMMA, KEY_PERIOD],
]
const PLAYER_KEY_NAMES := [["1", "2", "3", "4"], ["7", "8", "9", "0"], ["Z", "X", "C", "V"], ["N", "M", ",", "."]]
const SOLO_KEY_NAMES := ["D", "F", "J", "K"]
const PAD_BUTTONS := [JOY_BUTTON_X, JOY_BUTTON_A, JOY_BUTTON_Y, JOY_BUTTON_B]


static func ensure() -> void:
	if InputMap.has_action("posing_start"):
		return
	_add("posing_start", [_key(KEY_ENTER), _key(KEY_KP_ENTER), _pad(-1, JOY_BUTTON_START)])
	_add("posing_back", [_key(KEY_ESCAPE), _pad(-1, JOY_BUTTON_BACK)])
	_add("posing_reroll", [_key(KEY_B)])
	_add("posing_oil", [_key(KEY_O)])
	for lane in 4:
		var events: Array = []
		for k in SOLO_KEYS[lane]:
			events.append(_key(k))
		events.append(_pad(-1, PAD_BUTTONS[lane]))
		_add("solo_pose_%d" % lane, events)
	for p in 4:
		for lane in 4:
			_add("p%d_pose_%d" % [p, lane], [_key(PLAYER_KEYS[p][lane]), _pad(p, PAD_BUTTONS[lane])])


static func _add(action: String, events: Array) -> void:
	InputMap.add_action(action)
	for e in events:
		InputMap.action_add_event(action, e)


static func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


static func _pad(device: int, button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = button
	return e
