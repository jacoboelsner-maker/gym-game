class_name MirrorRoutine
extends Node
## The mirror posing minigame, played in the real gym with the player's real body.
##
## gym_game.gd starts it when you press E at the mirror:
##     var r := MirrorRoutine.new()
##     r.setup(game, pose_spot)
##     game.add_child(r)
##     r.finished.connect(...)
##
## What it pulls in from the other modules:
##   mirror-posing -> the rhythm chart, judging/scoring, pose strip, 2D crowd, beat
##   body-morph    -> your CartoonBody does the poses (no placeholder rig)
##   sim-core      -> your muscle, fat and pump set the size bonus
##   shop-upgrades -> body oil ("oiled" flag) makes you shine; posing_score_mult
##                    (oils, Big Mirror Wall, Posing Stage, some clothes) multiplies score
##   npcs          -> gym regulars nearby turn to watch, cheer, laugh or boo
##   audio         -> flex sparkle, crowd cheer, PR fanfare (beat is mirror-posing's)
##   ui-hud        -> PR-style popup on a good grade (A or S), feed lines
##
## Keys: D F J K (or arrows, or 1 2 3 4) for the four poses, Esc to quit,
## Enter/E on the results card to go again / leave.

const RhythmChart = preload("res://modules/mirror-posing/posing/rhythm_chart.gd")
const PoseScorer = preload("res://modules/mirror-posing/posing/pose_scorer.gd")
const PoseLibrary = preload("res://modules/mirror-posing/posing/pose_library.gd")
const LaneHighway = preload("res://modules/mirror-posing/posing/lane_highway.gd")
const PosingCrowd = preload("res://modules/mirror-posing/posing/crowd.gd")
const BeatAudio = preload("res://modules/mirror-posing/posing/beat_audio.gd")
const InputSetup = preload("res://modules/mirror-posing/posing/input_setup.gd")

## result: {"score", "grade", "accuracy", "max_combo", "counts", "new_best", "multiplier"}.
## Empty if the player quit before the end.
signal finished(result: Dictionary)

const BPM := 100.0
const BARS := 16
const GOOD_GRADES := ["S", "A"]
## How far gym NPCs can be and still react (metres).
const NPC_RANGE := 9.0
## Stand back from the mirror so the camera fits between you and it (metres).
const STEP_BACK := 1.2
## mirror-posing pose ids -> CartoonBody pose names.
const BODY_POSE := {
	"double_biceps": "double_biceps", "lat_spread": "front_lat_spread",
	"side_chest": "side_chest", "most_muscular": "most_muscular",
}
const JUDGE_COLORS := {"perfect": Color("ffd166"), "good": Color("8ce99a"), "wrong": Color("ff8787"),
	"miss": Color("adb5bd")}
const JUDGE_TEXT := {"perfect": "PERFECT!", "good": "GOOD", "wrong": "WRONG POSE", "miss": "MISSED"}
const NPC_CHEERS := ["YEAH BUDDY!", "LIGHTWEIGHT!", "Look at those lats!", "SHEESH", "Okay, I see you.", "HUGE!"]
const NPC_LAUGHS := ["Was that a wave?", "LMAO", "Bro forgot leg day", "My nan poses better", "*films it*"]

## Tuning guesses (playtest these).
## Size bonus: 1 + muscle x 0.3 + pump x 0.1 - fat x 0.1 (muscle = average of all groups).
const MUSCLE_BONUS := 0.3
const PUMP_BONUS := 0.1
const FAT_PENALTY := 0.1
## Shop "oiled" flag counts as full oil, worth +10% like in mirror-posing.
const OIL_BONUS := 0.1

var player: Node3D            # GymPlayer
var body: Node3D              # its CartoonBody
var sim: RefCounted           # GymSim (optional)
var spot: Node3D
var shop_pid := "local"
var best_path := "user://mirror_best.json"
var seed_value := 0

## Inputs to the score bonus, filled by setup() (tests may set them directly).
var muscle := 0.5
var fat := 0.2
var pump := 0.0
var oiled := false
var shop_mult := 1.0
var size_mult := 1.0
var total_mult := 1.0
var best_score := 0

var chart: RhythmChart
var scorer: PoseScorer
var state := "play"           # play, results
var song_time := 0.0
var result: Dictionary = {}

var _layer: CanvasLayer
var _ui: Node2D
var highway: LaneHighway
var crowd: PosingCrowd
var beat: BeatAudio
var _cam: Camera3D
var _old_cam: Camera3D
var _old_oil := 0.0
var _music_was_on := false
var _last_half := -999
var _idle := 0.0
var _popups: Array = []
var _npc_labels: Array = []
var _fov_kick := 0.0
var _face := Vector3.FORWARD
var _hud: CanvasItem


## Reads the player, body, sim and shop from the gym scene. Call before add_child.
func setup(game: Node, pose_spot: Node3D) -> void:
	spot = pose_spot
	player = game.get("player")
	body = player.get("body") if player else null
	sim = game.get("sim")
	_hud = game.get("hud")
	var sp = game.get("save_path")
	if sp is String and sp != "":
		best_path = str(sp).get_basename() + "_mirror.json"
	if sim and sim.has_method("get_body_snapshot"):
		var snap: Dictionary = sim.get_body_snapshot()
		var m: Dictionary = snap.get("muscle", {})
		var total := 0.0
		for g in m:
			total += float(m[g])
		muscle = total / maxf(1.0, float(m.size()))
		fat = clampf(float(snap.get("body_fat", 0.2)) + float(snap.get("bloat", 0.0)) * 0.3, 0.0, 1.0)
	if body:
		pump = float(body.get("pump"))
	var shop := _shop(game)
	if shop:
		oiled = shop.has_flag(shop_pid, "oiled")
		shop_mult = shop.get_stat(shop_pid, "posing_score_mult")
	var perks = game.get("swole")
	if perks and perks.has_method("posing_bonus"):
		shop_mult *= perks.posing_bonus()   # today's Swolelord poses better


## Size/oil/shop multiplier. Static so tests and the UI can show the math.
static func body_multiplier(muscle_v: float, fat_v: float, pump_v: float, oiled_v: bool, shop_v: float) -> float:
	var size := 1.0 + muscle_v * MUSCLE_BONUS + pump_v * PUMP_BONUS - fat_v * FAT_PENALTY + (OIL_BONUS if oiled_v else 0.0)
	return maxf(0.5, size) * maxf(0.1, shop_v)


func _ready() -> void:
	InputSetup.ensure()
	best_score = _load_best()
	beat = BeatAudio.new()
	add_child(beat)

	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
	highway = LaneHighway.new()
	highway.position = Vector2(60, 110)
	highway.size = Vector2(780, 280)
	highway.lane_hints = InputSetup.SOLO_KEY_NAMES.map(func(k): return "[%s]" % k)
	_layer.add_child(highway)
	crowd = PosingCrowd.new()
	crowd.width = 1400
	crowd.count = 18
	crowd.position = Vector2(260, 1070)
	_layer.add_child(crowd)
	_ui = Node2D.new()
	_ui.z_index = 10
	_ui.draw.connect(_draw_ui)
	_layer.add_child(_ui)

	if _hud:
		_hud.visible = false
	if has_node("/root/Audio"):
		var audio := get_node("/root/Audio")
		_music_was_on = audio.is_music_playing()
		if _music_was_on:
			audio.stop_music(0.4)
	_place_player_and_camera()
	restart()


func restart() -> void:
	if seed_value == 0:
		seed_value = randi()
	chart = RhythmChart.new()
	chart.generate(seed_value, BPM, BARS)
	size_mult = body_multiplier(muscle, fat, pump, oiled, 1.0)
	total_mult = body_multiplier(muscle, fat, pump, oiled, shop_mult)
	scorer = PoseScorer.new(chart, total_mult)
	highway.chart = chart
	highway.scorer = scorer
	song_time = 0.0
	_last_half = -999
	_popups.clear()
	result = {}
	state = "play"
	_body_pose("relaxed")


func _process(delta: float) -> void:
	step(delta)


## Advances the routine. Split from _process so tests can drive it.
func step(delta: float) -> void:
	if state == "play":
		song_time += delta
		_tick_beat()
		for m in scorer.update(song_time):
			_on_judged({"judgement": "miss", "note": m, "points": 0})
		if song_time > chart.end_time():
			_finish()
		_idle += delta
		if _idle > 1.4 and body and str(body.get("current_pose")) != "relaxed":
			_body_pose("relaxed")
	crowd.hype = scorer.hype
	highway.song_time = song_time
	_update_camera(delta)
	for p in _popups:
		p["life"] = float(p["life"]) - delta
	_popups = _popups.filter(func(p): return p["life"] > 0.0)
	for l in _npc_labels:
		if is_instance_valid(l):
			l.modulate.a -= delta * 0.5
			l.position.y += delta * 0.3
	_npc_labels = _npc_labels.filter(func(l): return is_instance_valid(l) and l.modulate.a > 0.0)
	_ui.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	var key_e: bool = event is InputEventKey and event.pressed and event.keycode == KEY_E
	if event.is_action_pressed("posing_back") or (state == "results" and key_e):
		get_viewport().set_input_as_handled()
		close()
		return
	if state == "results":
		if event.is_action_pressed("posing_start"):
			get_viewport().set_input_as_handled()
			seed_value = 0
			restart()
		return
	for lane in 4:
		if event.is_action_pressed("solo_pose_%d" % lane):
			get_viewport().set_input_as_handled()
			press(lane)
			return


func press(lane: int) -> void:
	if state != "play":
		return
	_body_pose(PoseLibrary.lane_pose_id(lane))
	_idle = 0.0
	_on_judged(scorer.press(lane, song_time))


## Leave the mirror. Emits finished with the last result (empty if quit mid-routine).
func close() -> void:
	if not is_inside_tree():
		return
	if _hud:
		_hud.visible = true
	if body:
		body.set("oil", _old_oil)
	if _old_cam and is_instance_valid(_old_cam):
		_old_cam.current = true
	if _music_was_on and has_node("/root/Audio"):
		get_node("/root/Audio").play_music(1.0)
	for l in _npc_labels:
		if is_instance_valid(l):
			l.queue_free()
	finished.emit(result)
	queue_free()


# ------------------------------------------------------------------ judging

func _on_judged(r: Dictionary) -> void:
	var j: String = r.get("judgement", "none")
	if j == "none":
		return
	var note_lane: int = chart.notes[int(r["note"])]["lane"]
	highway.flash_lane(note_lane, JUDGE_COLORS[j])
	_popup(JUDGE_TEXT[j] + ("  +%d" % r["points"] if r["points"] > 0 else ""), JUDGE_COLORS[j])
	match j:
		"perfect":
			beat.play("perfect")
			_sfx(&"pose_flex")
			crowd.react("cheer" if scorer.combo % 4 == 0 else "clap")
			_fov_kick = 1.0
			if body:
				body.kick_jiggle(Vector3(0, -0.4, 0))
				# Sweaty shine builds up with the combo.
				body.set("oil", maxf(float(body.get("oil")), minf(1.0, scorer.combo * 0.04)))
		"good":
			beat.play("good")
			crowd.react("clap")
			_fov_kick = 0.5
		"wrong":
			beat.play("miss")
			crowd.react("laugh")
			_npc_react("laugh")
		"miss":
			beat.play("miss")
			crowd.react("boo")
			_body_pose("relaxed")
			_idle = 0.6
			if body:
				body.kick_jiggle(Vector3(0, -1.4, 0.3))
	if (j == "perfect" or j == "good") and scorer.combo > 0 and scorer.combo % 10 == 0:
		crowd.react("roar")
		_sfx(&"crowd_cheer")
		_npc_react("cheer")
		_popup("COMBO x%d!" % scorer.combo, Color("ff6b6b"), 1.0)


func _finish() -> void:
	state = "results"
	_popups.clear()
	var g := scorer.grade()
	var good := g in GOOD_GRADES
	result = {"score": scorer.score, "grade": g, "accuracy": scorer.accuracy(),
		"max_combo": scorer.max_combo, "counts": scorer.counts.duplicate(),
		"new_best": scorer.score > best_score, "multiplier": total_mult}
	if result["new_best"]:
		best_score = scorer.score
		_save_best()
	_body_pose("victory" if scorer.accuracy() >= 0.7 else "relaxed")
	if body and scorer.accuracy() < 0.7:
		body.kick_jiggle(Vector3(0, -2.0, 0.5))
		body.set("redness", 1.0)
	crowd.react("roar" if good else ("clap" if scorer.accuracy() >= 0.7 else "laugh"))
	_npc_react("cheer" if scorer.accuracy() >= 0.7 else "laugh")
	if good:
		_sfx(&"personal_record")
		_sfx(&"crowd_cheer")
		if has_node("/root/UiBus"):
			var bus := get_node("/root/UiBus")
			var label := "GRADE %s MIRROR ROUTINE" % g
			if result["new_best"]:
				label = "GRADE %s MIRROR ROUTINE (NEW BEST)" % g
			bus.report_pr(bus.local_name, label, float(scorer.score), "PTS")


# ------------------------------------------------------------------ body, camera, NPCs

func _body_pose(pose_id: String) -> void:
	if body == null:
		return
	body.play_pose(BODY_POSE.get(pose_id, pose_id))


func _place_player_and_camera() -> void:
	if player == null or spot == null:
		return
	var mirror := get_tree().get_first_node_in_group("mirror") as Node3D
	var face := spot.global_rotation.y
	if mirror:
		var d := mirror.global_position - spot.global_position
		face = atan2(d.x, d.z)
	_face = Vector3(sin(face), 0, cos(face))
	if player.has_method("lock_to"):
		player.lock_to(spot.global_position - _face * STEP_BACK, face)
	if body:
		_old_oil = float(body.get("oil"))
		if oiled:
			body.set("oil", 1.0)
	_old_cam = player.get("camera")
	_cam = Camera3D.new()
	_cam.fov = 55
	add_child(_cam)
	_update_camera(1.0)
	_cam.current = true


## A 3/4 front view (as if from the mirror's corner), slowly swaying, punching in on hits.
func _update_camera(delta: float) -> void:
	if _cam == null or player == null:
		return
	_fov_kick = move_toward(_fov_kick, 0.0, delta * 3.0)
	var side := _face.cross(Vector3.UP).normalized()
	var sway := sin(song_time * 0.4) * 0.5
	var p := player.global_position
	_cam.global_position = p + _face * 2.3 + side * (0.8 + sway * 0.6) + Vector3.UP * (1.3 + (scorer.hype * 0.003 if scorer else 0.0))
	_cam.look_at(p + Vector3.UP * 1.0 + side * 0.55, Vector3.UP)
	_cam.fov = 60.0 - _fov_kick * 4.0


## Gym NPCs nearby (if any are in the scene) turn to the player and react.
func _npc_react(kind: String) -> void:
	if player == null or not is_inside_tree():
		return
	for npc in get_tree().get_nodes_in_group("gym_npc"):
		if not (npc is Node3D) or npc.global_position.distance_to(player.global_position) > NPC_RANGE:
			continue
		if npc.has_method("is_down") and npc.is_down():
			continue
		if npc.has_method("face_point"):
			npc.face_point(player.global_position)
		if kind == "cheer" and npc.has_method("pulse"):
			npc.pulse(0.3)
		var lines: Array = NPC_CHEERS if kind == "cheer" else NPC_LAUGHS
		var l := Label3D.new()
		l.text = lines[randi() % lines.size()]
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.font_size = 48
		l.outline_size = 12
		l.modulate = Color("ffd166") if kind == "cheer" else Color("bde0fe")
		l.no_depth_test = true
		npc.add_child(l)
		l.position = Vector3(0, 2.3, 0)
		_npc_labels.append(l)


func _tick_beat() -> void:
	if song_time >= chart.end_time():
		return
	var half := int(floor(song_time / (chart.beat_length() * 0.5)))
	if half == _last_half:
		return
	_last_half = half
	if half % 2 == 1:
		beat.play("hat")
	else:
		beat.play("kick_accent" if (half / 2) % 4 == 0 else "kick")


func _sfx(event: StringName) -> void:
	if has_node("/root/Audio"):
		get_node("/root/Audio").play(event)


func _shop(from: Node) -> Node:
	var shop := from.get_node_or_null("/root/Shop") if from.is_inside_tree() else null
	if shop and shop.has_method("has_player") and shop.has_player(shop_pid):
		return shop
	return null


func _load_best() -> int:
	if not FileAccess.file_exists(best_path):
		return 0
	var d = JSON.parse_string(FileAccess.get_file_as_string(best_path))
	return int(d.get("best", 0)) if d is Dictionary else 0


func _save_best() -> void:
	var f := FileAccess.open(best_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"best": best_score}))


# ------------------------------------------------------------------ UI

func _popup(text: String, col: Color, big: float = 0.0) -> void:
	_popups.append({"text": text, "col": col, "life": 0.8 + big * 0.6, "big": big})


func _draw_ui() -> void:
	var o := _ui
	var font := ThemeDB.fallback_font
	_text(o, font, Vector2(60, 80), "SCORE %d" % scorer.score, 40, Color.WHITE)
	_text(o, font, Vector2(460, 80), "COMBO %d   x%.1f" % [scorer.combo, scorer.combo_multiplier()], 30, Color("ffd166"))
	var bonus := "SIZE x%.2f" % size_mult
	if oiled:
		bonus += " (OILED)"
	if absf(shop_mult - 1.0) > 0.001:
		bonus += "   GEAR x%.2f" % shop_mult
	_text(o, font, Vector2(60, 425), "%s  =  x%.2f    BEST %d    [D F J K] pose  [Esc] leave" % [bonus, total_mult, best_score],
		20, Color(1, 1, 1, 0.75))
	var r := Rect2(60, 440, 780, 20)
	o.draw_rect(r, Color(0, 0, 0, 0.6))
	var v := clampf(scorer.hype / 100.0, 0, 1)
	o.draw_rect(Rect2(r.position, Vector2(r.size.x * v, r.size.y)), Color("ff6b6b").lerp(Color("ffd166"), v))
	o.draw_string(font, r.position + Vector2(6, r.size.y - 3), "CROWD HYPE", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.BLACK)
	var beat_i := int(floor(song_time / chart.beat_length()))
	if state == "play" and beat_i < chart.lead_in_beats:
		var t := "GET READY" if beat_i < 1 else str(chart.lead_in_beats - beat_i)
		_text(o, font, Vector2(960, 620), t, 80, Color.WHITE, true)
	for p in ([] if state == "results" else _popups):
		var col: Color = p["col"]
		col.a = clampf(float(p["life"]) / 0.3, 0.0, 1.0)
		var big: float = p["big"]
		var y := 640.0 - (1.0 - float(p["life"])) * 50.0 - big * 70.0
		_text(o, font, Vector2(420, y), p["text"], int(48 + big * 18), col, true)
	if state == "results":
		o.draw_rect(Rect2(610, 300, 700, 440), Color(0, 0, 0, 0.82))
		_text(o, font, Vector2(960, 370), "ROUTINE COMPLETE", 44, Color.WHITE, true)
		_text(o, font, Vector2(960, 470), "GRADE %s" % scorer.grade(), 76, Color("ffd166"), true)
		_text(o, font, Vector2(960, 530), "Score %d   Best combo %d   Accuracy %d%%" % [scorer.score, scorer.max_combo,
			int(scorer.accuracy() * 100)], 24, Color.WHITE, true)
		_text(o, font, Vector2(960, 570), "Perfect %d  Good %d  Wrong %d  Missed %d" % [scorer.counts["perfect"],
			scorer.counts["good"], scorer.counts["wrong"], scorer.counts["miss"]], 22, Color(1, 1, 1, 0.8), true)
		if result.get("new_best", false):
			_text(o, font, Vector2(960, 620), "NEW PERSONAL BEST!", 30, Color("7cff4f"), true)
		_text(o, font, Vector2(960, 700), "[Enter] go again     [E] / [Esc] leave the mirror", 24, Color(1, 1, 1, 0.7), true)


static func _text(o: CanvasItem, font: Font, pos: Vector2, text: String, size: int, col: Color, centered := false) -> void:
	var p := pos
	var w := -1.0
	var align := HORIZONTAL_ALIGNMENT_LEFT
	if centered:
		p = pos - Vector2(500, 0)
		w = 1000.0
		align = HORIZONTAL_ALIGNMENT_CENTER
	o.draw_string_outline(font, p, text, align, w, size, 8, Color(0, 0, 0, col.a))
	o.draw_string(font, p, text, align, w, size, col)
