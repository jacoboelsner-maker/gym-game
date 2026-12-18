class_name CoopWorldSync
extends Node
## Shares thrown plates/props and the NPC regulars in co-op. Child of CoopGame ("World").
##
## Props (plates, dumbbells, cones...), plain version:
##   - Nobody "owns" a prop that's lying still; every computer just shows it.
##   - The moment you grab, throw or shove one, your computer becomes its
##     owner and sends where it is 10 times a second. Everyone else steers
##     their copy after it (with real speed, so a plate a friend throws at
##     your head still knocks you over on your screen).
##   - When it settles, the owner sends its final resting spot and lets go.
##   - Two people grab at once: the host decides (whoever's claim it got last).
##
## NPCs: the host's computer runs their brains. Everyone else's NPCs are
## puppets that copy the host's (walking, falling over, what they say). Plates
## you throw at an NPC, and the noise/chaos you make, are sent to the host so
## the NPC reacts (and gets angry at YOU, not at nobody).

const SEND_HZ := 10.0
const REST_AFTER := 0.6        # owner lets go after the prop is still this long
const SNAP_DIST := 2.5         # further off than this: just teleport it

var game: Node3D
var coop: Node                  # CoopGame
var props: Dictionary = {}      # id -> ChaosProp
var owner_of: Dictionary = {}   # id -> peer_id (missing = nobody)
var npcs: Array = []            # host + guests: same order everywhere
## Ids of props anyone has claimed this session (for the test report).
var ever_claimed: Dictionary = {}
var npc_barks_heard := 0

var _start_pos: Dictionary = {}
var _targets: Dictionary = {}   # id -> {pos, quat, vel, ang, t, held_by}
var _still_t: Dictionary = {}   # id -> seconds still (props I own)
var _held_exc: Dictionary = {}  # id -> remote node it has a collision exception with
var _npc_targets: Array = []
var _send_t := 0.0
var _refresh_t := 0.0
var _hit_origin: Dictionary = {}   # npc index -> [peer_id, time] (host)


func _ready() -> void:
	_refresh_props()
	_collect_npcs()
	CoopNet.action_requested.connect(_on_action)
	CoopNet.game_event.connect(_on_event)
	if CoopNet.is_host():
		NpcEvents.npc_barked.connect(_on_host_bark)
	else:
		_make_npcs_puppets()
		NpcEvents.chaos_happened.connect(_on_guest_chaos)
		NpcEvents.noise_made.connect(_on_guest_noise)
		NpcEvents.npc_knocked_down.connect(_on_guest_knock)


func _me() -> int:
	return CoopNet.local_peer_id()


# ------------------------------------------------------------------ props

## Only props with a fixed name are shared (same path on every computer).
## Props made on the fly by local gags (plate rain) stay local.
func _refresh_props() -> void:
	for n in get_tree().get_nodes_in_group(&"chaos_props"):
		var p := n as ChaosProp
		if p == null or not game.is_ancestor_of(p):
			continue
		var id := str(game.get_path_to(p))
		if id.contains("@") or props.has(id):
			continue
		props[id] = p
		_start_pos[id] = p.global_position
	for id in props.keys():
		if not is_instance_valid(props[id]):
			props.erase(id)
			owner_of.erase(id)
			_targets.erase(id)


func _physics_process(delta: float) -> void:
	if not CoopNet.is_online():
		return
	_refresh_t += delta
	if _refresh_t > 2.0:
		_refresh_t = 0.0
		_refresh_props()
	_detect_my_touches()
	_drive_remote_props(delta)
	if not CoopNet.is_host():
		_drive_npcs(delta)
	_send_t += delta
	if _send_t >= 1.0 / SEND_HZ:
		_send_t = 0.0
		_send_my_props()
		if CoopNet.is_host():
			_send_npcs()
	_release_settled(delta)


func _detect_my_touches() -> void:
	var player: ChaosPlayer = game.player
	if player == null:
		return
	var touched: Array = []
	if player.held:
		touched.append(player.held)
	for i in player.get_slide_collision_count():
		var c := player.get_slide_collision(i).get_collider()
		if c is ChaosProp:
			touched.append(c)
	for p in props.values():
		if p.last_touched_by == player and p.linear_velocity.length() > 0.5:
			touched.append(p)
	for p in touched:
		if not is_instance_valid(p):
			continue
		var id := str(game.get_path_to(p))
		if props.has(id) and int(owner_of.get(id, 0)) != _me():
			claim(id)


func claim(id: String) -> void:
	owner_of[id] = _me()
	ever_claimed[id] = true
	_still_t[id] = 0.0
	_targets.erase(id)
	_restore_physics(id)
	CoopNet.request_action(&"prop_claim", {"id": id})


func _send_my_props() -> void:
	var out: Array = []
	for id in owner_of:
		if int(owner_of[id]) != _me() or not props.has(id):
			continue
		var p: ChaosProp = props[id]
		if p.sleeping and p.holder == null:
			continue
		var held := 0
		if p.holder == game.player:
			held = _me()
		out.append([id, p.global_position, p.global_basis.get_rotation_quaternion(), p.linear_velocity, p.angular_velocity, held])
	if not out.is_empty() and CoopSession.current():
		CoopSession.current().send_world(&"props", out)


## From CoopSession: another computer's prop positions.
func receive_props(pid: int, list: Array) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for e in list:
		if not (e is Array) or e.size() < 6:
			continue
		var id := str(e[0])
		if not props.has(id) or int(owner_of.get(id, pid)) != pid:
			continue   # unknown, or someone else took it over since
		owner_of[id] = pid
		ever_claimed[id] = true
		_targets[id] = {"pos": e[1], "quat": e[2], "vel": e[3], "ang": e[4], "t": now, "held_by": int(e[5])}


func _drive_remote_props(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for id in _targets.keys():
		if not props.has(id):
			continue
		var p: ChaosProp = props[id]
		var t: Dictionary = _targets[id]
		if now - float(t.t) > 1.5:
			# Owner went quiet (lag or left): let our physics take it from here.
			_targets.erase(id)
			owner_of.erase(id)
			_restore_physics(id)
			continue
		var age := minf(now - float(t.t), 0.3)
		var want: Vector3 = t.pos + t.vel * age
		var off := want - p.global_position
		p.gravity_scale = 0.0
		if p.sleeping:
			p.sleeping = false
		if off.length() > SNAP_DIST:
			p.global_position = want
			p.global_basis = Basis(t.quat)
			p.linear_velocity = t.vel
		else:
			p.linear_velocity = t.vel + off * 8.0
		var q: Quaternion = t.quat
		var cur := p.global_basis.get_rotation_quaternion()
		if cur.angle_to(q) > 0.6:
			p.global_basis = Basis(q)
		p.angular_velocity = t.ang
		_update_held_exception(id, int(t.held_by))


## A friend carrying it: don't let their puppet body bump their own plate.
func _update_held_exception(id: String, held_by: int) -> void:
	var p: ChaosProp = props[id]
	var current: Node = _held_exc.get(id)
	var want: Node = coop.remotes.get(held_by) if held_by != 0 else null
	if current == want:
		return
	if current and is_instance_valid(current):
		p.remove_collision_exception_with(current)
	if want:
		p.add_collision_exception_with(want)
		p.last_touched_by = want
	_held_exc[id] = want
	if want == null:
		_held_exc.erase(id)


func _restore_physics(id: String) -> void:
	if not props.has(id):
		return
	var p: ChaosProp = props[id]
	p.gravity_scale = 1.0
	_update_held_exception(id, 0)


func _release_settled(delta: float) -> void:
	for id in owner_of.keys():
		if int(owner_of[id]) != _me() or not props.has(id):
			continue
		var p: ChaosProp = props[id]
		var still := p.holder == null and (p.sleeping or (p.linear_velocity.length() < 0.05 and p.angular_velocity.length() < 0.1))
		_still_t[id] = (float(_still_t.get(id, 0.0)) + delta) if still else 0.0
		if _still_t[id] >= REST_AFTER:
			_still_t.erase(id)
			owner_of.erase(id)
			CoopNet.request_action(&"prop_rest", {"id": id, "pos": p.global_position, "quat": p.global_basis.get_rotation_quaternion()})


## A player left: their props go back to normal physics.
func forget(pid: int) -> void:
	for id in owner_of.keys():
		if int(owner_of[id]) == pid:
			owner_of.erase(id)
			_targets.erase(id)
			_restore_physics(id)


# ------------------------------------------------------------------ NPCs

func _collect_npcs() -> void:
	npcs = get_tree().get_nodes_in_group("gym_npc").filter(func(n): return game.is_ancestor_of(n))
	npcs.sort_custom(func(a, b): return str(a.name) < str(b.name))
	_npc_targets.resize(npcs.size())


## Guests: the host's NPCs think, ours just copy them.
func _make_npcs_puppets() -> void:
	for n in npcs:
		n.set_physics_process(false)
		if NpcEvents.chaos_happened.is_connected(n._on_chaos):
			NpcEvents.chaos_happened.disconnect(n._on_chaos)
		if NpcEvents.noise_made.is_connected(n._on_noise):
			NpcEvents.noise_made.disconnect(n._on_noise)


func _send_npcs() -> void:
	if npcs.is_empty() or not CoopSession.current():
		return
	var out: Array = []
	for n in npcs:
		if not is_instance_valid(n):
			out.append([])
			continue
		out.append([n.global_position, n.rotation.y, int(n.state), n._fall_amount, n._fall_axis, n.velocity])
	CoopSession.current().send_world(&"npcs", out)


## From CoopSession (guests): the host's NPC positions.
func receive_npcs(pid: int, list: Array) -> void:
	if pid != 1 or CoopNet.is_host():
		return
	for i in mini(list.size(), npcs.size()):
		if list[i] is Array and list[i].size() >= 6:
			_npc_targets[i] = list[i]


func _drive_npcs(delta: float) -> void:
	for i in npcs.size():
		var n: CharacterBody3D = npcs[i]
		var t = _npc_targets[i]
		if not is_instance_valid(n) or not (t is Array) or t.is_empty():
			continue
		var want: Vector3 = t[0]
		if n.global_position.distance_to(want) > SNAP_DIST:
			n.global_position = want
		else:
			n.global_position = n.global_position.lerp(want, clampf(delta * 10.0, 0.0, 1.0))
		n.rotation.y = lerp_angle(n.rotation.y, float(t[1]), clampf(delta * 10.0, 0.0, 1.0))
		n.state = int(t[2])
		n._fall_amount = float(t[3])
		n._fall_axis = t[4]
		n._animate(delta, t[5])
		n._update_bark_label(delta)


func _on_host_bark(npc: Node, text: String, kind: String) -> void:
	var i := npcs.find(npc)
	if i < 0:
		return
	var origin: Array = _hit_origin.get(i, [0, -100.0])
	var skip := int(origin[0]) if Time.get_ticks_msec() / 1000.0 - float(origin[1]) < 0.3 else 0
	CoopNet.broadcast_event(&"npc_bark", {"i": i, "text": text, "kind": kind, "skip": skip})


func _show_bark(i: int, text: String, kind: String) -> void:
	if i < 0 or i >= npcs.size() or not is_instance_valid(npcs[i]):
		return
	var n: Node = npcs[i]
	n.last_bark = text
	n._bark_show_left = 2.5
	if n._bark_label:
		n._bark_label.text = text
		n._bark_label.modulate.a = 1.0
	npc_barks_heard += 1
	NpcEvents.npc_barked.emit(n, text, kind)   # the gym's chat feed shows it


func _on_guest_chaos(pos: Vector3, strength: float, source: Node) -> void:
	if _is_from_remote(source):
		return   # their own computer reports it
	CoopNet.request_action(&"npc_chaos", {"pos": pos, "strength": strength, "noise": false})


func _on_guest_noise(pos: Vector3, loud: float, source: Node) -> void:
	if _is_from_remote(source):
		return
	CoopNet.request_action(&"npc_chaos", {"pos": pos, "strength": loud, "noise": true})


func _is_from_remote(source: Node) -> bool:
	if source == null or not is_instance_valid(source):
		return false
	if source is CoopRemotePlayer:
		return true
	if source is ChaosProp:
		var id := str(game.get_path_to(source))
		return int(owner_of.get(id, _me())) != _me()
	return false


## A guest knocked one of their puppet NPCs over: tell the host to do it for real.
func _on_guest_knock(npc: Node, by: Node) -> void:
	if by != game.player:
		return
	var i := npcs.find(npc)
	if i >= 0:
		CoopNet.request_action(&"npc_hit", {"i": i, "impulse": npc._knock_velocity * 1.0})


# ------------------------------------------------------------------ host referee + events

func _on_action(pid: int, action: StringName, data: Dictionary) -> void:
	match action:
		&"prop_claim":
			CoopNet.broadcast_event(&"prop_owner", {"id": str(data.get("id", "")), "peer_id": pid})
		&"prop_rest":
			CoopNet.broadcast_event(&"prop_rest", {"id": str(data.get("id", "")), "peer_id": pid,
				"pos": data.get("pos", Vector3.ZERO), "quat": data.get("quat", Quaternion.IDENTITY)})
		&"npc_chaos":
			if pid == 1:
				return
			var who: Node = coop.remotes.get(pid)
			if bool(data.get("noise", false)):
				NpcEvents.report_noise(data.get("pos", Vector3.ZERO), float(data.get("strength", 0.5)), who)
			else:
				NpcEvents.report_chaos(data.get("pos", Vector3.ZERO), float(data.get("strength", 0.5)), who)
		&"npc_hit":
			var i := int(data.get("i", -1))
			if pid == 1 or i < 0 or i >= npcs.size() or not is_instance_valid(npcs[i]):
				return
			_hit_origin[i] = [pid, Time.get_ticks_msec() / 1000.0]
			npcs[i].apply_hit(data.get("impulse", Vector3.ZERO), coop.remotes.get(pid))


func _on_event(event: StringName, data: Dictionary) -> void:
	match event:
		&"prop_owner":
			var id := str(data.get("id", ""))
			var pid := int(data.get("peer_id", 0))
			if not props.has(id):
				return
			ever_claimed[id] = true
			owner_of[id] = pid
			if pid != _me():
				_still_t.erase(id)
		&"prop_rest":
			var id := str(data.get("id", ""))
			var pid := int(data.get("peer_id", 0))
			if not props.has(id) or int(owner_of.get(id, pid)) != pid:
				return
			owner_of.erase(id)
			_targets.erase(id)
			_restore_physics(id)
			if pid != _me():
				var p: ChaosProp = props[id]
				p.global_position = data.get("pos", p.global_position)
				p.global_basis = Basis(data.get("quat", Quaternion.IDENTITY))
				p.linear_velocity = Vector3.ZERO
				p.angular_velocity = Vector3.ZERO
		&"npc_bark":
			if CoopNet.is_host() or int(data.get("skip", 0)) == _me():
				return
			_show_bark(int(data.get("i", -1)), str(data.get("text", "")), str(data.get("kind", "")))


# ------------------------------------------------------------------ tests

## "id:x,z;..." for every prop anyone claimed, so the test can compare screens.
func props_report() -> String:
	var parts: Array = []
	var ids := ever_claimed.keys()
	ids.sort()
	for id in ids:
		if props.has(id):
			var p: Vector3 = props[id].global_position
			parts.append("%s:%.2f,%.2f" % [str(id).replace(" ", "_"), p.x, p.z])
	return ";".join(parts) if not parts.is_empty() else "none"


func npcs_report() -> String:
	var parts: Array = []
	for n in npcs:
		if is_instance_valid(n):
			parts.append("%.2f,%.2f" % [n.global_position.x, n.global_position.z])
	return ";".join(parts)
