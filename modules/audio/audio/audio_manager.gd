extends Node
## Audio manager. Registered as the autoload "Audio", so any script can call:
##
##   Audio.play(&"plate_drop")                       # plain (UI-style) sound
##   Audio.play(&"ragdoll_hit", body.global_position) # 3D sound at a position
##   Audio.play(&"rep_grunt", null, {"pitch": 1.3})   # per-call overrides
##   Audio.play_music()                               # start the gym loop
##   Audio.set_music_intensity(1.0)                   # fade in the hype layer
##   Audio.set_bus_volume("SFX", 0.5)                 # settings menu sliders
##
## Co-op: sounds are local. To make everyone hear a sound, the networking code sends
## the event name in an RPC and each peer calls Audio.play() itself (see README).

signal sfx_ready
signal music_ready
signal event_played(event: StringName)

const BUSES := ["Music", "SFX", "Voice", "UI", "Ambience"]
const SETTINGS_PATH := "user://audio_settings.cfg"
const POOL_2D := 24
const POOL_3D := 32

var events: Dictionary = GymAudioEvents.EVENTS.duplicate(true)
var is_sfx_ready := false
var is_music_ready := false

var _streams: Dictionary = {}       # event -> Array[AudioStream]
var _last_played_ms: Dictionary = {} # event -> int
var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _music_base: AudioStreamPlayer
var _music_hype: AudioStreamPlayer
var _music_streams: Dictionary = {}   # the current track's {"base","hype"}
var _tracks: Array = []               # generated tracks: {"index","name","mood","streams"}
var _music_thread: Thread
var _music_wanted := false
var _music_mood := "any"              # "any" | "day" | "calm" | "night"
var _music_gap := false               # waiting in a quiet gap between tracks
var _music_epoch := 0                 # bumps to cancel a pending gap timer
var _music_bag: Array = []            # shuffled track indexes still to play
var _last_track := -1
var current_track_name := ""
signal music_track_changed(track_name: String)
var _intensity := 0.0
var _duck_db := 0.0
var _duck_tween: Tween
var _intensity_tween: Tween
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # keep UI sounds working while paused
	_rng.randomize()
	_ensure_buses()
	load_settings()
	_build_pools()
	_generate_sfx()
	_music_thread = Thread.new()
	_music_thread.start(_generate_music_threaded)


func _exit_tree() -> void:
	if _music_thread and _music_thread.is_started():
		_music_thread.wait_to_finish()


# --- Public API ----------------------------------------------------------------

## Plays an event. position: null for non-positional, or a Vector3 for 3D.
## overrides may contain volume_db, pitch, bus. Returns the player, or null if skipped.
func play(event: StringName, position: Variant = null, overrides: Dictionary = {}) -> Node:
	if not events.has(event):
		push_warning("Audio: unknown event '%s'" % event)
		return null
	var cfg: Dictionary = events[event]
	var variants: Array = _streams.get(event, [])
	if variants.is_empty():
		return null
	var now := Time.get_ticks_msec()
	var cooldown: int = cfg.get("cooldown_ms", 0)
	if _last_played_ms.has(event) and now - int(_last_played_ms[event]) < cooldown:
		return null
	if _count_playing(event) >= int(cfg.get("max_voices", 4)):
		return null
	_last_played_ms[event] = now

	var stream: AudioStream = variants[_rng.randi() % variants.size()]
	var pitch_range: Array = cfg.get("pitch", [1.0, 1.0])
	var pitch: float = overrides.get("pitch", _rng.randf_range(pitch_range[0], pitch_range[1]))
	var vol: float = overrides.get("volume_db", cfg.get("volume_db", 0.0))
	var bus: String = overrides.get("bus", cfg.get("bus", "SFX"))

	var player: Node
	if position is Vector3:
		var p3 := _grab_3d()
		p3.global_position = position
		p3.stream = stream
		p3.pitch_scale = pitch
		p3.volume_db = vol
		p3.bus = bus
		p3.set_meta("event", event)
		p3.play()
		player = p3
	else:
		var p2 := _grab_2d()
		p2.stream = stream
		p2.pitch_scale = pitch
		p2.volume_db = vol
		p2.bus = bus
		p2.set_meta("event", event)
		p2.play()
		player = p2

	if cfg.has("duck_music"):
		duck_music(float(cfg["duck_music"]), stream.get_length() / pitch)
	event_played.emit(event)
	return player


func has_event(event: StringName) -> bool:
	return events.has(event)


func stop_all_sfx() -> void:
	for p in _pool_2d:
		p.stop()
	for p in _pool_3d:
		p.stop()


func play_music(fade_in: float = 1.0) -> void:
	_music_wanted = true
	if not is_music_ready:
		return  # starts automatically when generation finishes
	if _music_base.playing or _music_gap:
		return
	_start_next_track(fade_in)


## Plays the next playlist track now (used at start, and after quiet gaps).
func _start_next_track(fade_in: float) -> void:
	var track := _pick_track()
	if track.is_empty():
		return
	_music_gap = false
	_last_track = int(track["index"])
	current_track_name = String(track["name"])
	_music_streams = track["streams"]
	_music_base.stream = _music_streams["base"]
	_music_hype.stream = _music_streams["hype"]
	_music_base.volume_db = -60.0
	_music_base.play()
	_music_hype.play()
	_apply_music_volumes()
	if fade_in > 0.0:
		var target := _music_base.volume_db
		_music_base.volume_db = -60.0
		create_tween().tween_property(_music_base, "volume_db", target, fade_in)
	music_track_changed.emit(current_track_name)


## Shuffle-bag pick: every track plays once before any repeats, never the same twice in a
## row, and tracks matching the mood are preferred.
func _pick_track() -> Dictionary:
	if _tracks.is_empty():
		return {}
	var usable: Array = []
	for t in _tracks:
		if _music_mood == "any" or t["mood"] == _music_mood or t["mood"] == "calm":
			usable.append(t)
	if usable.is_empty():
		usable = _tracks
	var fresh: Array = []
	for t in usable:
		if int(t["index"]) in _music_bag and int(t["index"]) != _last_track:
			fresh.append(t)
	if fresh.is_empty():
		_music_bag.clear()
		for t in _tracks:
			_music_bag.append(int(t["index"]))
		for t in usable:
			if int(t["index"]) != _last_track:
				fresh.append(t)
		if fresh.is_empty():
			fresh = usable
	var chosen: Dictionary = fresh[_rng.randi_range(0, fresh.size() - 1)]
	_music_bag.erase(int(chosen["index"]))
	return chosen


func _on_track_finished() -> void:
	if not _music_wanted or _music_gap:
		return
	# A quiet gap: 5-14 s of just gym sounds before the next track fades in.
	_music_gap = true
	_music_epoch += 1
	var epoch := _music_epoch
	var gap := _rng.randf_range(5.0, 14.0)
	get_tree().create_timer(gap).timeout.connect(func() -> void:
		if epoch == _music_epoch and _music_wanted and _music_gap:
			_music_gap = false
			_start_next_track(3.0))


## "day", "calm", "night" or "any". Takes effect at the next track; if the current track
## doesn't fit the new mood it fades out and a fitting one starts.
func set_music_mood(mood: String, switch_now: bool = true) -> void:
	if mood == _music_mood:
		return
	_music_mood = mood
	if not switch_now or not _music_base.playing:
		return
	for t in _tracks:
		if t["name"] == current_track_name:
			if mood == "any" or t["mood"] == mood or t["mood"] == "calm":
				return
	skip_music(2.0)


## Fades the current track out and starts the next one.
func skip_music(fade: float = 1.5) -> void:
	if not _music_wanted:
		return
	_music_epoch += 1
	var epoch := _music_epoch
	_music_gap = true
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_music_base, "volume_db", -60.0, fade)
	tw.tween_property(_music_hype, "volume_db", -60.0, fade)
	tw.chain().tween_callback(func() -> void:
		_music_base.stop()
		_music_hype.stop()
		if epoch == _music_epoch and _music_wanted:
			_music_gap = false
			_start_next_track(1.5))


func stop_music(fade_out: float = 1.0) -> void:
	_music_wanted = false
	_music_gap = false
	_music_epoch += 1
	if not _music_base.playing:
		return
	if fade_out <= 0.0:
		_music_base.stop()
		_music_hype.stop()
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_music_base, "volume_db", -60.0, fade_out)
	tw.tween_property(_music_hype, "volume_db", -60.0, fade_out)
	tw.chain().tween_callback(func() -> void:
		_music_base.stop()
		_music_hype.stop())


func is_music_playing() -> bool:
	return _music_base != null and _music_base.playing


## 0 = chill (base only), 1 = full hype layer. Use for heavy lifts, PR attempts, chaos.
func set_music_intensity(value: float, seconds: float = 1.5) -> void:
	value = clampf(value, 0.0, 1.0)
	if _intensity_tween:
		_intensity_tween.kill()
	if seconds <= 0.0:
		_intensity = value
		_apply_music_volumes()
		return
	_intensity_tween = create_tween()
	_intensity_tween.tween_method(func(v: float) -> void:
		_intensity = v
		_apply_music_volumes(), _intensity, value, seconds)


func get_music_intensity() -> float:
	return _intensity


## Dips the music by db for `hold` seconds, then recovers.
func duck_music(db: float, hold: float) -> void:
	if _duck_tween:
		_duck_tween.kill()
	_duck_tween = create_tween()
	_duck_tween.tween_method(_set_duck, _duck_db, db, 0.12)
	_duck_tween.tween_interval(maxf(0.0, hold - 0.5))
	_duck_tween.tween_method(_set_duck, db, 0.0, 0.8)


## linear 0..1 (what a settings slider gives you).
func set_bus_volume(bus: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		push_warning("Audio: no bus '%s'" % bus)
		return
	linear = clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(idx, linear <= 0.0001)


func get_bus_volume(bus: String) -> float:
	var idx := AudioServer.get_bus_index(bus)
	if idx < 0:
		return 0.0
	if AudioServer.is_bus_mute(idx):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(idx))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for bus in ["Master"] + BUSES:
		cfg.set_value("volume", bus, get_bus_volume(bus))
	cfg.save(SETTINGS_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	for bus in ["Master"] + BUSES:
		if cfg.has_section_key("volume", bus):
			set_bus_volume(bus, float(cfg.get_value("volume", bus)))


## Replace an event's sounds at runtime (e.g. from a mod or a DLC pack).
func register_streams(event: StringName, streams: Array, cfg: Dictionary = {}) -> void:
	if not events.has(event):
		events[event] = {"bus": "SFX", "volume_db": 0.0, "pitch": [1.0, 1.0], "cooldown_ms": 0, "max_voices": 4}
	for k in cfg:
		events[event][k] = cfg[k]
	_streams[event] = streams


# --- Internals -------------------------------------------------------------------

func _ensure_buses() -> void:
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, "Master")
	# A gentle limiter on Master so 4 players of chaos can't clip.
	var master := AudioServer.get_bus_index("Master")
	var has_limiter := false
	for i in AudioServer.get_bus_effect_count(master):
		if AudioServer.get_bus_effect(master, i) is AudioEffectHardLimiter:
			has_limiter = true
	if not has_limiter:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -0.5
		AudioServer.add_bus_effect(master, lim)


func _build_pools() -> void:
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.name = "Sfx2D_%d" % i
		add_child(p)
		_pool_2d.append(p)
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		p.name = "Sfx3D_%d" % i
		p.unit_size = 6.0
		p.max_distance = 60.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_pool_3d.append(p)
	_music_base = AudioStreamPlayer.new()
	_music_base.name = "MusicBase"
	_music_base.bus = "Music"
	add_child(_music_base)
	_music_hype = AudioStreamPlayer.new()
	_music_hype.name = "MusicHype"
	_music_hype.bus = "Music"
	add_child(_music_hype)
	_music_base.finished.connect(_on_track_finished)


func _grab_2d() -> AudioStreamPlayer:
	for p in _pool_2d:
		if not p.playing:
			return p
	# All busy: steal the one closest to finishing.
	var best := _pool_2d[0]
	for p in _pool_2d:
		if p.get_playback_position() > best.get_playback_position():
			best = p
	best.stop()
	return best


func _grab_3d() -> AudioStreamPlayer3D:
	for p in _pool_3d:
		if not p.playing:
			return p
	var best := _pool_3d[0]
	for p in _pool_3d:
		if p.get_playback_position() > best.get_playback_position():
			best = p
	best.stop()
	return best


func _count_playing(event: StringName) -> int:
	var c := 0
	for p in _pool_2d:
		if p.playing and p.get_meta("event", &"") == event:
			c += 1
	for p in _pool_3d:
		if p.playing and p.get_meta("event", &"") == event:
			c += 1
	return c


func _generate_sfx() -> void:
	var t0 := Time.get_ticks_msec()
	var cache: Dictionary = {}  # "sound:seed" -> buffer, shared between events
	for event in events:
		var cfg: Dictionary = events[event]
		var from_files := _load_files(cfg.get("files", []))
		if not from_files.is_empty():
			_streams[event] = from_files
			continue
		var list: Array = []
		for v in int(cfg.get("variants", 1)):
			var mixed := PackedFloat32Array()
			for sound in cfg.get("synth", []):
				var key := "%s:%d" % [sound, v]
				if not cache.has(key):
					cache[key] = GymSfxSynth.generate(sound, v + 1)
				var buf: PackedFloat32Array = cache[key]
				if buf.size() > mixed.size():
					var old := mixed.size()
					mixed.resize(buf.size())
					for i in range(old, mixed.size()):
						mixed[i] = 0.0
				GymDsp.mix_into(mixed, buf, 0, 1.0)
			if mixed.size() > 0:
				list.append(GymDsp.to_stream(GymDsp.normalize(mixed)))
		_streams[event] = list
	is_sfx_ready = true
	print("Audio: generated %d events in %d ms" % [_streams.size(), Time.get_ticks_msec() - t0])
	sfx_ready.emit()


func _load_files(paths: Array) -> Array:
	var out: Array = []
	for path in paths:
		if ResourceLoader.exists(path):
			var s := load(path) as AudioStream
			if s:
				out.append(s)
	return out


func _generate_music_threaded() -> void:
	# One track at a time, so music can start as soon as the first one is done.
	for i in GymMusicTracks.count():
		var t0 := Time.get_ticks_msec()
		var style := GymMusicTracks.style_for(i)
		var streams := GymMusicSynth.generate_streams(int(style.get("seed", 7)), style)
		_on_track_generated.call_deferred(i, streams, Time.get_ticks_msec() - t0)


func _on_track_generated(index: int, streams: Dictionary, ms: int) -> void:
	var style := GymMusicTracks.style_for(index)
	_tracks.append({"index": index, "name": style["name"], "mood": style["mood"], "streams": streams})
	_music_bag.append(index)
	print("Audio: generated track '%s' (%.0f s) in %d ms" % [style["name"], GymMusicSynth.loop_seconds(style), ms])
	if index == GymMusicTracks.count() - 1:
		_music_thread.wait_to_finish()
	if not is_music_ready:
		is_music_ready = true
		music_ready.emit()
		if _music_wanted:
			play_music()


func _set_duck(db: float) -> void:
	_duck_db = db
	_apply_music_volumes()


func _apply_music_volumes() -> void:
	if _music_base == null:
		return
	_music_base.volume_db = _duck_db
	_music_hype.volume_db = linear_to_db(maxf(_intensity, 0.0001)) + _duck_db
