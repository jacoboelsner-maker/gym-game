class_name PolishDayNight
extends Node
## Lighting that follows the in-game clock, blended smoothly instead of the
## level's three hard presets. Morning gold -> bright day -> sunset -> night,
## with the street lamps fading on. Also adds a soft no-shadow fill light so the
## cartoon shading reads from every camera angle.

## [hour, sun pitch, sun yaw, sun color, sun energy, sky top, sky horizon, ground bottom, ambient, lamps]
const KEYS := [
	[5.0, -8.0, -110.0, "ff9e7a", 0.5, "4a4a8a", "ffb38a", "3f5a3a", 0.5, 1.5],
	[8.0, -28.0, -80.0, "ffe2b8", 1.05, "5fa0ff", "ffe0c0", "5f9a4a", 0.8, 0.0],
	[11.0, -52.0, -35.0, "fff4e0", 1.25, "3d8bff", "bfe6ff", "6aa84f", 0.9, 0.0],
	[16.0, -40.0, 10.0, "fff0d8", 1.2, "4590ff", "cfe8ff", "6aa84f", 0.9, 0.0],
	[19.0, -12.0, 60.0, "ffa070", 1.05, "5b4b9a", "ff9e6d", "4a5a3a", 0.7, 1.0],
	[21.0, -40.0, 90.0, "8090ff", 0.16, "131840", "2c3670", "0d1620", 0.34, 2.5],
	[27.0, -55.0, 120.0, "7f8cff", 0.12, "0a0e2c", "222a56", "0a0e1c", 0.3, 2.5],
]

var polish: GamePolish
var shown_hour := -1.0
var _applied_hour := -99.0
var _applied_level: Object = null
var follow_speed := 0.6        # in-game hours per real second while catching up
var fill: DirectionalLight3D
## Night-only fill that lights characters but not the world (the world fill
## fades out at night so the street goes properly dark, not flat lavender).
var char_fill: DirectionalLight3D
var forced_hour := -1.0        # the sleep sequence pins the light while the screen is dark


func _init(p: GamePolish = null) -> void:
	polish = p
	name = "DayNight"


func _ready() -> void:
	var level = polish.game.get("level")
	if level == null or not ("sun" in level):
		return
	fill = DirectionalLight3D.new()
	fill.name = "ToonFill"
	fill.shadow_enabled = false
	fill.light_energy = 0.22
	fill.light_color = Color("b8c8ff")
	fill.light_specular = 0.0
	fill.rotation_degrees = Vector3(-25, 150, 0)
	level.add_child(fill)
	char_fill = fill.duplicate()
	char_fill.name = "CharacterFill"
	char_fill.light_energy = 0.0
	char_fill.light_cull_mask = CartoonBody.CHARACTER_LAYER
	level.add_child(char_fill)
	var sun: DirectionalLight3D = level.sun
	sun.shadow_blur = 1.5
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_bias = 0.04
	var env: Environment = level.env
	# Gentle depth haze and a touch more pop for the toon palette.
	env.fog_enabled = true
	env.fog_light_color = Color("cfe3ff")
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.0
	env.adjustment_contrast = 1.06
	env.glow_hdr_threshold = 0.9


func snap() -> void:
	shown_hour = -1.0
	_applied_hour = -99.0


func _process(delta: float) -> void:
	var level = polish.game.get("level")
	var sim := polish.sim()
	if level == null or sim == null or not ("sun" in level):
		return
	var target := forced_hour if forced_hour >= 0.0 else float(sim.hour)
	if shown_hour < 0.0 or absf(target - shown_hour) > 6.0:
		shown_hour = target
	else:
		shown_hour = move_toward(shown_hour, target, maxf(follow_speed, absf(target - shown_hour) * 1.5) * delta)
	# Only touch the sun and sky when the hour moved. Re-setting the sky colours
	# every frame makes Godot redraw the sky lighting every frame (cost, and a
	# faint shimmer on ambient light).
	if absf(shown_hour - _applied_hour) < 0.0005 and level == _applied_level:
		return
	_applied_hour = shown_hour
	_applied_level = level
	_apply(level, shown_hour)


func _apply(level: Node, hour: float) -> void:
	var a: Array = KEYS[0]
	var b: Array = KEYS[KEYS.size() - 1]
	var t := 0.0
	if hour <= KEYS[0][0]:
		b = a
	elif hour >= b[0]:
		a = b
	else:
		for i in KEYS.size() - 1:
			if hour >= KEYS[i][0] and hour <= KEYS[i + 1][0]:
				a = KEYS[i]
				b = KEYS[i + 1]
				t = smoothstep(0.0, 1.0, (hour - a[0]) / maxf(0.001, b[0] - a[0]))
				break
	var sun: DirectionalLight3D = level.sun
	var env: Environment = level.env
	sun.rotation_degrees = Vector3(lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), 0)
	sun.light_color = Color(a[3]).lerp(Color(b[3]), t)
	sun.light_energy = lerpf(a[4], b[4], t)
	var sky: ProceduralSkyMaterial = env.sky.sky_material
	sky.sky_top_color = Color(a[5]).lerp(Color(b[5]), t)
	var hz := Color(a[6]).lerp(Color(b[6]), t)
	sky.sky_horizon_color = hz
	sky.ground_horizon_color = hz
	sky.ground_bottom_color = Color(a[7]).lerp(Color(b[7]), t)
	env.ambient_light_energy = lerpf(a[8], b[8], t)
	env.fog_light_color = hz.lerp(Color.WHITE, 0.3)
	var lamps := lerpf(a[9], b[9], t)
	for l in get_tree().get_nodes_in_group("night_light"):
		l.light_energy = lamps
	var night := clampf(lamps / 2.5, 0.0, 1.0)
	if fill:
		fill.light_energy = lerpf(0.22, 0.04, night)
	if char_fill:
		char_fill.light_energy = lerpf(0.0, 0.28, night)
