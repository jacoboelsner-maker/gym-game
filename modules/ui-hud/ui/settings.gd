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
	"fullscreen": false,
	"vsync": true,
	"ui_scale": 1.0,
	# feel
	"screen_shake": 1.0,
	"mouse_sensitivity": 1.0,
	"invert_y": false,
	"pr_popups": true,
	# accessibility
	"reduce_flashing": false,
}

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
			if DisplayServer.get_name() != "headless":
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if value else DisplayServer.WINDOW_MODE_WINDOWED)
		"vsync":
			if DisplayServer.get_name() != "headless":
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if value else DisplayServer.VSYNC_DISABLED)
		"ui_scale":
			get_tree().root.content_scale_factor = value


func _set_bus(bus: String, linear: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i == -1:
		return
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(i, linear <= 0.001)
