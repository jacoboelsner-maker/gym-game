class_name SwoleMate
extends ChaosPlayer
## One AI swole mate: a bot crew member with its own GymSim, cartoon body and
## personality. It walks to stations, the fridge and the mirror, does real
## sim sets (rep by rep, so you can watch), eats, poses, gets ragdolled, and
## goes to bed. Its "done for the day" counts for the day flip like a player's.
##
## The SwoleMates manager owns these and tells them where things are.

signal barked(mate: SwoleMate, text: String, kind: String)
signal personal_record(mate: SwoleMate, lift_id: String, value: float)

enum State { THINK, WALK, LIFT, EAT, POSE, NAP, BED }

const ARRIVE_DIST := 0.35
const REP_TIME := 1.25
const BARK_CHANCE := 0.55

var mate_id := ""
var personality: Dictionary = {}
var sim: GymSim
var body: CartoonBody
var manager: Node            # SwoleMates (duck-typed to keep the class graph simple)
var state := State.THINK
var plan: Dictionary = {}
var color_index := 1
var display_name := ""       # same field NPCs use, so the feed can show our lines

var _target_node: Node3D
var _target_pos := Vector3.ZERO
var _timer := 0.0
var _reps_done := 0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _walk_t := 0.0
var _name_label: Label3D
var _status_label: Label3D
var _home := Vector3.ZERO


func setup(p: Dictionary, s: GymSim, idx: int) -> void:
	personality = p
	mate_id = "bot_" + str(p["id"])
	player_name = str(p["name"])
	display_name = player_name
	sim = s
	color_index = idx
	color = p.get("shorts", Color.WHITE)
	is_local = false


func _ready() -> void:
	add_to_group("player")      # NPCs react to us like any gym-goer
	add_to_group("swole_mate")
	super._ready()
	_home = global_position
	sim.body_changed.connect(_on_body_changed)
	sim.personal_record.connect(func(lift_id, kind, value):
		if kind == "weight":
			personal_record.emit(self, lift_id, value))
	recovered.connect(func(): if state == State.THINK: _timer = 0.5)
	# Flop as themselves, not as grey ovals (game/ragdoll_skin.gd).
	ragdolled.connect(func(_r): if is_instance_valid(ragdoll_body): RagdollSkin.attach(body, ragdoll_body, _visual))
	_on_body_changed(sim.get_body_snapshot(), true)
	_timer = randf_range(0.5, 2.5)   # don't all move on the same frame


func _build_visual() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	body = CartoonBody.new()
	body.name = "Body"
	body.rotation.y = PI   # CartoonBody faces +Z, ChaosPlayer faces -Z
	body.skin_color = personality.get("skin", body.skin_color)
	body.shorts_color = personality.get("shorts", body.shorts_color)
	body.hair_color = personality.get("hair", body.hair_color)
	body.band_color = personality.get("shorts", body.band_color).lightened(0.3)
	_visual.add_child(body)
	_name_label = Label3D.new()
	_name_label.text = player_name
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.position = Vector3(0, 2.25, 0)
	_name_label.font_size = 32
	_name_label.outline_size = 10
	_name_label.modulate = personality.get("shorts", Color.WHITE).lightened(0.35)
	add_child(_name_label)
	_status_label = Label3D.new()
	_status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_status_label.position = Vector3(0, 2.0, 0)
	_status_label.font_size = 22
	_status_label.outline_size = 8
	add_child(_status_label)


# ------------------------------------------------------------------ brain loop

func _process(delta: float) -> void:
	_bob(delta)
	if is_ragdoll:
		return
	match state:
		State.THINK:
			_timer -= delta
			if _timer <= 0.0:
				_think()
		State.WALK:
			_walk(delta)
		State.LIFT:
			_timer -= delta
			if _timer <= 0.0:
				_do_rep()
		State.EAT, State.POSE, State.NAP:
			_timer -= delta
			if _timer <= 0.0:
				_finish_action()
		State.BED:
			_status_label.text = "Zzz" if int(Time.get_ticks_msec() / 700.0) % 2 == 0 else "zZz"


func _think() -> void:
	if sim.done_for_day:
		_go_to_bed(false)
		return
	var blocked: Array = manager.call("blocked_lifts", self) if manager else []
	plan = SwoleMateBrain.decide(sim, personality, sim.rng, blocked)
	match plan["kind"]:
		"bed":
			_go_to_bed(true)
			return
		"nap":
			if sim.do_activity("nap")["ok"]:
				state = State.NAP
				_timer = 4.0
				body.play_pose("relaxed")
				_status_label.text = "nap"
			else:
				_go_to_bed(true)
			return
	var node: Node3D = manager.call("find_spot", self, plan) if manager else null
	if node == null:
		_timer = 1.5   # nowhere free right now; think again soon
		return
	_target_node = node
	_target_pos = node.global_position
	manager.call("claim", self, node)
	state = State.WALK
	_stuck_t = 0.0
	_walk_t = 0.0
	_last_pos = global_position
	_status_label.text = {"lift": "-> " + GSData.lift(plan.get("lift", "")).get("name", ""), "eat": "-> fridge", "pose": "-> mirror"}.get(plan["kind"], "")


func _walk(delta: float) -> void:
	var to := _target_pos - global_position
	to.y = 0.0
	if to.length() < ARRIVE_DIST:
		move_input = Vector2.ZERO
		_arrive()
		return
	var dir := to.normalized()
	_walk_t += delta
	# Stuck on a bench? Sidestep, then just squeeze through (it's a cartoon).
	_stuck_t += delta
	if _stuck_t > 0.8:
		if global_position.distance_to(_last_pos) < 0.2:
			dir = dir.rotated(Vector3.UP, PI * 0.5 * (1.0 if int(_walk_t) % 2 == 0 else -1.0))
		_last_pos = global_position
		_stuck_t = 0.0
	if _walk_t > 10.0:
		# Cartoon logic: squeeze through whatever is in the way, then get on with it.
		move_input = Vector2.ZERO
		global_position = Vector3(_target_pos.x, global_position.y, _target_pos.z)
		_bark("squeeze", 0.3)
		_arrive()
		return
	move_input = Vector2(dir.x, dir.z)


func _arrive() -> void:
	velocity = Vector3.ZERO
	match plan["kind"]:
		"lift":
			_start_lift()
		"eat":
			var r := sim.eat("boiled_chicken", 1, 0.5)
			if int(r.get("eaten", 0)) > 0:
				body.kick_jiggle(Vector3(0, -0.5, 0.3))
				Audio.play(&"eat_chomp", global_position)
				_bark("eat")
			state = State.EAT
			_timer = 2.0
			_status_label.text = "*chomp*"
		"pose":
			if not sim.do_activity("posing")["ok"]:
				_finish_action()
				return
			_face_mirror()
			state = State.POSE
			_timer = 3.0
			var poses := ["double_biceps", "front_lat_spread", "most_muscular", "side_chest"]
			body.play_pose(poses[sim.rng.randi() % poses.size()])
			body.add_pump(0.15)
			_bark("pose")
			_status_label.text = "*flex*"
		_:
			_finish_action()


func _start_lift() -> void:
	var r := sim.start_set(plan["lift"], plan["weight"])
	if not r["ok"]:
		_finish_action()
		return
	var station := _target_node.get_parent() as Node3D
	var d := station.global_position - _target_node.global_position if station else Vector3.ZERO
	var face := atan2(d.x, d.z) if d.length() > 0.05 else _target_node.global_rotation.y
	if held:
		drop()
	input_locked = true
	global_position = Vector3(_target_node.global_position.x, global_position.y, _target_node.global_position.z)
	rotation.y = face + PI
	_reps_done = 0
	state = State.LIFT
	_timer = 0.8
	_status_label.text = "%s %.1f kg" % [GSData.lift(plan["lift"])["name"], plan["weight"]]
	_bark("start")


func _do_rep() -> void:
	if not sim.is_set_active():
		_end_lift(false)
		return
	var c := SwoleMateBrain.sim_rep(sim, personality)
	var anim: String = {"squat": "squat", "deadlift": "deadlift", "bench": "bench", "ohp": "press", "row": "pullup"}.get(plan["lift"], "curl")
	if c["success"]:
		_reps_done += 1
		body.do_rep(anim)
		body.add_pump(0.05)
		var hard := float(c.get("difficulty", 0.0)) > 0.75
		Audio.play(&"max_effort_grunt" if hard else &"rep_grunt", global_position, {"volume_db": -6.0})
		NpcEvents.report_noise(global_position, 0.8 if hard else 0.3, self)
	if not c["success"]:
		body.kick_jiggle(Vector3(0, -2.0, 0.5))
		body.redness = 1.0
		Audio.play(&"plate_drop", global_position)
		_end_lift(true)
	elif c.get("set_over", false) or _reps_done >= int(plan.get("reps", 8)):
		_end_lift(false)
	else:
		_timer = REP_TIME


func _end_lift(failed: bool) -> void:
	var s := sim.end_set() if sim.is_set_active() else {}
	input_locked = false
	body.play_pose("relaxed")
	if failed:
		_bark("fail")
		# Ego lifting has consequences, more so at high chaos.
		if Chaos.roll(0.25, 0.9):
			var back := global_basis.z
			ragdoll(back * 3.0 * Chaos.launch_mult() + Vector3.UP * 1.5, &"faceplant")
			Chaos.gag.emit("%s got folded by %s" % [player_name, GSData.lift(plan["lift"])["name"]])
	elif not s.is_empty():
		_bark("done_set")
	_finish_action()


func _finish_action() -> void:
	if manager:
		manager.call("release", self)
	_target_node = null
	_status_label.text = ""
	if state != State.BED:
		state = State.THINK
		_timer = sim.rng.randf_range(0.8, 2.0)
		body.play_pose("relaxed")


func _face_mirror() -> void:
	var mirrors := get_tree().get_nodes_in_group("mirror")
	if mirrors.is_empty():
		return
	var d: Vector3 = (mirrors[0] as Node3D).global_position - global_position
	rotation.y = atan2(d.x, d.z) + PI


# ------------------------------------------------------------------ bed / day

func _go_to_bed(announce: bool) -> void:
	if sim.is_set_active():
		sim.end_set()
	if manager:
		manager.call("release", self)
	input_locked = false
	move_input = Vector2.ZERO
	if not sim.done_for_day:
		sim.set_done_for_day(true)
	if announce:
		_bark("bed", 1.0)
	state = State.BED
	body.play_pose("relaxed")


## Called by the manager when the human goes to bed: finish my day off-screen.
func fast_forward() -> Dictionary:
	if sim.done_for_day:
		return {}
	if sim.is_set_active():
		sim.end_set()
	if manager:
		manager.call("release", self)
	input_locked = false
	var out := SwoleMateBrain.fast_forward_day(sim, personality, sim.rng)
	state = State.BED
	return out


## New day: wake up, back to thinking.
func wake_up() -> void:
	state = State.THINK
	_timer = sim.rng.randf_range(0.5, 3.0)
	_status_label.text = ""
	input_locked = false
	if not is_ragdoll:
		global_position = Vector3(_home.x, global_position.y, _home.z)


func is_done() -> bool:
	return sim.done_for_day


# ------------------------------------------------------------------ body / talk

func _on_body_changed(snap: Dictionary, instant := false) -> void:
	var m: Dictionary = snap.get("muscle", {})
	var g := func(k): return float(m.get(k, 0.0))
	body.apply_stats_dict({
		"fat": clampf(float(snap.get("body_fat", 0.2)) + float(snap.get("bloat", 0.0)) * 0.3, 0.0, 1.0),
		"chest": g.call("chest"), "shoulders": g.call("shoulders"), "back": g.call("back"),
		"arms": g.call("arms"), "forearms": g.call("arms") * 0.8, "core": g.call("core"),
		"glutes": g.call("glutes"), "quads": maxf(g.call("quads"), g.call("hamstrings") * 0.8),
		"calves": g.call("calves"), "neck": (g.call("back") + g.call("shoulders")) * 0.4,
	}, instant)
	var w: float = 1.0 + float(snap.get("body_fat", 0.0)) * 0.35 + float(g.call("chest")) * 0.2
	body_scale = Vector3(w, 1.0, w)


func _bark(kind: String, chance := BARK_CHANCE) -> void:
	var lines: Array = personality.get("barks", {}).get(kind, [])
	if lines.is_empty() or sim.rng.randf() > chance:
		return
	_say(kind, lines)


func _say(kind: String, lines: Array) -> void:
	var text: String = lines[sim.rng.randi() % lines.size()]
	barked.emit(self, text, kind)


func _bob(_delta: float) -> void:
	# The body animates its own walk (body_motion.gd); tell it about the floor.
	body.grounded = 1 if is_on_floor() or is_ragdoll else 0
	body.carrying = held != null


## For the posedown / crew HUD.
func crew_entry() -> Dictionary:
	return {name = player_name, color_index = color_index, pump = body.pump if body else 0.0,
		is_host = false, done_for_day = sim.done_for_day, is_local = false, is_bot = true, id = mate_id}
