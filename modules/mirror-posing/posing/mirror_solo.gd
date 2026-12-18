extends Node2D
## Solo mirror routine. You stand with your back to us, flexing at the gym
## mirror; your reflection shows the front. Hit the pose the beat calls.
##
## Use it from the main game: add MirrorSolo.new() as a child, set `muscle`,
## `fat`, `oil` first if you like, and listen for `finished(result)`.

const RhythmChart = preload("res://modules/mirror-posing/posing/rhythm_chart.gd")
const PoseScorer = preload("res://modules/mirror-posing/posing/pose_scorer.gd")
const PoseLibrary = preload("res://modules/mirror-posing/posing/pose_library.gd")
const PoserRig = preload("res://modules/mirror-posing/posing/poser_rig.gd")
const LaneHighway = preload("res://modules/mirror-posing/posing/lane_highway.gd")
const PosingCrowd = preload("res://modules/mirror-posing/posing/crowd.gd")
const BeatAudio = preload("res://modules/mirror-posing/posing/beat_audio.gd")
const InputSetup = preload("res://modules/mirror-posing/posing/input_setup.gd")

## result: {"score", "grade", "accuracy", "max_combo", "counts"}. Empty if the player quit.
signal finished(result: Dictionary)

const BPM := 100.0
const BARS := 16
## Add to press times if the audio feels late on someone's setup (calibration).
const INPUT_OFFSET := 0.0
const JUDGE_COLORS := {"perfect": Color("ffd166"), "good": Color("8ce99a"), "wrong": Color("ff8787"),
	"miss": Color("adb5bd")}
const JUDGE_TEXT := {"perfect": "PERFECT!", "good": "GOOD", "wrong": "WRONG POSE", "miss": "MISSED"}

var muscle := 0.55
var fat := 0.2
var oil := 0.0
var seed_value := 0

var chart: RhythmChart
var scorer: PoseScorer
var rig: PoserRig
var reflection: PoserRig
var highway: LaneHighway
var crowd: PosingCrowd
var audio: BeatAudio
var overlay: Node2D
var song_time := 0.0
var state := "play"
var _last_beat := -999
var _idle := 0.0
var _popups: Array = []
var _shake := 0.0


func _ready() -> void:
	InputSetup.ensure()
	audio = BeatAudio.new()
	add_child(audio)

	reflection = PoserRig.new()
	reflection.position = Vector2(340, 390)
	reflection.scale = Vector2(-1.1, 1.1)
	reflection.modulate = Color(0.82, 0.92, 1.0, 0.9)
	add_child(reflection)

	rig = PoserRig.new()
	rig.show_face = false
	rig.position = Vector2(150, 575)
	rig.scale = Vector2(1.25, 1.25)
	add_child(rig)

	highway = LaneHighway.new()
	highway.position = Vector2(600, 110)
	highway.size = Vector2(650, 300)
	highway.lane_hints = InputSetup.SOLO_KEY_NAMES.map(func(k): return "[%s]" % k)
	add_child(highway)

	crowd = PosingCrowd.new()
	crowd.width = 650
	crowd.count = 12
	crowd.position = Vector2(600, 700)
	add_child(crowd)

	overlay = Node2D.new()
	overlay.z_index = 10
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	restart()


func restart() -> void:
	if seed_value == 0:
		seed_value = randi()
	chart = RhythmChart.new()
	chart.generate(seed_value, BPM, BARS)
	scorer = PoseScorer.new(chart, 1.0)
	for r in [rig, reflection]:
		r.muscle = muscle
		r.fat = fat
		r.oil = oil
		r.set_pose("relax", true)
	scorer.body_multiplier = rig.body_multiplier()
	highway.chart = chart
	highway.scorer = scorer
	song_time = 0.0
	_last_beat = -999
	_popups.clear()
	state = "play"


func _process(delta: float) -> void:
	step(delta)


## Advances the minigame. Split out so tests can run it without real time.
func step(delta: float) -> void:
	if state == "play":
		song_time += delta
		_tick_beat()
		for m in scorer.update(song_time):
			_on_result({"judgement": "miss", "note": m, "points": 0}, -1)
		if song_time > chart.end_time():
			_finish()
	_idle += delta
	if _idle > 1.4 and rig.current_pose_id != "relax" and state == "play":
		_set_pose("relax")
	reflection.mood = rig.mood
	crowd.hype = scorer.hype
	highway.song_time = song_time
	_shake = move_toward(_shake, 0.0, delta * 3.0)
	position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * 6.0
	for p in _popups:
		p["life"] = float(p["life"]) - delta
	_popups = _popups.filter(func(p): return p["life"] > 0.0)
	overlay.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("posing_back"):
		finished.emit({} if state == "play" else _result())
		return
	if state == "results":
		if event.is_action_pressed("posing_start"):
			seed_value = 0
			restart()
		return
	if event.is_action_pressed("posing_reroll"):
		muscle = randf()
		fat = randf() * 0.7
		for r in [rig, reflection]:
			r.muscle = muscle
			r.fat = fat
		scorer.body_multiplier = rig.body_multiplier()
	if event.is_action_pressed("posing_oil"):
		oil = 0.0 if oil > 0.5 else 1.0
		rig.oil = oil
		reflection.oil = oil
		scorer.body_multiplier = rig.body_multiplier()
	for lane in 4:
		if event.is_action_pressed("solo_pose_%d" % lane):
			press(lane)


func press(lane: int) -> void:
	if state != "play":
		return
	_set_pose(PoseLibrary.lane_pose_id(lane))
	_idle = 0.0
	var r := scorer.press(lane, song_time + INPUT_OFFSET)
	_on_result(r, lane)


func _on_result(r: Dictionary, lane: int) -> void:
	var j: String = r["judgement"]
	if j == "none":
		return
	var note_lane: int = chart.notes[int(r["note"])]["lane"]
	highway.flash_lane(note_lane, JUDGE_COLORS[j])
	_popup(JUDGE_TEXT[j] + ("  +%d" % r["points"] if r["points"] > 0 else ""), JUDGE_COLORS[j])
	match j:
		"perfect":
			rig.punch(1.0)
			reflection.punch(1.0)
			rig.mood = 1.0
			audio.play("perfect")
			crowd.react("cheer" if scorer.combo % 4 == 0 else "clap")
			if scorer.combo >= 10:
				_shake = 0.6
		"good":
			rig.punch(0.5)
			reflection.punch(0.5)
			rig.mood = 0.5
			audio.play("good")
			crowd.react("clap")
		"wrong":
			rig.mood = -1.0
			audio.play("miss")
			crowd.react("laugh")
		"miss":
			_set_pose("flop")
			_idle = 0.6
			rig.mood = -1.0
			audio.play("miss")
			crowd.react("boo")
	if (j == "perfect" or j == "good") and scorer.combo > 0 and scorer.combo % 10 == 0:
		crowd.react("roar")
		audio.play("cheer")
		_popup("COMBO x%d!" % scorer.combo, Color("ff6b6b"), 1.0)


func _set_pose(id: String) -> void:
	rig.set_pose(id)
	reflection.set_pose(id)


func _tick_beat() -> void:
	if song_time >= chart.end_time():
		return
	var half := int(floor(song_time / (chart.beat_length() * 0.5)))
	if half == _last_beat:
		return
	_last_beat = half
	if half % 2 == 1:
		audio.play("hat")
	else:
		audio.play("kick_accent" if (half / 2) % 4 == 0 else "kick")


func _finish() -> void:
	state = "results"
	_popups.clear()
	_set_pose("victory" if scorer.accuracy() >= 0.7 else "flop")
	rig.mood = 1.0 if scorer.accuracy() >= 0.7 else -1.0
	crowd.react("roar" if scorer.accuracy() >= 0.7 else "laugh")


func _result() -> Dictionary:
	return {"score": scorer.score, "grade": scorer.grade(), "accuracy": scorer.accuracy(),
		"max_combo": scorer.max_combo, "counts": scorer.counts.duplicate()}


func _popup(text: String, col: Color, big: float = 0.0) -> void:
	_popups.append({"text": text, "col": col, "life": 0.8 + big * 0.6, "big": big})


func _draw() -> void:
	# Gym wall, floor and the mirror
	draw_rect(Rect2(0, 0, 1280, 720), Color("2b2d42"))
	for i in 8:
		draw_rect(Rect2(0, i * 90, 1280, 3), Color(1, 1, 1, 0.03))
	draw_rect(Rect2(0, 600, 1280, 120), Color("3a3335"))
	draw_rect(Rect2(50, 60, 520, 520), Color("adb5bd"))
	draw_rect(Rect2(62, 72, 496, 496), Color("cfe8ef").darkened(0.35))
	draw_rect(Rect2(62, 470, 496, 98), Color("3a3335").lerp(Color("cfe8ef"), 0.3).darkened(0.3))
	for k in 3:
		var x0 := 120.0 + k * 140.0
		draw_line(Vector2(x0, 80), Vector2(x0 + 90, 170), Color(1, 1, 1, 0.12), 10.0)


func _draw_overlay() -> void:
	var font := ThemeDB.fallback_font
	var o := overlay
	_text(o, font, Vector2(600, 50), "SCORE %d" % scorer.score, 34, Color.WHITE)
	_text(o, font, Vector2(900, 50), "COMBO %d   x%.1f" % [scorer.combo, scorer.combo_multiplier()], 26, Color("ffd166"))
	_text(o, font, Vector2(600, 450), "BODY BONUS x%.2f   [B] new body  [O] oil  [Esc] quit" % scorer.body_multiplier, 16, Color(1, 1, 1, 0.6))
	# Hype meter
	draw_meter(o, Rect2(600, 470, 650, 18), scorer.hype / 100.0, "CROWD HYPE")
	# Count-in
	var beat_i := int(floor(song_time / chart.beat_length()))
	if state == "play" and beat_i < chart.lead_in_beats:
		var t := "GET READY" if beat_i < 1 else str(chart.lead_in_beats - beat_i)
		_text(o, font, Vector2(310, 330), t, 64, Color.WHITE, true)
	for p in ([] if state == "results" else _popups):
		var a := clampf(float(p["life"]) / 0.3, 0.0, 1.0)
		var col: Color = p["col"]
		col.a = a
		var big: float = p["big"]
		var y := 250.0 - (1.0 - float(p["life"])) * 40.0 - big * 60.0
		_text(o, font, Vector2(310, y), p["text"], int(40 + big * 16), col, true)
	if state == "results":
		o.draw_rect(Rect2(340, 140, 600, 400), Color(0, 0, 0, 0.82))
		_text(o, font, Vector2(640, 200), "ROUTINE COMPLETE", 40, Color.WHITE, true)
		_text(o, font, Vector2(640, 290), "GRADE %s" % scorer.grade(), 64, Color("ffd166"), true)
		_text(o, font, Vector2(640, 350), "Score %d   Best combo %d   Accuracy %d%%" % [scorer.score, scorer.max_combo,
			int(scorer.accuracy() * 100)], 22, Color.WHITE, true)
		_text(o, font, Vector2(640, 390), "Perfect %d  Good %d  Wrong %d  Missed %d" % [scorer.counts["perfect"],
			scorer.counts["good"], scorer.counts["wrong"], scorer.counts["miss"]], 20, Color(1, 1, 1, 0.8), true)
		_text(o, font, Vector2(640, 480), "[Enter] new routine     [Esc] back", 22, Color(1, 1, 1, 0.7), true)


static func draw_meter(o: CanvasItem, r: Rect2, v: float, label: String) -> void:
	o.draw_rect(r, Color(0, 0, 0, 0.6))
	var col := Color("ff6b6b").lerp(Color("ffd166"), clampf(v, 0, 1))
	o.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(v, 0, 1), r.size.y)), col)
	o.draw_string(ThemeDB.fallback_font, r.position + Vector2(6, r.size.y - 3), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.BLACK)


static func _text(o: CanvasItem, font: Font, pos: Vector2, text: String, size: int, col: Color, centered: bool = false) -> void:
	var p := pos
	var w := -1.0
	var align := HORIZONTAL_ALIGNMENT_LEFT
	if centered:
		p = pos - Vector2(400, 0)
		w = 800.0
		align = HORIZONTAL_ALIGNMENT_CENTER
	o.draw_string_outline(font, p, text, align, w, size, 8, Color(0, 0, 0, col.a))
	o.draw_string(font, p, text, align, w, size, col)
