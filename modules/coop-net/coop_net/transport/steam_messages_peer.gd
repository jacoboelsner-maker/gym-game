class_name SteamMessagesPeer
extends MultiplayerPeerExtension
## A Godot MultiplayerPeer that sends everything through Steam's relay network
## (ISteamNetworkingMessages), so friends connect with no router setup and
## nobody sees anyone's IP address. Written in GDScript so it only needs the
## plain GodotSteam GDExtension, no special Godot build.
##
## Star layout like ENet: every guest talks only to the host (peer 1); Godot's
## SceneMultiplayer relays guest-to-guest messages through the host.
##
## `backend` does the actual sending. SteamBackend = real Steam; tests use
## FakeSteamBackend (UDP on this computer) to check this file without Steam.

const T_HELLO := 1
const T_WELCOME := 2
const T_DATA := 3
const T_BYE := 4
const T_PING := 5
const PROTOCOL := 1
const TIMEOUT_SEC := 10.0      # no packets this long = gone
const CONNECT_TIMEOUT_SEC := 15.0

var backend: Object              # SteamBackend or FakeSteamBackend
var _server := false
var _host_id := 0                # guest: the host's Steam id
var _unique_id := 0
var _status := CONNECTION_DISCONNECTED
var _refusing := false
var _target := 0
var _channel := 0
var _mode := TRANSFER_MODE_RELIABLE
var _peers := {}                 # host: peer_id -> steam_id
var _steam_to_peer := {}         # host: steam_id -> peer_id
var _last_heard := {}            # steam_id -> seconds
var _incoming: Array = []        # [peer, channel, mode, bytes]
var _ping_t := 0.0
var _hello_t := 0.0
var _start_t := 0.0
## Optional: host-side filter, func(steam_id) -> bool (e.g. "is in my Steam lobby").
var allow_guest: Callable


func create_host(b: Object) -> Error:
	backend = b
	_server = true
	_unique_id = 1
	_status = CONNECTION_CONNECTED
	backend.session_request.connect(_on_session_request)
	return OK


func create_client(b: Object, host_steam_id: int) -> Error:
	backend = b
	_server = false
	_host_id = host_steam_id
	_unique_id = generate_unique_id()
	_status = CONNECTION_CONNECTING
	_start_t = _now()
	_last_heard[_host_id] = _now()
	backend.session_request.connect(_on_session_request)
	_send_hello()
	return OK


func _on_session_request(steam_id: int) -> void:
	# Guests only accept the host; the host accepts anyone allowed in its lobby.
	if (_server and (not allow_guest.is_valid() or allow_guest.call(steam_id))) or (not _server and steam_id == _host_id):
		backend.accept(steam_id)


func _send_hello() -> void:
	var b := PackedByteArray([T_HELLO, PROTOCOL, 0, 0, 0, 0])
	b.encode_s32(2, _unique_id)
	backend.send(_host_id, b, true)


# ------------------------------------------------------------------ MultiplayerPeer API

func _poll() -> void:
	if backend == null or _status == CONNECTION_DISCONNECTED:
		return
	var now := _now()
	for msg in backend.receive():
		_handle(int(msg[0]), msg[1])
	if not _server and _status == CONNECTION_CONNECTING:
		if now - _hello_t > 0.5:
			_hello_t = now
			_send_hello()
		if now - _start_t > CONNECT_TIMEOUT_SEC:
			_status = CONNECTION_DISCONNECTED   # Godot reports connection_failed
		return
	if now - _ping_t > 1.0:
		_ping_t = now
		for sid in _remote_ids():
			backend.send(sid, PackedByteArray([T_PING]), false)
	for sid in _remote_ids():
		if now - float(_last_heard.get(sid, now)) > TIMEOUT_SEC:
			_drop(sid)


func _remote_ids() -> Array:
	return _peers.values() if _server else ([_host_id] if _status == CONNECTION_CONNECTED else [])


func _handle(from: int, b: PackedByteArray) -> void:
	if b.is_empty():
		return
	if _server:
		if b[0] == T_HELLO:
			_host_hello(from, b)
			return
		if not _steam_to_peer.has(from):
			return  # unknown sender: ignore
	elif from != _host_id:
		return
	_last_heard[from] = _now()
	match b[0]:
		T_WELCOME:
			if not _server and _status == CONNECTION_CONNECTING:
				_status = CONNECTION_CONNECTED
				peer_connected.emit(1)
		T_DATA:
			if b.size() < 3:
				return
			var pid: int = _steam_to_peer[from] if _server else 1
			_incoming.append([pid, b[1], b[2], b.slice(3)])
		T_BYE:
			_drop(from)


func _host_hello(from: int, b: PackedByteArray) -> void:
	if b.size() < 6 or b[1] != PROTOCOL:
		return
	if allow_guest.is_valid() and not allow_guest.call(from):
		return
	_last_heard[from] = _now()
	if _steam_to_peer.has(from):
		backend.send(from, PackedByteArray([T_WELCOME]), true)  # resend, theirs got lost
		return
	if _refusing:
		return
	var pid := b.decode_s32(2)
	if pid <= 1 or _peers.has(pid):
		return
	_peers[pid] = from
	_steam_to_peer[from] = pid
	backend.send(from, PackedByteArray([T_WELCOME]), true)
	peer_connected.emit(pid)


func _drop(steam_id: int) -> void:
	_last_heard.erase(steam_id)
	if _server:
		if _steam_to_peer.has(steam_id):
			var pid: int = _steam_to_peer[steam_id]
			_steam_to_peer.erase(steam_id)
			_peers.erase(pid)
			backend.close_session(steam_id)
			# Forget anything still queued from them, Godot no longer knows them.
			_incoming = _incoming.filter(func(m): return int(m[0]) != pid)
			peer_disconnected.emit(pid)
	elif steam_id == _host_id and _status != CONNECTION_DISCONNECTED:
		_status = CONNECTION_DISCONNECTED
		peer_disconnected.emit(1)


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _status != CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	var reliable := _mode == TRANSFER_MODE_RELIABLE
	var pkt := PackedByteArray([T_DATA, _channel, _mode])
	pkt.append_array(buffer)
	if not _server:
		backend.send(_host_id, pkt, reliable)
		return OK
	if _target > 0:
		if not _peers.has(_target):
			return ERR_INVALID_PARAMETER
		backend.send(_peers[_target], pkt, reliable)
	else:
		for pid in _peers:
			if _target < 0 and pid == -_target:
				continue
			backend.send(_peers[pid], pkt, reliable)
	return OK


func _get_available_packet_count() -> int:
	return _incoming.size()


func _get_packet_script() -> PackedByteArray:
	# Godot asks for sender/channel/mode first, then takes the packet, so
	# those three always describe the packet at the front of the queue.
	if _incoming.is_empty():
		return PackedByteArray()
	return _incoming.pop_front()[3]


func _get_packet_peer() -> int:
	return int(_incoming[0][0]) if not _incoming.is_empty() else 0


func _get_packet_channel() -> int:
	return int(_incoming[0][1]) if not _incoming.is_empty() else 0


func _get_packet_mode() -> TransferMode:
	return int(_incoming[0][2]) as TransferMode if not _incoming.is_empty() else TRANSFER_MODE_RELIABLE


func _get_max_packet_size() -> int:
	return 500 * 1024


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _set_transfer_mode(mode: TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> TransferMode:
	return _mode


func _set_target_peer(peer: int) -> void:
	_target = peer


func _is_server() -> bool:
	return _server


func _is_server_relay_supported() -> bool:
	return true


func _get_unique_id() -> int:
	return _unique_id


func _set_refuse_new_connections(enable: bool) -> void:
	_refusing = enable


func _is_refusing_new_connections() -> bool:
	return _refusing


func _get_connection_status() -> ConnectionStatus:
	return _status


func _disconnect_peer(peer: int, _force: bool) -> void:
	if _server and _peers.has(peer):
		var sid: int = _peers[peer]
		backend.send(sid, PackedByteArray([T_BYE]), true)
		_drop(sid)


func _close() -> void:
	if backend:
		for sid in _remote_ids():
			backend.send(sid, PackedByteArray([T_BYE]), true)
	_peers.clear()
	_steam_to_peer.clear()
	_status = CONNECTION_DISCONNECTED


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
