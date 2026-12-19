class_name GymSfxSynth
extends RefCounted
## Procedural placeholder sound effects. No audio files needed.
## Each sound takes a seed so we can make several slightly different variants
## (repeating the exact same grunt 200 times is what makes games sound cheap).
##
## These are PLACEHOLDERS: good enough to playtest timing and feel, meant to be
## swapped for recorded or bought sounds later (see README, "Swapping in real sounds").

const D = preload("res://modules/audio/audio/dsp.gd")

const SOUNDS: Array[StringName] = [
	&"clang", &"clang_heavy", &"grunt", &"grunt_strain", &"boing", &"cheer",
	&"chomp", &"gulp", &"thud", &"whoosh", &"ding", &"cash", &"click",
	&"rip", &"sparkle", &"cough", &"footstep",
	# Soft comedy layer (added 2026-12-19): short, quiet, a little goofy.
	&"squeak", &"womp", &"slide_up", &"slide_down", &"pop", &"boop", &"toot",
	&"yawn", &"snore", &"clunk",
]


static func generate(sound: StringName, seed_value: int = 1) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(sound)) ^ seed_value
	var out: PackedFloat32Array
	match sound:
		&"clang": out = _clang(rng, false)
		&"clang_heavy": out = _clang(rng, true)
		&"grunt": out = _grunt(rng, false)
		&"grunt_strain": out = _grunt(rng, true)
		&"boing": out = _boing(rng)
		&"cheer": out = _cheer(rng)
		&"chomp": out = _chomp(rng)
		&"gulp": out = _gulp(rng)
		&"thud": out = _thud(rng)
		&"whoosh": out = _whoosh(rng)
		&"ding": out = _ding(rng)
		&"cash": out = _cash(rng)
		&"click": out = _click(rng)
		&"rip": out = _rip(rng)
		&"sparkle": out = _sparkle(rng)
		&"cough": out = _cough(rng)
		&"footstep": out = _footstep(rng)
		&"squeak": out = _squeak(rng)
		&"womp": out = _womp(rng)
		&"slide_up": out = _slide(rng, true)
		&"slide_down": out = _slide(rng, false)
		&"pop": out = _pop(rng)
		&"boop": out = _boop(rng)
		&"toot": out = _toot(rng)
		&"yawn": out = _yawn(rng)
		&"snore": out = _snore(rng)
		&"clunk": out = _clunk(rng)
		_:
			push_error("GymSfxSynth: unknown sound '%s'" % sound)
			return PackedFloat32Array()
	D.fade_out(out)
	return D.normalize(out)


static func generate_stream(sound: StringName, seed_value: int = 1) -> AudioStreamWAV:
	return D.to_stream(generate(sound, seed_value))


# --- Metal -------------------------------------------------------------------

## Weight plate / dumbbell hit: inharmonic partials (like a struck metal plate) + a click.
static func _clang(rng: RandomNumberGenerator, heavy: bool) -> PackedFloat32Array:
	var dur := 1.8 if heavy else 1.1
	var out := D.buffer(dur)
	var base := rng.randf_range(150.0, 210.0) if heavy else rng.randf_range(320.0, 480.0)
	var ratios := [1.0, 2.76, 5.40, 8.93, 13.34, 3.9]
	var amps := [1.0, 0.7, 0.45, 0.3, 0.18, 0.35]
	var decays := [3.0, 4.5, 6.0, 9.0, 13.0, 5.0]
	for p in ratios.size():
		var f: float = base * ratios[p] * rng.randf_range(0.98, 1.02)
		var a: float = amps[p]
		var dk: float = decays[p] * (0.7 if heavy else 1.0)
		var ph := rng.randf() * TAU
		for i in out.size():
			var t := float(i) / D.RATE
			out[i] += a * sin(TAU * f * t + ph) * exp(-dk * t)
	# Impact click / crunch.
	var click := D.highpass(D.noise(0.03, rng), 2000.0)
	D.apply_decay(click, 120.0, 0.0005)
	D.mix_into(out, click, 0, 2.5)
	if heavy:
		# Floor thump under the ring.
		var thump := D.buffer(0.3)
		for i in thump.size():
			var t := float(i) / D.RATE
			thump[i] = sin(TAU * (55.0 + 40.0 * exp(-t * 25.0)) * t) * exp(-t * 14.0)
		D.mix_into(out, thump, 0, 2.0)
	D.apply_decay(out, 0.0)
	return out


# --- Voices --------------------------------------------------------------------

## Cartoon gym grunt: a buzzy glottal source pushed through vowel formants ("UHH").
## strain = true makes the long, wobbly, rising max-effort version.
static func _grunt(rng: RandomNumberGenerator, strain: bool) -> PackedFloat32Array:
	var dur := rng.randf_range(0.8, 1.1) if strain else rng.randf_range(0.28, 0.4)
	var src := D.buffer(dur)
	var f0 := rng.randf_range(95.0, 140.0)
	var phase := 0.0
	for i in src.size():
		var t := float(i) / D.RATE
		var u := t / dur
		var f: float
		if strain:
			# Rising effort with a shaky vibrato.
			f = f0 * (1.0 + 0.45 * u) * (1.0 + 0.06 * sin(TAU * 7.0 * t) + 0.03 * rng.randf_range(-1.0, 1.0))
		else:
			# Punchy "HUH": starts high, drops.
			f = f0 * (1.35 - 0.45 * u)
		phase = fmod(phase + f / D.RATE, 1.0)
		var saw := 2.0 * phase - 1.0
		var breath := rng.randf_range(-1.0, 1.0) * 0.35
		var env: float
		if strain:
			env = minf(1.0, t / 0.06) * minf(1.0, (dur - t) / 0.15)
		else:
			env = minf(1.0, t / 0.015) * pow(maxf(0.0, 1.0 - u), 1.5)
		src[i] = (saw + breath) * env
	var f1 := rng.randf_range(600.0, 720.0)
	var f2 := rng.randf_range(1050.0, 1250.0)
	var out := D.buffer(dur)
	D.mix_into(out, D.bandpass(src, f1, 5.0), 0, 1.0)
	D.mix_into(out, D.bandpass(src, f2, 7.0), 0, 0.6)
	D.mix_into(out, D.bandpass(src, 2500.0, 9.0), 0, 0.25)
	D.mix_into(out, D.lowpass(src, 300.0), 0, 0.5)
	return D.saturate(out, 3.0 if strain else 2.0)


## Crowd cheer for personal records: a handful of formant "voices" + applause claps.
static func _cheer(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := 2.6
	var out := D.buffer(dur)
	var vowels := [[750.0, 1200.0], [500.0, 1900.0], [400.0, 900.0], [650.0, 1700.0]]
	for v in 8:
		var start := rng.randf_range(0.0, 0.35)
		var seg := dur - start - rng.randf_range(0.2, 0.8)
		var src := D.buffer(seg)
		var f0 := rng.randf_range(140.0, 320.0)
		var phase := 0.0
		for i in src.size():
			var t := float(i) / D.RATE
			var f := f0 * (1.0 + 0.25 * sin(PI * t / seg)) * (1.0 + 0.02 * sin(TAU * 5.5 * t + v))
			phase = fmod(phase + f / D.RATE, 1.0)
			var env := minf(1.0, t / 0.12) * minf(1.0, (seg - t) / 0.4)
			src[i] = ((2.0 * phase - 1.0) * 0.6 + rng.randf_range(-1.0, 1.0) * 0.4) * env
		var vw: Array = vowels[rng.randi() % vowels.size()]
		var voice := D.bandpass(src, vw[0], 4.0)
		D.mix_into(voice, D.bandpass(src, vw[1], 6.0), 0, 0.5)
		D.mix_into(out, voice, int(start * D.RATE), rng.randf_range(0.5, 1.0))
	# Applause: lots of tiny noise bursts.
	var clap_env := D.buffer(dur)
	var claps := int(dur * 70.0)
	for c in claps:
		var at := int(rng.randf_range(0.05, dur - 0.05) * D.RATE)
		var amp := rng.randf_range(0.3, 1.0)
		for k in 260:
			if at + k < clap_env.size():
				clap_env[at + k] += amp * exp(-float(k) / 40.0)
	var hiss := D.bandpass(D.noise(dur, rng), 1800.0, 0.8)
	for i in hiss.size():
		hiss[i] *= clap_env[i]
	D.mix_into(out, D.normalize(hiss, 1.0), 0, 0.5)
	# Overall swell and fade.
	for i in out.size():
		var t := float(i) / D.RATE
		out[i] *= minf(1.0, t / 0.25) * minf(1.0, (dur - t) / 0.9)
	return out


## Weed-joke cough: three throaty bursts getting weaker.
static func _cough(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.buffer(1.0)
	var t0 := 0.0
	for k in 3:
		var seg := rng.randf_range(0.13, 0.2)
		var burst := D.noise(seg, rng)
		var tone := D.buffer(seg)
		var f0 := rng.randf_range(140.0, 200.0)
		for i in burst.size():
			var t := float(i) / D.RATE
			tone[i] = (fmod(f0 * t, 1.0) * 2.0 - 1.0) * 0.5
			burst[i] = (burst[i] + tone[i]) * minf(1.0, t / 0.005) * exp(-t * 18.0)
		var shaped := D.bandpass(burst, rng.randf_range(900.0, 1300.0), 2.0)
		D.mix_into(shaped, D.bandpass(burst, 2600.0, 3.0), 0, 0.4)
		D.mix_into(out, shaped, int(t0 * D.RATE), 1.0 - k * 0.25)
		t0 += seg + rng.randf_range(0.08, 0.14)
	return out


# --- Cartoon -------------------------------------------------------------------

## Spring "BOI-OI-OING" for jumps and bouncy physics.
static func _boing(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := 0.75
	var out := D.buffer(dur)
	var base := rng.randf_range(160.0, 230.0)
	var phase := 0.0
	for i in out.size():
		var t := float(i) / D.RATE
		var wobble := 0.5 * exp(-t * 4.0) * sin(TAU * rng.randf_range(11.5, 12.5) * t)
		var f := base * (1.0 + 0.7 * t) * (1.0 + wobble)
		phase += TAU * f / D.RATE
		out[i] = (sin(phase) + 0.3 * sin(2.0 * phase) + 0.12 * sin(3.0 * phase)) * minf(1.0, t / 0.004) * exp(-t * 4.5)
	return out


## Pants ripping during a deep squat.
static func _rip(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := rng.randf_range(0.4, 0.6)
	var n := D.noise(dur, rng)
	var crackle := 0.0
	for i in n.size():
		var t := float(i) / D.RATE
		if rng.randf() < 0.02:
			crackle = rng.randf_range(0.5, 1.0)
		crackle *= 0.995
		var env := minf(1.0, t / 0.05) * (1.0 if t < dur * 0.85 else maxf(0.0, (dur - t) / (dur * 0.15)))
		n[i] *= (0.3 + crackle) * env * (0.6 + 0.4 * t / dur)
	var out := D.sweep_bandpass(n, func(t: float) -> float: return 1400.0 + 1800.0 * t / dur, 1.5)
	return out


## Mirror-pose sparkle: a cluster of high bell pings.
static func _sparkle(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.buffer(1.0)
	for k in 7:
		var at := rng.randf_range(0.0, 0.45)
		var f := rng.randf_range(2200.0, 5000.0)
		var ping := D.buffer(0.5)
		for i in ping.size():
			var t := float(i) / D.RATE
			ping[i] = (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.01 * t)) * exp(-t * 9.0)
		D.apply_decay(ping, 0.0, 0.001)
		D.mix_into(out, ping, int(at * D.RATE), rng.randf_range(0.4, 1.0))
	return out


# --- Food ----------------------------------------------------------------------

## Chomping boiled chicken: two or three wet, crunchy bites.
static func _chomp(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.buffer(0.7)
	var bites := rng.randi_range(2, 3)
	var t0 := 0.0
	for b in bites:
		var seg := 0.12
		var crunch := D.bandpass(D.noise(seg, rng), rng.randf_range(1500.0, 2500.0), 1.2)
		D.apply_decay(crunch, 35.0, 0.002)
		var squelch := D.bandpass(D.noise(seg, rng), rng.randf_range(500.0, 800.0), 3.0)
		D.apply_decay(squelch, 20.0, 0.01)
		var jaw := D.buffer(seg)
		for i in jaw.size():
			var t := float(i) / D.RATE
			jaw[i] = sin(TAU * 95.0 * t) * exp(-t * 40.0)
		var bite := D.buffer(seg)
		D.mix_into(bite, crunch, 0, 0.8)
		D.mix_into(bite, squelch, 0, 1.0)
		D.mix_into(bite, jaw, 0, 0.6)
		D.mix_into(out, bite, int(t0 * D.RATE), 1.0 - 0.2 * b)
		t0 += rng.randf_range(0.17, 0.22)
	return out


## Drinking a protein shake: a pitch-dipping "glunk" with a bubble.
static func _gulp(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.buffer(0.35)
	var phase := 0.0
	var f0 := rng.randf_range(350.0, 450.0)
	for i in out.size():
		var t := float(i) / D.RATE
		var f := f0 * (1.0 - 0.55 * minf(1.0, t / 0.12)) + 600.0 * maxf(0.0, t - 0.18)
		phase += TAU * f / D.RATE
		out[i] = sin(phase) * minf(1.0, t / 0.01) * exp(-t * 9.0)
	return out


# --- Bodies and movement -------------------------------------------------------

## Body hitting the floor (ragdolls, falls, dropped bar on a friend).
static func _thud(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.buffer(0.4)
	var f0 := rng.randf_range(60.0, 80.0)
	for i in out.size():
		var t := float(i) / D.RATE
		out[i] = sin(TAU * (f0 - 25.0 * minf(1.0, t / 0.2)) * t) * exp(-t * 12.0)
	var slap := D.lowpass(D.noise(0.08, rng), 900.0)
	D.apply_decay(slap, 50.0, 0.0005)
	D.mix_into(out, slap, 0, 3.0)
	return D.saturate(out, 1.8)


## Swing or fast arm movement.
static func _whoosh(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := rng.randf_range(0.4, 0.55)
	var n := D.noise(dur, rng)
	var lo := rng.randf_range(250.0, 400.0)
	var out := D.sweep_bandpass(n, func(t: float) -> float: return lo + 1400.0 * sin(PI * t / dur), 2.0)
	for i in out.size():
		var t := float(i) / D.RATE
		out[i] *= pow(sin(PI * t / dur), 2.0)
	return out


static func _footstep(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.lowpass(D.noise(0.09, rng), rng.randf_range(500.0, 900.0))
	D.apply_decay(out, 45.0, 0.001)
	var knock := D.buffer(0.09)
	for i in knock.size():
		var t := float(i) / D.RATE
		knock[i] = sin(TAU * 110.0 * t) * exp(-t * 60.0)
	D.mix_into(out, knock, 0, 0.3)
	return out


# --- UI and rewards ------------------------------------------------------------

## Rep complete / level-up bell.
static func _ding(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.buffer(0.9)
	var base := 880.0 * pow(2.0, rng.randi_range(-1, 1) / 12.0)
	var notes := [[base, 0.0], [base * 1.5, 0.08]]
	for nt in notes:
		var f: float = nt[0]
		var at := int(float(nt[1]) * D.RATE)
		var tone := D.buffer(0.8)
		for i in tone.size():
			var t := float(i) / D.RATE
			tone[i] = (sin(TAU * f * t) + 0.25 * sin(TAU * f * 2.0 * t) + 0.1 * sin(TAU * f * 3.0 * t)) * exp(-t * 5.0)
		D.apply_decay(tone, 0.0, 0.002)
		D.mix_into(out, tone, at, 1.0)
	return out


## Shop purchase "ka-CHING".
static func _cash(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.buffer(1.0)
	var clunk := D.bandpass(D.noise(0.06, rng), 700.0, 2.0)
	D.apply_decay(clunk, 60.0, 0.001)
	D.mix_into(out, clunk, 0, 1.5)
	for f in [2093.0, 2637.0, 3136.0]:
		var bell := D.buffer(0.8)
		var ff: float = f * rng.randf_range(0.995, 1.005)
		for i in bell.size():
			var t := float(i) / D.RATE
			bell[i] = (sin(TAU * ff * t) + 0.4 * sin(TAU * ff * 2.76 * t)) * exp(-t * 4.0)
		D.apply_decay(bell, 0.0, 0.001)
		D.mix_into(out, bell, int(0.09 * D.RATE), 0.5)
	return out


static func _click(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.buffer(0.06)
	var f := rng.randf_range(1100.0, 1400.0)
	for i in out.size():
		var t := float(i) / D.RATE
		out[i] = sin(TAU * f * t) * exp(-t * 90.0)
	var tick := D.highpass(D.noise(0.004, rng), 3000.0)
	D.mix_into(out, tick, 0, 0.6)
	return out


# --- Soft comedy layer -----------------------------------------------------------
# Gentle cartoon touches. Everything here is short, rounded (sine or filtered
# buzz, no harsh highs) and meant to sit quietly under the game, not on top of it.

## A soft kazoo-ish voice: buzzy source, rounded off by a low-pass and one formant.
## f_at(t) gives the pitch over time; returns the shaped buffer.
static func _kazoo(dur: float, f_at: Callable, vib: float = 5.5, formant: float = 900.0) -> PackedFloat32Array:
	var src := D.buffer(dur)
	var phase := 0.0
	for i in src.size():
		var t := float(i) / D.RATE
		var f: float = f_at.call(t) * (1.0 + 0.015 * sin(TAU * vib * t))
		phase = fmod(phase + f / D.RATE, 1.0)
		var env := minf(1.0, t / 0.02) * minf(1.0, (dur - t) / 0.06)
		src[i] = (2.0 * phase - 1.0) * env
	var out := D.lowpass(src, 1600.0)
	D.mix_into(out, D.bandpass(src, formant, 4.0), 0, 0.8)
	return out


## Rubber-duck squeak: a quick sine chirp up and back down. For a fumbled tap.
static func _squeak(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := rng.randf_range(0.11, 0.15)
	var out := D.buffer(dur)
	var f0 := rng.randf_range(900.0, 1150.0)
	var phase := 0.0
	for i in out.size():
		var t := float(i) / D.RATE
		var u := t / dur
		var f := f0 * (1.0 + 0.6 * sin(PI * u))
		phase += TAU * f / D.RATE
		out[i] = (sin(phase) + 0.15 * sin(2.0 * phase)) * sin(PI * u)
	return out


## Tiny "wah-wahh" sad trombone: two falling notes, the second one droops.
static func _womp(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var base := rng.randf_range(210.0, 240.0)
	var out := D.buffer(0.95)
	var a := _kazoo(0.28, func(_t: float) -> float: return base, 5.0, 700.0)
	var b := _kazoo(0.6, func(t: float) -> float: return base * 0.84 * (1.0 - 0.12 * minf(1.0, t / 0.6)), 4.5, 650.0)
	D.mix_into(out, a, 0, 1.0)
	D.mix_into(out, b, int(0.32 * D.RATE), 1.0)
	return out


## Slide whistle, up (launched, whee) or down (ouch, deflate).
static func _slide(rng: RandomNumberGenerator, up: bool) -> PackedFloat32Array:
	var dur := rng.randf_range(0.4, 0.5)
	var out := D.buffer(dur)
	var lo := rng.randf_range(500.0, 600.0)
	var hi := lo * 2.3
	var phase := 0.0
	for i in out.size():
		var t := float(i) / D.RATE
		var u := t / dur
		var k := u * u * (3.0 - 2.0 * u)
		var f := lerpf(lo, hi, k) if up else lerpf(hi, lo, k)
		f *= 1.0 + 0.01 * sin(TAU * 6.0 * t)
		phase += TAU * f / D.RATE
		out[i] = (sin(phase) + 0.08 * rng.randf_range(-1.0, 1.0)) * minf(1.0, t / 0.03) * minf(1.0, (dur - t) / 0.08)
	return out


## Cork / bubble pop: a very short downward blip. Picking things up, getting up.
static func _pop(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.buffer(0.09)
	var f0 := rng.randf_range(520.0, 700.0)
	var phase := 0.0
	for i in out.size():
		var t := float(i) / D.RATE
		var f := f0 * (1.0 + 1.2 * exp(-t * 60.0))
		phase += TAU * f / D.RATE
		out[i] = sin(phase) * minf(1.0, t / 0.002) * exp(-t * 45.0)
	return out


## Soft two-note "boo-boop" for notices (a random event started, a goal ticked).
static func _boop(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.buffer(0.45)
	var base := 520.0 * pow(2.0, rng.randi_range(-1, 1) / 12.0)
	for nt in [[base, 0.0], [base * 1.335, 0.11]]:
		var tone := D.buffer(0.3)
		var f: float = nt[0]
		for i in tone.size():
			var t := float(i) / D.RATE
			tone[i] = (sin(TAU * f * t) + 0.12 * sin(TAU * f * 2.0 * t)) * minf(1.0, t / 0.008) * exp(-t * 11.0)
		D.mix_into(out, tone, int(float(nt[1]) * D.RATE), 1.0)
	return out


## Little kazoo "doot-doot-doooo" fanfare for small wins (plate club, rank up).
static func _toot(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var base := rng.randf_range(330.0, 370.0)
	var out := D.buffer(0.85)
	var notes := [[1.0, 0.0, 0.12], [1.0, 0.15, 0.12], [1.5, 0.3, 0.5]]
	for nt in notes:
		var f: float = base * float(nt[0])
		var seg := _kazoo(float(nt[2]), func(_t: float) -> float: return f, 6.0, 1000.0)
		D.mix_into(out, seg, int(float(nt[1]) * D.RATE), 1.0)
	return out


## Big lazy yawn: a vowel that opens from "ah" and sighs downward. Calling it a day.
static func _yawn(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := rng.randf_range(1.0, 1.2)
	var src := D.buffer(dur)
	var f0 := rng.randf_range(150.0, 185.0)
	var phase := 0.0
	for i in src.size():
		var t := float(i) / D.RATE
		var u := t / dur
		var f := f0 * (1.0 + 0.35 * sin(PI * minf(1.0, u * 1.6)) - 0.3 * u)
		phase = fmod(phase + f / D.RATE, 1.0)
		var env := minf(1.0, t / 0.15) * pow(maxf(0.0, 1.0 - u), 0.8)
		src[i] = ((2.0 * phase - 1.0) * 0.7 + rng.randf_range(-1.0, 1.0) * 0.3) * env
	var out := D.sweep_bandpass(src, func(t: float) -> float: return 500.0 + 350.0 * sin(PI * minf(1.0, t / dur * 1.4)), 4.0)
	D.mix_into(out, D.lowpass(src, 400.0), 0, 0.5)
	return out


## One soft snore: a breathy, buzzy inhale, then a quiet whistle out.
static func _snore(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.buffer(1.6)
	var inhale := D.lowpass(D.noise(0.75, rng), 500.0)
	var f0 := rng.randf_range(38.0, 48.0)
	for i in inhale.size():
		var t := float(i) / D.RATE
		var rattle := 0.6 + 0.4 * sin(TAU * f0 * t)
		inhale[i] *= rattle * sin(PI * t / 0.75)
	D.mix_into(out, inhale, 0, 1.6)
	var whistle := D.buffer(0.55)
	var wf := rng.randf_range(900.0, 1100.0)
	for i in whistle.size():
		var t := float(i) / D.RATE
		whistle[i] = sin(TAU * wf * (1.0 - 0.15 * t) * t) * sin(PI * t / 0.55)
	D.mix_into(out, whistle, int(0.95 * D.RATE), 0.25)
	return out


## Soft dull "clunk": the bar settling into the rack hooks (muted, not a clang).
static func _clunk(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := D.buffer(0.35)
	var f0 := rng.randf_range(180.0, 230.0)
	for i in out.size():
		var t := float(i) / D.RATE
		out[i] = (sin(TAU * f0 * t) + 0.4 * sin(TAU * f0 * 2.7 * t) * exp(-t * 30.0)) * exp(-t * 16.0)
	var knock := D.lowpass(D.noise(0.03, rng), 1200.0)
	D.apply_decay(knock, 80.0, 0.0005)
	D.mix_into(out, knock, 0, 1.2)
	return out
