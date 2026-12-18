extends Node2D
## 4-player pose-off on stage. Everyone gets the same routine; the crowd
## picks favorites. Empty slots are filled by bots.
##
## Lobby: press any of your pose keys to join, Enter to start.
## Use from the main game: add PoseOffScene.new() as a child and listen for
## `finished(results)`. For online play, see the README.

const PoseOffMatch = preload("res://modules/mirror-posing/posing/pose_off_match.gd")
const PoseLibrary = preload("res://modules/mirror-posing/posing/pose_library.gd")
const PoserRig = preload("res://modules/mirror-posing/posing/poser_rig.gd")
const LaneHighway = preload("res://modules/mirror-posing/posing/lane_highway.gd")
const PosingCrowd = preload("res://modules/mirror-posing/posing/crowd.gd")
const BeatAudio = preload("res://modules/mirror-posing/posing/beat_audio.gd")
const InputSetup = preload("res://modules/mirror-posing/posing/input_setup.gd")
const MirrorSolo = preload("res://modules/mirror-posing/posing/mirror_solo.gd")

## results: Array from PoseOffMatch.results(). Empty if quit from the lobby.
signal finished(results: Array)

const BPM := 104.0
const BARS := 16
const SLOT_X := [190.0, 490.0, 790.0, 1090.0]
const TRUNKS := [Color("e63946"), Color("4361ee"), Color("2a9d8f"), Color("f4a261")]
const BOT_NAMES := ["Big Gary", "Shredded Sal", "Tiny Tony", "Oily Olga", "Captain Calves", "Mike Rofone"]
const JUDGE_COLORS := {"perfect": Color("ffd166"), "good": Color("8ce99a"), "wrong": Color("ff8787"), "miss": Color("adb5bd")}
const JUDGE_TEXT := {"perfect": "PERFECT", "good": "GOOD", "wrong": "WRONG!", "miss": "MISS"}

var state := "lobby"
var joined := [false, false, false, false]
var bodies: Array = []
var match_: PoseOffMatch
var rigs: Array = []
var highway: LaneHighway
var crowd: PosingCrowd
var audio: BeatAudio
var overlay: Node2D
var song_time := 0.0
var final_results: Array = []
var _last_half := -999
var _popups: Array = []  # per player: {"text","col","life"}
var _idle := [0.0, 0.0, 0.0, 0.0]
var _bot_names: Array = []


func _ready() -> void:
	InputSetup.ensure()
	audio = BeatAudio.new()
	add_child(audio)
	for i in 4:
		var r := PoserRig.new()
		r.position = Vector2(SLOT_X[i], 470)
		r.scale = Vector2(1.05, 1.05)
		r.trunks_color = TRUNKS[i]
		add_child(r)
		rigs.append(r)
		_popups.append({"text": "", "col": Color.WHITE, "life": 0.0})
	highway = LaneHighway.new()
	highway.position = Vector2(140, 14)
	highway.size = Vector2(1000, 200)
	highway.label_width = 150
	add_child(highway)
	crowd = PosingCrowd.new()
	crowd.width = 1280
	crowd.count = 22
	crowd.position = Vector2(0, 718)
	add_child(crowd)
	overlay = Node2D.new()
	overlay.z_index = 10
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	_roll_bodies()
	to_lobby()


func to_lobby() -> void:
	state = "lobby"
	song_time = 0.0
	match_ = null
	highway.visible = false
	var names := BOT_NAMES.duplicate()
	names.shuffle()
	_bot_names = names.slice(0, 4)
	for r in rigs:
		r.set_pose("relax")


func _roll_bodies() -> void:
	bodies.clear()
	for i in 4:
		var b := {"muscle": randf_range(0.2, 1.0), "fat": randf_range(0.0, 0.7), "oil": 1.0 if randf() < 0.3 else 0.0}
		bodies.append(b)
		rigs[i].muscle = b["muscle"]
		rigs[i].fat = b["fat"]
		rigs[i].oil = b["oil"]


func player_name(i: int) -> String:
	return "Player %d" % (i + 1) if joined[i] else "%s (bot)" % _bot_names[i]


## Starts the routine. seed 0 picks a random one. Online: the host picks it and sends it.
func start_match(seed_v: int = 0) -> void:
	if seed_v == 0:
		seed_v = randi_range(1, 1 << 30)
	match_ = PoseOffMatch.new(seed_v, BPM, BARS)
	for i in 4:
		var skill := randf_range(0.35, 0.85)
		match_.add_player(player_name(i), not joined[i], skill, rigs[i].body_multiplier())
	highway.chart = match_.chart
	highway.scorer = null
	highway.lane_hints = ["", "", "", ""]
	highway.visible = true
	song_time = 0.0
	_last_half = -999
	state = "play"


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if state == "play":
		song_time += delta
		_tick_beat()
		for e in match_.update(song_time):
			_on_event(e)
		crowd.hype = match_.crowd_hype()
		if match_.is_finished(song_time):
			_finish()
	elif state == "lobby":
		crowd.hype = 40.0 + 15.0 * joined.count(true)
	highway.song_time = song_time
	for i in 4:
		_idle[i] = float(_idle[i]) + delta
		_popups[i]["life"] = float(_popups[i]["life"]) - delta
		if state == "play" and _idle[i] > 1.4 and rigs[i].current_pose_id != "relax":
			rigs[i].set_pose("relax")
	overlay.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("posing_back"):
		finished.emit(final_results if state == "results" else [])
		return
	match state:
		"lobby":
			if event.is_action_pressed("posing_start"):
				start_match()
				return
			if event.is_action_pressed("posing_reroll"):
				_roll_bodies()
			for p in 4:
				for lane in 4:
					if event.is_action_pressed("p%d_pose_%d" % [p, lane]):
						if not joined[p]:
							joined[p] = true
							crowd.react("cheer", SLOT_X[p])
						rigs[p].set_pose(PoseLibrary.lane_pose_id(lane))
						rigs[p].punch(0.6)
		"play":
			for p in 4:
				if not joined[p]:
					continue
				for lane in 4:
					if event.is_action_pressed("p%d_pose_%d" % [p, lane]):
						press(p, lane)
		"results":
			if event.is_action_pressed("posing_start"):
				to_lobby()


func press(p: int, lane: int) -> void:
	if state != "play":
		return
	_on_event(match_.press(p, lane, song_time))


func _on_event(e: Dictionary) -> void:
	var p: int = e["player"]
	var j: String = e["judgement"]
	var r: PoserRig = rigs[p]
	if j != "miss":
		r.set_pose(PoseLibrary.lane_pose_id(int(e["lane"])))
		_idle[p] = 0.0
	if j == "none":
		return
	_popups[p] = {"text": JUDGE_TEXT[j], "col": JUDGE_COLORS[j], "life": 0.6}
	var s = match_.scorer(p)
	match j:
		"perfect":
			r.punch(1.0)
			r.mood = 1.0
			if s.combo % 8 == 0:
				crowd.react("cheer", SLOT_X[p])
			if joined[p]:
				audio.play("perfect")
		"good":
			r.punch(0.5)
			r.mood = 0.5
			if joined[p]:
				audio.play("good")
		"wrong":
			r.mood = -1.0
			crowd.react("laugh", SLOT_X[p])
			if joined[p]:
				audio.play("miss")
		"miss":
			r.set_pose("flop")
			_idle[p] = 0.8
			r.mood = -1.0
	if (j == "perfect" or j == "good") and s.combo > 0 and s.combo % 15 == 0:
		crowd.react("roar")
		audio.play("cheer")


func _tick_beat() -> void:
	if song_time >= match_.chart.end_time():
		return
	var half := int(floor(song_time / (match_.chart.beat_length() * 0.5)))
	if half == _last_half:
		return
	_last_half = half
	if half % 2 == 1:
		audio.play("hat")
	else:
		audio.play("kick_accent" if (half / 2) % 4 == 0 else "kick")


func _finish() -> void:
	state = "results"
	for p in _popups:
		p["life"] = 0.0
	final_results = match_.results()
	highway.visible = false
	for row in final_results:
		var r: PoserRig = rigs[row["index"]]
		if row["place"] == 1:
			r.set_pose("victory")
			r.mood = 1.0
			r.punch(1.0)
		elif row["title"] == "Biggest Flop":
			r.set_pose("flop")
			r.mood = -1.0
		else:
			r.set_pose("relax")
	crowd.react("roar")
	audio.play("cheer")


func _draw() -> void:
	# Stage with spotlights
	draw_rect(Rect2(0, 0, 1280, 720), Color("1b1b2f"))
	for i in 4:
		var x: float = SLOT_X[i]
		var lit := 0.10
		if state == "play" and match_ != null:
			lit = 0.06 + 0.16 * match_.scorer(i).hype / 100.0
		elif state == "results" and not final_results.is_empty() and final_results[0]["index"] == i:
			lit = 0.35
		draw_colored_polygon(PackedVector2Array([Vector2(x - 30, 0), Vector2(x + 30, 0), Vector2(x + 140, 600), Vector2(x - 140, 600)]),
			Color(1, 0.95, 0.7, lit))
	draw_rect(Rect2(0, 590, 1280, 40), Color("6c4f3d"))
	draw_rect(Rect2(0, 590, 1280, 6), Color("8d6e5a"))


func _draw_overlay() -> void:
	var font := ThemeDB.fallback_font
	var o := overlay
	for i in 4:
		var x: float = SLOT_X[i]
		var col: Color = TRUNKS[i]
		MirrorSolo._text(o, font, Vector2(x, 260), player_name(i), 20, col.lightened(0.3), true)
		if state == "lobby":
			var keys: Array = InputSetup.PLAYER_KEY_NAMES[i]
			var hint := "JOINED" if joined[i] else "Press %s to join" % " ".join(keys)
			MirrorSolo._text(o, font, Vector2(x, 290), hint, 16, Color.WHITE if joined[i] else Color(1, 1, 1, 0.6), true)
			MirrorSolo._text(o, font, Vector2(x, 318), "Body bonus x%.2f" % rigs[i].body_multiplier(), 16, Color(1, 1, 1, 0.7), true)
		elif state == "play":
			var s = match_.scorer(i)
			MirrorSolo._text(o, font, Vector2(x, 290), "%d" % s.score, 28, Color.WHITE, true)
			MirrorSolo._text(o, font, Vector2(x, 318), "combo %d" % s.combo if s.combo > 1 else " ", 18, Color("ffd166"), true)
			MirrorSolo.draw_meter(o, Rect2(x - 100, 600, 200, 14), s.hype / 100.0, "HYPE")
		var pop: Dictionary = _popups[i]
		if float(pop["life"]) > 0.0:
			var pc: Color = pop["col"]
			pc.a = clampf(float(pop["life"]) / 0.25, 0, 1)
			MirrorSolo._text(o, font, Vector2(x, 345 - (0.6 - float(pop["life"])) * 40.0), pop["text"], 30, pc, true)
	if state == "lobby":
		MirrorSolo._text(o, font, Vector2(640, 80), "POSE-OFF", 64, Color("ffd166"), true)
		MirrorSolo._text(o, font, Vector2(640, 130), "Join with your pose keys or gamepad. Empty spots get bots.", 20, Color.WHITE, true)
		MirrorSolo._text(o, font, Vector2(640, 165), "Lanes: 1st key Double Biceps, 2nd Lat Spread, 3rd Side Chest, 4th Most Muscular", 16, Color(1, 1, 1, 0.7), true)
		MirrorSolo._text(o, font, Vector2(640, 200), "[Enter] start    [B] new bodies    [Esc] back", 18, Color(1, 1, 1, 0.7), true)
	elif state == "play":
		var beat_i := int(floor(song_time / match_.chart.beat_length()))
		if beat_i < match_.chart.lead_in_beats:
			MirrorSolo._text(o, font, Vector2(640, 420), "JUDGES READY" if beat_i < 1 else str(match_.chart.lead_in_beats - beat_i), 56, Color.WHITE, true)
	elif state == "results":
		o.draw_rect(Rect2(290, 20, 700, 210), Color(0, 0, 0, 0.8))
		var y := 60.0
		for row in final_results:
			var col: Color = TRUNKS[row["index"]]
			MirrorSolo._text(o, font, Vector2(640, y), "#%d  %s   %d pts   %s   \"%s\"" % [row["place"], row["name"], row["score"],
				row["grade"], row["title"]], 22 if row["place"] == 1 else 18, col.lightened(0.35), true)
			y += 38.0
		MirrorSolo._text(o, font, Vector2(640, 215), "[Enter] rematch    [Esc] back", 16, Color(1, 1, 1, 0.7), true)
