extends Node3D
## Test scene for CoopNet: a floor, a camera, capsule players and a tiny lobby UI.
##
## Controls: WASD/arrows move, Space jump, N toggles "done for today" (the day
## flips once everyone is done), T "train" (asks the host to add
## muscle, which then syncs to everyone; your capsule gets wider).
##
## Command-line options (after "--"):
##   --host               host immediately
##   --join=IP:PORT       join immediately (e.g. --join=127.0.0.1:24680)
##   --name=NAME          player name
##   --bot                walk in circles and press "train" every 2 s
##   --autoquit=SECONDS   print a REPORT line and quit (used by the test script)

var _status: Label
var _roster: Label
var _name_edit: LineEdit
var _addr_edit: LineEdit
var _args := {}
var _bot_t := 0.0
var _train_timer := 0.0
var _events_seen := 0
var _max_players := 0
var _bot_done_timer := 0.0


func _ready() -> void:
	_parse_args()
	_ensure_input_actions()
	_build_world()
	_build_ui()

	CoopNet.set_spawn_root(self)
	CoopNet.hosting_started.connect(func(code: String) -> void: _set_status("Hosting. Others join with: " + code))
	CoopNet.joined_lobby.connect(func() -> void: _set_status("Joined lobby as peer %d" % CoopNet.local_peer_id()))
	CoopNet.join_failed.connect(func(r: String) -> void: _set_status("Join failed: " + r); print("JOIN_FAILED ", r))
	CoopNet.session_ended.connect(func(r: String) -> void: _set_status("Session ended: " + r))
	CoopNet.player_joined.connect(func(_p: int, _i: Dictionary) -> void:
		_max_players = maxi(_max_players, CoopNet.get_players().size())
		_refresh_roster())
	CoopNet.player_left.connect(func(_p: int) -> void: _refresh_roster())
	CoopNet.body_stats_changed.connect(func(_p: int, _s: Dictionary) -> void: _refresh_roster())
	CoopNet.action_requested.connect(_on_action_requested)
	CoopNet.game_event.connect(_on_game_event)
	CoopNet.day_done_changed.connect(func(p: int, d: bool) -> void:
		print("DAY_DONE peer=%d done=%s" % [p, d])
		_refresh_roster())
	CoopNet.day_flipped.connect(func(d: int) -> void:
		_set_status("Everyone was done. Day %d begins!" % d)
		_refresh_roster())

	if _args.has("name"):
		_name_edit.text = _args["name"]
	if _args.has("bot"):
		CoopNet.input_override = _bot_input
	if _args.has("host"):
		_on_host_pressed()
	elif _args.has("join"):
		_addr_edit.text = _args["join"]
		_on_join_pressed()
	if _args.has("autoquit"):
		get_tree().create_timer(float(_args["autoquit"])).timeout.connect(_report_and_quit)


# ---------------------------------------------------------------- game logic (host decides)

func _on_action_requested(peer_id: int, action: StringName, _data: Dictionary) -> void:
	# This runs only on the host. A real training system would check that the
	# player is at a bench, has stamina, etc.
	if action == &"train":
		var stats := CoopNet.get_body_stats(peer_id)
		var muscle: float = minf(stats.get("muscle", 0.0) + 0.1, 1.0)
		CoopNet.set_body_stat(peer_id, "muscle", muscle)
		if muscle >= 1.0:
			CoopNet.broadcast_event(&"maxed_out", {"peer_id": peer_id})


func _on_game_event(event: StringName, data: Dictionary) -> void:
	_events_seen += 1
	if event == &"maxed_out":
		_set_status("%s is maxed out!" % CoopNet.get_players().get(data.get("peer_id"), {}).get("name", "?"))


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("train"):
		CoopNet.request_action(&"train")
	elif e.is_action_pressed("day_done"):
		CoopNet.set_day_done(not CoopNet.is_day_done(CoopNet.local_peer_id()))


# ---------------------------------------------------------------- bot

func _bot_input() -> Dictionary:
	_bot_t += get_physics_process_delta_time()
	var phase := float(CoopNet.local_peer_id() % 7)
	var move := Vector2(cos(_bot_t + phase), sin(_bot_t + phase))
	return {"move": move, "yaw": atan2(-move.x, -move.y), "buttons": 1 if fmod(_bot_t, 3.0) < 0.05 else 0}


func _process(delta: float) -> void:
	if _args.has("bot") and CoopNet.is_online():
		_train_timer += delta
		if _train_timer > 2.0:
			_train_timer = 0.0
			CoopNet.request_action(&"train")
		# Bots say "done for today" once, 5 s after going online.
		if CoopNet.get_day() == 1 and _bot_done_timer >= 0.0:
			_bot_done_timer += delta
			if _bot_done_timer > 5.0:
				_bot_done_timer = -1.0
				CoopNet.set_day_done(true)


# ---------------------------------------------------------------- report for automated test

func _report_and_quit() -> void:
	var players := CoopNet.get_players()
	var parts := []
	for pid in players:
		var n := CoopNet.get_player_node(pid)
		var pos := n.global_position if n else Vector3.ZERO
		parts.append("%s(peer=%d slot=%d muscle=%.1f pos=%.1f,%.1f,%.1f)" % [
			players[pid]["name"], pid, players[pid]["slot"],
			players[pid]["body_stats"].get("muscle", 0.0), pos.x, pos.y, pos.z])
	var pred := ""
	var me := CoopNet.get_player_node(CoopNet.local_peer_id())
	if me and not CoopNet.is_host() and me.debug_corrections > 0:
		pred = " prediction_err_avg=%.3fm max=%.3fm over %d checks" % [
			me.debug_err_sum / me.debug_corrections, me.debug_err_max, me.debug_corrections]
	print("REPORT name=%s host=%s online=%s max_players=%d day=%d events=%d%s :: %s" % [
		_name_edit.text, CoopNet.is_host(), CoopNet.is_online(), _max_players,
		CoopNet.get_day(), _events_seen, pred, " ".join(parts)])
	CoopNet.leave()
	get_tree().quit()


# ---------------------------------------------------------------- UI

func _on_host_pressed() -> void:
	CoopNet.local_name = _name_edit.text
	var port := int(_args.get("port", 24680))
	if CoopNet.host_lobby({"port": port}) == OK:
		_set_status("Starting host...")
	_release_focus()


func _on_join_pressed() -> void:
	CoopNet.local_name = _name_edit.text
	if CoopNet.join_lobby(_addr_edit.text) == OK:
		_set_status("Connecting to %s..." % _addr_edit.text)
	_release_focus()


func _release_focus() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f:
		f.release_focus()


func _set_status(t: String) -> void:
	_status.text = t
	print("[%s] %s" % [_name_edit.text, t])


func _refresh_roster() -> void:
	var lines := []
	var players := CoopNet.get_players()
	for pid in players:
		var p: Dictionary = players[pid]
		lines.append("%s  (slot %d%s)  muscle %.1f  fat %.1f  %s" % [p["name"], p["slot"],
			", host" if pid == 1 else "", p["body_stats"].get("muscle", 0.0),
			p["body_stats"].get("fat", 0.0), "DONE" if p.get("day_done", false) else "training"])
	var dc := CoopNet.get_day_done_count()
	_roster.text = "Day %d  (%d/%d done)\nPlayers %d/%d\n%s" % [CoopNet.get_day(), dc[0], dc[1],
		players.size(), CoopNet.MAX_PLAYERS, "\n".join(lines)]


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var box := VBoxContainer.new()
	box.position = Vector2(10, 10)
	layer.add_child(box)
	_name_edit = LineEdit.new()
	_name_edit.text = "Lifter%d" % (randi() % 100)
	_name_edit.placeholder_text = "Your name"
	_name_edit.custom_minimum_size.x = 220
	box.add_child(_name_edit)
	var host_btn := Button.new()
	host_btn.text = "Host"
	host_btn.pressed.connect(_on_host_pressed)
	box.add_child(host_btn)
	_addr_edit = LineEdit.new()
	_addr_edit.text = "127.0.0.1:24680"
	box.add_child(_addr_edit)
	var join_btn := Button.new()
	join_btn.text = "Join"
	join_btn.pressed.connect(_on_join_pressed)
	box.add_child(join_btn)
	var leave_btn := Button.new()
	leave_btn.text = "Leave"
	leave_btn.pressed.connect(func() -> void: CoopNet.leave())
	box.add_child(leave_btn)
	_status = Label.new()
	_status.text = "Host or join. WASD move, Space jump, T train, N done for today."
	box.add_child(_status)
	_roster = Label.new()
	box.add_child(_roster)


func _build_world() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(30, 1, 30)
	shape.shape = box_shape
	floor_body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_shape.size
	mesh.mesh = box_mesh
	floor_body.add_child(mesh)
	floor_body.position = Vector3(0, -0.5, 0)
	add_child(floor_body)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 30, 0)
	light.shadow_enabled = true
	add_child(light)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 14, 12)
	add_child(cam)
	cam.look_at(Vector3.ZERO)


func _ensure_input_actions() -> void:
	var map := {
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"jump": [KEY_SPACE], "train": [KEY_T], "day_done": [KEY_N],
	}
	for action in map:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key in map[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		a = a.trim_prefix("--")
		if a.contains("="):
			_args[a.get_slice("=", 0)] = a.get_slice("=", 1)
		else:
			_args[a] = true
