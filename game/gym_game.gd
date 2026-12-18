extends Node3D
## The playable gym: wires the modules together for one local player.
##   gym-level   -> the garage, stations, spawn points, fridge, mirror
##   body-morph  -> the player's cartoon body (grows from the sim)
##   sim-core    -> sets, reps minigame, food, sleep, PRs
##   ui-hud      -> HUD (stats, clock, PR flash, feed, "done for today")
## Co-op, shop, NPCs, chaos and posing get wired in next.

const LevelScene := preload("res://modules/gym-level/main.tscn")
const HudScene := preload("res://modules/ui-hud/ui/hud/hud.tscn")
var save_path := "user://save_local.json"

## Gym-level station id -> sim lift id + body animation.
const STATIONS := {
	"squat": {"lift": "squat", "anim": "squat"},
	"bench": {"lift": "bench", "anim": "press"},
	"deadlift": {"lift": "deadlift", "anim": "squat"},
	"dumbbell": {"lift": "curl", "anim": "curl"},
	"pullup": {"lift": "row", "anim": "curl"},
}
const USE_RANGE := 1.6

var level: Node3D
var player: GymPlayer
var sim: GymSim
var hud: Control
var meter: RepMeter
var mg := GSRepMinigame.new()
var day_flow := GSDayFlow.new()

var _target: Dictionary = {}     # what the player can interact with right now
var _weights := {}               # lift id -> chosen weight (kg)
var _set_lift := ""
var _set_anim := ""
var _next_rep_in := -1.0
var _posing := false
var last_set: Dictionary = {}
var _goals: Array = [
	{id = "sets", text = "Do 3 sets", progress = 0, target = 3, done = false},
	{id = "chicken", text = "Eat 3 chicken breasts", progress = 0, target = 3, done = false},
	{id = "pose", text = "Flex in the mirror", progress = 0, target = 1, done = false},
]


func _ready() -> void:
	level = LevelScene.instantiate()
	level.preview_mode = false
	add_child(level)
	level.set_upgrade_slots_visible(false)
	_spawn_art_props()

	sim = GymSim.new()
	if FileAccess.file_exists(save_path):
		sim.load_from_file(save_path)
	sim.body_changed.connect(_on_body_changed)
	sim.personal_record.connect(_on_pr)
	UiBus.ui_sound.connect(func(kind): if kind in ["click", "hover", "back"]: Audio.play(&"ui_click"))
	sim.comedy_event.connect(func(_id, text): UiBus.feed_message.emit(text, Color("ffd23f")))
	mg.rep_finished.connect(_on_rep_finished)
	# Offline day flip: one player here; coop-net replaces this with GSDayFlow.bind_coop_net.
	day_flow.add_player("local", sim)
	day_flow.day_flipped.connect(_on_day_flipped)
	sim.done_for_day_changed.connect(_on_done_changed)

	player = GymPlayer.new()
	player.name = "Player"
	add_child(player)
	var spawns: Array = level.get_player_spawns()
	if spawns.size() > 0:
		var s: Node3D = spawns[0]
		player.global_position = s.global_position + Vector3(0, 0.1, 0)
		player.set_camera_yaw(s.global_rotation.y)
	_on_body_changed(sim.get_body_snapshot(), true)

	var ui := CanvasLayer.new()
	add_child(ui)
	hud = HudScene.instantiate()
	ui.add_child(hud)
	meter = RepMeter.new()
	meter.game = mg
	ui.add_child(meter)

	UiBus.day_done_requested.connect(_on_day_done)
	UiBus.crew_changed.emit([{name = UiBus.local_name, color_index = 0, pump = 0.0, is_host = true, done_for_day = false, is_local = true}])
	UiBus.goals_changed.emit(_goals)
	UiBus.money_changed.emit(0)
	UiBus.feed_message.emit("Welcome to the garage. Walk up to a station and press E.", Color.WHITE)
	_push_stats()


# ------------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	mg.update(delta)
	if _next_rep_in > 0.0:
		_next_rep_in -= delta
		if _next_rep_in <= 0.0 and sim.is_set_active():
			_begin_rep()
	if not sim.is_set_active() and not _posing:
		_find_target()
	if Engine.get_process_frames() % 15 == 0:
		_push_stats()


func _find_target() -> void:
	var best := {}
	var best_d := USE_RANGE
	var p := player.global_position
	for n in get_tree().get_nodes_in_group("station_use_point"):
		var st := str(n.get_meta("station", ""))
		var d := _flat_dist(p, n.global_position)
		if d < best_d and STATIONS.has(st):
			best_d = d
			best = {kind = "station", station = st, node = n}
	for n in get_tree().get_nodes_in_group("food_spot"):
		var d := _flat_dist(p, n.global_position)
		if d < best_d + 0.6:
			best_d = d
			best = {kind = "food", node = n}
	for n in get_tree().get_nodes_in_group("pose_spot"):
		var d := _flat_dist(p, n.global_position)
		if d < best_d:
			best_d = d
			best = {kind = "pose", node = n}
	_target = best
	hud.set_prompt(_prompt_text())


func _prompt_text() -> String:
	match _target.get("kind", ""):
		"station":
			var lift: String = STATIONS[_target.station].lift
			return "[E] %s  %.1f KG    [UP/DOWN] weight" % [GSData.lift(lift)["name"].to_upper(), _weight_for(lift)]
		"food":
			return "[E] EAT BOILED CHICKEN"
		"pose":
			return "[E] FLEX IN THE MIRROR"
	return ""


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ------------------------------------------------------------------ input

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or event.echo:
		return
	var k: int = event.keycode
	if k == KEY_SPACE and sim.is_set_active():
		if event.pressed:
			mg.press()
		else:
			mg.release()
		get_viewport().set_input_as_handled()
		return
	if not event.pressed:
		return
	if _posing:
		match k:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				var poses: Array = player.body.pose_names()
				player.body.play_pose(poses[mini(k - KEY_1, poses.size() - 1)])
				player.body.oil = minf(player.body.oil + 0.1, 1.0)
				Audio.play(&"pose_flex", player.global_position)
			KEY_E, KEY_ESCAPE:
				_posing = false
				player.unlock()
				UiBus.feed_message.emit("Mirror session over. You were magnificent.", Color.WHITE)
		return
	if sim.is_set_active():
		if k == KEY_R:
			_end_set()
		return
	match k:
		KEY_E:
			_interact()
		KEY_F2:
			player.toggle_blender_character()
			UiBus.feed_message.emit("Character: " + ("Blender model (preview, no animations yet)" if player.using_blender else "animated cartoon body"), Color.WHITE)
		KEY_UP, KEY_DOWN:
			if _target.get("kind", "") == "station":
				var lift: String = STATIONS[_target.station].lift
				_weights[lift] = maxf(2.5, _weight_for(lift) + (2.5 if k == KEY_UP else -2.5))


func _interact() -> void:
	match _target.get("kind", ""):
		"station":
			_start_set(_target.station, _target.node)
		"food":
			var r := sim.eat("boiled_chicken", 1, 0.5)
			if not r.get("ok", true) and r["eaten"] == 0 and r.has("reason"):
				UiBus.feed_message.emit(str(r["reason"]), Color("ff8a1f"))
			elif r["eaten"] > 0:
				UiBus.feed_message.emit("*chews boiled chicken sadly* (+31 g protein)", Color.WHITE)
				player.body.kick_jiggle(Vector3(0, -0.5, 0.3))
				Audio.play(&"eat_chomp", player.global_position)
				_bump_goal("chicken")
			else:
				UiBus.feed_message.emit("Your stomach says no. Not one more bite.", Color("ff8a1f"))
		"pose":
			_posing = true
			var n: Node3D = _target.node
			var mirror := get_tree().get_first_node_in_group("mirror") as Node3D
			var face := n.global_rotation.y
			if mirror:
				var d := mirror.global_position - n.global_position
				face = atan2(d.x, d.z)
			player.lock_to(n.global_position, face)
			player.set_camera_yaw(face)
			hud.set_prompt("[1-5] POSE    [E] DONE")
			_bump_goal("pose")


# ------------------------------------------------------------------ training

func _weight_for(lift: String) -> float:
	if not _weights.has(lift):
		var bar: float = GSData.lift(lift).get("bar", 0.0)
		_weights[lift] = maxf(maxf(bar, 2.5), snappedf(sim.current_1rm(lift) * 0.7, 2.5))
	return _weights[lift]


func _start_set(station: String, use_point: Node3D) -> void:
	var info: Dictionary = STATIONS[station]
	var w := _weight_for(info.lift)
	var r := sim.start_set(info.lift, w)
	if not r["ok"]:
		UiBus.feed_message.emit(str(r["reason"]), Color("ff6b6b"))
		return
	_set_lift = info.lift
	_set_anim = info.anim
	var station_node := use_point.get_parent() as Node3D
	var d := station_node.global_position - use_point.global_position
	var face := atan2(d.x, d.z) if d.length() > 0.05 else use_point.global_rotation.y
	player.lock_to(use_point.global_position, face)
	meter.title = "%s  %.1f kg" % [GSData.lift(info.lift)["name"], w]
	hud.set_prompt("")
	UiBus.ui_sound.emit("click")
	_begin_rep()


func _begin_rep() -> void:
	var p := sim.next_rep_params()
	mg.start(p["difficulty"], p["technique"])


func _on_rep_finished(result: Dictionary) -> void:
	var p := sim.next_rep_params()
	if p.get("impossible", false):
		result["success"] = false
	var c := sim.commit_rep(result)
	if result["success"]:
		player.body.do_rep(_set_anim)
		player.body.add_pump(0.05)
		var hard := float(result.get("difficulty", 0.0)) > 0.75
		Audio.play(&"max_effort_grunt" if hard else &"rep_grunt", player.global_position)
		Audio.set_music_intensity(clampf(float(result.get("difficulty", 0.0)) * 1.2, 0.0, 1.0))
	else:
		player.body.kick_jiggle(Vector3(0, -2.0, 0.5))
		player.body.redness = 1.0
		Audio.play(&"plate_drop", player.global_position)
	if c["set_over"]:
		_end_set()
	else:
		_next_rep_in = 1.1


func _end_set() -> void:
	if not sim.is_set_active():
		return
	mg.phase = GSRepMinigame.Phase.IDLE
	_next_rep_in = -1.0
	var s := sim.end_set()
	last_set = s
	UiBus.feed_message.emit("%s: %d reps, form %s" % [GSData.lift(_set_lift)["name"], s["reps"], s["grade"]], Color("7cff4f"))
	if s["reps"] > 0:
		_bump_goal("sets")
		Audio.play(&"rep_complete")
	Audio.set_music_intensity(0.0)
	_weights.erase(_set_lift)
	player.unlock()
	sim.save_to_file(save_path)


func _on_pr(lift_id: String, kind: String, value: float) -> void:
	if kind == "weight":
		Audio.play(&"personal_record")
		Audio.play(&"crowd_cheer")
		UiBus.report_pr(UiBus.local_name, GSData.lift(lift_id)["name"], roundf(value * 2.2046), "LB")


# ------------------------------------------------------------------ day / body / HUD

func _on_day_done(done: bool) -> void:
	if done:
		_end_set()
	if not sim.set_done_for_day(done):
		UiBus.feed_message.emit("Too late to get up. You're out cold.", Color("ff8a1f"))


func _on_done_changed(done: bool) -> void:
	UiBus.crew_changed.emit([{name = UiBus.local_name, color_index = 0, pump = player.body.pump, is_host = true, done_for_day = done, is_local = true}])
	if done:
		sim.save_to_file(save_path)


func _on_day_flipped(day: int, reports: Dictionary) -> void:
	var report: Dictionary = reports.get("local", {})
	sim.save_to_file(save_path)
	UiBus.day_flipped.emit(day)
	var grown := []
	for g in report.get("growth", {}).keys():
		if float(report["growth"][g]) > 0.002:
			grown.append(g)
	if report.get("passed_out", false):
		UiBus.feed_message.emit("You woke up on the gym floor. Bad sleep.", Color("ff8a1f"))
	if grown.is_empty():
		UiBus.feed_message.emit("You slept. Nothing grew. Train, eat protein, sleep.", Color.WHITE)
	else:
		UiBus.feed_message.emit("Overnight gains: " + ", ".join(grown), Color("7cff4f"))
	for goal in _goals:
		goal.progress = 0
		goal.done = false
	UiBus.goals_changed.emit(_goals)
	_on_done_changed(false)


func _on_body_changed(snap: Dictionary, instant := false) -> void:
	var m: Dictionary = snap.get("muscle", {})
	var g := func(k): return float(m.get(k, 0.0))
	var stats := {
		"fat": clampf(float(snap.get("body_fat", 0.2)) + float(snap.get("bloat", 0.0)) * 0.3, 0.0, 1.0),
		"chest": g.call("chest"), "shoulders": g.call("shoulders"), "back": g.call("back"),
		"arms": g.call("arms"), "forearms": g.call("arms") * 0.8, "core": g.call("core"),
		"glutes": g.call("glutes"), "quads": maxf(g.call("quads"), g.call("hamstrings") * 0.8),
		"calves": g.call("calves"), "neck": (g.call("back") + g.call("shoulders")) * 0.4,
	}
	player.body.apply_stats_dict(stats, instant)
	player.apply_blender_stats(stats)


func _push_stats() -> void:
	var st := sim.get_stats()
	var big := 0.0
	var elite := 0.0
	for id in ["squat", "bench", "deadlift"]:
		big += sim.base_1rm(id)
		elite += float(GSData.lift(id)["elite_1rm"])
	UiBus.stat_changed.emit("strength", 100.0 * big / elite, 100.0)
	UiBus.stat_changed.emit("stamina", float(st["endurance"]) * 100.0, 100.0)
	UiBus.stat_changed.emit("energy", float(st["energy"]), 100.0)
	var n: Dictionary = st["nutrition"]
	UiBus.stat_changed.emit("hunger", clampf(100.0 * float(n["kcal"]) / maxf(1.0, float(n["kcal_target"])), 0.0, 100.0), 100.0)
	UiBus.stat_changed.emit("pump", player.body.pump * 100.0, 100.0)
	var h := float(st["hour"])
	UiBus.clock_changed.emit(int(st["day"]), int(h) % 24, int(fmod(h, 1.0) * 60.0))


func _bump_goal(id: String) -> void:
	for goal in _goals:
		if goal.id == id:
			goal.progress = mini(goal.progress + 1, goal.target)
			goal.done = goal.progress >= goal.target
	UiBus.goals_changed.emit(_goals)


## Loose Blender-made plates and dumbbells on the floor, as rigid bodies for chaos.
func _spawn_art_props() -> void:
	var items := [
		["Plate_20kg", 20.0, Vector3(-2.6, 0.3, -2.2)], ["Plate_10kg", 10.0, Vector3(-2.2, 0.3, -2.6)],
		["Plate_5kg", 5.0, Vector3(1.8, 0.3, -1.8)], ["Dumbbell_10kg", 10.0, Vector3(-3.2, 0.2, -5.6)],
		["Dumbbell_15kg", 15.0, Vector3(-3.0, 0.2, -5.0)], ["Kettlebell_16kg", 16.0, Vector3(2.6, 0.3, -2.8)],
	]
	for it in items:
		var rb := ArtProps.make_loose(it[0], it[1])
		if rb == null:
			continue
		rb.position = it[2]
		if str(it[0]).begins_with("Plate"):
			rb.rotation_degrees = Vector3(0, 0, 90)  # lie flat
		level.add_child(rb)
		rb.body_entered.connect(func(_b): if rb.linear_velocity.length() > 2.0: Audio.play(&"plate_clink", rb.global_position))
		rb.contact_monitor = true
		rb.max_contacts_reported = 2
