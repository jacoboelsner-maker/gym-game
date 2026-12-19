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
	# Full playlist tracks (base + hype mixed), what the game plays in order.
	var tdir := dir + "/tracks"
	DirAccess.make_dir_recursive_absolute(tdir)
	for i in GymMusicTracks.count():
		var st := GymMusicTracks.style_for(i)
		var tr := GymMusicSynth.generate(int(st["seed"]), st)
		var tb: PackedFloat32Array = tr["base"]
		var th: PackedFloat32Array = tr["hype"]
		var tm := PackedFloat32Array()
		tm.resize(tb.size())
		for j in tb.size():
			tm[j] = tb[j] + th[j]
		var fname := "%s/%02d_%s_%s.wav" % [tdir, i + 1, st["mood"], String(st["name"]).to_lower().replace(" ", "_").replace("'", "")]
		GymDsp.to_stream(GymDsp.normalize(tm, 0.9), false).save_to_wav(fname)
	print("Wrote WAVs to ", dir)
	quit()
