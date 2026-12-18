## Bright toon palette and cached materials for the garage gym level.
extends RefCounted

const OUTLINE_SHADER := preload("res://modules/gym-level/level/shaders/outline.gdshader")

# --- Palette (guess: bright, saturated, "Saturday morning cartoon") ---
const FLOOR_MAT := Color("2b3a55")      # rubber mats, deep slate blue
const FLOOR_MAT_ALT := Color("324566")
const WALL := Color("ffe9b8")           # warm cream drywall
const WALL_TRIM := Color("ff8a5b")      # orange trim
const ROOF := Color("8d6e63")
const RAFTER := Color("c08a5b")
const CONCRETE := Color("c9c4bc")
const ASPHALT := Color("4a4a58")
const LANE := Color("ffd23f")
const GRASS := Color("7bd15a")
const GRASS_DARK := Color("5fb845")
const STEEL := Color("9aa7b8")
const STEEL_DARK := Color("596579")
const RACK_RED := Color("ef3e4a")
const BENCH_BLUE := Color("2d7dd2")
const PAD_BLACK := Color("23232d")
const TREAD_ORANGE := Color("ff9f1c")
const MIRROR_FRAME := Color("ff5fa2")
const WOOD := Color("d9a066")
const FRIDGE := Color("e9f5ff")
const NEON_PINK := Color("ff3ea5")
const NEON_CYAN := Color("3ef2ff")
const UPGRADE_GLOW := Color("7dff6b")
const INK := Color("1a1224")

# Bumper plate colours by weight (kg), loosely following competition colours.
const PLATE_COLORS := {
	25: Color("e63946"),
	20: Color("1d70d6"),
	15: Color("ffc93c"),
	10: Color("3bb273"),
	5: Color("f1f1f1"),
}

static var _cache := {}


## Toon material. `outline` adds the ink hull; `emission` > 0 makes it glow.
static func mat(color: Color, outline := true, emission := 0.0) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [color.to_html(), outline, emission]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	m.roughness = 0.75
	m.rim_enabled = true
	m.rim = 0.35
	m.rim_tint = 0.6
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	if outline:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE_SHADER
		m.next_pass = o
	_cache[key] = m
	return m


## Shiny steel / chrome, still toon-lit.
static func metal(color: Color, outline := true) -> StandardMaterial3D:
	var key := "metal|%s|%s" % [color.to_html(), outline]
	if _cache.has(key):
		return _cache[key]
	var m: StandardMaterial3D = mat(color, outline).duplicate()
	m.metallic = 0.6
	m.roughness = 0.35
	_cache[key] = m
	return m


static func mirror() -> StandardMaterial3D:
	if _cache.has("mirror"):
		return _cache["mirror"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("dff6ff")
	m.metallic = 1.0
	m.roughness = 0.03
	_cache["mirror"] = m
	return m


static func glass() -> StandardMaterial3D:
	if _cache.has("glass"):
		return _cache["glass"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.75, 0.92, 1.0, 0.45)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.3
	m.roughness = 0.05
	m.emission_enabled = true
	m.emission = Color("bfe9ff")
	m.emission_energy_multiplier = 0.4
	_cache["glass"] = m
	return m


static func upgrade_pad() -> StandardMaterial3D:
	if _cache.has("upgrade_pad"):
		return _cache["upgrade_pad"]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(UPGRADE_GLOW, 0.35)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = UPGRADE_GLOW
	m.emission_energy_multiplier = 1.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cache["upgrade_pad"] = m
	return m
