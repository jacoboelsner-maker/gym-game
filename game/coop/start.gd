extends Node
## First scene the game opens (project.godot run/main_scene).
## Starts the co-op session helper, then shows the main menu, unless the game
## was launched with --host or --join (tests), which go straight to the gym.


func _ready() -> void:
	var session := CoopSession.get_or_create(get_tree())
	if session.args.has("host") or session.args.has("join"):
		return
	UiBus.go_to.call_deferred("main_menu")
