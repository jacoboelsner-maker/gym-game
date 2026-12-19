class_name GymMusicTracks
extends RefCounted
## The playlist: several different code-made tracks (own key, tempo, groove and song form),
## each 1 to 1.5 minutes long. The Audio autoload plays them in a shuffled order with quiet
## gaps in between, so the music never sounds like one short loop on repeat.
## mood: "day" = upbeat, "calm" = laid back, "night" = late, soft. Used by Audio.set_music_mood().

const TRACKS: Array = [
	{
		"name": "Warm-Up Jog", "mood": "calm", "seed": 11,
		"bpm": 108.0, "bars": 32, "drums": "half", "bass": "long", "pad": 0.9, "stabs": 0.6,
		"chords": [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]],
		"bass_roots": [45, 41, 36, 43], "scale": [69, 72, 74, 76, 79, 81],
		"lead_pattern": [0, 3, 2, 4, 1, 3, 5, 2], "lead_rest": 0.3,
		"form": "iivvvvvvvvvvccccvvvvvvvvccccbbvv",
	},
	{
		"name": "Pump It", "mood": "day", "seed": 7,
		"bpm": 124.0, "bars": 32, "drums": "four", "bass": "offbeat", "pad": 0.0, "stabs": 1.0,
		"form": "iivvvvvvccccccccbbbbvvvvcccccccc",
	},
	{
		"name": "Leg Day Lounge", "mood": "calm", "seed": 23,
		"bpm": 98.0, "bars": 32, "drums": "boom", "bass": "walk", "pad": 0.5, "stabs": 0.7, "swing": 0.22,
		"chords": [[48, 52, 55], [57, 60, 64], [53, 57, 60], [55, 59, 62]],
		"bass_roots": [36, 33, 41, 43], "scale": [72, 74, 76, 79, 81, 84],
		"lead_pattern": [0, 1, 2, 4, 3, 2, 1, 0], "lead_rest": 0.35,
		"form": "iivvvvvvvvccccvvvvvvccccbbvvvvcc",
	},
	{
		"name": "Late Night Cardio", "mood": "night", "seed": 31,
		"bpm": 106.0, "bars": 32, "drums": "half", "bass": "long", "pad": 1.1, "stabs": 0.35,
		"chords": [[50, 53, 57], [46, 50, 53], [53, 57, 60], [48, 52, 55]],
		"bass_roots": [38, 34, 41, 36], "scale": [74, 77, 79, 81, 84, 86],
		"lead_pattern": [0, 2, 1, 3, 2, 4, 3, 5], "lead_rest": 0.4,
		"form": "iiivvvvvvvvvccvvvvvvbbbbvvvvccvv",
	},
	{
		"name": "Sunny Squats", "mood": "day", "seed": 41,
		"bpm": 118.0, "bars": 32, "drums": "four", "bass": "walk", "pad": 0.3, "stabs": 0.9, "swing": 0.1,
		"chords": [[55, 59, 62], [50, 54, 57], [52, 55, 59], [48, 52, 55]],
		"bass_roots": [43, 38, 40, 36], "scale": [71, 74, 76, 79, 81, 83],
		"lead_pattern": [0, 1, 3, 1, 2, 4, 5, 3], "lead_rest": 0.2,
		"form": "iivvvvvvccccvvvvccccbbvvcccccccc",
	},
	{
		"name": "Spotter's Shuffle", "mood": "day", "seed": 53,
		"bpm": 104.0, "bars": 32, "drums": "boom", "bass": "offbeat", "pad": 0.2, "stabs": 0.9, "swing": 0.25,
		"chords": [[52, 55, 59], [48, 52, 55], [55, 59, 62], [50, 54, 57]],
		"bass_roots": [40, 36, 43, 38], "scale": [67, 69, 71, 74, 76, 79],
		"lead_pattern": [0, 0, 2, 3, 2, 1, 4, 3], "lead_rest": 0.3,
		"form": "iivvvvvvvvvvccccvvvvvvvvccccbbcc",
	},
	{
		"name": "Cooldown Stretch", "mood": "night", "seed": 67,
		"bpm": 84.0, "bars": 24, "drums": "none", "bass": "long", "pad": 1.3, "stabs": 0.0,
		"chords": [[57, 60, 64], [53, 57, 60], [50, 53, 57], [52, 55, 59]],
		"bass_roots": [45, 41, 38, 40], "scale": [69, 72, 74, 76, 79, 81],
		"lead_pattern": [0, 2, 4, 2], "lead_rest": 0.55,
		"form": "iiiivvvvvvvvvvvvvvvvvvvv",
	},
]


static func count() -> int:
	return TRACKS.size()


## Style dictionary for GymMusicSynth (a track that ends, not a loop).
static func style_for(index: int) -> Dictionary:
	var s: Dictionary = (TRACKS[index] as Dictionary).duplicate(true)
	s["loop"] = false
	return s
