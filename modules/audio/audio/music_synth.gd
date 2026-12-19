class_name GymMusicSynth
extends RefCounted
## Procedural placeholder gym music. One generator, many "styles" (see music_tracks.gd):
## each style has its own tempo, key, chords, drum groove and song form, so the game can
## play a playlist of different tracks instead of one looping 16 seconds.
## Renders two stems of the same length so the game can crossfade them:
##   base  = drums + bass + chord stabs + pad (always playing)
##   hype  = lead arpeggio + extra percussion (fade in for big lifts / PR attempts)
## With an empty style you get the original 8-bar loop (loops seamlessly).
##
## Song form: one letter per bar in style["form"] (repeated/padded to style["bars"]):
##   i = intro  (pad + hats only)      v = verse   (drums + bass + pad)
##   c = chorus (everything)           b = breakdown (pad + soft bass, no drums)

const D = preload("res://modules/audio/audio/dsp.gd")

const BPM := 124.0
const BARS := 8
## A minor, Am - F - C - G (two bars each = 8 bars). MIDI note numbers.
const CHORDS := [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]]
const BASS_ROOTS := [45, 41, 36, 43]
const LEAD_SCALE := [69, 72, 74, 76, 79, 81]  # A minor pentatonic, upper octave

const DEFAULT_STYLE := {
	"bpm": BPM,
	"bars": BARS,
	"chords": CHORDS,
	"bass_roots": BASS_ROOTS,
	"scale": LEAD_SCALE,
	"chord_bars": 2,         # bars each chord lasts
	"drums": "four",         # four | half | boom | none
	"form": "c",             # see header
	"pad": 0.0,              # pad level (0 = no pad)
	"stabs": 1.0,            # chord stab level
	"bass": "offbeat",       # offbeat | walk | long
	"lead_pattern": [0, 2, 4, 2, 5, 4, 2, 1],
	"lead_rest": 0.12,
	"swing": 0.0,            # 0..0.3 delays off 16ths
	"loop": true,
}


static func style_with_defaults(style: Dictionary) -> Dictionary:
	var s: Dictionary = DEFAULT_STYLE.duplicate(true)
	for k in style:
		s[k] = style[k]
	return s


static func beat_seconds(bpm: float = BPM) -> float:
	return 60.0 / bpm


static func loop_seconds(style: Dictionary = {}) -> float:
	var s := style_with_defaults(style)
	return beat_seconds(float(s["bpm"])) * 4.0 * int(s["bars"])


static func midi_hz(note: float) -> float:
	return 440.0 * pow(2.0, (note - 69.0) / 12.0)


## Returns {"base": AudioStreamWAV, "hype": AudioStreamWAV}.
static func generate_streams(seed_value: int = 7, style: Dictionary = {}) -> Dictionary:
	var s := style_with_defaults(style)
	var stems := generate(seed_value, style)
	var loop: bool = s["loop"]
	return {
		"base": D.to_stream(stems["base"], loop),
		"hype": D.to_stream(stems["hype"], loop),
	}


static func _form_at(form: String, bar: int) -> String:
	if form.is_empty():
		return "c"
	return form[mini(bar, form.length() - 1)] if bar < form.length() else form[form.length() - 1]


## Returns {"base": PackedFloat32Array, "hype": PackedFloat32Array}.
static func generate(seed_value: int = 7, style: Dictionary = {}) -> Dictionary:
	var st := style_with_defaults(style)
	var bpm: float = st["bpm"]
	var bars: int = st["bars"]
	var chords: Array = st["chords"]
	var roots: Array = st["bass_roots"]
	var scale: Array = st["scale"]
	var chord_bars: int = st["chord_bars"]
	var drums: String = st["drums"]
	var form: String = st["form"]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var beat := beat_seconds(bpm)
	var n := int(round(beat * 4.0 * bars * D.RATE))
	var base := PackedFloat32Array()
	base.resize(n)
	base.fill(0.0)
	var hype := base.duplicate()

	var kick := _kick()
	var snare := _snare(rng)
	var hat := _hat(rng, 0.05)
	var open_hat := _hat(rng, 0.18)
	var clap := _snare(rng)
	var swing_samples := int(float(st["swing"]) * 0.25 * beat * D.RATE)

	var beats := bars * 4
	for b in beats:
		var bar := b / 4
		var f := _form_at(form, bar)
		var t := int(b * beat * D.RATE)
		var play_drums := drums != "none" and f != "b"
		if not play_drums:
			continue
		var light := f == "i"  # intro: just hats
		var in_bar := b % 4
		match drums:
			"four":
				if not light:
					D.mix_into(base, kick, t, 1.0, true)
					if b % 2 == 1:
						D.mix_into(base, snare, t, 0.55, true)
			"half":
				if not light and (in_bar == 0 or (in_bar == 2 and bar % 2 == 1)):
					D.mix_into(base, kick, t, 0.9, true)
				if not light and in_bar == 2:
					D.mix_into(base, snare, t, 0.5, true)
			"boom":
				if not light and in_bar == 0:
					D.mix_into(base, kick, t, 1.0, true)
				if not light and in_bar == 1:
					D.mix_into(base, kick, t + int(0.5 * beat * D.RATE), 0.7, true)
				if not light and in_bar == 3:
					D.mix_into(base, snare, t, 0.5, true)
		# Off-beat open hat (the classic workout "tss").
		D.mix_into(base, open_hat, t + int(0.5 * beat * D.RATE), 0.22 if drums == "four" else 0.12, true)
		# 16th closed hats (8ths for the relaxed grooves).
		for sub in 4:
			if drums != "four" and sub % 2 == 1:
				continue
			if sub != 2:
				var swing := swing_samples if sub % 2 == 1 else 0
				D.mix_into(base, hat, t + int(sub * 0.25 * beat * D.RATE) + swing, 0.12 if sub % 2 == 0 else 0.07, true)

	# Sidechain-style pumping envelope (music "breathes" with the kick).
	var pump := PackedFloat32Array()
	pump.resize(n)
	var beat_len := beat * D.RATE
	var pump_amt := 0.65 if drums == "four" else 0.3
	for i in n:
		var since := fmod(float(i), beat_len) / D.RATE
		pump[i] = 1.0 - pump_amt * exp(-since * 9.0)

	# Bass.
	var bass_buf := PackedFloat32Array()
	bass_buf.resize(n)
	bass_buf.fill(0.0)
	var bass_kind: String = st["bass"]
	for b in beats:
		var bar := b / 4
		var f := _form_at(form, bar)
		if f == "i":
			continue
		var chord_i := (bar / chord_bars) % chords.size()
		var root: int = roots[chord_i]
		var soft := 0.6 if f == "b" else 1.0
		match bass_kind:
			"offbeat":
				var t := int((b + 0.5) * beat * D.RATE)
				D.mix_into(bass_buf, _bass_note(midi_hz(root), beat * 0.45), t, soft, true)
				if b % 4 == 3:
					D.mix_into(bass_buf, _bass_note(midi_hz(root + 12), beat * 0.2), t + int(0.25 * beat * D.RATE), 0.6 * soft, true)
			"walk":
				# Quarter-note walk: root, fifth, octave, fifth.
				var steps := [0, 7, 12, 7]
				var t2 := int(b * beat * D.RATE)
				D.mix_into(bass_buf, _bass_note(midi_hz(root + steps[b % 4]), beat * 0.8), t2, 0.8 * soft, true)
			"long":
				if b % 4 == 0:
					D.mix_into(bass_buf, _bass_note(midi_hz(root), beat * 3.6), int(b * beat * D.RATE), 0.9 * soft, true)
	for i in n:
		base[i] += bass_buf[i] * pump[i] * 0.6

	# Chord stabs on the "and" of 2 and 4 (chorus/verse only).
	var stab_level: float = st["stabs"]
	var chord_buf := PackedFloat32Array()
	chord_buf.resize(n)
	chord_buf.fill(0.0)
	if stab_level > 0.0:
		for bar in bars:
			var f := _form_at(form, bar)
			if f == "i" or f == "b":
				continue
			var chord: Array = chords[(bar / chord_bars) % chords.size()]
			var stab_beats := [1.5, 3.5] if f == "c" else [3.5]
			for stab_beat in stab_beats:
				var t := int((bar * 4 + stab_beat) * beat * D.RATE)
				for note in chord:
					D.mix_into(chord_buf, _saw_stab(midi_hz(note), beat * 0.35, rng), t, 0.3 * stab_level, true)
		chord_buf = D.lowpass(chord_buf, 2200.0)
		for i in n:
			base[i] += chord_buf[i] * pump[i] * 0.8

	# Pad: soft sustained chords, one per bar, for the calmer tracks.
	var pad_level: float = st["pad"]
	if pad_level > 0.0:
		var pad_buf := PackedFloat32Array()
		pad_buf.resize(n)
		pad_buf.fill(0.0)
		for bar in bars:
			var chord2: Array = chords[(bar / chord_bars) % chords.size()]
			var tp := int(bar * 4 * beat * D.RATE)
			for note in chord2:
				D.mix_into(pad_buf, _pad_note(midi_hz(note), beat * 4.2), tp, 0.28, true)
		pad_buf = D.lowpass(pad_buf, 1800.0)
		for i in n:
			base[i] += pad_buf[i] * pad_level

	# Hype stem: 16th-note lead arpeggio + claps on every beat (not in intro/breakdown).
	var lead_buf := PackedFloat32Array()
	lead_buf.resize(n)
	lead_buf.fill(0.0)
	var pattern: Array = st["lead_pattern"]
	var lead_rest: float = st["lead_rest"]
	for step in beats * 4:
		var bar := step / 16
		var f := _form_at(form, bar)
		if f == "i" or f == "b":
			continue
		var chord_i := (bar / chord_bars) % chords.size()
		var shift: int = int(roots[chord_i]) - int(roots[0])  # follow the chords loosely
		var deg: int = pattern[step % pattern.size()]
		var note: int = int(scale[deg % scale.size()]) + shift
		if rng.randf() < lead_rest:
			continue  # a few rests keep it from sounding like a ringtone
		var t := int(step * 0.25 * beat * D.RATE)
		D.mix_into(lead_buf, _square_pluck(midi_hz(note), beat * 0.22), t, 0.35, true)
	for b in beats:
		if _form_at(form, b / 4) == "c" and drums != "none":
			D.mix_into(lead_buf, clap, int(b * beat * D.RATE), 0.25, true)
	for i in n:
		hype[i] += lead_buf[i] * (0.5 + 0.5 * pump[i])

	# Master both stems with the same gain so they sit together.
	var p := maxf(D.peak(base), D.peak(hype))
	var g := 0.8 / maxf(p, 0.0001)
	base = D.saturate(D.multiply(base, g), 1.2)
	hype = D.saturate(D.multiply(hype, g), 1.2)
	if not bool(st["loop"]):
		# A track that ends: soften the start and fade the very end.
		for i in mini(400, n):
			base[i] *= float(i) / 400.0
			hype[i] *= float(i) / 400.0
		var fade := mini(int(D.RATE * 0.6), n)
		for i in fade:
			var k := float(i) / fade
			base[n - 1 - i] *= k
			hype[n - 1 - i] *= k
	return {"base": base, "hype": hype}


static func _pad_note(f: float, seconds: float) -> PackedFloat32Array:
	var out := D.buffer(seconds)
	for i in out.size():
		var t := float(i) / D.RATE
		var env := minf(1.0, t / 0.7) * minf(1.0, (seconds - t) / 0.6)
		out[i] = (sin(TAU * f * t) + 0.35 * sin(TAU * f * 2.0 * t + 0.4) + 0.2 * sin(TAU * f * 1.004 * t)) * env * 0.5
	return out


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
