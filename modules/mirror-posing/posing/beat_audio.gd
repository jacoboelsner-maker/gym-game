extends Node
## Placeholder music: a kick, hi-hat and hit sounds made in code, so the
## minigame needs no audio files. Replace with a real track from the sound thread.

var _players: Array = []
var _next := 0
var _sounds := {}


func _ready() -> void:
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_sounds["kick"] = _tone(110.0, 0.18, 0.8, 0.0, 40.0)
	_sounds["kick_accent"] = _tone(140.0, 0.22, 0.95, 0.0, 30.0)
	_sounds["hat"] = _tone(0.0, 0.05, 0.25, 1.0, 0.0)
	_sounds["perfect"] = _tone(880.0, 0.12, 0.35, 0.0, 0.0)
	_sounds["good"] = _tone(660.0, 0.1, 0.3, 0.0, 0.0)
	_sounds["miss"] = _tone(90.0, 0.25, 0.4, 0.3, 0.0)
	_sounds["cheer"] = _tone(0.0, 0.6, 0.15, 1.0, 0.0)


func play(sound: String) -> void:
	if not _sounds.has(sound) or _players.is_empty():
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _sounds[sound]
	p.play()


## freq 0 with noise 1 gives a hiss. sweep drops the pitch for a kick drum.
func _tone(freq: float, dur: float, vol: float, noise: float, sweep: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(freq * 1000.0 + dur * 100.0)
	var phase := 0.0
	for i in n:
		var t := float(i) / rate
		var env := exp(-t * (6.0 / dur))
		var f := freq * (1.0 + sweep * exp(-t * 40.0) * 0.1)
		phase += TAU * f / rate
		var v := sin(phase) * (1.0 - noise) + rng.randf_range(-1.0, 1.0) * noise
		data.encode_s16(i * 2, int(clampf(v * env * vol, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w
