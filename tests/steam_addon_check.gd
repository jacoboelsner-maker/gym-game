extends Node
## Run in CI after tools/get_godotsteam.sh: checks the Steam add-on loads and
## has every function and signal SteamBackend uses. Steam itself isn't
## running on the build machine, so it doesn't try to log in.

const METHODS := ["acceptSessionWithUser", "activateGameOverlayInviteDialog",
	"closeSessionWithUser", "createLobby", "getFriendByIndex", "getFriendCount",
	"getFriendGamePlayed", "getFriendPersonaName", "getLobbyData",
	"getLobbyMemberByIndex", "getLobbyOwner", "getNumLobbyMembers",
	"getPersonaName", "getSteamID", "joinLobby", "leaveLobby",
	"receiveMessagesOnChannel", "sendMessageToUser", "setLobbyData",
	"setRichPresence", "steamInitEx", "run_callbacks"]
const SIGNALS := ["network_messages_session_request", "lobby_created",
	"lobby_joined", "join_requested"]


func _ready() -> void:
	var fails := 0
	if not Engine.has_singleton("Steam"):
		print("FAIL  Steam add-on not loaded")
		get_tree().quit(1)
		return
	var s := Engine.get_singleton("Steam")
	var by_name := {}
	for m in s.get_method_list():
		by_name[m["name"]] = m
	for name in METHODS:
		if by_name.has(name):
			print("PASS  ", name, " (", ", ".join(by_name[name]["args"].map(func(a): return a["name"])), ")")
		else:
			print("FAIL  missing method ", name)
			fails += 1
	for sig in SIGNALS:
		if s.has_signal(sig):
			var args := []
			for sl in s.get_signal_list():
				if sl["name"] == sig:
					args = sl["args"].map(func(a): return a["name"])
			print("PASS  signal ", sig, " (", ", ".join(args), ")")
		else:
			print("FAIL  missing signal ", sig)
			fails += 1
	print("RESULT: ", "OK" if fails == 0 else "%d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)
