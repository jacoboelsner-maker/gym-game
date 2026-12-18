class_name GymMusicSynth
extends RefCounted
## Procedural placeholder gym music: a bouncy, slightly dumb workout loop.
## Renders two stems of the same length so the game can crossfade them:
##   base  = drums + bass + chord stabs (always playing)
##   hype  = lead arpeggio + extra percussion (fade in for big lifts / PR attempts)
## Both loop seamlessly (note tails wrap around to the start).

const D = preload("res://modules/audio/audio/dsp.gd")

const BPM := 124.0
const BARS := 8
## A minor, Am - F - C - G (two bars each = 8 bars). MIDI note numbers.
const CHORDS := [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]]
const BASS_ROOTS := [45, 41, 36, 43]
const LEAD_SCALE := [69, 72, 74, 76, 79, 81]  # A minor pentatonic, upper octave


static func beat_seconds() -> float:
	return 60.0 / BPM


static func loop_seconds() -> float:
	return beat_seconds() * 4.0 * BARS


static func midi_hz(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)


## Returns {"base": AudioStreamWAV, "hype": AudioStreamWAV}.
static func generate_streams(seed_value: int = 7) -> Dictionary:
	var stems := generate(seed_value)
	return {
		"base": D.to_stream(stems["base"], true),
		"hype": D.to_stream(stems["hype"], true),
	}


## Returns {"base": PackedFloat32Array, "hype": PackedFloat32Array}.
static func generate(seed_value: int = 7) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var n := int(round(loop_seconds() * D.RATE))
	var beat := beat_seconds()
	var base := PackedFloat32Array()
	base.resize(n)
	base.fill(0.0)
	var hype := base.duplicate()

	var kick := _kick()
	var snare := _snare(rng)
	var hat := _hat(rng, 0.05)
	var open_hat := _hat(rng, 0.18)
	var clap := _snare(rng)

	var beats := BARS * 4
	for b in beats:
		var t := int(b * beat * D.RATE)
		D.mix_into(base, kick, t, 1.0, true)
		if b % 2 == 1:
			D.mix_into(base, snare, t, 0.55, true)
		# Off-beat open hat (the classic workout "tss").
		D.mix_into(base, open_hat, t + int(0.5 * beat * D.RATE), 0.22, true)
		# 16th closed hats.
		for s in 4:
			if s != 2:
				D.mix_into(base, hat, t + int(s * 0.25 * beat * D.RATE), 0.12 if s % 2 == 0 else 0.07, true)

	# Sidechain-style pumping envelope (music "breathes" with the kick).
	var pump := PackedFloat32Array()
	pump.resize(n)
	var beat_len := beat * D.RATE
	for i in n:
		var since := fmod(float(i), beat_len) / D.RATE
		pump[i] = 1.0 - 0.65 * exp(-since * 9.0)

	# Bass: off-beat 8ths on the chord root, plus a ghost on the beat.
	var bass_buf := PackedFloat32Array()
	bass_buf.resize(n)
	bass_buf.fill(0.0)
	for b in beats:
		var chord_i := (b / 8) % CHORDS.size()
		var root: int = BASS_ROOTS[chord_i]
		var t := int((b + 0.5) * beat * D.RATE)
		D.mix_into(bass_buf, _bass_note(midi_hz(root), beat * 0.45), t, 1.0, true)
		if b % 4 == 3:
			D.mix_into(bass_buf, _bass_note(midi_hz(root + 12), beat * 0.2), t + int(0.25 * beat * D.RATE), 0.6, true)
	for i in n:
		base[i] += bass_buf[i] * pump[i] * 0.6

	# Chord stabs on the "and" of 2 and 4, plus a sustained pad underneath.
	var chord_buf := PackedFloat32Array()
	chord_buf.resize(n)
	chord_buf.fill(0.0)
	for bar in BARS:
		var chord: Array = CHORDS[(bar / 2) % CHORDS.size()]
		for stab_beat in [1.5, 3.5]:
			var t := int((bar * 4 + stab_beat) * beat * D.RATE)
			for note in chord:
				D.mix_into(chord_buf, _saw_stab(midi_hz(note), beat * 0.35, rng), t, 0.3, true)
	chord_buf = D.lowpass(chord_buf, 2200.0)
	for i in n:
		base[i] += chord_buf[i] * pump[i] * 0.8

	# Hype stem: 16th-note lead arpeggio + claps on every beat.
	var lead_buf := PackedFloat32Array()
	lead_buf.resize(n)
	lead_buf.fill(0.0)
	var pattern := [0, 2, 4, 2, 5, 4, 2, 1]
	for step in beats * 4:
		var bar := step / 16
		var shift: int = [0, -4, -9, -2][(bar / 2) % 4]  # follow the chords loosely
		var deg: int = pattern[step % pattern.size()]
		var note: int = LEAD_SCALE[deg] + shift
		if rng.randf() < 0.12:
			continue  # a few rests keep it from sounding like a ringtone
		var t := int(step * 0.25 * beat * D.RATE)
		D.mix_into(lead_buf, _square_pluck(midi_hz(note), beat * 0.22), t, 0.35, true)
	for b in beats:
		D.mix_into(lead_buf, clap, int(b * beat * D.RATE), 0.25, true)
	for i in n:
		hype[i] += lead_buf[i] * (0.5 + 0.5 * pump[i])

	# Master both stems with the same gain so they sit together.
	var p := maxf(D.peak(base), D.peak(hype))
	var g := 0.8 / maxf(p, 0.0001)
	base = D.saturate(D.multiply(base, g), 1.2)
	hype = D.saturate(D.multiply(hype, g), 1.2)
	return {"base": base, "hype": hype}


static func _kick() -> PackedFloat32Array:
	var out := D.buffer(0.32)
	var phase := 0.0
	for i in out.size():
		var t := float(i) / D.RATE
		var f := 48.0 + 110.0 * exp(-t * 30.0)
		phase += TAU * f / D.RATE
		out[i] = sin(phase) * exp(-t * 9.0)
	return D.saturate(out, 2.0)


static func _snare(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.bandpass(D.noise(0.2, rng), 2500.0, 0.7)
	D.apply_decay(out, 22.0, 0.001)
	for i in out.size():
		var t := float(i) / D.RATE
		out[i] += 0.5 * sin(TAU * 190.0 * t) * exp(-t * 30.0)
	return out


static func _hat(rng: RandomNumberGenerator, seconds: float) -> PackedFloat32Array:
	var out := D.highpass(D.noise(seconds, rng), 6000.0)
	D.apply_decay(out, 4.0 / seconds, 0.0005)
	return out


static func _bass_note(f: float, seconds: float) -> PackedFloat32Array:
	var out := D.buffer(seconds)
	var phase := 0.0
	for i in out.size():
		var t := float(i) / D.RATE
		phase = fmod(phase + f / D.RATE, 1.0)
		var saw := 2.0 * phase - 1.0
		var sub := sin(TAU * f * t)
		out[i] = (0.5 * saw + 0.8 * sub) * minf(1.0, t / 0.004) * minf(1.0, (seconds - t) / 0.02)
	return D.lowpass(out, 500.0)


static func _saw_stab(f: float, seconds: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.buffer(seconds)
	var p1 := rng.randf()
	var p2 := rng.randf()
	for i in out.size():
		var t := float(i) / D.RATE
		p1 = fmod(p1 + f * 1.003 / D.RATE, 1.0)
		p2 = fmod(p2 + f * 0.997 / D.RATE, 1.0)
		out[i] = ((2.0 * p1 - 1.0) + (2.0 * p2 - 1.0)) * 0.5 * minf(1.0, t / 0.005) * exp(-t * 7.0)
	D.fade_out(out, 0.02)
	return out


static func _square_pluck(f: float, seconds: float) -> PackedFloat32Array:
	var out := D.buffer(seconds)
	var phase := 0.0
	for i in out.size():
		var t := float(i) / D.RATE
		phase = fmod(phase + f / D.RATE, 1.0)
		var sq := 1.0 if phase < 0.5 else -1.0
		out[i] = sq * minf(1.0, t / 0.003) * exp(-t * 14.0)
	D.fade_out(out, 0.01)
	return D.lowpass(out, 3500.0)
