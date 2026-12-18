class_name FakeSteamBackend
extends RefCounted
## Test stand-in for SteamBackend: same functions, but "Steam ids" are UDP
## ports on this computer and a "lobby id" is the host's port. Lets the
## automated tests run SteamMessagesPeer + SteamTransport without Steam.

signal session_request(steam_id: int)
signal lobby_created(ok: bool, lobby_id: int, error: String)
signal lobby_joined(ok: bool, lobby_id: int, error: String)
signal join_requested(lobby_id: int, friend_id: int)

const HOST_PORT := 25700
var _udp := PacketPeerUDP.new()
var _port := 0


func _bind(port: int) -> bool:
	for p in ([port] if port > 0 else range(25710, 25790)):
		if _udp.bind(p, "127.0.0.1") == OK:
			_port = p
			return true
	return false


func my_id() -> int:
	return _port


func send(to: int, data: PackedByteArray, _reliable: bool, _channel := 0) -> bool:
	_udp.set_dest_address("127.0.0.1", to)
	return _udp.put_packet(data) == OK


func receive(_channel := 0) -> Array:
	var out := []
	while _udp.get_available_packet_count() > 0:
		var pkt := _udp.get_packet()
		out.append([_udp.get_packet_port(), pkt])
	return out


func accept(_from: int) -> void:
	pass


func close_session(_with: int) -> void:
	pass


func create_lobby(_max_members: int) -> void:
	var ok := _bind(HOST_PORT)
	lobby_created.emit.call_deferred(ok, _port if ok else 0, "" if ok else "fake: port busy")


func join_lobby(lobby_id: int) -> void:
	var ok := _bind(0)
	lobby_joined.emit.call_deferred(ok, lobby_id, "" if ok else "fake: no port")


func leave_lobby() -> void:
	_udp.close()


func lobby_owner(lobby_id: int) -> int:
	return lobby_id


func is_lobby_member(_steam_id: int) -> bool:
	return true


func dispose() -> void:
	_udp.close()
