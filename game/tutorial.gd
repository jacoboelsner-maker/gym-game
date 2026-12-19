class_name GymTutorial
extends PanelContainer
## First-day tips: one short step at a time, top-centre of the screen, so a new
## player knows what to press. Shown only on day 1; gone once the day flips.
## gym_game.gd calls notify("moved" | "set_started" | "rep" | "set_ended" | "ate" | "posed" | "money" | "day").
## The controls-card key (F1 / D-pad right by default) hides or shows the tips.

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const UiFx = preload("res://modules/ui-hud/ui/theme/ui_fx.gd")

## [KEY] tokens are swapped for the player's real binds (FlatBurrito Custom Keybinds).
const STEPS := [
	{id = "moved", text = "WELCOME TO THE GARAGE\nEvery day: LIFT, EAT, POSE, then vote for the SWOLELORD.\n[WASD] to walk, Shift to run.\nClick the window, then move the mouse to look."},
	{id = "set_started", text = "LIFT\nWalk up to the BENCH (or any station) and press [E].\n[UP/DOWN] changes the weight first."},
	{id = "rep", text = "DO A REP\n1. MASH [@lift_push] fast to push the bar up to the TOP line.\n2. At the top, HOLD [@lift_push] to lower it slowly.\nThe rep counts when the bar is back down."},
	{id = "set_ended", text = "NICE REP\nAfter each rep: [@lift_push] another rep, or [@lift_rack] finish the set.\n3 sets ticks off the LIFT goal (top right)."},
	{id = "ate", text = "EAT\nWalk to the fridge and press [E]. [UP/DOWN] picks the food.\nProtein makes muscles grow overnight.\n3 protein meals ticks off EAT."},
	{id = "posed", text = "POSE\nWalk to the mirror and press [E]. HOLD [@solo_pose_0] [@solo_pose_1] [@solo_pose_2] [@solo_pose_3] to flex,\nlet go in the GOLD, don't over-flex.\nGood posing gives you an edge at tonight's vote."},
	{id = "money", text = "GET PAID\nEvery goal you tick pays cash. All three pays a bonus.\n[B] opens the shop (costs 1 hour of your day)."},
	{id = "day", text = "CALL IT A DAY\nPress [N] (or the green button) when you're done.\nTonight the crew votes for the SWOLELORD,\nthen you sleep and the gains show up."},
]

## Every notify() event, even after the tips are gone (the guided tutorial listens).
signal event_happened(event: String)

var active := false
var step := 0
var _label: Label
var _done := {}


func _ready() -> void:
	name = "Tutorial"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiTheme.box(UiTheme.INK.lightened(0.08), UiTheme.YELLOW, 4, 14, 4, 14))
	var v := VBoxContainer.new()
	v.name = "VBoxContainer"
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", UiTheme.CREAM)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_label)
	var hint := Label.new()
	hint.text = "tip %s   [F1] hide tips"
	hint.name = "Hint"
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", UiTheme.YELLOW)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	visible = false


## Start the tips (call on day 1 only).
func begin() -> void:
	active = true
	step = 0
	_done.clear()
	_show()


func notify(event: String) -> void:
	event_happened.emit(event)
	if not active:
		return
	if event == "day":
		finish()
		return
	_done[event] = true
	# Skip past every step the player has already done, in any order.
	while step < STEPS.size() and _done.has(STEPS[step].id):
		step += 1
	_show()


func finish() -> void:
	active = false
	visible = false


func _show() -> void:
	if not active or step >= STEPS.size():
		finish()
		return
	_label.text = Keybinds.translate(STEPS[step].text)
	(get_node("VBoxContainer/Hint") as Label).text = "tip %d of %d    [%s] hide tips" % [step + 1, STEPS.size(), Keybinds.label("controls_card")]
	visible = true
	reset_size()
	# Centred at the top (under the chaos bar if it's shown); anchors keep it centred.
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -size.x / 2.0
	offset_right = size.x / 2.0
	var top := 84.0 if DailyLoop.SHOW_CHAOS_SLIDER else 16.0
	offset_top = top
	offset_bottom = top + size.y
	UiFx.pop_in(self)


func _unhandled_input(event: InputEvent) -> void:
	if active and Keybinds.pressed(event, &"controls_card"):
		visible = not visible
		get_viewport().set_input_as_handled()
