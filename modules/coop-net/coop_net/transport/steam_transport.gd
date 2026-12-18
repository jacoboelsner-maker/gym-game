extends CoopTransport
## Steam lobbies via the GodotSteam GDExtension (https://godotsteam.com).
##
## STATUS: UNTESTED STUB. GodotSteam is not installed in this project yet, so
## host()/join() return ERR_UNAVAILABLE. The code below is a sketch of the real
## flow written against the GodotSteam 4.x API as I understand it (a guess);
## method and signal names must be checked against the installed version.
##
## Real flow:
##   host: Steam.createLobby() -> lobby_created(result, lobby_id)
##         -> SteamMultiplayerPeer.create_host(0) -> peer_ready
##   join: Steam.joinLobby(lobby_id) -> lobby_joined(lobby_id, ...)
##         -> SteamMultiplayerPeer.create_client(owner_steam_id, 0) -> peer_ready
##   Friends can also join through the Steam overlay ("join_requested" signal).

var _steam: Object
var _peer: MultiplayerPeer
var _lobby_id := 0
var _max_members := 4


func get_transport_name() -> String:
	return "steam"


static func is_available() -> bool:
	return Engine.has_singleton("Steam") and ClassDB.class_exists("SteamMultiplayerPeer")


func host(max_clients: int, _options: Dictionary) -> Error:
	if not is_available():
		last_error = "Steam is not available (GodotSteam not installed yet)"
		return ERR_UNAVAILABLE
	_steam = Engine.get_singleton("Steam")
	_max_members = max_clients + 1
	_steam.connect("lobby_created", _on_lobby_created, CONNECT_ONE_SHOT)
	# 1 = LOBBY_TYPE_FRIENDS_ONLY in Steamworks.
	_steam.call("createLobby", 1, _max_members)
	return OK


func join(target: String, _options: Dictionary) -> Error:
	if not is_available():
		last_error = "Steam is not available (GodotSteam not installed yet)"
		return ERR_UNAVAILABLE
	_steam = Engine.get_singleton("Steam")
	_steam.connect("lobby_joined", _on_lobby_joined, CONNECT_ONE_SHOT)
	_steam.call("joinLobby", int(target))
	return OK


func _on_lobby_created(result: int, lobby_id: int) -> void:
	if result != 1:  # 1 = k_EResultOK
		failed.emit("Steam lobby creation failed (code %d)" % result)
		return
	_lobby_id = lobby_id
	_peer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int = _peer.call("create_host", 0)
	if err != OK:
		failed.emit("Steam host peer failed (%d)" % err)
		return
	peer_ready.emit(_peer)


func _on_lobby_joined(lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	if response != 1:
		failed.emit("Could not join Steam lobby (code %d)" % response)
		return
	_lobby_id = lobby_id
	var owner_id: int = _steam.call("getLobbyOwner", lobby_id)
	_peer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: int = _peer.call("create_client", owner_id, 0)
	if err != OK:
		failed.emit("Steam client peer failed (%d)" % err)
		return
	peer_ready.emit(_peer)


func get_join_code() -> String:
	return str(_lobby_id) if _lobby_id != 0 else ""


func poll() -> void:
	if _steam:
		_steam.call("run_callbacks")


func close() -> void:
	if _steam and _lobby_id != 0:
		_steam.call("leaveLobby", _lobby_id)
	if _peer:
		_peer.close()
	_peer = null
	_lobby_id = 0
