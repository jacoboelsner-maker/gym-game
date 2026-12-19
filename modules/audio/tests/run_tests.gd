extends SceneTree
## Headless test run:
##   godot --headless --path . -s res://modules/audio/tests/run_tests.gd
## Exits with code 0 when everything passes, 1 otherwise.

var failures := 0
var checks := 0


func check(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FAIL: ", what)


## Headless frames run faster than real time, so wait on the wall clock.
func _wait_ms(ms: int) -> void:
	var end := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < end:
		await process_frame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# 1. Every procedural sound renders, is audible, isn't broken.
	for sound in GymSfxSynth.SOUNDS:
		for seed_value in [1, 2]:
			var buf := GymSfxSynth.generate(sound, seed_value)
			var secs := float(buf.size()) / GymDsp.RATE
			check(buf.size() > 0, "%s renders" % sound)
			check(secs > 0.02 and secs < 4.0, "%s length %.2fs is sane" % [sound, secs])
			var p := GymDsp.peak(buf)
			check(p > 0.5 and p <= 1.0, "%s peak %.3f in range" % [sound, p])
			var finite := true
			for v in buf:
				if is_nan(v) or is_inf(v):
					finite = false
					break
			check(finite, "%s has no NaN/inf samples" % sound)
			check(absf(buf[buf.size() - 1]) < 0.01, "%s ends without a click" % sound)
	# Variants actually differ.
	check(GymSfxSynth.generate(&"grunt", 1) != GymSfxSynth.generate(&"grunt", 2), "grunt variants differ")

	# 2. Music: two stems, same length, exact loop length, looping enabled.
	var t0 := Time.get_ticks_msec()
	var stems := GymMusicSynth.generate()
	var music_ms := Time.get_ticks_msec() - t0
	var base: PackedFloat32Array = stems["base"]
	var hype: PackedFloat32Array = stems["hype"]
	check(base.size() == hype.size(), "music stems same length")
	check(absi(base.size() - int(round(GymMusicSynth.loop_seconds() * GymDsp.RATE))) <= 1, "music loop length matches bars")
	check(GymDsp.peak(base) > 0.3 and GymDsp.peak(base) <= 1.0, "music base level ok")
	check(GymDsp.peak(hype) > 0.1, "music hype layer audible")
	# Seamless loop: last and first sample close together.
	check(absf(base[base.size() - 1] - base[0]) < 0.2, "music loop seam is smooth")
	var ms := GymMusicSynth.generate_streams()
	var bs: AudioStreamWAV = ms["base"]
	check(bs.loop_mode == AudioStreamWAV.LOOP_FORWARD, "music stream loops")

	# 3. Every event points at real sounds and valid buses.
	for ev in GymAudioEvents.EVENTS:
		var cfg: Dictionary = GymAudioEvents.EVENTS[ev]
		for s in cfg.get("synth", []):
			check(s in GymSfxSynth.SOUNDS, "%s uses known sound %s" % [ev, s])
		check(cfg.get("bus", "") in ["Music", "SFX", "Voice", "UI", "Ambience"], "%s has valid bus" % ev)

	# 4. The manager: buses, playback, cooldown, voice limit, 3D, settings.
	var mgr: Node = root.get_node_or_null("Audio")
	if mgr == null:
		mgr = load("res://modules/audio/audio/audio_manager.gd").new()
		mgr.name = "Audio"
		root.add_child(mgr)
	await process_frame
	for bus in ["Music", "SFX", "Voice", "UI", "Ambience"]:
		check(AudioServer.get_bus_index(bus) >= 0, "bus %s exists" % bus)
	check(mgr.is_sfx_ready, "sfx generated at startup")
	for ev in GymAudioEvents.EVENTS:
		var p: Node = mgr.play(ev)
		check(p != null, "play %s returns a player" % ev)
	check(mgr.play(&"plate_drop") == null, "cooldown blocks instant repeat")
	check(mgr.play(&"not_a_real_event") == null, "unknown event is ignored")
	await _wait_ms(200)
	var p3: Node = mgr.play(&"ragdoll_hit", Vector3(5, 0, 0))
	check(p3 is AudioStreamPlayer3D, "Vector3 position uses a 3D player (got %s)" % p3)
	# Voice limit: footstep max_voices = 8, cooldown 90ms.
	mgr.stop_all_sfx()
	mgr.events[&"footstep"]["cooldown_ms"] = 0
	var started := 0
	for i in 12:
		if mgr.play(&"footstep") != null:
			started += 1
	check(started == 8, "footstep voice limit is 8 (%d started)" % started)
	mgr.events[&"footstep"]["cooldown_ms"] = 90
	mgr.set_bus_volume("SFX", 0.5)
	check(absf(mgr.get_bus_volume("SFX") - 0.5) < 0.01, "bus volume round-trips")
	mgr.save_settings()
	mgr.set_bus_volume("SFX", 1.0)
	mgr.load_settings()
	check(absf(mgr.get_bus_volume("SFX") - 0.5) < 0.01, "settings save/load works")
	mgr.set_bus_volume("SFX", 1.0)
	mgr.save_settings()

	# Music generation finishes on the background thread and starts playing.
	mgr.play_music(0.0)
	var waited := 0.0
	while not mgr.is_music_ready and waited < 30.0:
		await create_timer(0.1).timeout
		waited += 0.1
	check(mgr.is_music_ready, "music generated on background thread")
	await process_frame
	check(mgr.is_music_playing(), "music plays once ready")
	mgr.set_music_intensity(1.0, 0.0)
	check(absf(mgr.get_music_intensity() - 1.0) < 0.001, "music intensity set")

	# Playlist: several different, finite tracks with real song forms.
	check(GymMusicTracks.count() >= 5, "playlist has at least 5 tracks")
	var lengths := {}
	var first_samples := []
	var moods := {}
	for i in GymMusicTracks.count():
		var st := GymMusicTracks.style_for(i)
		var tr := GymMusicSynth.generate(int(st["seed"]), st)
		var tb: PackedFloat32Array = tr["base"]
		check(tb.size() == (tr["hype"] as PackedFloat32Array).size(), "track %d stems same length" % i)
		check(GymDsp.peak(tb) > 0.3, "track %d audible" % i)
		check(tb.size() / GymDsp.RATE > 45.0, "track %d is long (%.0f s)" % [i, tb.size() / GymDsp.RATE])
		check(String(st["form"]).length() <= int(st["bars"]), "track %d form fits bars" % i)
		check(absf(tb[tb.size() - 1]) < 0.01, "track %d ends quietly" % i)
		lengths[tb.size()] = true
		first_samples.append(tb.slice(int(tb.size() * 0.3), int(tb.size() * 0.3) + 4000))
		moods[st["mood"]] = true
	check(lengths.size() >= 4, "tracks have varied lengths")
	check(moods.has("day") and moods.has("calm") and moods.has("night"), "tracks cover day, calm and night moods")
	for a in first_samples.size():
		for b in range(a + 1, first_samples.size()):
			check(first_samples[a] != first_samples[b], "tracks %d and %d differ" % [a, b])

	# Shuffle bag: all tracks before a repeat, never the same track twice in a row.
	var waited2 := 0.0
	while mgr._tracks.size() < GymMusicTracks.count() and waited2 < 60.0:
		await create_timer(0.2).timeout
		waited2 += 0.2
	var seen := {}
	var prev := -1
	var repeat_ok := true
	for k in GymMusicTracks.count() * 3:
		mgr._last_track = prev
		var pick: Dictionary = mgr._pick_track()
		if int(pick["index"]) == prev:
			repeat_ok = false
		if k < GymMusicTracks.count() * 2:
			seen[int(pick["index"])] = true
		prev = int(pick["index"])
	check(repeat_ok, "never the same track twice in a row")
	check(seen.size() == GymMusicTracks.count(), "every track gets played (shuffle bag)")
	mgr.set_music_mood("night", false)
	var night_ok := true
	for k in 12:
		var pk: Dictionary = mgr._pick_track()
		if pk["mood"] == "day":
			night_ok = false
	check(night_ok, "night mood never picks upbeat day tracks")
	mgr.set_music_mood("any", false)

	print("Music render time: %d ms" % music_ms)
	print("%d checks, %d failures" % [checks, failures])
	print("PASS" if failures == 0 else "FAILED")
	quit(0 if failures == 0 else 1)
