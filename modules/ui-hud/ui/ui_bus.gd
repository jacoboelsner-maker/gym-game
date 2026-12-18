## UiBus autoload: the ONE place other modules talk to the UI.
## The sim/net/shop modules call these functions or emit these signals; the HUD listens.
## Nothing here knows about the real game, so the UI runs on fake data until wired up.
extends Node

# --- things the game tells the UI -------------------------------------------
signal stat_changed(id: String, value: float, max_value: float)
signal pr_hit(player_name: String, lift: String, weight: float, unit: String)
signal chaos_changed(value: float)              # 0..1, host-owned
signal goals_changed(goals: Array)              # Array of {id, text, progress, target, done}
signal money_changed(amount: int)
signal clock_changed(day: int, hour: int, minute: int)
signal crew_changed(players: Array)             # Array of {name, color_index, pump, is_host, done_for_day, is_local?}
signal day_flipped(day: int)                    # everyone was done -> new day started (HUD shows a banner)
signal feed_message(text: String, color: Color) # "Dave dropped the bar on his face"

# --- things the UI tells the game -------------------------------------------
signal chaos_requested(value: float)            # host moved the chaos slider
signal host_requested(settings: Dictionary)     # main menu -> Host
signal join_requested(code: String)             # main menu -> Join
signal start_requested(lobby: Dictionary)       # lobby -> Start
signal leave_requested()                        # pause -> Leave
signal day_done_requested(done: bool)           # local player pressed "I'm done for the day" (or took it back)
signal ui_sound(kind: String)                   # "hover", "click", "pr", "goal", "back"

const SCENES := {
	"main_menu": "res://modules/ui-hud/ui/menus/main_menu.tscn",
	"lobby": "res://modules/ui-hud/ui/lobby/lobby.tscn",
	"game": "res://modules/ui-hud/demo/game_demo.tscn",
}

## Is the local player the lobby host? (Only host can change chaos / start.)
var is_host := true
var local_name := "You"
var lobby_code := ""
var chaos := 0.35

## Latest stat values so newly-created HUDs can catch up.
var stats := {}


func _ready() -> void:
	stat_changed.connect(func(id, v, m): stats[id] = [v, m])
	chaos_changed.connect(func(v): chaos = v)


func go_to(scene_key: String) -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(SCENES[scene_key])


## Convenience for other modules: report a PR.
func report_pr(player_name: String, lift: String, weight: float, unit := "LB") -> void:
	pr_hit.emit(player_name, lift, weight, unit)


## Name for a chaos level, shared by lobby + HUD.
static func chaos_label(v: float) -> String:
	if v < 0.2:
		return "CHILL"
	if v < 0.45:
		return "SPICY"
	if v < 0.7:
		return "ROWDY"
	if v < 0.9:
		return "UNHINGED"
	return "FULL SEND"


static func chaos_color(v: float) -> Color:
	return Color("7cff4f").lerp(Color("ffd23f"), clampf(v * 2.0, 0, 1)).lerp(Color("ff3b3b"), clampf(v * 2.0 - 1.0, 0, 1))
