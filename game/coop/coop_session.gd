class_name CoopSession
extends Node
## Lives for the whole run (under the scene tree root, not inside a scene), so
## it survives the menu -> lobby -> gym scene changes. It connects the menus
## (UiBus signals from ui-hud) to the CoopNet autoload (coop-net):
##   main menu HOST / JOIN  -> CoopNet.host_lobby / join_lobby
##   lobby seats + ready     <- host broadcasts the roster
##   lobby HIT THE GYM!      -> everyone loads the gym scene
##   pause LEAVE / host quit -> back to the main menu
## Inside the gym scene, CoopGame (coop_game.gd) takes over.
##
## Command-line options (used by tests/coop_test.sh, handy for testing too):
##   --host / --join=IP[:PORT]   skip the menus and go straight into the gym
##   --name=NAME  --bot  --autoquit=SECONDS  --save=TAG  --fresh

const GYM_SCENE := "res://game/gym_game.tscn"
const PORT := 24680

var in_game := false          # host: the crew already left the lobby
var lobby_ready := {}         # host: peer_id -> bool
var args := {}                # parsed command line
var last_error := ""          # shown on the main menu after a failed join

static var _instance: CoopSession


static func get_or_create(tree: SceneTree) -> CoopSession:
	if _instance == null or not is_instance_valid(_instance):
		_instance = CoopSession.new()
		_instance.name = "CoopSession"
		tree.root.add_child.call_deferred(_instance)
	return _instance


static func current() -> CoopSession:
	return _instance if _instance != null and is_instance_valid(_instance) else null


func _init() -> void:
	for a in OS.get_cmdline_user_args() + OS.get_cmdline_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "true"


func _ready() -> void:
	UiBus.host_requested.connect(_on_host_requested)
	UiBus.join_requested.connect(_on_join_requested)
	UiBus.start_requested.connect(_on_start_requested)
	UiBus.leave_requested.connect(func(): CoopNet.leave())
	UiBus.chaos_requested.connect(_on_chaos_requested)
	CoopNet.join_failed.connect(_on_join_failed)
	CoopNet.session_ended.connect(_on_session_ended)
	CoopNet.player_joined.connect(func(_p, _i): _host_push_lobby())
	CoopNet.player_left.connect(func(p):
		lobby_ready.erase(p)
		_host_push_lobby())
	CoopNet.action_requested.connect(_on_action)
	CoopNet.game_event.connect(_on_event)
	get_tree().node_added.connect(_on_node_added)
	CoopNet.hosting_started.connect(_on_hosting_started)
	# Steam starts only when co-op needs it (see _steam_ready). Launched from a
	# Steam invite ("+connect_lobby") it starts right away to join.
	if SteamBackend.lobby_from_command_line() != 0 or args.get("transport", "") == "steam":
		_steam_ready()
	if args.has("name"):
		UiBus.local_name = args["name"]
	if args.has("host"):
		UiBus.is_host = true
		_on_host_requested({})
		in_game = true
		_go_to_gym.call_deferred()
	elif args.has("join"):
		UiBus.is_host = false
		_on_join_requested(args["join"])
	if args.has("report_at"):   # unix time, so all test windows report at the same moment
		get_tree().create_timer(maxf(0.1, float(args["report_at"]) - Time.get_unix_time_from_system())).timeout.connect(_report)
	if args.has("shot"):   # --shot=file.png --shot_at=SECONDS: save a picture (needs a display)
		get_tree().create_timer(float(args.get("shot_at", "8"))).timeout.connect(func():
			get_tree().root.get_texture().get_image().save_png(args["shot"]))
	if args.has("autoquit"):
		get_tree().create_timer(float(args["autoquit"])).timeout.connect(_report_and_quit)


# ------------------------------------------------------------------ menus

## Steam when it's installed and running (friends join with no router setup),
## otherwise direct IP. --transport=enet|steam|fakesteam forces one (tests).
func transport_kind() -> String:
	if args.has("transport"):
		return args["transport"]
	return "steam" if _steam_ready() else "enet"


func _transport_options() -> Dictionary:
	var kind := transport_kind()
	if kind == "fakesteam":
		return {"transport": "steam", "backend": FakeSteamBackend.new()}
	return {"transport": kind, "port": PORT}


func _on_host_requested(_settings: Dictionary) -> void:
	_fill_name()
	lobby_ready.clear()
	in_game = false
	UiBus.lobby_code = "..."
	var err := CoopNet.host_lobby(_transport_options())
	if err != OK:
		UiBus.lobby_code = "CAN'T HOST"
		last_error = "Couldn't open a gym on this computer (is another copy already hosting?)"
		return
	if transport_kind() == "enet":
		# ENet joins by address, so the "gym code" is this computer's address.
		UiBus.lobby_code = local_address()


func _on_hosting_started(code: String) -> void:
	if transport_kind() == "enet":
		return
	UiBus.lobby_code = code   # Steam lobby number (friends normally join from the list or an invite)
	var lobby := get_tree().current_scene
	var l := lobby.find_child("CodeLabel", true, false) as Label if lobby else null
	if l:
		l.text = "STEAM GYM  #%s" % code.right(6)


func _fill_name() -> void:
	if (UiBus.local_name == "You" or UiBus.local_name.strip_edges() == "") and _steam_ready():
		UiBus.local_name = SteamBackend.my_name()
	CoopNet.local_name = UiBus.local_name


## Accepts "LOCAL", "192.168.1.20" or "192.168.1.20:24680". Anything else
## (like an old 6-letter code) is treated as "same computer".
static func parse_address(code: String) -> String:
	var c := code.strip_edges()
	if not c.contains("."):
		return "127.0.0.1:%d" % PORT
	return c if c.contains(":") else "%s:%d" % [c, PORT]


func _on_join_requested(code: String) -> void:
	_fill_name()
	last_error = ""
	var c := code.strip_edges()
	# Steam lobby numbers are long and all digits; anything else is an address.
	if c.is_valid_int() and c.length() >= 5 and transport_kind() != "enet":
		CoopNet.join_lobby(c, _transport_options())
	else:
		CoopNet.join_lobby(parse_address(c), {"transport": "enet"})


# ------------------------------------------------------------------ Steam

var _steam_hooked := false
var _steam_reason_shown := false


## Starts Steam the first time co-op needs it (opening the co-op menu, hosting,
## joining) and hooks its invite signals. Not at boot: while the game is
## connected to Steam as the test app 480 ("Spacewar"), Steam Input grabs the
## Xbox controller and the game only sees a dead virtual pad. Solo play never
## touches Steam, so the controller just works there.
func _steam_ready() -> bool:
	if not SteamBackend.available():
		if Engine.has_singleton("Steam") and not _steam_reason_shown:
			_steam_reason_shown = true
			print("Steam: ", SteamBackend.init_error)
		return false
	if not _steam_hooked:
		_steam_hooked = true
		_setup_steam()
		Pad.steam_started()
	return true


func _setup_steam() -> void:
	print("Steam: ready as ", SteamBackend.my_name())
	var s := SteamBackend.steam()
	# A friend's invite accepted (or "Join game" in the friends list) while we're running.
	if s.has_signal("join_requested"):
		s.connect("join_requested", func(lobby_id, _friend): join_steam_gym(int(lobby_id)))
	var from_cmd := SteamBackend.lobby_from_command_line()
	if from_cmd != 0:
		join_steam_gym.call_deferred(from_cmd)


## Leave whatever we're doing and join a friend's Steam gym.
func join_steam_gym(lobby_id: int) -> void:
	if CoopNet.is_online():
		CoopNet.leave()
	UiBus.is_host = false
	_fill_name()
	UiBus.lobby_code = str(lobby_id)
	UiBus.go_to("lobby")
	_on_join_requested(str(lobby_id))


func _process(_delta: float) -> void:
	SteamBackend.run_callbacks()


func _on_join_failed(reason: String) -> void:
	print("JOIN_FAILED ", reason)
	var nice := {
		"lobby_full": "That gym is full (4 lifters max).",
		"version_mismatch": "Your game version doesn't match the host's. Both download the latest.",
	}
	last_error = nice.get(reason, "Couldn't reach that gym. Check the address, and that the host is in the locker room.")
	_back_to_menu()


func _on_session_ended(reason: String) -> void:
	in_game = false
	if reason == "host_left":
		last_error = "The host went home. Session over."
		_back_to_menu()


func _back_to_menu() -> void:
	var cur := get_tree().current_scene
	if cur and cur.scene_file_path == UiBus.SCENES["main_menu"]:
		_show_menu_error(cur)
		return
	if not args.has("autoquit"):
		UiBus.go_to("main_menu")


func _show_menu_error(menu: Node) -> void:
	if last_error == "" or not is_instance_valid(menu):
		return
	var l := Label.new()
	l.name = "CoopError"
	l.text = last_error
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", Color("ffd23f"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	l.position.y -= 90
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	menu.add_child(l)
	last_error = ""


## Called for every node entering the tree, before its _ready().
func _on_node_added(n: Node) -> void:
	if n.scene_file_path == UiBus.SCENES["lobby"]:
		n.set("use_fake_backend", false)
		_hook_lobby.call_deferred(n)
	elif n.scene_file_path == UiBus.SCENES["main_menu"]:
		_show_menu_error.call_deferred(n)
		_prefill_name.call_deferred(n)
	elif n.name == "JoinPopup":
		_add_friend_gyms.call_deferred(n)
	elif n.scene_file_path == GYM_SCENE:
		_prepare_gym(n)


func _prefill_name(menu: Node) -> void:
	var e := menu.find_child("NameEdit", true, false) as LineEdit if is_instance_valid(menu) else null
	if e and e.text.strip_edges() == "" and _steam_ready():
		e.text = SteamBackend.my_name()


## Steam: show a button per friend who is hosting a gym right now.
func _add_friend_gyms(popup: Node) -> void:
	if not is_instance_valid(popup) or not _steam_ready():
		return
	var code := popup.find_child("CodeEdit", true, false) as LineEdit
	if code == null:
		return
	var box := code.get_parent()
	var gyms := SteamBackend.friend_gyms()
	var title := Label.new()
	title.text = "Friends lifting right now:" if not gyms.is_empty() else "No Steam friends are hosting yet.\nThey can also invite you from Steam."
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	box.move_child(title, code.get_index())
	for g in gyms:
		var b := Button.new()
		b.text = "JOIN %s'S GYM" % str(g["name"]).to_upper()
		b.pressed.connect(func():
			var menu := get_tree().current_scene
			var ne := menu.find_child("NameEdit", true, false) as LineEdit if menu else null
			if ne and ne.text.strip_edges() != "":
				UiBus.local_name = ne.text.strip_edges()
			join_steam_gym(int(g["lobby_id"])))
		box.add_child(b)
		box.move_child(b, code.get_index())


## Lobby seats' INVITE buttons open the Steam invite window.
func _hook_invite_buttons(lobby: Node) -> void:
	if not is_instance_valid(lobby) or transport_kind() != "steam":
		return
	for b in lobby.find_children("*", "Button", true, false):
		if b.text == "INVITE" and not b.has_meta("steam_hooked"):
			b.set_meta("steam_hooked", true)
			b.pressed.connect(func(): SteamBackend.open_invite_overlay(int(CoopNet.get_join_code())))


func _prepare_gym(game: Node) -> void:
	if args.has("save"):
		game.set("save_path", "user://save_%s.json" % args["save"])
		game.set("shop_save_path", "user://shop_%s.json" % args["save"])
	elif CoopNet.is_online() and not CoopNet.is_host():
		# A guest's shop file holds THEIR wallet and bag; the gym fund comes from the host.
		# First visit: start the wallet from the solo save.
		var guest := "user://shop_guest.json"
		if not FileAccess.file_exists(guest) and FileAccess.file_exists("user://shop_local.json"):
			DirAccess.copy_absolute(ProjectSettings.globalize_path("user://shop_local.json"), ProjectSettings.globalize_path(guest))
		game.set("shop_save_path", guest)
	if args.has("fresh"):
		for key in ["save_path", "shop_save_path"]:
			var p: String = game.get(key)
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


# ------------------------------------------------------------------ lobby

func _hook_lobby(lobby: Node) -> void:
	if not is_instance_valid(lobby):
		return
	var rb := lobby.find_child("ReadyButton", true, false) as Button
	if rb:
		rb.toggled.connect(func(on): CoopNet.request_action(&"lobby_ready", {"ready": on}))
	_hook_invite_buttons.call_deferred(lobby)
	if CoopNet.is_host():
		_host_push_lobby()
	elif not CoopNet.is_online():
		# Still connecting: show just us until the host's roster arrives.
		lobby.call("set_players", [{"name": UiBus.local_name, "ready": false, "is_host": false, "is_local": true}])
	var status := lobby.find_child("Status", true, false) as Label
	if status and not CoopNet.is_online() and not CoopNet.is_host():
		status.text = "Connecting to the gym..."


func _host_push_lobby() -> void:
	if not CoopNet.is_host():
		return
	var roster := []
	var players := CoopNet.get_players()
	var ids := players.keys()
	ids.sort_custom(func(a, b): return players[a]["slot"] < players[b]["slot"])
	for pid in ids:
		roster.append({"peer": pid, "name": players[pid]["name"], "ready": lobby_ready.get(pid, false), "is_host": pid == 1})
	CoopNet.broadcast_event(&"lobby", {"players": roster, "in_game": in_game, "chaos": UiBus.chaos})


func _on_action(peer_id: int, action: StringName, data: Dictionary) -> void:
	if action == &"lobby_ready":
		lobby_ready[peer_id] = bool(data.get("ready", false))
		_host_push_lobby()


func _on_event(event: StringName, data: Dictionary) -> void:
	match event:
		&"lobby":
			var chaos := float(data.get("chaos", UiBus.chaos))
			if not CoopNet.is_host():
				UiBus.chaos = chaos
				UiBus.chaos_changed.emit(chaos)
			if data.get("in_game", false):
				_go_to_gym()
				return
			var lobby := get_tree().current_scene
			if lobby and lobby.scene_file_path == UiBus.SCENES["lobby"]:
				var me := CoopNet.local_peer_id()
				var list := []
				for p in data.get("players", []):
					var e: Dictionary = p.duplicate()
					e["is_local"] = int(p["peer"]) == me
					list.append(e)
				lobby.call("set_players", list)
				_hook_invite_buttons.call_deferred(lobby)
		&"start_game":
			_go_to_gym()
		&"chaos":
			if not CoopNet.is_host():
				UiBus.chaos = float(data.get("value", 0.35))
				UiBus.chaos_changed.emit(UiBus.chaos)
				Chaos.level = UiBus.chaos


func _on_start_requested(_lobby: Dictionary) -> void:
	# The lobby itself loads the gym for the host (UiBus.go_to("game")).
	if CoopNet.is_host():
		in_game = true
		CoopNet.broadcast_event(&"start_game")


func _on_chaos_requested(v: float) -> void:
	if CoopNet.is_host():
		CoopNet.broadcast_event(&"chaos", {"value": v})


func _go_to_gym() -> void:
	var cur := get_tree().current_scene
	if cur and cur.scene_file_path == GYM_SCENE:
		return
	get_tree().paused = false
	get_tree().change_scene_to_file(GYM_SCENE)


# ------------------------------------------------------------------ movement state (20/s)
# Lives here (always at /root/CoopSession on every computer) so the message
# always finds its target, even while someone is still loading the gym.

func send_state(state: Array) -> void:
	if CoopNet.is_online():
		_rpc_state.rpc(state)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_state(state: Array) -> void:
	var game := get_tree().current_scene
	var glue: Node = game.get_node_or_null("CoopGame") if game else null
	if glue:
		glue.receive_state(multiplayer.get_remote_sender_id(), state)


# ------------------------------------------------------------------ props + NPCs (10/s)
# Own channel (1). kind = "props" (anyone's moving props) or "npcs" (host only).

func send_world(kind: StringName, data: Array) -> void:
	if CoopNet.is_online():
		_rpc_world.rpc(String(kind), data)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _rpc_world(kind: String, data: Array) -> void:
	var game := get_tree().current_scene
	var world: Node = game.get_node_or_null("CoopGame/World") if game else null
	if world == null:
		return
	if kind == "props":
		world.receive_props(multiplayer.get_remote_sender_id(), data)
	elif kind == "npcs":
		world.receive_npcs(multiplayer.get_remote_sender_id(), data)


# ------------------------------------------------------------------ voice chat
# Own channel (2), so a burst of voice never delays movement or game events.

func send_voice(pkt: PackedByteArray) -> void:
	if CoopNet.is_online():
		_rpc_voice.rpc(pkt)


@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _rpc_voice(pkt: PackedByteArray) -> void:
	var game := get_tree().current_scene
	var voice: Node = game.get_node_or_null("CoopGame/Voice") if game else null
	if voice:
		voice.receive(multiplayer.get_remote_sender_id(), pkt)


# ------------------------------------------------------------------ helpers

## This computer's LAN address, for friends on the same Wi-Fi.
static func local_address() -> String:
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and not a.begins_with("172.17.")):
			return a
	return "LOCAL"


func _report_and_quit() -> void:
	if not args.has("report_at"):
		_report()
	CoopNet.leave()
	get_tree().quit()


func _report() -> void:
	var game := get_tree().current_scene
	var glue: Node = game.get_node_or_null("CoopGame") if game else null
	var extra: String = glue.call("report") if glue else ""
	print("REPORT name=%s host=%s online=%s players=%d day=%d %s" % [UiBus.local_name, CoopNet.is_host(),
		CoopNet.is_online(), CoopNet.get_players().size(), CoopNet.get_day(), extra])
