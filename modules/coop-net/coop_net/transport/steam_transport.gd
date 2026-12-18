extends CoopTransport
## Steam lobbies: friends join through Steam (friends list, invites, or the
## gym list in JOIN THE CREW) with no router setup. Traffic goes through
## Steam's relay servers via SteamMessagesPeer.
##
##   host: create a friends-only Steam lobby -> SteamMessagesPeer host
##   join: join the lobby -> SteamMessagesPeer client talking to the lobby owner
##
## options: {backend = FakeSteamBackend.new()} for tests; default is real Steam.

var _backend: Object
var _peer: SteamMessagesPeer
var _lobby_id := 0
var _hosting := false


func get_transport_name() -> String:
	return "steam"


static func is_available() -> bool:
	return SteamBackend.available()


func _make_backend(options: Dictionary) -> bool:
	_backend = options.get("backend")
	if _backend == null:
		if not SteamBackend.available():
			last_error = SteamBackend.init_error
			return false
		_backend = SteamBackend.new()
	return true


func host(max_clients: int, options: Dictionary) -> Error:
	if not _make_backend(options):
		return ERR_UNAVAILABLE
	_hosting = true
	_backend.lobby_created.connect(_on_lobby_created, CONNECT_ONE_SHOT)
	_backend.create_lobby(max_clients + 1)
	return OK


func join(target: String, options: Dictionary) -> Error:
	if not _make_backend(options):
		return ERR_UNAVAILABLE
	var lobby := int(target)
	if lobby <= 0:
		last_error = "That's not a Steam gym code"
		return ERR_INVALID_PARAMETER
	_backend.lobby_joined.connect(_on_lobby_joined, CONNECT_ONE_SHOT)
	_backend.join_lobby(lobby)
	return OK


func _on_lobby_created(ok: bool, lobby_id: int, error: String) -> void:
	if not ok:
		failed.emit(error)
		return
	_lobby_id = lobby_id
	_peer = SteamMessagesPeer.new()
	_peer.allow_guest = func(steam_id: int) -> bool: return _backend.is_lobby_member(steam_id)
	_peer.create_host(_backend)
	peer_ready.emit(_peer)


func _on_lobby_joined(ok: bool, lobby_id: int, error: String) -> void:
	if not ok:
		failed.emit(error)
		return
	_lobby_id = lobby_id
	_peer = SteamMessagesPeer.new()
	_peer.create_client(_backend, _backend.lobby_owner(lobby_id))
	peer_ready.emit(_peer)


func get_join_code() -> String:
	return str(_lobby_id) if _lobby_id != 0 else ""


func get_lobby_id() -> int:
	return _lobby_id


func poll() -> void:
	pass  # CoopSession runs Steam callbacks every frame; the peer polls itself.


func close() -> void:
	if _peer:
		_peer.close()
	if _backend:
		_backend.leave_lobby()
		_backend.dispose()
	_peer = null
	_backend = null
	_lobby_id = 0
