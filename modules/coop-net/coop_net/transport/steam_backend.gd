class_name SteamBackend
extends RefCounted
## Thin wrapper around the GodotSteam GDExtension (the `Steam` singleton), so
## the rest of the co-op code never calls Steam directly. If GodotSteam isn't
## installed, or Steam isn't running, `available()` is false and the game
## falls back to direct IP (ENet).
##
## Uses the free Steam test app 480 ("Spacewar") until the game has its own
## Steam App ID. To switch: change APP_ID here and in steam_appid.txt.
##
## Written against GodotSteam 4.24 (GDExtension). Method names that changed
## between GodotSteam versions are looked up at runtime (see _call()).

signal session_request(steam_id: int)
signal lobby_created(ok: bool, lobby_id: int, error: String)
signal lobby_joined(ok: bool, lobby_id: int, error: String)
## A friend invited us (Steam overlay "Join game" / invite accepted).
signal join_requested(lobby_id: int, friend_id: int)

const APP_ID := 480
const GAME_TAG := "gymgame"          # lobby data, so we never join another game's 480 lobby
const SEND_UNRELIABLE := 0
const SEND_NO_NAGLE := 1
const SEND_RELIABLE := 8
const LOBBY_FRIENDS_ONLY := 1
const FRIEND_FLAG_IMMEDIATE := 4

static var _steam: Object
static var _init_done := false
static var init_error := ""
static var _signals_hooked: Array = []   # backends listening to the singleton


## True when GodotSteam is installed AND Steam is running and logged in.
static func available() -> bool:
	if _init_done:
		return _steam != null
	_init_done = true
	if not Engine.has_singleton("Steam"):
		init_error = "GodotSteam add-on not installed (see tools/get_godotsteam.sh)"
		return false
	var s: Object = Engine.get_singleton("Steam")
	OS.set_environment("SteamAppId", str(APP_ID))
	OS.set_environment("SteamGameId", str(APP_ID))
	var result: Variant = _init_steam(s)
	var status := int(result.get("status", -1)) if result is Dictionary else (0 if result else -1)
	if status != 0:
		init_error = "Steam isn't running or you're not logged in (%s)" % (result.get("verbal", status) if result is Dictionary else status)
		return false
	_steam = s
	return true


## steamInitEx changed its arguments between GodotSteam versions; read the
## argument names and call it the right way.
static func _init_steam(s: Object) -> Variant:
	for m in s.get_method_list():
		if m["name"] != "steamInitEx":
			continue
		var names: Array = m["args"].map(func(a): return a["name"])
		if names.size() > 0 and names[0] == "app_id":
			return s.call("steamInitEx", APP_ID, false)
		if names.size() >= 2 and names[1] == "app_id":
			return s.call("steamInitEx", false, APP_ID, false)
	return s.call("steamInitEx")


static func steam() -> Object:
	return _steam if available() else null


## Call once per frame (CoopSession does it).
static func run_callbacks() -> void:
	if _steam:
		_steam.call("run_callbacks")


static func my_steam_id() -> int:
	return int(_steam.call("getSteamID")) if available() else 0


static func my_name() -> String:
	return str(_steam.call("getPersonaName")) if available() else ""


static func friend_name(steam_id: int) -> String:
	return str(_steam.call("getFriendPersonaName", steam_id)) if available() else ""


## Friends who are in a gym right now: [{name, lobby_id}].
static func friend_gyms() -> Array:
	var out := []
	if not available():
		return out
	var n := int(_steam.call("getFriendCount", FRIEND_FLAG_IMMEDIATE))
	for i in n:
		var fid := int(_steam.call("getFriendByIndex", i, FRIEND_FLAG_IMMEDIATE))
		var game: Variant = _steam.call("getFriendGamePlayed", fid)
		if game is Dictionary and int(game.get("id", 0)) == APP_ID and int(game.get("lobby", 0)) != 0:
			out.append({"name": friend_name(fid), "lobby_id": int(game["lobby"])})
	return out


## Opens the Steam overlay's "invite friends to this lobby" window.
static func open_invite_overlay(lobby_id: int) -> void:
	if available() and lobby_id != 0:
		_steam.call("activateGameOverlayInviteDialog", lobby_id)


## If Steam launched the game to join a friend: "+connect_lobby <id>".
static func lobby_from_command_line() -> int:
	var a := OS.get_cmdline_args()
	for i in a.size() - 1:
		if a[i] == "+connect_lobby":
			return int(a[i + 1])
	return 0


# ------------------------------------------------------------------ per-connection API

var _lobby_id := 0


func _init() -> void:
	if not available():
		return
	_connect(&"network_messages_session_request", func(id): session_request.emit(int(id)))
	_connect(&"lobby_created", _on_lobby_created)
	_connect(&"lobby_joined", _on_lobby_joined)
	_connect(&"join_requested", func(lobby, friend): join_requested.emit(int(lobby), int(friend)))


func _connect(sig: StringName, f: Callable) -> void:
	if _steam.has_signal(sig):
		_steam.connect(sig, f)
		_signals_hooked.append([sig, f])


## Disconnect from the Steam singleton (it outlives us).
func dispose() -> void:
	for pair in _signals_hooked:
		if _steam and _steam.is_connected(pair[0], pair[1]):
			_steam.disconnect(pair[0], pair[1])
	_signals_hooked.clear()


func my_id() -> int:
	return my_steam_id()


func send(to: int, data: PackedByteArray, reliable: bool, channel := 0) -> bool:
	var flags := SEND_RELIABLE if reliable else (SEND_UNRELIABLE | SEND_NO_NAGLE)
	var r: Variant = _steam.call("sendMessageToUser", to, data, flags, channel)
	return int(r) == 1   # k_EResultOK


## -> [[from_steam_id, PackedByteArray], ...]
func receive(channel := 0) -> Array:
	var out := []
	var msgs: Variant = _steam.call("receiveMessagesOnChannel", channel, 64)
	if not (msgs is Array):
		return out
	for m in msgs:
		if not (m is Dictionary):
			continue
		var from := int(m.get("remote_steam_id", m.get("identity", m.get("steam_id", 0))))
		var payload: Variant = m.get("payload", PackedByteArray())
		if payload is String:
			payload = (payload as String).to_utf8_buffer()
		out.append([from, payload])
	return out


func accept(from: int) -> void:
	_steam.call("acceptSessionWithUser", from)


func close_session(with: int) -> void:
	if _steam.has_method("closeSessionWithUser"):
		_steam.call("closeSessionWithUser", with)


func create_lobby(max_members: int) -> void:
	_steam.call("createLobby", LOBBY_FRIENDS_ONLY, max_members)


func join_lobby(lobby_id: int) -> void:
	_steam.call("joinLobby", lobby_id)


func leave_lobby() -> void:
	if _lobby_id != 0:
		_steam.call("leaveLobby", _lobby_id)
	_lobby_id = 0


func lobby_owner(lobby_id: int) -> int:
	return int(_steam.call("getLobbyOwner", lobby_id))


func is_lobby_member(steam_id: int) -> bool:
	if _lobby_id == 0:
		return false
	var n := int(_steam.call("getNumLobbyMembers", _lobby_id))
	for i in n:
		if int(_steam.call("getLobbyMemberByIndex", _lobby_id, i)) == steam_id:
			return true
	return false


func _on_lobby_created(result: int, lobby_id: int) -> void:
	if result != 1:
		lobby_created.emit(false, 0, "Steam couldn't create a lobby (code %d)" % result)
		return
	_lobby_id = lobby_id
	_steam.call("setLobbyData", lobby_id, "game", GAME_TAG)
	_steam.call("setLobbyData", lobby_id, "host", my_name())
	if _steam.has_method("setRichPresence"):
		_steam.call("setRichPresence", "connect", "+connect_lobby %d" % lobby_id)
	lobby_created.emit(true, lobby_id, "")


func _on_lobby_joined(lobby_id: int, _permissions: int, _locked: bool, response: int) -> void:
	if response != 1:
		lobby_joined.emit(false, lobby_id, "Couldn't join that gym (Steam code %d)" % response)
		return
	if str(_steam.call("getLobbyData", lobby_id, "game")) != GAME_TAG:
		_steam.call("leaveLobby", lobby_id)
		lobby_joined.emit(false, lobby_id, "That Steam lobby isn't a gym from this game")
		return
	_lobby_id = lobby_id
	lobby_joined.emit(true, lobby_id, "")
