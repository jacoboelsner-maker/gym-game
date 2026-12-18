class_name PolishAudioDefaults
extends RefCounted
## Sensible first-run volume levels. Only used when the player has never saved
## audio settings; after that, their own slider positions win.

const DEFAULTS := {
	"Master": 0.8,
	"Music": 0.4,      # background loop sits under the grunts and clangs
	"SFX": 0.85,
	"Voice": 0.7,      # grunts get old fast
	"UI": 0.6,
	"Ambience": 0.6,
}


static func apply() -> void:
	if FileAccess.file_exists(Audio.SETTINGS_PATH):
		return
	for bus in DEFAULTS:
		Audio.set_bus_volume(bus, DEFAULTS[bus])

