class_name GymDsp
extends RefCounted
## Small DSP helpers used by the procedural sound and music generators.
## Everything works on mono PackedFloat32Array buffers in the range -1..1.

const RATE := 22050  # Placeholder audio is 22.05 kHz mono: cheap to generate, fine for a prototype.


static func buffer(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	b.fill(0.0)
	return b


static func noise(seconds: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := buffer(seconds)
	for i in b.size():
		b[i] = rng.randf_range(-1.0, 1.0)
	return b


## One-pole low-pass filter.
static func lowpass(x: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var y := PackedFloat32Array()
	y.resize(x.size())
	var a: float = 1.0 - exp(-TAU * cutoff / RATE)
	var s := 0.0
	for i in x.size():
		s += a * (x[i] - s)
		y[i] = s
	return y


## One-pole high-pass filter.
static func highpass(x: PackedFloat32Array, cutoff: float) -> PackedFloat32Array:
	var lp := lowpass(x, cutoff)
	var y := PackedFloat32Array()
	y.resize(x.size())
	for i in x.size():
		y[i] = x[i] - lp[i]
	return y


## RBJ biquad band-pass (constant 0 dB peak gain).
static func bandpass(x: PackedFloat32Array, freq: float, q: float) -> PackedFloat32Array:
	var w0: float = TAU * freq / RATE
	var alpha: float = sin(w0) / (2.0 * q)
	var a0: float = 1.0 + alpha
	var b0: float = alpha / a0
	var b2: float = -alpha / a0
	var a1: float = -2.0 * cos(w0) / a0
	var a2: float = (1.0 - alpha) / a0
	var y := PackedFloat32Array()
	y.resize(x.size())
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in x.size():
		var xn: float = x[i]
		var yn: float = b0 * xn + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = xn
		y2 = y1
		y1 = yn
		y[i] = yn
	return y


## Band-pass whose centre frequency follows a Callable(t: float) -> float.
## Coefficients are refreshed every 32 samples to keep GDScript fast.
static func sweep_bandpass(x: PackedFloat32Array, freq_at: Callable, q: float) -> PackedFloat32Array:
	var y := PackedFloat32Array()
	y.resize(x.size())
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	var b0 := 0.0
	var b2 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	for i in x.size():
		if i % 32 == 0:
			var f: float = clampf(freq_at.call(float(i) / RATE), 40.0, RATE * 0.45)
			var w0: float = TAU * f / RATE
			var alpha: float = sin(w0) / (2.0 * q)
			var a0: float = 1.0 + alpha
			b0 = alpha / a0
			b2 = -alpha / a0
			a1 = -2.0 * cos(w0) / a0
			a2 = (1.0 - alpha) / a0
		var xn: float = x[i]
		var yn: float = b0 * xn + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = xn
		y2 = y1
		y1 = yn
		y[i] = yn
	return y


## Adds src into dst starting at sample offset, scaled by gain.
## With wrap = true, samples past the end wrap to the start (for seamless loops).
static func mix_into(dst: PackedFloat32Array, src: PackedFloat32Array, offset: int, gain: float = 1.0, wrap: bool = false) -> void:
	var n := dst.size()
	for i in src.size():
		var j := offset + i
		if j >= n:
			if not wrap:
				return
			j = j % n
		dst[j] += src[i] * gain


static func multiply(x: PackedFloat32Array, gain: float) -> PackedFloat32Array:
	var y := x.duplicate()
	for i in y.size():
		y[i] *= gain
	return y


## Exponential decay envelope multiplied in place; also applies a short attack to avoid clicks.
static func apply_decay(x: PackedFloat32Array, decay_per_sec: float, attack_sec: float = 0.002) -> void:
	var attack := maxi(1, int(attack_sec * RATE))
	for i in x.size():
		var t := float(i) / RATE
		var e: float = exp(-decay_per_sec * t)
		if i < attack:
			e *= float(i) / attack
		x[i] *= e


## Short linear fade at the end so one-shots never end on a click.
static func fade_out(x: PackedFloat32Array, seconds: float = 0.01) -> void:
	var n := mini(x.size(), int(seconds * RATE))
	for k in n:
		x[x.size() - 1 - k] *= float(k) / n


static func peak(x: PackedFloat32Array) -> float:
	var p := 0.0
	for v in x:
		p = maxf(p, absf(v))
	return p


## Scales the buffer so its loudest sample hits target (default about -1 dBFS).
static func normalize(x: PackedFloat32Array, target: float = 0.89) -> PackedFloat32Array:
	var p := peak(x)
	if p < 0.000001:
		return x
	return multiply(x, target / p)


## Soft clip (tanh-like) for a bit of punch without hard clipping.
static func saturate(x: PackedFloat32Array, drive: float) -> PackedFloat32Array:
	var y := PackedFloat32Array()
	y.resize(x.size())
	for i in x.size():
		var v: float = x[i] * drive
		y[i] = v / (1.0 + absf(v))
	return y


## Packs a float buffer into a 16-bit mono AudioStreamWAV.
static func to_stream(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = bytes
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = samples.size()
	return s
