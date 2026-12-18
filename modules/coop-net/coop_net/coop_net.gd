extends Node
## CoopNet: 4-player host-authoritative co-op networking (autoload singleton).
##
## One player hosts; up to 3 others join. The host runs the real game
## simulation; clients send inputs and get snapshots back. See README.md for
## the full public API and how other systems plug in.
##
## Everything other systems should call is in the "PUBLIC API" section.
## Anything starting with _ is internal.

# ---------------------------------------------------------------- signals
signal hosting_started(join_code: String)
signal joined_lobby
signal join_failed(reason: String)
signal session_ended(reason: String)
signal player_joined(peer_id: int, info: Dictionary)
signal player_left(peer_id: int)
signal player_spawned(peer_id: int, node: Node3D)
signal body_stats_changed(peer_id: int, stats: Dictionary)
## Host only: a player (could be the host itself) asked to do something.
## The host decides whether it happens (e.g. "start_exercise", "buy_item").
signal action_requested(peer_id: int, action: StringName, data: Dictionary)
## Everyone: the host broadcast a game event (e.g. "ragdoll", "pr_lifted").
signal game_event(event: StringName, data: Dictionary)
## Everyone: a player marked themselves done (or not done) for the day.
signal day_done_changed(peer_id: int, done: bool)
## Everyone: every player was done, so the host moved to the next day.
## Day-start logic (food, sleep, stat decay) should run on the host here.
signal day_flipped(day: int)
## Host only: everyone is done, but hold_day_flip is on, so the flip waits.
## Run the end-of-day moment (posedown vote...), then call force_next_day().
signal all_players_done(day: int)

# ---------------------------------------------------------------- constants
const PROTOCOL_VERSION := 1
const MAX_PLAYERS := 4
const SNAPSHOT_HZ := 20
## How far behind the host clients draw OTHER players, to smooth out jitter.
const INTERP_DELAY := 0.1
const INPUT_REDUNDANCY := 3

enum State { OFFLINE, HOSTING, CONNECTING, IN_LOBBY }

const ENetTransport := preload("res://modules/coop-net/coop_net/transport/enet_transport.gd")
const SteamTransport := preload("res://modules/coop-net/coop_net/transport/steam_transport.gd")

# ---------------------------------------------------------------- config (set before hosting/joining)
## Scene instanced for each player. Its root should extend CoopPlayer.
var player_scene: PackedScene = preload("res://modules/coop-net/coop_net/player/coop_player.tscn")
## Where players appear, indexed by slot (0 = host).
var spawn_points: Array[Vector3] = [
	Vector3(-2, 1, -2), Vector3(2, 1, -2), Vector3(-2, 1, 2), Vector3(2, 1, 2)]
var local_name := "Lifter"
## This player's own body. Sent to the host on join (your body travels with
## you between lobbies) and kept up to date while the host changes it.
var local_body_stats: Dictionary = {"muscle": 0.0, "fat": 0.2}
## Optional func() -> {move: Vector2, yaw: float, buttons: int}. Used by bots
## and tests; when empty, input comes from the move_*/jump input actions.
var input_override: Callable
## Host: when true, the day does not flip by itself once everyone is done;
## all_players_done fires instead and the game calls force_next_day().
var hold_day_flip := false

# ---------------------------------------------------------------- state
var state := State.OFFLINE
var transport: CoopTransport

var _players: Dictionary = {}       # peer_id -> {name, slot, body_stats}
var _nodes: Dictionary = {}         # peer_id -> CoopPlayer
var _spawn_root: Node3D
var _dirty_stats: Dictionary = {}   # host: peer_id -> true
var _snapshot_accum := 0.0
var _input_seq := 0
var _recent_inputs: Array = []      # client: last few inputs, resent for loss
var _input_queues: Dictionary = {}  # host: peer_id -> Array[[seq, move, yaw, buttons]]
var _last_input: Dictionary = {}    # host: peer_id -> last input dict
var _last_seq: Dictionary = {}      # host: peer_id -> newest seq received
var _acked: Dictionary = {}         # host: peer_id -> newest seq simulated
var _time_offset := 0.0             # client: host clock - local clock
var _have_offset := false
var _local_yaw := 0.0
var _day := 1
var _flip_held := false


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


# ======================================================================
# PUBLIC API
# ======================================================================

## Host a lobby. options: {transport: "enet"|"steam", port: int}
func host_lobby(options: Dictionary = {}) -> Error:
	if state != State.OFFLINE:
		leave()
	transport = _make_transport(options.get("transport", "enet"))
	# MAX_PLAYERS (not -1) so a 5th player can connect and be told "lobby full".
	var err := transport.host(MAX_PLAYERS, options)
	if err != OK:
		push_warning("CoopNet: host failed: " + transport.last_error)
		join_failed.emit(transport.last_error)
		transport = null
		return err
	state = State.HOSTING
	transport.peer_ready.connect(_on_host_peer_ready, CONNECT_ONE_SHOT)
	transport.failed.connect(_on_transport_failed, CONNECT_ONE_SHOT)
	return OK


## Join a lobby. target: "ip:port" (ENet) or lobby id (Steam).
func join_lobby(target: String, options: Dictionary = {}) -> Error:
	if state != State.OFFLINE:
		leave()
	transport = _make_transport(options.get("transport", "enet"))
	var err := transport.join(target, options)
	if err != OK:
		join_failed.emit(transport.last_error)
		transport = null
		return err
	state = State.CONNECTING
	transport.peer_ready.connect(func(p: MultiplayerPeer) -> void: multiplayer.multiplayer_peer = p,
		CONNECT_ONE_SHOT)
	transport.failed.connect(_on_transport_failed, CONNECT_ONE_SHOT)
	return OK


## Leave the session (host leaving ends it for everyone).
func leave(reason: String = "left") -> void:
	var was_online := state != State.OFFLINE
	state = State.OFFLINE  # before closing, so disconnect callbacks don't try to send
	if transport:
		transport.close()
	transport = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	for pid in _nodes.keys():
		if is_instance_valid(_nodes[pid]):
			_nodes[pid].queue_free()
	_nodes.clear()
	_players.clear()
	_input_queues.clear()
	_last_input.clear()
	_last_seq.clear()
	_acked.clear()
	_dirty_stats.clear()
	_recent_inputs.clear()
	_have_offset = false
	_day = 1
	_flip_held = false
	state = State.OFFLINE
	if was_online:
		session_ended.emit(reason)


func is_host() -> bool:
	return state == State.HOSTING


func is_online() -> bool:
	return state == State.HOSTING or state == State.IN_LOBBY


func local_peer_id() -> int:
	return multiplayer.get_unique_id()


func get_join_code() -> String:
	return transport.get_join_code() if transport else ""


## peer_id -> {name: String, slot: int, body_stats: Dictionary}. A copy.
func get_players() -> Dictionary:
	return _players.duplicate(true)


func get_player_node(peer_id: int) -> CoopPlayer:
	return _nodes.get(peer_id)


func get_body_stats(peer_id: int) -> Dictionary:
	return _players.get(peer_id, {}).get("body_stats", {}).duplicate()


## Tell CoopNet where to put player nodes. Call from your level's _ready().
## Players already in the lobby are spawned immediately.
func set_spawn_root(root: Node3D) -> void:
	_spawn_root = root
	for pid in _players:
		_spawn_player(pid)


## HOST ONLY. Merge new values into a player's body stats; synced to everyone
## (batched, up to SNAPSHOT_HZ times a second, reliable).
func set_body_stats(peer_id: int, stats: Dictionary) -> void:
	if not is_host():
		push_warning("CoopNet.set_body_stats: only the host can change stats. Use request_action().")
		return
	if not _players.has(peer_id):
		return
	var current: Dictionary = _players[peer_id]["body_stats"]
	current.merge(stats, true)
	_dirty_stats[peer_id] = true
	_apply_stats_locally(peer_id, current)


## HOST ONLY. Convenience for one stat.
func set_body_stat(peer_id: int, key: String, value: float) -> void:
	set_body_stats(peer_id, {key: value})


## Anyone. Ask the host to do something. Host gets action_requested.
func request_action(action: StringName, data: Dictionary = {}) -> void:
	if is_host():
		action_requested.emit(1, action, data)
	elif state == State.IN_LOBBY:
		_rpc_request_action.rpc_id(1, String(action), data)


## HOST ONLY. Send an event to every player (host included).
func broadcast_event(event: StringName, data: Dictionary = {}) -> void:
	if not is_host():
		push_warning("CoopNet.broadcast_event: host only")
		return
	_rpc_game_event.rpc(String(event), data)
	game_event.emit(event, data)


## HOST ONLY.
func kick(peer_id: int, reason: String = "kicked") -> void:
	if not is_host() or peer_id == 1:
		return
	_rpc_kicked.rpc_id(peer_id, reason)
	# Give the reliable message a moment to arrive before cutting the line.
	get_tree().create_timer(0.3).timeout.connect(func() -> void:
		if is_host() and peer_id in multiplayer.get_peers():
			multiplayer.multiplayer_peer.disconnect_peer(peer_id))


## Anyone. Mark yourself done (or not) for today. The day only flips once
## EVERY player in the lobby is done (Jacob's rule). Flags reset on flip.
func set_day_done(done: bool) -> void:
	if is_host():
		_host_set_day_done(1, done)
	elif state == State.IN_LOBBY:
		_rpc_set_day_done.rpc_id(1, done)


func is_day_done(peer_id: int) -> bool:
	return bool(_players.get(peer_id, {}).get("day_done", false))


## [done_count, player_count]
func get_day_done_count() -> Array:
	var done := 0
	for p in _players.values():
		if p.get("day_done", false):
			done += 1
	return [done, _players.size()]


func get_day() -> int:
	return _day


## HOST ONLY. Flip the day now even if someone isn't done (e.g. AFK player).
func force_next_day() -> void:
	if is_host():
		_flip_day()


## Client: the host-clock time at which other players are being drawn.
func get_render_time() -> float:
	return _now() + _time_offset - INTERP_DELAY


# ======================================================================
# Internals: connection lifecycle
# ======================================================================

func _make_transport(kind: String) -> CoopTransport:
	match kind:
		"steam":
			return SteamTransport.new()
		_:
			return ENetTransport.new()


func _on_host_peer_ready(peer: MultiplayerPeer) -> void:
	multiplayer.multiplayer_peer = peer
	_players[1] = {"name": _clean_name(local_name), "slot": 0,
		"body_stats": _clean_stats(local_body_stats), "day_done": false}
	player_joined.emit(1, _players[1].duplicate(true))
	_spawn_player(1)
	hosting_started.emit(transport.get_join_code())


func _on_transport_failed(reason: String) -> void:
	join_failed.emit(reason)
	leave("failed")


func _on_connected_to_server() -> void:
	_rpc_hello.rpc_id(1, _clean_name(local_name), PROTOCOL_VERSION, local_body_stats)


func _on_connection_failed() -> void:
	join_failed.emit("Could not reach the host")
	state = State.OFFLINE
	leave("failed")


func _on_server_disconnected() -> void:
	leave("host_left")


func _on_peer_connected(_peer_id: int) -> void:
	pass  # Wait for _rpc_hello before treating them as a player.


func _on_peer_disconnected(peer_id: int) -> void:
	if not is_host() or not _players.has(peer_id):
		return
	_remove_player(peer_id)
	_rpc_player_removed.rpc(peer_id)
	_check_day_flip()  # the last holdout may have just left


func _free_slot() -> int:
	var used := []
	for p in _players.values():
		used.append(p["slot"])
	for s in MAX_PLAYERS:
		if s not in used:
			return s
	return -1


# ======================================================================
# Internals: RPCs (client -> host)
# ======================================================================

@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(player_name: String, version: int, stats: Dictionary) -> void:
	if not is_host():
		return
	var pid := multiplayer.get_remote_sender_id()
	if version != PROTOCOL_VERSION:
		kick(pid, "version_mismatch")
		return
	var slot := _free_slot()
	if slot < 0:
		kick(pid, "lobby_full")
		return
	_players[pid] = {"name": _clean_name(player_name), "slot": slot,
		"body_stats": _clean_stats(stats), "day_done": false}
	_input_queues[pid] = []
	_acked[pid] = 0
	_last_seq[pid] = 0
	# Tell the newcomer about everyone, and everyone else about the newcomer.
	_rpc_welcome.rpc_id(pid, _players, _day)
	for other in _players:
		if other != 1 and other != pid:
			_rpc_player_added.rpc_id(other, pid, _players[pid])
	player_joined.emit(pid, _players[pid].duplicate(true))
	_spawn_player(pid)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_input(inputs: Array) -> void:
	if not is_host():
		return
	var pid := multiplayer.get_remote_sender_id()
	if not _input_queues.has(pid):
		return
	# Each packet carries the last few inputs, so one lost packet costs nothing.
	for inp in inputs:
		if typeof(inp) != TYPE_ARRAY or inp.size() != 4:
			continue
		var seq := int(inp[0])
		if seq > _last_seq[pid]:
			_last_seq[pid] = seq
			_input_queues[pid].append(inp)
	if _input_queues[pid].size() > 30:  # client flooding or long stall
		_input_queues[pid] = _input_queues[pid].slice(-5)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_day_done(done: bool) -> void:
	if is_host():
		_host_set_day_done(multiplayer.get_remote_sender_id(), done)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_action(action: String, data: Dictionary) -> void:
	if not is_host():
		return
	var pid := multiplayer.get_remote_sender_id()
	if _players.has(pid):
		action_requested.emit(pid, StringName(action), data)


# ======================================================================
# Internals: RPCs (host -> clients)
# ======================================================================

@rpc("authority", "call_remote", "reliable")
func _rpc_welcome(roster: Dictionary, day: int) -> void:
	_players = roster
	_day = day
	state = State.IN_LOBBY
	var me := multiplayer.get_unique_id()
	if _players.has(me):
		local_body_stats = _players[me]["body_stats"].duplicate()
	for pid in _players:
		player_joined.emit(pid, _players[pid].duplicate(true))
		_spawn_player(pid)
	joined_lobby.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_player_added(peer_id: int, info: Dictionary) -> void:
	_players[peer_id] = info
	player_joined.emit(peer_id, info.duplicate(true))
	_spawn_player(peer_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_removed(peer_id: int) -> void:
	_remove_player(peer_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_body_stats(peer_id: int, stats: Dictionary) -> void:
	if not _players.has(peer_id):
		return
	_players[peer_id]["body_stats"] = stats
	if peer_id == multiplayer.get_unique_id():
		local_body_stats = stats.duplicate()
	_apply_stats_locally(peer_id, stats)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_snapshot(host_time: float, ack_seq: int, data: Array) -> void:
	var offset := host_time - _now()
	if not _have_offset or offset > _time_offset:
		_time_offset = offset  # newest/fastest packet = best clock estimate
		_have_offset = true
	else:
		_time_offset = lerpf(_time_offset, offset, 0.02)
	var me := multiplayer.get_unique_id()
	for entry in data:
		var pid: int = entry[0]
		var node: CoopPlayer = _nodes.get(pid)
		if node == null:
			continue
		if pid == me:
			node.reconcile(ack_seq, entry[1], entry[2])
		else:
			node.push_snapshot(host_time, entry[1], entry[2], entry[3])


@rpc("authority", "call_remote", "reliable")
func _rpc_game_event(event: String, data: Dictionary) -> void:
	game_event.emit(StringName(event), data)


@rpc("authority", "call_remote", "reliable")
func _rpc_day_done(peer_id: int, done: bool) -> void:
	if _players.has(peer_id):
		_players[peer_id]["day_done"] = done
		day_done_changed.emit(peer_id, done)


@rpc("authority", "call_remote", "reliable")
func _rpc_day_flipped(day: int) -> void:
	_apply_day_flip(day)


@rpc("authority", "call_remote", "reliable")
func _rpc_kicked(reason: String) -> void:
	join_failed.emit(reason)
	leave(reason)


# ======================================================================
# Internals: simulation loop
# ======================================================================

func _process(_delta: float) -> void:
	if transport:
		transport.poll()


func _physics_process(delta: float) -> void:
	if is_host():
		_host_tick(delta)
	elif state == State.IN_LOBBY:
		_client_tick(delta)


func _host_tick(delta: float) -> void:
	var local: CoopPlayer = _nodes.get(1)
	if local:
		local.simulate(_gather_local_input(), delta)
	for pid in _input_queues:
		var node: CoopPlayer = _nodes.get(pid)
		if node == null:
			continue
		var q: Array = _input_queues[pid]
		# Normally one input per tick; catch up (2 per tick) if we fell behind.
		var steps := 2 if q.size() > 3 else 1
		for i in steps:
			if q.is_empty():
				# Input late or lost: keep moving the same way, no new jump.
				var last: Dictionary = _last_input.get(pid, {})
				node.simulate({"move": last.get("move", Vector2.ZERO),
					"yaw": last.get("yaw", node.yaw), "buttons": 0}, delta)
				break
			var inp: Array = q.pop_front()
			var input := {"move": inp[1], "yaw": inp[2], "buttons": inp[3]}
			_last_input[pid] = input
			_acked[pid] = int(inp[0])
			node.simulate(input, delta)

	_snapshot_accum += delta
	if _snapshot_accum >= 1.0 / SNAPSHOT_HZ:
		_snapshot_accum = 0.0
		_send_snapshots()
		_flush_body_stats()


func _send_snapshots() -> void:
	var data := []
	for pid in _nodes:
		var n: CoopPlayer = _nodes[pid]
		data.append([pid, n.global_position, n.velocity, n.yaw])
	var t := _now()
	for pid in _players:
		if pid != 1:
			_rpc_snapshot.rpc_id(pid, t, _acked.get(pid, 0), data)


func _flush_body_stats() -> void:
	for pid in _dirty_stats:
		if _players.has(pid):
			_rpc_body_stats.rpc(pid, _players[pid]["body_stats"])
	_dirty_stats.clear()


func _client_tick(delta: float) -> void:
	var me := multiplayer.get_unique_id()
	var node: CoopPlayer = _nodes.get(me)
	if node == null:
		return
	var input := _gather_local_input()
	_input_seq += 1
	node.simulate(input, delta)  # prediction: move now, host corrects later
	node.record_prediction(_input_seq)
	_recent_inputs.append([_input_seq, input["move"], input["yaw"], input["buttons"]])
	if _recent_inputs.size() > INPUT_REDUNDANCY:
		_recent_inputs.pop_front()
	_rpc_input.rpc_id(1, _recent_inputs)


func _gather_local_input() -> Dictionary:
	if input_override.is_valid():
		return input_override.call()
	var move := Vector2.ZERO
	if InputMap.has_action("move_left"):
		move = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if move.length() > 0.1:
		_local_yaw = atan2(-move.x, -move.y)
	var buttons := 0
	if InputMap.has_action("jump") and Input.is_action_pressed("jump"):
		buttons |= CoopPlayer.BTN_JUMP
	return {"move": move, "yaw": _local_yaw, "buttons": buttons}


# ======================================================================
# Internals: spawning and helpers
# ======================================================================

func _spawn_player(peer_id: int) -> void:
	if _spawn_root == null or not is_instance_valid(_spawn_root) or _nodes.has(peer_id):
		return
	var info: Dictionary = _players[peer_id]
	var node: CoopPlayer = player_scene.instantiate()
	node.name = "Player_%d" % peer_id
	node.peer_id = peer_id
	node.slot = info["slot"]
	node.is_local = peer_id == multiplayer.get_unique_id()
	node.display_name = info["name"]
	node.body_stats = info["body_stats"]
	_spawn_root.add_child(node)
	node.global_position = spawn_points[info["slot"] % spawn_points.size()]
	_nodes[peer_id] = node
	player_spawned.emit(peer_id, node)


func _remove_player(peer_id: int) -> void:
	_players.erase(peer_id)
	_input_queues.erase(peer_id)
	_last_input.erase(peer_id)
	_last_seq.erase(peer_id)
	_acked.erase(peer_id)
	if _nodes.has(peer_id):
		if is_instance_valid(_nodes[peer_id]):
			_nodes[peer_id].queue_free()
		_nodes.erase(peer_id)
	player_left.emit(peer_id)


func _apply_stats_locally(peer_id: int, stats: Dictionary) -> void:
	var node: CoopPlayer = _nodes.get(peer_id)
	if node:
		node.apply_body_stats(stats)
	body_stats_changed.emit(peer_id, stats.duplicate())


func _host_set_day_done(peer_id: int, done: bool) -> void:
	if not _players.has(peer_id) or _players[peer_id].get("day_done", false) == done:
		return
	_players[peer_id]["day_done"] = done
	_rpc_day_done.rpc(peer_id, done)
	day_done_changed.emit(peer_id, done)
	_check_day_flip()


func _check_day_flip() -> void:
	if not is_host() or _players.is_empty():
		return
	for p in _players.values():
		if not p.get("day_done", false):
			_flip_held = false
			return
	if hold_day_flip:
		if not _flip_held:
			_flip_held = true
			all_players_done.emit(_day)
		return
	_flip_day()


func _flip_day() -> void:
	_flip_held = false
	var next := _day + 1
	_rpc_day_flipped.rpc(next)
	_apply_day_flip(next)


func _apply_day_flip(day: int) -> void:
	_day = day
	for p in _players.values():
		p["day_done"] = false
	day_flipped.emit(day)


func _clean_name(n: String) -> String:
	n = n.strip_edges().left(24)
	return n if not n.is_empty() else "Lifter"


## Body stats from clients: string keys, number values only.
func _clean_stats(stats: Dictionary) -> Dictionary:
	var out := {}
	for k in stats:
		var v = stats[k]
		if typeof(k) == TYPE_STRING and (typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT):
			out[k] = float(v)
	return out


func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0
