class_name GymAudioEvents
extends RefCounted
## The one table to edit when adding or tuning sounds.
## Gameplay code only ever says Audio.play(&"plate_drop") and never touches files,
## so swapping a placeholder for a real recording is a one-line change here.
##
## Keys per event:
##   synth       Array of procedural sounds layered together (see GymSfxSynth.SOUNDS)
##   files       Optional Array of audio file paths (res://modules/audio/...). If present and the files
##               exist, they REPLACE the synth sound; one is picked at random per play.
##   bus         Which mixer bus: Music, SFX, Voice, UI, Ambience
##   volume_db   Base loudness. 0 = as generated, -6 = about half as loud.
##   pitch       [min, max] random pitch per play, to stop repetition fatigue.
##   variants    How many procedural variants to pre-generate (picked at random).
##   cooldown_ms Ignore repeat calls closer than this (stops 4 players stacking 40 clangs).
##   max_voices  At most this many copies playing at once.
##   duck_music  Optional dB to dip the music by while this plays (big moments).

const EVENTS := {
	# Lifting
	&"plate_clink": {"synth": [&"clang"], "bus": "SFX", "volume_db": -6.0, "pitch": [0.92, 1.1], "variants": 4, "cooldown_ms": 40, "max_voices": 6},
	&"plate_drop": {"synth": [&"clang_heavy"], "bus": "SFX", "volume_db": 0.0, "pitch": [0.9, 1.05], "variants": 3, "cooldown_ms": 80, "max_voices": 4},
	&"rep_grunt": {"synth": [&"grunt"], "bus": "Voice", "volume_db": -3.0, "pitch": [0.85, 1.2], "variants": 5, "cooldown_ms": 150, "max_voices": 4},
	&"max_effort_grunt": {"synth": [&"grunt_strain"], "bus": "Voice", "volume_db": 0.0, "pitch": [0.9, 1.1], "variants": 3, "cooldown_ms": 600, "max_voices": 2},
	&"rep_complete": {"synth": [&"ding"], "bus": "UI", "volume_db": -8.0, "pitch": [1.0, 1.0], "variants": 1, "cooldown_ms": 60, "max_voices": 3},
	&"personal_record": {"synth": [&"ding", &"cheer"], "bus": "SFX", "volume_db": 0.0, "pitch": [0.97, 1.03], "variants": 2, "cooldown_ms": 1500, "max_voices": 1, "duck_music": -8.0},
	&"crowd_cheer": {"synth": [&"cheer"], "bus": "Ambience", "volume_db": -2.0, "pitch": [0.95, 1.05], "variants": 3, "cooldown_ms": 1000, "max_voices": 2, "duck_music": -5.0},

	# Physics chaos
	&"jump_boing": {"synth": [&"boing"], "bus": "SFX", "volume_db": -4.0, "pitch": [0.85, 1.25], "variants": 3, "cooldown_ms": 60, "max_voices": 4},
	&"ragdoll_hit": {"synth": [&"thud"], "bus": "SFX", "volume_db": -2.0, "pitch": [0.8, 1.15], "variants": 4, "cooldown_ms": 50, "max_voices": 6},
	&"swing_whoosh": {"synth": [&"whoosh"], "bus": "SFX", "volume_db": -6.0, "pitch": [0.9, 1.2], "variants": 3, "cooldown_ms": 80, "max_voices": 4},
	&"footstep": {"synth": [&"footstep"], "bus": "SFX", "volume_db": -14.0, "pitch": [0.85, 1.15], "variants": 4, "cooldown_ms": 90, "max_voices": 8},
	&"pants_rip": {"synth": [&"rip"], "bus": "SFX", "volume_db": -2.0, "pitch": [0.9, 1.1], "variants": 2, "cooldown_ms": 500, "max_voices": 2},

	# Nutrition and substances
	&"eat_chomp": {"synth": [&"chomp"], "bus": "SFX", "volume_db": -3.0, "pitch": [0.9, 1.15], "variants": 4, "cooldown_ms": 120, "max_voices": 4},
	&"drink_gulp": {"synth": [&"gulp"], "bus": "SFX", "volume_db": -5.0, "pitch": [0.9, 1.1], "variants": 3, "cooldown_ms": 150, "max_voices": 3},
	&"cough": {"synth": [&"cough"], "bus": "Voice", "volume_db": -3.0, "pitch": [0.9, 1.15], "variants": 3, "cooldown_ms": 800, "max_voices": 2},

	# Posing, shop, UI
	&"pose_flex": {"synth": [&"sparkle"], "bus": "SFX", "volume_db": -6.0, "pitch": [0.95, 1.1], "variants": 3, "cooldown_ms": 300, "max_voices": 2},
	&"purchase": {"synth": [&"cash"], "bus": "UI", "volume_db": -4.0, "pitch": [1.0, 1.0], "variants": 1, "cooldown_ms": 100, "max_voices": 2},
	&"ui_click": {"synth": [&"click"], "bus": "UI", "volume_db": -10.0, "pitch": [0.95, 1.05], "variants": 2, "cooldown_ms": 30, "max_voices": 3},

	# Soft comedy layer (2026-12-19). Jacob's brief: subtle, slightly funny, never
	# overstimulating. So these are all quiet (-12 dB or lower) with long cooldowns.
	&"bar_unrack": {"synth": [&"clang"], "bus": "SFX", "volume_db": -16.0, "pitch": [0.7, 0.8], "variants": 2, "cooldown_ms": 800, "max_voices": 1},
	&"bar_rack": {"synth": [&"clunk"], "bus": "SFX", "volume_db": -12.0, "pitch": [0.9, 1.05], "variants": 3, "cooldown_ms": 800, "max_voices": 1},
	&"tap_fumble": {"synth": [&"squeak"], "bus": "SFX", "volume_db": -18.0, "pitch": [0.9, 1.15], "variants": 3, "cooldown_ms": 350, "max_voices": 1},
	&"sad_womp": {"synth": [&"womp"], "bus": "SFX", "volume_db": -15.0, "pitch": [0.96, 1.04], "variants": 2, "cooldown_ms": 4000, "max_voices": 1},
	&"ouch_slide": {"synth": [&"slide_down"], "bus": "SFX", "volume_db": -16.0, "pitch": [0.95, 1.05], "variants": 2, "cooldown_ms": 3000, "max_voices": 1},
	&"soft_pop": {"synth": [&"pop"], "bus": "SFX", "volume_db": -15.0, "pitch": [0.85, 1.2], "variants": 3, "cooldown_ms": 250, "max_voices": 2},
	&"notice_boop": {"synth": [&"boop"], "bus": "UI", "volume_db": -14.0, "pitch": [1.0, 1.0], "variants": 2, "cooldown_ms": 1500, "max_voices": 1},
	&"small_win_toot": {"synth": [&"toot"], "bus": "SFX", "volume_db": -13.0, "pitch": [0.98, 1.02], "variants": 2, "cooldown_ms": 3000, "max_voices": 1},
	&"yawn": {"synth": [&"yawn"], "bus": "Voice", "volume_db": -12.0, "pitch": [0.9, 1.1], "variants": 2, "cooldown_ms": 5000, "max_voices": 1},
	&"snore": {"synth": [&"snore"], "bus": "Voice", "volume_db": -14.0, "pitch": [0.9, 1.05], "variants": 2, "cooldown_ms": 1200, "max_voices": 1},
	&"soft_land": {"synth": [&"thud"], "bus": "SFX", "volume_db": -20.0, "pitch": [1.1, 1.3], "variants": 2, "cooldown_ms": 300, "max_voices": 1},
}
