class_name MirrorRoutine
extends Node
## THE MIRROR FLEX-OFF: a short, silly flexing minigame with your real body.
##
## HOLD a pose button to flex harder: you swell up, go red and tremble. Let go
## in the gold zone for a HUGE flex. Hold too long and you OVER-FLEX: pants rip,
## cramp, fart or a popped bicep, and the gym laughs at you. Chain different
## poses for a multiplier. HYPE MOMENTS ask you to mash one button. 25 seconds.
## Rules live in game/flex_off.gd; this file is the show.
##
## gym_game.gd starts it when you press E at the mirror:
##     var r := MirrorRoutine.new()
##     r.setup(game, pose_spot)
##     game.add_child(r)
##     r.finished.connect(...)
##
## Uses: body-morph (your CartoonBody poses, swells, goes red), sim-core (muscle,
## fat, pump -> size bonus), shop-upgrades (oil + posing_score_mult), npcs (regulars
## cheer or laugh), audio (grunts, rips, crowd), ui-hud (PR popup on an A or S),
## mirror-posing (input actions incl. gamepad, 2D crowd).
##
## Controller: X / A / Y / B. Keyboard: D F J K (or 1 2 3 4, or arrows).
## Esc / Back leaves. Enter / Start on the results card goes again, E leaves.

const PosingCrowd = preload("res://modules/mirror-posing/posing/crowd.gd")
const InputSetup = preload("res://modules/mirror-posing/posing/input_setup.gd")

## result: {"score", "grade", "accuracy", "max_combo", "counts", "new_best", "multiplier"}.
## Empty if the player quit before the end.
signal finished(result: Dictionary)

const GOOD_GRADES := ["S", "A"]
## How far gym NPCs can be and still react (metres).
const NPC_RANGE := 9.0
## Stand back from the mirror so the camera fits between you and it (metres).
const STEP_BACK := 1.2
## Lane -> CartoonBody pose, button label (Xbox layout first), button colour.
const LANES := [
	{"pose": "double_biceps", "name": "DOUBLE BICEPS", "pad": "X", "key": "D", "col": Color("4da3ff")},
	{"pose": "front_lat_spread", "name": "LAT SPREAD", "pad": "A", "key": "F", "col": Color("3ecf8e")},
	{"pose": "side_chest", "name": "SIDE CHEST", "pad": "Y", "key": "J", "col": Color("ffd23f")},
	{"pose": "most_muscular", "name": "MOST MUSCULAR", "pad": "B", "key": "K", "col": Color("ff5d73")},
]
const QUALITY_TEXT := {"huge": ["HUGE!", "MONSTROUS!", "UNREAL!", "GODLIKE!"], "good": ["NICE", "SOLID", "OKAY OKAY"],
	"weak": ["...was that a flex?", "weak", "*polite clapping*"]}
const GAG_TEXT := {
	"pants_rip": ["*RIIIIIP*", "Your shorts gave up."],
	"cramp": ["CRAMP! CRAMP! CRAMP!", "Locked up like a statue."],
	"fart": ["*PFFFRRRT*", "Flexed a little too hard."],
	"popped_bicep": ["*POP*", "Your bicep went somewhere."],
}
const NPC_CHEERS := ["YEAH BUDDY!", "LIGHTWEIGHT!", "Look at those lats!", "SHEESH", "Okay, I see you.", "HUGE!"]
const NPC_LAUGHS := ["HAHAHA", "LMAO did he just", "Bro...", "*films it*", "Somebody open a window", "I felt that one"]

## Size bonus guesses: 1 + muscle x 0.3 + pump x 0.1 - fat x 0.1 (+0.1 oiled), then x shop gear.
const MUSCLE_BONUS := 0.3
const PUMP_BONUS := 0.1
const FAT_PENALTY := 0.1
const OIL_BONUS := 0.1

var player: Node3D            # GymPlayer
var body: Node3D              # its CartoonBody
var sim: RefCounted           # GymSim (optional)
var spot: Node3D
var shop_pid := "local"
var best_path := "user://mirror_best.json"
var seed_value := 0
var auto_play := false        # tests: a bot plays the flex-off

var muscle := 0.5
var fat := 0.2
var pump := 0.0
var oiled := false
var shop_mult := 1.0
var size_mult := 1.0
var total_mult := 1.0
var best_score := 0

var flex: FlexOff
var state := "play"           # howto, play, results
var _card: HowToCard          # first-visit "how to flex" card
var _tips: CanvasItem         # first-day tips box, hidden while flexing
var game_time := 0.0
var result: Dictionary = {}

var _layer: CanvasLayer
var _ui: Node2D
var crowd: PosingCrowd
var _cam: Camera3D
var _old_cam: Camera3D
var _old_oil := 0.0
var _old_scale := Vector3.ONE
var _old_shorts := Color.TRANSPARENT
var _popups: Array = []
var _npc_labels: Array = []
var _fov_kick := 0.0
var _shake := 0.0
var _face := Vector3.FORWARD
var _hud: CanvasItem
var _gag := ""
var _gag_t := 0.0
var _swell := 0.0             # extra size from mashing during hype moments
var _bot_t := 0.0
var _bot_target := 0.85


## Reads the player, body, sim and shop from the gym scene. Call before add_child.
func setup(game: Node, pose_spot: Node3D) -> void:
	spot = pose_spot
	player = game.get("player")
	body = player.get("body") if player else null
	sim = game.get("sim")
	_hud = game.get("hud")
	_tips = game.get("tutorial")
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
	_layer = CanvasLayer.new()
	_layer.layer = 5
	add_child(_layer)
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
	if _tips and _tips.visible:
		_tips.visible = false   # the tips box sat on top of the crowd meter
	else:
		_tips = null
	if body:
		_old_scale = body.scale
	_place_player_and_camera()
	restart()
	# First couple of visits: a "how to flex" card; any pose button starts.
	_card = HowToCard.for_flex_off()
	if _card:
		state = "howto"
		_layer.add_child(_card)


func restart() -> void:
	if seed_value == 0:
		seed_value = randi()
	size_mult = body_multiplier(muscle, fat, pump, oiled, 1.0)
	total_mult = body_multiplier(muscle, fat, pump, oiled, shop_mult)
	flex = FlexOff.new(seed_value, total_mult)
	flex.flex_started.connect(_on_flex_started)
	flex.flexed.connect(_on_flexed)
	flex.over_flexed.connect(_on_over_flexed)
	flex.hype_started.connect(_on_hype_started)
	flex.hype_ended.connect(_on_hype_ended)
	flex.finished.connect(_finish)
	game_time = 0.0
	_popups.clear()
	_gag = ""
	_swell = 0.0
	result = {}
	state = "play"
	_body_pose("relaxed")
	_music(0.4)


func _process(delta: float) -> void:
	step(delta)


## Advances the flex-off. Split from _process so tests can drive it.
func step(delta: float) -> void:
	game_time += delta
	if state == "play":
		if auto_play:
			_bot(delta)
		flex.update(delta)
	_gag_t = maxf(0.0, _gag_t - delta)
	_swell = move_toward(_swell, 0.0, delta * 0.08)
	_animate_body(delta)
	crowd.hype = flex.hype
	_shake = move_toward(_shake, 0.0, delta * 2.5)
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
	var interact: bool = InputMap.has_action("interact") and event.is_action_pressed("interact")
	if event.is_action_pressed("posing_back") or (state == "results" and interact):
		get_viewport().set_input_as_handled()
		close()
		return
	if state == "howto":
		var go := interact or event.is_action_pressed("posing_start")
		for lane in 4:
			go = go or event.is_action_pressed("solo_pose_%d" % lane)
		if go and _card and _card.can_dismiss():
			get_viewport().set_input_as_handled()
			_card.dismiss()
			_card = null
			state = "play"
		return
	if state == "results":
		if event.is_action_pressed("posing_start"):
			get_viewport().set_input_as_handled()
			seed_value = 0
			restart()
		return
	for lane in 4:
		var a := "solo_pose_%d" % lane
		if event.is_action_pressed(a):
			get_viewport().set_input_as_handled()
			press(lane)
			return
		if event.is_action_released(a):
			get_viewport().set_input_as_handled()
			release(lane)
			return


## Current bind for a lane, from the FlatBurrito Custom Keybinds when that autoload exists.
func _key_label(lane: int) -> String:
	var kb := get_node_or_null("/root/Keybinds")
	if kb and kb.has_method("label"):
		return str(kb.label("solo_pose_%d" % lane))
	return LANES[lane]["key"]


## Button down (also used by tests).
func press(lane: int) -> void:
	if state == "play":
		flex.press(lane)


## Button up.
func release(lane: int) -> void:
	if state == "play":
		flex.release(lane)


## Leave the mirror. Emits finished with the last result (empty if quit mid-routine).
func close() -> void:
	if not is_inside_tree():
		return
	if _hud:
		_hud.visible = true
	if _tips and is_instance_valid(_tips) and _tips.get("active"):
		_tips.visible = true
	if body:
		body.set("oil", _old_oil)
		body.scale = _old_scale
		body.set("redness", 0.0)
		if _old_shorts != Color.TRANSPARENT:
			body.set_colors(body.skin_color, _old_shorts)
	if _old_cam and is_instance_valid(_old_cam):
		_old_cam.current = true
	_music(0.0)
	for l in _npc_labels:
		if is_instance_valid(l):
			l.queue_free()
	finished.emit(result)
	queue_free()


# ------------------------------------------------------------------ the show

func _on_flex_started(lane: int) -> void:
	_body_pose(LANES[lane]["pose"])
	_sfx(&"rep_grunt")


func _on_flexed(lane: int, quality: String, pts: int) -> void:
	var lines: Array = QUALITY_TEXT[quality]
	var col := {"huge": Color("ffd166"), "good": Color("8ce99a"), "weak": Color("adb5bd")}[quality] as Color
	_popup("%s  +%d" % [lines[randi() % lines.size()], pts], col, 1.0 if quality == "huge" else 0.0)
	if flex.chain >= 2 and quality != "weak":
		_popup("POSE CHAIN x%.2f" % flex.chain_multiplier(), Color("ff9f1c"), 0.4)
	match quality:
		"huge":
			_sfx(&"pose_flex")
			crowd.react("cheer")
			_fov_kick = 1.0
			if body:
				body.kick_jiggle(Vector3(0, -1.0, 0))
				body.set("oil", maxf(float(body.get("oil")), minf(1.0, 0.2 + flex.chain * 0.15)))
				body.add_pump(0.05)
			if flex.chain >= 3:
				_sfx(&"crowd_cheer")
				crowd.react("roar")
				_npc_react("cheer")
		"good":
			_sfx(&"rep_complete")
			crowd.react("clap")
			_fov_kick = 0.4
		"weak":
			crowd.react("boo")
	_music(clampf(flex.hype / 100.0, 0.2, 1.0))
	if body and quality != "huge":
		_body_pose("relaxed")


func _on_over_flexed(_lane: int, gag: String) -> void:
	_gag = gag
	_gag_t = FlexOff.STUN_SEC[gag] + 0.4
	_shake = 1.0
	var t: Array = GAG_TEXT[gag]
	_popup(t[0], Color("ff6b6b"), 1.4)
	_popup(t[1], Color.WHITE, 0.0)
	crowd.react("laugh")
	_npc_react("laugh")
	if body == null:
		return
	match gag:
		"pants_rip":
			_sfx(&"pants_rip")
			body.kick_jiggle(Vector3(0, -2.0, -1.0))
			if _old_shorts == Color.TRANSPARENT:
				_old_shorts = body.shorts_color
			body.set_colors(body.skin_color, Color("ff5d73"))   # boxers showing
		"cramp":
			_sfx(&"max_effort_grunt")
			body.set("redness", 1.0)
		"fart":
			if has_node("/root/Audio"):
				get_node("/root/Audio").play(&"pants_rip", null, {"pitch": randf_range(0.42, 0.5), "volume_db": 2.0})
			body.kick_jiggle(Vector3(0, 0.5, -2.5))
		"popped_bicep":
			_sfx(&"ragdoll_hit")
			body.kick_jiggle(Vector3(1.5, -2.5, 0))
			_body_pose("relaxed")


func _on_hype_started(lane: int) -> void:
	var l: Dictionary = LANES[lane]
	_sfx(&"crowd_cheer")
	_body_pose(l["pose"])
	crowd.react("roar")


func _on_hype_ended(taps: int, pts: int) -> void:
	var msg := "%d TAPS  +%d" % [taps, pts]
	if taps >= 18:
		msg = "THE MIRROR CRACKED. " + msg
		_npc_react("cheer")
	elif taps < 5:
		msg = "*crickets*  " + msg
	_popup(msg, Color("ffd166"), 0.6)
	_body_pose("relaxed")


func _finish() -> void:
	state = "results"
	_popups.clear()
	var g := flex.grade()
	var good := g in GOOD_GRADES
	result = {"score": flex.score, "grade": g, "accuracy": flex.accuracy(),
		"max_combo": flex.max_chain, "counts": flex.counts.duplicate(),
		"new_best": flex.score > best_score, "multiplier": total_mult, "gags": flex.gags_seen.duplicate()}
	if result["new_best"]:
		best_score = flex.score
		_save_best()
	_body_pose("victory" if good or g == "B" else "relaxed")
	crowd.react("roar" if good else ("clap" if g == "B" else "laugh"))
	_npc_react("cheer" if good else "laugh")
	if good:
		_sfx(&"personal_record")
		_sfx(&"crowd_cheer")
		if has_node("/root/UiBus"):
			var bus := get_node("/root/UiBus")
			var label := "GRADE %s FLEX-OFF" % g
			if result["new_best"]:
				label += " (NEW BEST)"
			bus.report_pr(bus.local_name, label, float(flex.score), "PTS")


## Swell, go red and shake while holding; cramp freezes you trembling.
func _animate_body(delta: float) -> void:
	if body == null:
		return
	var p := flex.power if flex and flex.holding != -1 else 0.0
	var wob := sin(game_time * (20.0 + p * 30.0)) * 0.02 * p
	var cramp := _gag == "cramp" and _gag_t > 0.0
	if cramp:
		wob = sin(game_time * 60.0) * 0.03
	var target := 1.0 + p * 0.1 + _swell + (0.06 if _gag == "popped_bicep" and _gag_t > 0.0 else 0.0)
	var cur: float = body.scale.y / maxf(0.01, _old_scale.y)
	var s := lerpf(cur, target, minf(1.0, delta * 10.0))
	body.scale = _old_scale * Vector3(s + wob, s - wob * 0.5, s + wob)
	if not cramp:
		body.set("redness", maxf(float(body.get("redness")) - delta * 0.6, p))
	_shake = maxf(_shake, maxf(0.0, p - 0.6) * 0.8)
	if p > FlexOff.ZONE.y and Engine.get_process_frames() % 12 == 0:
		body.kick_jiggle(Vector3(randf_range(-0.4, 0.4), -0.3, 0))
	if flex and flex.hype_left > 0.0:
		_swell = minf(0.25, 0.01 * flex.hype_taps)


## Test bot: holds a new pose each time and lets go around the zone (sometimes late).
func _bot(delta: float) -> void:
	_bot_t -= delta
	if flex.hype_left > 0.0:
		if _bot_t <= 0.0:
			flex.press(flex.hype_lane)
			_bot_t = 0.12
		return
	if flex.holding == -1 and flex.stun <= 0.0 and _bot_t <= 0.0:
		flex.press((maxi(flex.last_lane, 0) + 1) % 4)
		_bot_target = randf_range(0.7, 1.2)   # sometimes over-flexes
	elif flex.holding != -1 and flex.power >= _bot_target:
		flex.release(flex.holding)
		_bot_t = 0.15


func _body_pose(pose: String) -> void:
	if body:
		body.play_pose(pose)


func _music(intensity: float) -> void:
	if has_node("/root/Audio"):
		get_node("/root/Audio").set_music_intensity(intensity, 0.8)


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


## A 3/4 front view from the mirror's side, swaying, shaking while you strain, punching in on big flexes.
func _update_camera(delta: float) -> void:
	if _cam == null or player == null:
		return
	_fov_kick = move_toward(_fov_kick, 0.0, delta * 3.0)
	var side := _face.cross(Vector3.UP).normalized()
	var sway := sin(game_time * 0.4) * 0.5
	var p := player.global_position
	var shake := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.05
	_cam.global_position = p + _face * 2.3 + side * (0.8 + sway * 0.6) + Vector3.UP * 1.3 + shake
	_cam.look_at(p + Vector3.UP * 1.0 + side * 0.55, Vector3.UP)
	_cam.fov = 60.0 - _fov_kick * 6.0


## Gym NPCs nearby (if any are in the scene) turn to the player and react.
func _npc_react(kind: String) -> void:
	if player == null or not is_inside_tree():
		return
	var near := get_tree().get_nodes_in_group("gym_npc").filter(func(n): return n is Node3D \
		and n.global_position.distance_to(player.global_position) <= NPC_RANGE)
	near.sort_custom(func(a, b): return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position))
	for npc in near.slice(0, 2):   # two reactions at a time keeps it readable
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
		l.font_size = 30
		l.outline_size = 10
		l.modulate = Color("ffd166") if kind == "cheer" else Color("bde0fe")
		l.no_depth_test = true
		npc.add_child(l)
		l.position = Vector3(0, 2.3, 0)
		_npc_labels.append(l)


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
	_popups.append({"text": text, "col": col, "life": 0.9 + big * 0.5, "big": big})
	if _popups.size() > 4:
		_popups.pop_front()


func _draw_ui() -> void:
	var o := _ui
	var font := ThemeDB.fallback_font
	_text(o, font, Vector2(60, 80), "FLEX-OFF", 44, Color("ffd166"))
	_text(o, font, Vector2(60, 130), "SCORE %d" % flex.score, 36, Color.WHITE)
	_text(o, font, Vector2(60, 172), "CHAIN x%.2f" % flex.chain_multiplier(), 26, Color("ff9f1c"))
	# Time left
	var tr := Rect2(60, 190, 420, 14)
	o.draw_rect(tr, Color(0, 0, 0, 0.6))
	o.draw_rect(Rect2(tr.position, Vector2(tr.size.x * flex.time_left() / FlexOff.ROUND_SEC, tr.size.y)), Color("8ce99a"))
	# Buttons: hold to flex
	for i in 4:
		var l: Dictionary = LANES[i]
		var c := Vector2(110, 270 + i * 82)
		var held := flex.holding == i or (flex.hype_lane == i and flex.hype_left > 0.0 and int(game_time * 12) % 2 == 0)
		o.draw_circle(c, 30.0 if held else 26.0, l["col"] if held else Color(l["col"], 0.75))
		o.draw_string(font, c + Vector2(-9, 10), l["pad"], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.BLACK)
		_text(o, font, c + Vector2(44, 8), "%s   [%s]" % [l["name"], _key_label(i)], 24, Color.WHITE if held else Color(1, 1, 1, 0.8))
	_text(o, font, Vector2(60, 620), "HOLD to flex, let go in the GOLD.", 20, Color(1, 1, 1, 0.75))
	_text(o, font, Vector2(60, 646), "Don't over-flex. Switch poses to chain.", 20, Color(1, 1, 1, 0.75))
	# Flex meter (vertical, right of centre)
	var m := Rect2(1760, 260, 46, 520)
	o.draw_rect(m, Color(0, 0, 0, 0.65))
	var y_of := func(v: float) -> float: return m.end.y - m.size.y * clampf(v / FlexOff.OVER, 0.0, 1.0)
	o.draw_rect(Rect2(m.position.x, y_of.call(FlexOff.ZONE.y), m.size.x, y_of.call(FlexOff.ZONE.x) - y_of.call(FlexOff.ZONE.y)), Color("ffd166", 0.5))
	o.draw_rect(Rect2(m.position.x, m.position.y, m.size.x, y_of.call(FlexOff.ZONE.y) - m.position.y), Color("ff5d73", 0.35))
	var p := flex.power if flex.holding != -1 else 0.0
	var fill_col := Color("8ce99a")
	if p >= FlexOff.ZONE.x:
		fill_col = Color("ffd166")
	if p > FlexOff.ZONE.y:
		fill_col = Color("ff5d73")
	var fy: float = y_of.call(p)
	o.draw_rect(Rect2(m.position.x + 6, fy, m.size.x - 12, m.end.y - fy), fill_col)
	_text(o, font, Vector2(1783, 245), "FLEX", 22, Color.WHITE, true)
	if p > FlexOff.ZONE.y:
		_text(o, font, Vector2(1740, 830), "TOO MUCH!", 26, Color("ff5d73"), true)
	# Crowd hype
	var r := Rect2(560, 40, 800, 20)
	o.draw_rect(r, Color(0, 0, 0, 0.6))
	var v := clampf(flex.hype / 100.0, 0, 1)
	o.draw_rect(Rect2(r.position, Vector2(r.size.x * v, r.size.y)), Color("ff6b6b").lerp(Color("ffd166"), v))
	o.draw_string(font, r.position + Vector2(6, r.size.y - 3), "CROWD", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color.BLACK)
	var bonus := "SIZE x%.2f" % size_mult
	if oiled:
		bonus += " (OILED)"
	if absf(shop_mult - 1.0) > 0.001:
		bonus += "  GEAR x%.2f" % shop_mult
	_text(o, font, Vector2(560, 85), "%s  =  x%.2f     BEST %d     [%s] leave" % [bonus, total_mult, best_score, Pad.key_name("@posing_back")], 18, Color(1, 1, 1, 0.7))
	if flex.hype_left > 0.0:
		var l: Dictionary = LANES[flex.hype_lane]
		_text(o, font, Vector2(960, 200), "HYPE MOMENT! MASH [%s] / [%s]!!" % [l["pad"], _key_label(flex.hype_lane)], 64, l["col"], true)
		_text(o, font, Vector2(960, 260), "%d" % flex.hype_taps, 48, Color.WHITE, true)
	for pp in ([] if state == "results" else _popups):
		var col: Color = pp["col"]
		col.a = clampf(float(pp["life"]) / 0.3, 0.0, 1.0)
		var big: float = pp["big"]
		var y := 700.0 - (1.0 - float(pp["life"])) * 60.0 - big * 50.0
		_text(o, font, Vector2(700, y), pp["text"], int(40 + big * 22), col, true)
	if state == "results":
		o.draw_rect(Rect2(610, 300, 700, 440), Color(0, 0, 0, 0.82))
		_text(o, font, Vector2(960, 370), "FLEX-OFF OVER", 44, Color.WHITE, true)
		_text(o, font, Vector2(960, 470), "GRADE %s" % flex.grade(), 76, Color("ffd166"), true)
		_text(o, font, Vector2(960, 530), "Score %d   Best chain %d" % [flex.score, flex.max_chain], 24, Color.WHITE, true)
		var c: Dictionary = flex.counts
		_text(o, font, Vector2(960, 570), "Huge %d  Good %d  Weak %d  Over-flexed %d" % [c["huge"], c["good"], c["weak"], c["over"]], 22, Color(1, 1, 1, 0.8), true)
		if not flex.gags_seen.is_empty():
			_text(o, font, Vector2(960, 605), "Casualties: " + ", ".join(flex.gags_seen.map(func(g): return str(g).replace("_", " "))), 20, Color("ff8787"), true)
		if result.get("new_best", false):
			_text(o, font, Vector2(960, 645), "NEW PERSONAL BEST!", 30, Color("7cff4f"), true)
		_text(o, font, Vector2(960, 710), "[Enter / Start] again     [E / Back] leave", 24, Color(1, 1, 1, 0.7), true)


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
