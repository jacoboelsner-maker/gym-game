extends "res://modules/mirror-posing/posing/mirror_solo.gd"
## The mirror-posing minigame as played inside the gym: your real body and oil
## are used, so the "new random body" and oil hotkeys of the demo are off.

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("posing_reroll") or event.is_action_pressed("posing_oil"):
		get_viewport().set_input_as_handled()
		return
	super._unhandled_input(event)
