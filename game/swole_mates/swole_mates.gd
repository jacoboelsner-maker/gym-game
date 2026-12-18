class_name SwoleMates
extends Node
## AI swole mates manager. Fills empty crew seats with bot gym bros.
##
## Wiring (done in game/gym_game.gd, a few lines):
##   mates = SwoleMates.new(); add_child(mates)
##   mates.start(level, day_flow, count, save_path)
## Then:
##   - every bot's GymSim is in day_flow, so the day flips only when the
##     human AND every bot is in bed (Jacob's rule).
##   - when the local human goes to bed, call mates.local_went_to_bed():
##     bots that are still up finish their day off-screen at once, so nobody
##     waits for bots to lift until 11 PM.
##   - crew_entries() gives HUD crew rows for the bots.
##
## Posedown / Swolelord API (for the posedown code):
##   get_entrants() -> Array of {id, name, score, snapshot, is_bot, node}
##   cast_votes(candidates) -> Array of {voter_id, voter_name, id, name, line}
##       candidates: Array of {id, name, score, is_local?}. Bots never self-vote.
##   SwoleMateBrain.body_score(snapshot, pump, oil) scores any body 0..100.
##
## Co-op: only the host should run bots (host-authoritative). Bots fill seats
## up to MAX_CREW minus the humans. Not wired into coop-net yet.

signal mate_barked(mate: SwoleMate, text: String, kind: String)
signal mates_changed

const MAX_CREW := 4
const DEFAULT_COUNT := 0   # Jacob: empty gym by default; F3 adds swole mates

var mates: Array[SwoleMate] = []
var day_flow: GSDayFlow
var level: Node3D
var save_path := "user://swole_mates.json"
var _claims := {}   # spot node instance id -> SwoleMate


## count -1 = use the saved count (or DEFAULT_COUNT on a new game).
func start(p_level: Node3D, p_day_flow: GSDayFlow, count := -1, p_save_path := "") -> void:
	level = p_level
	day_flow = p_day_flow
	if p_save_path != "":
		save_path = p_save_path
	var saved := _load()
	if count < 0:
		count = int(saved.get("_count", DEFAULT_COUNT))
	set_count(count, saved)


## F3 in game: 0 -> 1 -> 2 -> 3 -> 0 bots.
func cycle_count() -> int:
	set_count((mates.size() + 1) % MAX_CREW)
	save()
	return mates.size()


## Change how many bots are in the crew (0..3). Existing bots keep their bodies.
func set_count(count: int, saved := {}) -> void:
	count = clampi(count, 0, MAX_CREW - 1)
	if saved.is_empty():
		if not mates.is_empty():
			save()
		saved = _load()
	while mates.size() > count:
		var m: SwoleMate = mates.pop_back()
		if day_flow:
			day_flow.remove_player(m.mate_id)
		release(m)
		m.queue_free()
	var picks := SwoleMatePersonalities.pick(count)
	for i in range(mates.size(), count):
		_spawn(picks[i], i + 1, saved.get(str(picks[i]["id"]), {}))
	mates_changed.emit()


func _spawn(p: Dictionary, idx: int, saved: Dictionary) -> void:
	var sim := GymSim.new()
	var loaded := false
	if not saved.is_empty():
		loaded = sim.from_dict(saved)
	if not loaded:
		SwoleMateBrain.apply_start_body(sim, p)
	# Keep bots on the same day as the human if a save got out of step.
	if day_flow and not day_flow.players.is_empty():
		var any_sim: GymSim = day_flow.players.values()[0]
		if sim.day != any_sim.day:
			sim.day = any_sim.day
			sim.hour = GymSim.WAKE_HOUR
			sim.done_for_day = false
	var m := SwoleMate.new()
	m.name = "SwoleMate_" + str(p["id"])
	m.setup(p, sim, idx)
	m.manager = self
	var spawns: Array = level.get_player_spawns() if level and level.has_method("get_player_spawns") else []
	var pos := Vector3(1.5 * idx, 0.1, 2.0)
	if spawns.size() > idx:
		pos = (spawns[idx] as Node3D).global_position + Vector3(0, 0.1, 0)
	get_parent().add_child(m)
	m.global_position = pos
	m.barked.connect(func(mate, text, kind): mate_barked.emit(mate, text, kind))
	m.personal_record.connect(func(mate, lift_id, value):
		mate_barked.emit(mate, "NEW PR! %s %d LB!" % [GSData.lift(lift_id)["name"], roundi(value * 2.2046)], "pr"))
	mates.append(m)
	if day_flow:
		day_flow.add_player(m.mate_id, sim)
	sim.done_for_day_changed.connect(func(_d): mates_changed.emit())
	if sim.done_for_day:
		m.state = SwoleMate.State.BED


# ------------------------------------------------------------------ day

## The human just went to bed: every bot still up finishes its day now.
## (Bots that are done already just keep snoring.) Triggers the day flip.
func local_went_to_bed() -> void:
	for m in mates.duplicate():
		if is_instance_valid(m) and not m.is_done():
			m.fast_forward()


## Call after the day flips.
func on_day_flipped() -> void:
	for m in mates:
		m.wake_up()
	save()
	mates_changed.emit()


func all_done() -> bool:
	return mates.all(func(m): return m.is_done())


# ------------------------------------------------------------------ spots

## Lifts whose station another bot (or the human) is using right now.
func blocked_lifts(asker: SwoleMate) -> Array:
	var out := []
	for n in get_tree().get_nodes_in_group("station_use_point"):
		var lift := _lift_for_station(str(n.get_meta("station", "")))
		if lift != "" and _is_taken(n, asker):
			out.append(lift)
	return out


func find_spot(asker: SwoleMate, plan: Dictionary) -> Node3D:
	var group := ""
	match plan.get("kind", ""):
		"lift":
			for n in get_tree().get_nodes_in_group("station_use_point"):
				if _lift_for_station(str(n.get_meta("station", ""))) == plan.get("lift", "") and not _is_taken(n, asker):
					return n
			return null
		"eat":
			group = "food_spot"
		"pose":
			group = "pose_spot"
	var best: Node3D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group(group):
		if _is_taken(n, asker):
			continue
		var d := asker.global_position.distance_to((n as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = n
	if best and group == "food_spot":
		# Stand in front of the fridge, not inside it.
		var spot := _front_marker(best)
		return spot
	return best


func _front_marker(fridge: Node3D) -> Node3D:
	var key := "_swole_front"
	if fridge.has_meta(key) and is_instance_valid(fridge.get_meta(key)):
		return fridge.get_meta(key)
	var m := Marker3D.new()
	fridge.add_child(m)
	m.position = Vector3(0, 0, 0.9)
	fridge.set_meta(key, m)
	return m


func claim(m: SwoleMate, spot: Node3D) -> void:
	release(m)
	_claims[spot.get_instance_id()] = m


## True while a bot is lifting at this spot (the human can't take it then).
func spot_busy(spot: Node3D) -> bool:
	var c = _claims.get(spot.get_instance_id())
	return c != null and is_instance_valid(c) and c.state == SwoleMate.State.LIFT


func release(m: SwoleMate) -> void:
	for k in _claims.keys():
		if _claims[k] == m:
			_claims.erase(k)


func _is_taken(spot: Node3D, asker: SwoleMate) -> bool:
	var c = _claims.get(spot.get_instance_id())
	if c != null and is_instance_valid(c) and c != asker:
		return true
	# The human (or an NPC regular hogging it) standing there counts as taken too.
	for p in get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("gym_npc"):
		if p is SwoleMate or not (p is Node3D):
			continue
		var d := Vector2(p.global_position.x - spot.global_position.x, p.global_position.z - spot.global_position.z).length()
		if d < 1.0:
			return true
	return false


const STATION_LIFT := {"squat": "squat", "bench": "bench", "deadlift": "deadlift", "dumbbell": "curl", "pullup": "row"}

static func _lift_for_station(st: String) -> String:
	return STATION_LIFT.get(st, "")


# ------------------------------------------------------------------ posedown / HUD

func crew_entries() -> Array:
	return mates.map(func(m): return m.crew_entry())


func get_entrants() -> Array:
	var out := []
	for m in mates:
		var snap := m.sim.get_body_snapshot()
		out.append({id = m.mate_id, name = m.player_name, is_bot = true, node = m, snapshot = snap,
			score = SwoleMateBrain.body_score(snap, m.body.pump, m.body.oil)})
	return out


func cast_votes(candidates: Array) -> Array:
	var out := []
	for m in mates:
		var v := SwoleMateBrain.pick_vote(m.mate_id, candidates, m.personality, m.sim.rng)
		if v.is_empty():
			continue
		v["voter_id"] = m.mate_id
		v["voter_name"] = m.player_name
		out.append(v)
	return out


# ------------------------------------------------------------------ save

func _exit_tree() -> void:
	save()


func save() -> void:
	var d := _load()   # keep bodies of bots that are switched off right now
	d["_count"] = mates.size()
	for m in mates:
		d[str(m.personality["id"])] = m.sim.to_dict()
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))


func _load() -> Dictionary:
	if not FileAccess.file_exists(save_path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	return d if d is Dictionary else {}
