class_name GamePolish
extends Node
## Look-and-feel layer for the playable gym. Adds no rules and changes no numbers:
## it only listens to the game, the sim and UiBus, and makes things feel better.
##
##   CameraFx      smooth follow, zoom in for sets, shake, FOV kick
##   DayNight      lighting that follows the in-game clock, plus a soft fill light
##   JuiceFx       floating numbers, sweat, chalk, confetti, squash and stretch
##   PromptBar     key-cap style "[E] BENCH" prompts + F1 controls card
##   SleepSequence fade out, overnight report, sunrise, DAY N
##   TitleScreen   start screen (only when the gym is the game's main scene)
##   PauseMenu     Esc menu with volume sliders
##   SoundTouches  quiet, slightly funny sounds for moments that were silent
##
## Hooked in with one line in gym_game.gd: add_child(GamePolish.new(self))

var game: Node3D
var camera_fx: PolishCameraFx
var day_night: PolishDayNight
var juice: PolishJuice
var prompt_bar: PolishPromptBar
var sleep_seq: PolishSleepSequence
var title: PolishTitleScreen
var pause_menu: PolishPauseMenu
var ui_layer: CanvasLayer     # above the HUD, below shop/mirror
var top_layer: CanvasLayer    # title, sleep, pause: above everything


func _init(the_game: Node3D = null) -> void:
	game = the_game
	name = "Polish"


func _ready() -> void:
	if game == null:
		game = get_parent() as Node3D
	process_mode = Node.PROCESS_MODE_ALWAYS
	PolishAudioDefaults.apply()

	ui_layer = CanvasLayer.new()
	ui_layer.name = "PolishUI"
	ui_layer.layer = 2
	add_child(ui_layer)
	top_layer = CanvasLayer.new()
	top_layer.name = "PolishTop"
	top_layer.layer = 20
	add_child(top_layer)

	camera_fx = PolishCameraFx.new(self)
	day_night = PolishDayNight.new(self)
	juice = PolishJuice.new(self)
	for n in [camera_fx, day_night, juice]:
		n.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(n)
	add_child(PolishSoundTouches.new(self))   # quiet, slightly goofy sound touches
	prompt_bar = PolishPromptBar.new(self)
	ui_layer.add_child(prompt_bar)
	sleep_seq = PolishSleepSequence.new(self)
	top_layer.add_child(sleep_seq)
	pause_menu = PolishPauseMenu.new(self)
	top_layer.add_child(pause_menu)

	# The start screen only shows when the gym is what the game booted into,
	# so tests and other scenes that embed the gym skip it.
	if wants_title():
		title = PolishTitleScreen.new(self)
		top_layer.add_child(title)
	else:
		Audio.play_music(2.0)


func wants_title() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if "--no-title" in OS.get_cmdline_user_args():
		return false
	if CoopNet.is_online():   # co-op already went through the menus and lobby
		return false
	if PolishTitleScreen.skip_once:   # just came out of the creator: go lift
		PolishTitleScreen.skip_once = false
		return false
	return get_tree().current_scene == game


## True while a menu, the title, the sleep sequence, the shop or the mirror game owns the screen.
func is_busy() -> bool:
	if title and title.visible:
		return true
	if sleep_seq.running or pause_menu.visible:
		return true
	if game.get("shop_ui") != null or game.get("mirror") != null or game.get("posedown") != null:
		return true
	return false


func player() -> Node3D:
	return game.get("player")


func sim() -> GymSim:
	return game.get("sim")


func hud() -> Control:
	return game.get("hud")


## Show/hide the game's own UI layer (HUD, rep meter, first-day tips) together.
func set_game_ui_visible(on: bool) -> void:
	var h := hud()
	if h == null:
		return
	var layer := h.get_parent()
	if layer is CanvasLayer:
		layer.visible = on
	else:
		h.visible = on
