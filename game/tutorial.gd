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
	{id = "moved", text = "WELCOME TO THE GARAGE\n[WASD] to walk, Shift to run. Click the window, then move the mouse to look around."},
	{id = "set_started", text = "LIFT SOMETHING\nWalk up to the BENCH (or any station) and press [E].\n[UP/DOWN] changes the weight first."},
	{id = "rep", text = "DO A REP\nMASH [@lift_push] to push the bar to the green line.\nHeavy reps get stuck halfway. Mash harder!\nThen HOLD [@lift_push] to lower it slowly."},
	{id = "set_ended", text = "NICE REP\nKeep going until you fail, or press [@lift_rack] to rack the bar."},
	{id = "ate", text = "REFUEL\nWalk to the fridge and press [E] to eat boiled chicken.\nProtein makes muscles grow overnight."},
	{id = "posed", text = "ADMIRE YOURSELF\nWalk to the mirror and press [E] to pose.\nGood routines earn tips."},
	{id = "money", text = "GET PAID, GET STUFF\n[J] works a 4-hour shift for cash. [B] opens the shop.\nBoth use up hours of your day."},
	{id = "day", text = "CALL IT A DAY\nPress [N] (or the green button) to sleep.\nMuscles grow overnight. Every set and meal uses up the clock."},
]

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
	# Centred under the chaos bar; anchors keep it centred if the window resizes.
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -size.x / 2.0
	offset_right = size.x / 2.0
	offset_top = 84.0
	offset_bottom = 84.0 + size.y
	UiFx.pop_in(self)


func _unhandled_input(event: InputEvent) -> void:
	if active and Keybinds.pressed(event, &"controls_card"):
		visible = not visible
		get_viewport().set_input_as_handled()
