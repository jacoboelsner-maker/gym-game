class_name GameWorld
extends Node3D
## The world around the garage: a backdrop that runs to the horizon, nicer light,
## and ambient life. Pure presentation, no rules or numbers.
##
##   WorldBackdrop  more houses, the street running off into the haze, tree lines,
##                  hills, a little town skyline, clouds, power lines
##   WorldLight     warmer garage lights, house windows and porch lights at night,
##                  fake light pools under lamps and in front of the garage door
##   WorldLife      birds, a passing car that honks if you stand in the road, dust
##                  motes, fireflies, swaying trees, chirps/crickets/breeze sounds
##
## Hooked in with one line in gym_game.gd: add_child(GameWorld.new(self))

var game: Node3D
var backdrop: WorldBackdrop
var light: WorldLight
var life: WorldLife


func _init(the_game: Node3D = null) -> void:
	game = the_game
	name = "World"


func _ready() -> void:
	if game == null:
		game = get_parent() as Node3D
	backdrop = WorldBackdrop.new()
	add_child(backdrop)
	light = WorldLight.new(self)
	add_child(light)
	life = WorldLife.new(self)
	add_child(life)


## 0 in daylight, 1 at full night. Follows the polish layer's street lamps so
## everything fades together with the day/night lighting.
func night_amount() -> float:
	var lamps := get_tree().get_nodes_in_group("night_light")
	for l in lamps:
		if l is Light3D and not l.is_in_group("world_light"):
			return clampf(l.light_energy / 2.5, 0.0, 1.0)
	return 0.0
