## Demo "game" scene: a placeholder gym floor + HUD + pause menu, driven by fake data.
extends Node

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const PauseMenu = preload("res://modules/ui-hud/ui/menus/pause_menu.gd")
const FakeGame = preload("res://modules/ui-hud/demo/fake_game.gd")
const HudScene = preload("res://modules/ui-hud/ui/hud/hud.tscn")

@export var use_fake_game := true

var hud: Control
var pause: Control


func _ready() -> void:
	# Placeholder floor: checkered gym tiles so the HUD has something to sit on.
	var bg := _Floor.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg_layer := CanvasLayer.new()
	bg_layer.layer = -1
	bg_layer.add_child(bg)
	add_child(bg_layer)

	var hud_layer := CanvasLayer.new()
	hud_layer.name = "HUDLayer"
	add_child(hud_layer)
	hud = HudScene.instantiate()
	hud_layer.add_child(hud)

	var pause_layer := CanvasLayer.new()
	pause_layer.name = "PauseLayer"
	pause_layer.layer = 10
	add_child(pause_layer)
	pause = PauseMenu.new()
	pause_layer.add_child(pause)

	if use_fake_game:
		var fake := FakeGame.new()
		fake.name = "FakeGame"
		fake.hud = hud
		add_child(fake)
	hud.add_feed("Welcome to the gym! N = done for the day, P = PR, G = goal, F = feed, E = prompt, Esc = pause", UiTheme.CYAN)


class _Floor extends Control:
	func _draw() -> void:
		var s := 80.0
		for y in int(size.y / s) + 1:
			for x in int(size.x / s) + 1:
				var c := Color("4d3a7a") if (x + y) % 2 == 0 else Color("3f2f66")
				draw_rect(Rect2(x * s, y * s, s, s), c)
		draw_string(ThemeDB.fallback_font, Vector2(size.x / 2 - 260, size.y / 2 + 10), "(the 3D gym goes here)", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1, 1, 1, 0.25))
