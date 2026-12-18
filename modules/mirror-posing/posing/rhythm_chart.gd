extends RefCounted
## A posing routine: which pose is called on which beat.
##
## Charts are built from a seed, so every machine in a co-op match makes the
## same chart from the same seed. Only the seed has to be sent over the network.

var seed_value := 0
var bpm := 100.0
var bars := 16
var lane_count := 4
var lead_in_beats := 4
## Each note: {"time": seconds from song start, "lane": int, "beat": int}
var notes: Array = []


## Fills this chart. density 0..1 controls how many off-beat poses get added.
## The routine gets busier toward the end.
func generate(seed_v: int, bpm_v: float = 100.0, bars_v: int = 16, lanes: int = 4,
		density: float = 0.6) -> RefCounted:
	seed_value = seed_v
	bpm = bpm_v
	bars = bars_v
	lane_count = lanes
	notes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var total_beats := bars * 4
	var last_lane := -1
	for b in range(total_beats):
		var progress := float(b) / float(total_beats)
		var on_strong_beat := b % 2 == 0
		var extra_chance := density * lerpf(0.15, 0.7, progress)
		if not on_strong_beat and rng.randf() >= extra_chance:
			continue
		var lane := rng.randi_range(0, lanes - 1)
		if lane == last_lane:
			lane = (lane + rng.randi_range(1, lanes - 1)) % lanes
		last_lane = lane
		notes.append({"time": beat_time(b), "lane": lane, "beat": b})
	return self


func beat_length() -> float:
	return 60.0 / bpm


## Song time of a routine beat (beat 0 is the first possible pose, after the count-in).
func beat_time(beat: int) -> float:
	return float(lead_in_beats + beat) * beat_length()


## When the routine is over and results can show.
func end_time() -> float:
	if notes.is_empty():
		return beat_time(bars * 4)
	return float(notes[-1]["time"]) + 2.0 * beat_length()
