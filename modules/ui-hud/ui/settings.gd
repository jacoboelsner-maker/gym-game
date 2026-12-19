## Settings autoload. Saves to user://settings.cfg and applies on change.
## Other modules read with Settings.get_value("key") and listen to Settings.changed.
extends Node

signal changed(key: String, value)

const PATH := "user://settings.cfg"
const DEFAULTS := {
	# audio (0..1). Buses "Music" and "SFX" are used if the sound module adds them.
	"master_volume": 0.8,
	"music_volume": 0.7,
	"sfx_volume": 0.9,
	# video
	"fullscreen": false,          # old key, kept so older saves still load; window_mode wins
	"window_mode": "windowed",    # windowed / borderless / fullscreen
	"resolution": "1920x1080",    # window size when windowed
	"vsync": true,
	"fps_cap": 0,                 # 0 = no cap
	"render_scale": 1.0,          # 3D resolution, 0.5..1.0 (lower = faster)
	"msaa": 2,                    # 0 / 2 / 4 / 8 anti-aliasing
	"effects": "high",            # high / medium / low lighting effects (game/perf/graphics_quality.gd)
	"show_fps": false,            # frames-per-second counter in the corner
	"ui_scale": 1.0,
	# feel
	"screen_shake": 1.0,
	"mouse_sensitivity": 1.0,
	"pad_look_sensitivity": 1.0,
	"invert_y": false,
	"mash_difficulty": "normal",  # chill / normal / hard / gigachad (how far each tap pushes)
	"pr_popups": true,
	"feed_messages": true,        # the chat-style feed / subtitles on the left
	# accessibility
	"reduce_flashing": false,
	"colorblind_prompts": false,
	"hold_to_mash": false,        # hold the mash button instead of tapping fast
}

## How far each tap pushes the bar, per mash difficulty (guess, tune in playtests).
const MASH_SCALE := {"chill": 1.4, "normal": 1.0, "hard": 0.8, "gigachad": 0.65}
const RESOLUTIONS := ["1280x720", "1600x900", "1920x1080", "2560x1440", "3840x2160"]

var _values := {}


func _ready() -> void:
	_values = DEFAULTS.duplicate()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for k in DEFAULTS:
			_values[k] = cfg.get_value("settings", k, DEFAULTS[k])
	for k in _values:
		_apply(k, _values[k])


func get_value(key: String):
	return _values.get(key, DEFAULTS.get(key))


func set_value(key: String, value) -> void:
	if _values.get(key) == value:
		return
	_values[key] = value
	_apply(key, value)
	changed.emit(key, value)


func save() -> void:
	var cfg := ConfigFile.new()
	for k in _values:
		cfg.set_value("settings", k, _values[k])
	cfg.save(PATH)


func reset_to_defaults() -> void:
	for k in DEFAULTS:
		set_value(k, DEFAULTS[k])


func _apply(key: String, value) -> void:
	match key:
		"master_volume":
			_set_bus("Master", value)
		"music_volume":
			_set_bus("Music", value)
		"sfx_volume":
			_set_bus("SFX", value)
		"fullscreen":
			# Old on/off switch: maps onto window_mode.
			if value and _values.get("window_mode") == "windowed":
				_values["window_mode"] = "fullscreen"
				_apply("window_mode", "fullscreen")
		"window_mode", "resolution":
			_apply_window()
		"vsync":
			if _has_window():
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if value else DisplayServer.VSYNC_DISABLED)
		"fps_cap":
			Engine.max_fps = int(value)
		"render_scale":
			get_tree().root.scaling_3d_scale = clampf(float(value), 0.5, 1.0)
		"msaa":
			var m := {0: Viewport.MSAA_DISABLED, 2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X, 8: Viewport.MSAA_8X}
			get_tree().root.msaa_3d = m.get(int(value), Viewport.MSAA_2X)
		"ui_scale":
			get_tree().root.content_scale_factor = value
		"mash_difficulty", "hold_to_mash":
			_apply_mash()


func _has_window() -> bool:
	return DisplayServer.get_name() != "headless"


func _apply_window() -> void:
	if not _has_window():
		return
	match str(_values.get("window_mode", "windowed")):
		"fullscreen":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		"borderless":
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			var p := str(_values.get("resolution", "1920x1080")).split("x")
			if p.size() == 2:
				var want := Vector2i(int(p[0]), int(p[1]))
				var screen := DisplayServer.screen_get_usable_rect().size
				want = Vector2i(mini(want.x, screen.x), mini(want.y, screen.y))
				DisplayServer.window_set_size(want)
				DisplayServer.window_set_position(DisplayServer.screen_get_usable_rect().position + (screen - want) / 2)


## The lifting minigame reads these statics, so sets started later pick them up.
func _apply_mash() -> void:
	var tl = load("res://game/lifting/tap_lift.gd") if ResourceLoader.exists("res://game/lifting/tap_lift.gd") else null
	if tl == null:
		return
	tl.mash_scale = MASH_SCALE.get(str(_values.get("mash_difficulty", "normal")), 1.0)
	tl.hold_to_mash = bool(_values.get("hold_to_mash", false))


func _set_bus(bus: String, linear: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i == -1:
		return
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(i, linear <= 0.001)
