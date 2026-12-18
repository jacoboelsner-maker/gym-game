extends SceneTree
## Writes every placeholder sound and the music stems to preview_wavs/ so you can
## listen in any media player without opening Godot:
##   godot --headless --path . -s res://modules/audio/tools/export_wavs.gd
## preview_wavs/ has a .gdignore file, so Godot itself never imports these.


func _initialize() -> void:
	var dir := ProjectSettings.globalize_path("res://modules/audio/preview_wavs")
	DirAccess.make_dir_recursive_absolute(dir)
	for sound in GymSfxSynth.SOUNDS:
		for v in [1, 2]:
			var path := "%s/%s_%d.wav" % [dir, sound, v]
			GymSfxSynth.generate_stream(sound, v).save_to_wav(path)
	var music := GymMusicSynth.generate_streams()
	(music["base"] as AudioStreamWAV).save_to_wav(dir + "/music_gym_loop_base.wav")
	(music["hype"] as AudioStreamWAV).save_to_wav(dir + "/music_gym_loop_hype_layer.wav")
	# A full mix too, so you can hear both layers together.
	var stems := GymMusicSynth.generate()
	var a: PackedFloat32Array = stems["base"]
	var b: PackedFloat32Array = stems["hype"]
	var mix := PackedFloat32Array()
	mix.resize(a.size())
	for i in a.size():
		mix[i] = a[i] + b[i]
	GymDsp.to_stream(GymDsp.normalize(mix, 0.9), true).save_to_wav(dir + "/music_gym_loop_full.wav")
	print("Wrote WAVs to ", dir)
	quit()
