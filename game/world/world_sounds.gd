class_name WorldSounds
extends RefCounted
## Tiny code-made ambience sounds (no files, nothing to license): bird chirps,
## a cricket bed for night, a soft breeze bed for day, and a car engine hum.

const RATE := 22050


static func chirp(seed_value: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var notes := rng.randi_range(1, 4)
	var base := rng.randf_range(2600.0, 4200.0)
	var out := PackedFloat32Array()
	for n in notes:
		var dur := rng.randf_range(0.05, 0.13)
		var f0 := base * rng.randf_range(0.85, 1.2)
		var f1 := f0 * rng.randf_range(0.7, 1.5)
		var phase := 0.0
		var count := int(dur * RATE)
		for i in count:
			var t := float(i) / count
			var f := lerpf(f0, f1, t) + sin(t * 60.0) * 120.0
			phase += TAU * f / RATE
			var env := sin(PI * t)
			out.append(sin(phase) * env * env * 0.5)
		var gap := int(rng.randf_range(0.03, 0.09) * RATE)
		for i in gap:
			out.append(0.0)
	return _stream(out, false)


static func crickets() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var secs := 4.0
	var count := int(secs * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	# A few crickets at different pitches and rhythms, all looping cleanly.
	for c in 4:
		var f := rng.randf_range(4200.0, 5200.0)
		var rate := float(rng.randi_range(2, 4)) / secs * 4.0   # chirp trains per second, divides loop
		var amp := rng.randf_range(0.08, 0.16)
		var off := rng.randf()
		for i in count:
			var t := float(i) / RATE
			var train := fposmod(t * rate + off, 1.0)
			var gate := 0.0
			if train < 0.35:
				# three quick pulses per train
				var pulse := fposmod(train / 0.35 * 3.0, 1.0)
				gate = sin(PI * pulse)
			out[i] += sin(TAU * f * t) * gate * amp
	return _stream(out, true)


static func breeze() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var secs := 6.0
	var count := int(secs * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	var lp := 0.0
	var lp2 := 0.0
	for i in count:
		var n := rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.05
		lp2 += (lp - lp2) * 0.05
		var t := float(i) / count
		var swell := 0.6 + 0.4 * sin(TAU * t) * sin(TAU * t * 2.0 + 1.0)
		out[i] = lp2 * swell * 2.2
	# crossfade the ends so it loops without a click
	var fade := int(0.3 * RATE)
	for i in fade:
		var a := float(i) / fade
		out[i] = out[i] * a + out[count - fade + i] * (1.0 - a)
	out.resize(count - fade)
	return _stream(out, true)


static func engine() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var count := RATE   # 1 s loop, 46 Hz fits whole cycles
	var out := PackedFloat32Array()
	out.resize(count)
	var lp := 0.0
	for i in count:
		var t := float(i) / RATE
		var saw := fposmod(t * 46.0, 1.0) * 2.0 - 1.0
		var n := rng.randf_range(-1.0, 1.0)
		lp += (n - lp) * 0.08
		out[i] = saw * 0.25 + sin(TAU * 92.0 * t) * 0.15 + lp * 0.5
	return _stream(out, true)


static func honk() -> AudioStreamWAV:
	var count := int(0.45 * RATE)
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		var t := float(i) / RATE
		var env := minf(1.0, t * 40.0) * minf(1.0, (0.45 - t) * 20.0)
		var s := 0.0
		for f in [392.0, 494.0]:
			s += (fposmod(t * f, 1.0) * 2.0 - 1.0) * 0.3
		out[i] = clampf(s * 1.6, -0.8, 0.8) * env
	return _stream(out, false)


static func _stream(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = samples.size()
	return s
