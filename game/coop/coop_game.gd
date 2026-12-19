class_name CoopGame
extends Node
## Co-op glue for the gym scene (game/gym_game.gd). Added only when a co-op
## session is running; solo play never creates it.
##
## Who decides what (plain version):
##   - Your own computer moves your character (walking, ragdolls, sets, posing)
##     and sends where you are 20 times a second. Everyone else sees a puppet.
##   - Body stats go through the host (CoopNet.set_body_stats), so every
##     screen shows the same body.
##   - Day flip: Jacob's rule, the day only flips when everyone is done.
##     CoopNet keeps the flags; this file runs each player's own sleep on flip.
##   - Shop: each player keeps their own wallet and bag; the host owns the
##     shared gym fund and the gym upgrades, and sends them to everyone.
##   - Nightly Swolelord vote: game/posedown.gd runs it (host counts the votes).
##   - Proximity voice chat: see CoopVoice (child "Voice").
##   - Thrown plates/props and NPCs: see CoopWorldSync (child "World").

const SEND_HZ := 20.0
const RemotePlayer := preload("res://game/coop/remote_player.gd")
const ShopSync := preload("res://game/coop/coop_shop_sync.gd")
const Voice := preload("res://game/coop/coop_voice.gd")
const WorldSync := preload("res://game/coop/coop_world_sync.gd")

var game: Node3D                  # the gym_game.gd root
var remotes: Dictionary = {}      # peer_id -> CoopRemotePlayer
var shop_sync: Node
var voice: CoopVoice
var world: CoopWorldSync
var _send_accum := 0.0
var _last_sent_stats := {}
var _bot_t := 0.0
var _bot_dir := Vector2.ZERO
var _bot_events := {}
var day_flips_seen := 0


## Called at the end of gym_game.gd _ready(). Does nothing when playing solo.
static func attach_if_online(gym: Node3D) -> void:
	# Always have the session helper around, so Steam invites work from solo too.
	CoopSession.get_or_create(gym.get_tree())
	if not CoopNet.is_online():
		return
	var g := CoopGame.new()
	g.name = "CoopGame"
	g.game = gym
	gym.add_child(g)


func _ready() -> void:
	var player: GymPlayer = game.player
	# Spawn at our own slot so four players don't stack on one spot.
	var me := CoopNet.local_peer_id()
	var spawns: Array = game.level.get_player_spawns()
	var slot := int(CoopNet.get_players().get(me, {}).get("slot", 0))
	if spawns.size() > 0:
		var s: Node3D = spawns[slot % spawns.size()]
		player.global_position = s.global_position + Vector3(0, 0.1, 0)
	player.player_name = UiBus.local_name

	# Day flip: CoopNet decides (everyone done), not the solo GSDayFlow.
	game.day_flow.remove_player("local")
	game.sim.done_for_day_changed.connect(func(done): CoopNet.set_day_done(done))
	CoopNet.day_flipped.connect(_on_net_day_flipped)
	CoopNet.day_done_changed.connect(func(pid, done):
		print("DAY_DONE peer=%d done=%s" % [pid, done])
		if pid != me and done:
			UiBus.feed_message.emit("%s is done for the day." % _name_of(pid), Color.WHITE)
		_push_crew())
	if game.sim.done_for_day:
		CoopNet.set_day_done(true)

	# Other players.
	CoopNet.player_joined.connect(func(pid, _info):
		_spawn_remote(pid)
		UiBus.feed_message.emit("%s walked into the gym." % _name_of(pid), Color("7cff4f"))
		_push_crew())
	CoopNet.player_left.connect(_on_player_left)
	CoopNet.body_stats_changed.connect(_on_body_stats)
	CoopNet.game_event.connect(_on_event)
	CoopNet.action_requested.connect(_on_action)
	for pid in CoopNet.get_players():
		_spawn_remote(pid)

	# Our body: send it now and whenever the sim changes it.
	game.sim.body_changed.connect(func(_s): _send_body_stats())
	_send_body_stats()
	player.body.rep_finished.connect(func(ex): CoopNet.request_action(&"anim", {"kind": "rep", "name": ex}))
	player.body.pose_changed.connect(func(p): CoopNet.request_action(&"anim", {"kind": "pose", "name": p}))
	game.sim.personal_record.connect(func(lift, kind, value):
		if kind == "weight":
			CoopNet.request_action(&"pr", {"lift": GSData.lift(lift)["name"], "lb": roundf(value * 2.2046)}))

	shop_sync = ShopSync.new()
	shop_sync.name = "ShopSync"
	add_child(shop_sync)
	world = WorldSync.new()
	world.name = "World"
	world.game = game
	world.coop = self
	add_child(world)
	voice = Voice.new()
	voice.name = "Voice"
	voice.game = game
	voice.coop = self
	if CoopSession.current() and CoopSession.current().args.has("voice"):
		# Test: every bot "talks" a 220 Hz hum (loud enough to count as a grunt).
		var t := [0]
		voice.fake_mic = func():
			var f := PackedFloat32Array()
			f.resize(VoiceCodec.FRAME)
			for i in VoiceCodec.FRAME:
				f[i] = 0.4 * sin(TAU * 220.0 * float(t[0] + i) / VoiceCodec.RATE)
			t[0] += VoiceCodec.FRAME
			return f
	add_child(voice)
	if CoopSession.current() and CoopSession.current().args.has("posedown"):
		# Test: run the real Swolelord vote headless, fast-forwarded; each
		# bot votes for the player to its right.
		game.posedown_instant_headless = false

	UiBus.feed_message.emit(("You're hosting. Friends join with address %s" % UiBus.lobby_code) if CoopNet.is_host()
		else "Joined %s's gym." % _name_of(1), Color("ffd23f"))
	_push_crew()


func _exit_tree() -> void:
	for pid in remotes:
		if is_instance_valid(remotes[pid]):
			remotes[pid].queue_free()
	remotes.clear()


# ------------------------------------------------------------------ players

func _spawn_remote(pid: int) -> void:
	if pid == CoopNet.local_peer_id() or remotes.has(pid):
		return
	var info: Dictionary = CoopNet.get_players().get(pid, {})
	if info.is_empty():
		return
	var r: CoopRemotePlayer = RemotePlayer.new()
	r.name = "Remote_%d" % pid
	r.peer_id = pid
	r.slot = int(info.get("slot", 0))
	r.display_name = str(info.get("name", "Lifter"))
	r.body_stats = info.get("body_stats", {})
	game.add_child(r)
	var spawns: Array = game.level.get_player_spawns()
	if spawns.size() > 0:
		r.global_position = (spawns[r.slot % spawns.size()] as Node3D).global_position
	remotes[pid] = r


func _on_player_left(pid: int) -> void:
	if voice:
		voice.forget(pid)
	if world:
		world.forget(pid)
	if remotes.has(pid):
		UiBus.feed_message.emit("%s went home." % remotes[pid].display_name, Color.WHITE)
		remotes[pid].queue_free()
		remotes.erase(pid)
	_push_crew()


func _on_body_stats(pid: int, stats: Dictionary) -> void:
	if remotes.has(pid):
		remotes[pid].apply_body_stats(stats)


func _send_body_stats() -> void:
	var stats: Dictionary = game.player.body.get_stats_dict()
	if game.get("night_theme"):
		stats["theme_scores"] = game.night_theme.last_scores.duplicate()   # tonight's theme bonus
	if stats == _last_sent_stats:
		return
	_last_sent_stats = stats.duplicate()
	CoopNet.request_action(&"body_stats", stats)


func _physics_process(delta: float) -> void:
	if not CoopNet.is_online():
		return
	if CoopSession.current() and CoopSession.current().args.has("bot"):
		_bot_tick(delta)
		_bot_posedown()
	_send_accum += delta
	if _send_accum < 1.0 / SEND_HZ:
		return
	_send_accum = 0.0
	var p: GymPlayer = game.player
	var rag: Vector3 = p.get_focus_point() if p.is_ragdoll else p.global_position
	var flags := 1 if p.is_ragdoll else 0
	CoopSession.current().send_state([p.global_position, p.global_rotation.y, flags, p.body.pump, p.body.oil, p.body.redness, rag])


## From CoopSession: another player's movement state arrived.
func receive_state(pid: int, state: Array) -> void:
	if remotes.has(pid):
		remotes[pid].push_state(state)


# ------------------------------------------------------------------ host: actions -> events

func _on_action(pid: int, action: StringName, data: Dictionary) -> void:
	match action:
		&"body_stats":
			CoopNet.set_body_stats(pid, data)
		&"anim":
			CoopNet.broadcast_event(&"anim", {"peer_id": pid, "kind": str(data.get("kind", "")), "name": str(data.get("name", ""))})
		&"pr":
			CoopNet.broadcast_event(&"pr", {"peer_id": pid, "lift": str(data.get("lift", "")), "lb": float(data.get("lb", 0))})


func _on_event(event: StringName, data: Dictionary) -> void:
	var pid := int(data.get("peer_id", 0))
	var remote: CoopRemotePlayer = remotes.get(pid)
	match event:
		&"anim":
			if remote == null:
				return
			if data["kind"] == "rep":
				remote.body.do_rep(data["name"])
				remote.grunt(false)
			elif data["kind"] == "pose":
				remote.body.play_pose(data["name"])
		&"pr":
			if remote:   # our own PR is already shown by gym_game.gd
				UiBus.report_pr(remote.display_name, data["lift"], data["lb"], "LB")
				Audio.play(&"crowd_cheer")


# ------------------------------------------------------------------ day flip

func _on_net_day_flipped(day: int) -> void:
	day_flips_seen += 1
	print("DAY_FLIP day=%d" % day)
	var report: Dictionary = game.sim.end_day()
	game._on_day_flipped(day, {"local": report})
	_push_crew()


# ------------------------------------------------------------------ crew HUD

func _push_crew() -> void:
	var me := CoopNet.local_peer_id()
	var players := CoopNet.get_players()
	var ids := players.keys()
	ids.sort_custom(func(a, b): return players[a]["slot"] < players[b]["slot"])
	var crew := []
	for pid in ids:
		var pump: float = game.player.body.pump if pid == me else (remotes[pid].pump if remotes.has(pid) else 0.0)
		crew.append({name = players[pid]["name"], color_index = int(players[pid]["slot"]), pump = pump,
			is_host = pid == 1, done_for_day = CoopNet.is_day_done(pid), is_local = pid == me})
	UiBus.crew_changed.emit(crew)


func _process(_delta: float) -> void:
	if Engine.get_process_frames() % 30 == 0:
		_push_crew()


func _name_of(pid: int) -> String:
	return str(CoopNet.get_players().get(pid, {}).get("name", "Someone"))


# ------------------------------------------------------------------ test bot (--bot)

func _bot_tick(delta: float) -> void:
	_bot_t += delta
	if int(_bot_t * 2.0) != int((_bot_t - delta) * 2.0):
		for a in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
			Input.action_release(a)
		if _bot_t < 11.0:
			var acts := [&"move_left", &"move_right", &"move_forward", &"move_back"]
			Input.action_press(acts[randi() % 4])
	var slot := int(CoopNet.get_players().get(CoopNet.local_peer_id(), {}).get("slot", 0))
	_bot_once("stats", 12.0, func():
		game.player.body.apply_stats_dict({"arms": 0.5 + 0.1 * slot}, true)
		_send_body_stats())
	if CoopNet.is_host():
		_bot_once("fund", 1.0, func(): Shop.add_crew_money(1000))
	elif slot == 1:
		_bot_once("buy", 4.0, func(): print("BOT_BUY ", Shop.buy("local", "pullup_bar")))
	elif slot == 2:
		_bot_once("earn", 4.5, func(): Shop.earn("local", 100))
	_bot_once("pose", 3.0, func(): game.player.body.play_pose("double_biceps"))
	if slot == 1 and world:
		# Grab the nearest shared prop and chuck it (tests prop sharing).
		_bot_once("grab", 5.0, func():
			var best: ChaosProp = null
			for id in world.props:
				var pr: ChaosProp = world.props[id]
				if pr.can_carry and pr.mass < 30.0 and (best == null or pr.global_position.distance_to(game.player.global_position) < best.global_position.distance_to(game.player.global_position)):
					best = pr
			if best:
				best.global_position = game.player.global_position + game.player.forward() * 0.8 + Vector3.UP * 1.2
				best.linear_velocity = Vector3.ZERO
				game.player.pick_up(best)
				print("BOT_GRAB ", game.get_path_to(best)))
		_bot_once("throw", 5.8, func():
			if game.player.held:
				game.player.throw()
				print("BOT_THROW"))
	_bot_once("done", 6.0 + slot * 0.4, func(): UiBus.day_done_requested.emit(true))


## Test: hurry the Swolelord show along and print what this screen saw.
func _bot_posedown() -> void:
	var pd: Posedown = game.posedown
	if pd == null or not is_instance_valid(pd) or not pd.is_inside_tree():
		return
	if not pd.auto_play:
		pd.auto_play = true
		pd.finished.connect(func(st: Array):
			var humans := 0
			for id in pd.vote.votes:
				if pd.vote.human_voter_ids().has(id):
					humans += 1
			print("SWOLELORD winner=%s human_votes=%d" % [str(st[0]["name"]).replace(" ", "_"), humans]))
	if pd.state in ["intro", "showcase", "reveal", "crown"]:
		pd._skip()


func _bot_once(key: String, at: float, f: Callable) -> void:
	if _bot_t >= at and not _bot_events.has(key):
		_bot_events[key] = true
		f.call()


## One line of facts for the automated test.
func report() -> String:
	var bodies := 0
	var moved := 0
	var stats_ok := 0
	var dressed := 0
	for pid in remotes:
		var r: CoopRemotePlayer = remotes[pid]
		if r.body != null:
			bodies += 1
		if r.body != null and r.body.get_node_or_null("LookDresser") != null:
			dressed += 1
		if r.first_position != Vector3.INF and r.global_position.distance_to(r.first_position) > 0.3:
			moved += 1
		if absf(float(r.body_stats.get("arms", -1.0)) - (0.5 + 0.1 * r.slot)) < 0.001:
			stats_ok += 1
	var heard := 0
	if voice:
		for pid in voice.packets_heard:
			if int(voice.packets_heard[pid]) >= 10:
				heard += 1
	var voice_txt := " voice_heard=%d voice_sent=%d" % [heard, voice.packets_sent if voice else 0]
	var world_txt := " props=%s npcs=%s npc_barks=%d" % [world.props_report(), world.npcs_report(), world.npc_barks_heard] if world else ""
	return voice_txt.substr(1) + world_txt + " " + "dressed=%d remotes=%d bodies=%d moved=%d stats_ok=%d flips=%d sim_day=%d crew_money=%d pullup=%s" % [
		dressed, remotes.size(), bodies, moved, stats_ok, day_flips_seen, game.sim.day, Shop.get_crew_money(),
		Shop.owns_crew_item("pullup_bar")]
