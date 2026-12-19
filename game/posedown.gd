class_name Posedown
extends Node3D
## THE NIGHTLY POSEDOWN: who is the SWOLELORD?
##
## Runs at the end of every day, once everyone is done (gym_game.gd starts it on
## the day flip). Everybody lines up at the mirror wall under spotlights, each
## contestant gets a flex in the spotlight, then everyone votes for who looks the
## most jacked (never yourself). Votes get revealed one at a time with the
## judges' reasons, and the winner is crowned SWOLELORD: crown drop, spotlight,
## confetti, crowd roar, prize money and +1 on the all-time Swolelord tally.
##
## Single player: you vs gym regulars who have also been training, judged by
## the regulars plus two guest judges. Co-op (tested with 4 players, see
## tests/coop_test.sh POSEDOWN=1): the host owns the PosedownVote and sends it
## to clients; clients send their vote with
## CoopNet.request_action(&"posedown_vote", {target}).
##
## Actions (rebindable): vote_prev/vote_next or vote_pick_1..4 pick, vote_confirm votes, vote_skip skips ahead.

signal finished(standings: Array)

## Tuning guesses, all to playtest.
const INTRO_SEC := 3.0
const SHOWCASE_SEC := 1.6
const VOTE_SEC := 15.0
const REVEAL_SEC := 1.5
const CROWN_SEC := 4.5
const MIRROR_GRADE_BONUS := {"S": 0.08, "A": 0.05, "B": 0.02}   # rehearsed at the mirror today
const STAGE_SPACING := 1.3
const POSES := ["double_biceps", "front_lat_spread", "most_muscular", "side_chest"]

## Rivals for single player: the gym regulars, who train too. growth goes from
## "average" toward their preset as the days go by.
const RIVALS := [
	{"id": "mirror_hog", "name": "Mirror Hog", "preset": "gym_bro", "oil": 1.0, "skin": Color(0.85, 0.6, 0.42), "shorts": Color("ffd166")},
	{"id": "grunter", "name": "The Grunter", "preset": "strongman", "oil": 0.0, "skin": Color(0.95, 0.72, 0.6), "shorts": Color("e63946")},
	{"id": "advice_guy", "name": "Advice Guy", "preset": "dad_bod", "oil": 0.0, "skin": Color(0.98, 0.8, 0.68), "shorts": Color("8d99ae")},
	{"id": "rack_curler", "name": "Rack Curler", "preset": "gym_bro", "oil": 0.3, "skin": Color(0.6, 0.42, 0.3), "shorts": Color("2a9d8f"),
		"tweak": {"quads": 0.0, "calves": 0.0, "glutes": 0.0}},
]
const GUEST_JUDGES := ["Old Man Deadlift", "Your Mom (on FaceTime)"]
const HUMAN_SHORTS := [Color(0.16, 0.42, 0.95), Color("ff5d73"), Color("3ecf8e"), Color("ffb02e")]

var vote: PosedownVote
var day := 1
var local_id := "local"
var perks: SwolelordPerks      # tally, crown, Hungry buff, Wall of Swole (owned by gym_game)
var tally := {}                 # name -> crowns, all time (perks.tally)
var side_awards: Array = []     # [{title, name, why}]
var night: Dictionary = {}      # what perks.record_night returned
var theme: Dictionary = {}      # tonight's NightTheme entry
var state := "intro"            # intro, showcase, vote, reveal, crown, results
var standings: Array = []
var prize_paid := 0
var auto_play := false          # tests: vote for whoever is to your right

var _game: Node
var _t := 0.0
var _show_i := 0
var _reveal_i := 0
var _reveal: Array = []
var _pick := 0
var _msg := ""
var _msg_t := 0.0
var _bodies := {}               # contestant id -> CartoonBody
var _labels := {}               # contestant id -> Label3D (votes)
var _spots := {}                # contestant id -> SpotLight3D
var _cam: Camera3D
var _cam_target := Vector3.ZERO
var _cam_pos := Vector3.ZERO
var _crown: Node3D
var _confetti: CPUParticles3D
var _layer: CanvasLayer
var _ui: Node2D
var _crowd: Node2D
var _dimmed: Array = []         # [light, old_energy]
var _hidden: Array = []         # nodes we hid for the show
var _old_cam: Camera3D
var _online := false
var _is_host := true


## Gathers contestants from the gym scene. Call before add_child.
## stage: where the lineup stands (centre), facing +Z into the room.
func setup(game: Node, day_v: int, stage: Transform3D, seed_v := 0) -> void:
	ensure_vote_actions()
	_game = game
	day = day_v
	transform = stage
	perks = game.get("swole")
	if perks == null:
		perks = SwolelordPerks.new()
		var sp = game.get("save_path")
		if sp is String and sp != "":
			perks.load_file(str(sp).get_basename() + "_swolelord.json")
	tally = perks.tally
	var net := game.get_node_or_null("/root/CoopNet")
	_online = net != null and net.is_online()
	_is_host = (not _online) or net.is_host()
	vote = PosedownVote.new(seed_v, day)
	theme = NightTheme.for_day(day)
	vote.theme_id = str(theme.get("id", ""))
	var player = game.get("player")
	var local_name := "You"
	var bus := game.get_node_or_null("/root/UiBus")
	if bus:
		local_name = str(bus.local_name)
	if _online:
		local_id = str(net.local_peer_id())
		var players: Dictionary = net.get_players()
		for peer in players:
			var info: Dictionary = players[peer]
			var stats: Dictionary = net.get_body_stats(peer)
			if str(peer) == local_id and player:
				stats = player.body.get_stats_dict()
			var tscore := float(stats.get("theme_scores", {}).get(str(day), 0.0))
			if str(peer) == local_id and game.get("night_theme"):
				tscore = game.night_theme.score_for(day)
			vote.add_contestant(str(peer), str(info.get("name", "Player %s" % peer)), true, stats,
				float(stats.get("oil", 0.0)), float(stats.get("pump", 0.0)), NightTheme.BONUS * tscore)
			vote.contestants[-1]["theme"] = tscore
	elif player:
		var bonus: float = MIRROR_GRADE_BONUS.get(str(game.get("mirror_grade_today")), 0.0)
		var tscore: float = game.night_theme.score_for(day) if game.get("night_theme") else 0.0
		bonus += NightTheme.BONUS * tscore
		vote.add_contestant(local_id, local_name, true, player.body.get_stats_dict(), player.body.oil, player.body.pump, bonus)
		var c: Dictionary = vote.contestants[-1]
		c["theme"] = tscore
		c["posing"] = int(game.get("mirror_score_today")) if game.get("mirror_score_today") != null else 0
		var t: Dictionary = perks.today
		c["card"] = {"sets": int(t.get("sets", 0)), "prs": int(t.get("prs", 0)), "kcal": int(t.get("kcal", 0.0)),
			"growth": perks.last_growth, "fails": int(t.get("fails", 0)), "ragdolls": int(t.get("ragdolls", 0))}
	_fill_rivals()
	var used := {}
	for c in vote.contestants:
		used[c["name"]] = true
	var n := 0
	for npc in game.get_tree().get_nodes_in_group("gym_npc"):
		var nm := str(npc.get("display_name"))
		if nm != "" and nm != "null" and not used.has(nm) and n < 3:
			vote.add_judge("npc_%d" % n, nm)
			used[nm] = true
			n += 1
	for j in GUEST_JUDGES:
		vote.add_judge("guest_" + j.to_lower().replace(" ", "_"), j)


func _fill_rivals() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = vote.seed_value
	var pool := RIVALS.duplicate()
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	# Day 1 they're scrawny like you; by about day 15 they're at full size.
	var growth := clampf(0.1 + day * 0.06, 0.1, 1.0)
	var theme_rng := RandomNumberGenerator.new()   # own RNG so the old rival rolls stay the same
	theme_rng.seed = vote.seed_value + 99
	var base: Dictionary = CartoonBodyStats.PRESETS["skinny"]
	while vote.contestants.size() < 4 and not pool.is_empty():
		var r: Dictionary = pool.pop_front()
		var target: Dictionary = CartoonBodyStats.PRESETS[r["preset"]].duplicate()
		target.merge(r.get("tweak", {}), true)
		var stats := {}
		for k in target:
			stats[k] = lerpf(float(base.get(k, 0.2)), float(target[k]), growth)
		var tscore := 1.0 if theme_rng.randf() < 0.4 else 0.0   # rivals hit the theme sometimes (guess)
		if r["id"] == "advice_guy":
			tscore = 0.0   # too busy giving advice
		vote.add_contestant(r["id"], r["name"], false, stats, float(r["oil"]), rng.randf_range(0.2, 0.7), NightTheme.BONUS * tscore)
		var c: Dictionary = vote.contestants[-1]
		c["theme"] = tscore
		c["posing"] = rng.randi_range(2000, 9000)
		c["card"] = {"sets": rng.randi_range(2, 9), "prs": rng.randi_range(0, 2), "kcal": rng.randi_range(18, 42) * 100,
			"growth": rng.randf_range(0.2, 1.6), "fails": rng.randi_range(0, 3), "ragdolls": rng.randi_range(0, 2)}
		if r["id"] == "advice_guy":
			c["card"]["sets"] = 0   # he was busy giving advice


func _ready() -> void:
	_build_stage()
	_build_ui()
	_take_over_scene()
	if _online:
		_bind_net()
	_set_state("intro")


# ------------------------------------------------------------------ flow

func _process(delta: float) -> void:
	step(delta)


## Advances the show. Split from _process so tests can drive it.
func step(delta: float) -> void:
	_t += delta
	_msg_t -= delta
	match state:
		"intro":
			if _t > INTRO_SEC:
				_set_state("showcase")
		"showcase":
			if _t > SHOWCASE_SEC:
				_show_i += 1
				if _show_i >= vote.contestants.size():
					_set_state("vote")
				else:
					_spotlight(vote.contestants[_show_i]["id"])
		"vote":
			if auto_play and not vote.has_voted(local_id):
				_pick = (_index_of(local_id) + 1) % vote.contestants.size()
				_confirm_pick()
			var humans_done := vote.human_voter_ids().all(func(id): return vote.has_voted(id))
			if _is_host and (_t > VOTE_SEC or humans_done):
				vote.cast_ai_votes(true)
				if _online:
					_game.get_node("/root/CoopNet").broadcast_event(&"posedown_reveal", vote.to_dict())
				_set_state("reveal")
		"reveal":
			if _t > REVEAL_SEC:
				_t = 0.0
				_reveal_i += 1
				if _reveal_i >= _reveal.size():
					_set_state("crown")
				else:
					_show_vote(_reveal[_reveal_i])
		"crown":
			if _t > CROWN_SEC:
				_set_state("results")
		"results":
			if auto_play and _t > 0.5:
				close()
	_animate(delta)
	_ui.queue_redraw()


func _set_state(s: String) -> void:
	state = s
	_t = 0.0
	match s:
		"intro":
			_cam_pos = Vector3(0, 2.2, 6.0)
			_cam_target = Vector3(0, 1.1, 0)
			_audio(&"crowd_cheer")
			for c in vote.contestants:
				_pose(c["id"], POSES[randi() % POSES.size()])
		"showcase":
			_show_i = 0
			_spotlight(vote.contestants[0]["id"])
		"vote":
			_spotlight("")
			_cam_pos = Vector3(0, 1.9, 5.2)
			_cam_target = Vector3(0, 1.1, 0)
			_pick = (_index_of(local_id) + 1) % vote.contestants.size()
			for c in vote.contestants:
				_pose(c["id"], "relaxed")
		"reveal":
			_reveal = vote.reveal_order()
			_reveal_i = 0
			for id in _labels:
				_labels[id].text = "0"
				_labels[id].visible = true
			if not _reveal.is_empty():
				_show_vote(_reveal[0])
		"crown":
			standings = vote.standings()
			_crown_winner(standings[0])
		"results":
			_spotlight(standings[0]["id"])


## Vote inputs are named actions so the FlatBurrito Custom Keybinds can rebind them.
## The Keybinds autoload makes them at startup; this only fills in defaults if it is missing.
const VOTE_DEFAULTS := {
	"vote_prev": [KEY_A, KEY_LEFT, JOY_BUTTON_DPAD_LEFT],
	"vote_next": [KEY_D, KEY_RIGHT, JOY_BUTTON_DPAD_RIGHT],
	"vote_confirm": [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E, JOY_BUTTON_A],
	"vote_back": [KEY_ESCAPE, JOY_BUTTON_B],
	"vote_skip": [KEY_ENTER, KEY_KP_ENTER, JOY_BUTTON_START],
	"vote_pick_1": [KEY_1], "vote_pick_2": [KEY_2], "vote_pick_3": [KEY_3], "vote_pick_4": [KEY_4],
}


static func ensure_vote_actions() -> void:
	for a in VOTE_DEFAULTS:
		if InputMap.has_action(a):
			continue
		InputMap.add_action(a)
		for code in VOTE_DEFAULTS[a]:
			var ev: InputEvent
			if code < 64:  # joypad button ids are small, key codes are not
				ev = InputEventJoypadButton.new()
				ev.button_index = code
			else:
				ev = InputEventKey.new()
				ev.physical_keycode = code
			InputMap.action_add_event(a, ev)


var _last_stick := 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	var step := 0
	if event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_X:
		# Left-stick flick picks too (one step per flick).
		if absf(event.axis_value) > 0.6 and absf(_last_stick) <= 0.6:
			step = 1 if event.axis_value > 0.0 else -1
		_last_stick = event.axis_value
	elif Keybinds.pressed(event, "vote_prev"):
		step = -1
	elif Keybinds.pressed(event, "vote_next"):
		step = 1
	var pick := -1
	for i in 4:
		if Keybinds.pressed(event, "vote_pick_%d" % (i + 1)):
			pick = i
	var confirm := Keybinds.pressed(event, "vote_confirm")
	var back := Keybinds.pressed(event, "vote_back")
	var skip := Keybinds.pressed(event, "vote_skip")
	if step == 0 and pick == -1 and not confirm and not back and not skip:
		return
	get_viewport().set_input_as_handled()
	match state:
		"vote":
			if vote.has_voted(local_id):
				return
			if step != 0:
				_pick = posmod(_pick + step, vote.contestants.size())
				_audio(&"ui_click")
			elif pick != -1 and pick < vote.contestants.size():
				_pick = pick
				_confirm_pick()
			elif confirm:
				_confirm_pick()
		"results":
			if confirm or back:
				close()
		_:
			if skip:
				_skip()


## Current bind name for an action ("ENTER", or "A" on a pad).
func _key(action: String, fallback: String) -> String:
	var kb := get_node_or_null("/root/Keybinds")
	if kb and kb.has_method("label"):
		return str(kb.label(action))
	return fallback


func _skip() -> void:
	match state:
		"intro", "showcase":
			_set_state("vote")
		"reveal":
			for r in _reveal.slice(_reveal_i + 1):
				_count_vote(r)
			_set_state("crown")
		"crown":
			_set_state("results")


## Vote for the highlighted contestant (refused if it's you).
func _confirm_pick() -> void:
	var target: String = vote.contestants[_pick]["id"]
	if _online and not _is_host:
		if target == local_id:
			vote.self_vote_attempts[local_id] = 1
			_say(PosedownVote.NO_SELF_VOTE)
			return
		_game.get_node("/root/CoopNet").request_action(&"posedown_vote", {"target": target})
		vote.votes[local_id] = {"target": target, "reason": ""}   # local echo; host has the real one
		_say("Vote sent. Waiting for the others...")
		return
	var r := vote.cast(local_id, target, "My vote. Look at him.")
	if r["ok"]:
		_say("You voted for %s." % vote.contestants[_pick]["name"])
		_audio(&"rep_complete")
	else:
		_say(r["reason"])
		_audio(&"cough")
		_pose(local_id, "double_biceps")   # caught flexing at yourself


func close() -> void:
	if not is_inside_tree():
		return
	if standings.is_empty():
		vote.cast_ai_votes(true)
		standings = vote.standings()
		_award(standings[0])
	_restore_scene()
	finished.emit(standings)
	queue_free()


# ------------------------------------------------------------------ results

func _show_vote(r: Dictionary) -> void:
	_count_vote(r)
	_say("%s votes %s: \"%s\"" % [r["voter_name"], r["target_name"], r["reason"]])
	_pose(r["target"], POSES[randi() % POSES.size()])
	_audio(&"pose_flex")
	if _crowd:
		_crowd.react("cheer" if randf() < 0.6 else "laugh")


func _count_vote(r: Dictionary) -> void:
	var l: Label3D = _labels.get(r["target"])
	if l:
		l.text = str(int(l.text) + 1)


func _crown_winner(w: Dictionary) -> void:
	_award(w)
	for id in _labels:
		_labels[id].visible = false
	_spotlight(w["id"])
	_pose(w["id"], "victory")
	for c in vote.contestants:
		if c["id"] != w["id"]:
			_pose(c["id"], "relaxed")
			var b: Node3D = _bodies[c["id"]]
			b.kick_jiggle(Vector3(0, -1.5, 0.2))
	var head := _head_pos(w["id"])
	_crown.visible = true
	_crown.position = head + Vector3(0, 2.0, 0)
	var tw := create_tween()
	tw.tween_property(_crown, "position", head + Vector3(0, 0.12, 0), 0.7).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_confetti.position = head + Vector3(0, 2.5, 0)
	_confetti.restart()
	_confetti.emitting = true
	var x := _slot_x(_index_of(w["id"]))
	_cam_pos = Vector3(x * 0.6, 1.7, 3.0)
	_cam_target = Vector3(x, 1.3, 0)
	_audio(&"personal_record")
	_audio(&"crowd_cheer")
	if _crowd:
		_crowd.react("roar")
		_crowd.hype = 100.0


## Prize, crown, tally, side awards and HUD lines (once).
func _award(w: Dictionary) -> void:
	if prize_paid > 0 or w.is_empty():
		return
	if standings.is_empty():
		standings = vote.standings()
	prize_paid = SwolelordPerks.PRIZE * (SwoleRank.BIG_SHOW_PRIZE_MULT if SwoleRank.is_big_show(day) else 1)
	_side_awards()
	night = perks.record_night(day, standings, local_id)
	tally = perks.tally
	var nm: String = w["name"]
	var shop := get_node_or_null("/root/Shop")
	var pid = _game.get("PID") if _game else null
	if w["id"] == local_id and shop and pid != null and shop.has_player(str(pid)):
		shop.earn(str(pid), prize_paid, "swolelord prize")
	var bus := get_node_or_null("/root/UiBus")
	if bus:
		bus.feed_message.emit("%s is the SWOLELORD of day %d! (%d all-time)" % [nm, day, tally[nm]], Color("ffd166"))
		for aw in side_awards:
			bus.feed_message.emit("%s: %s" % [aw["title"], aw["name"]], Color("9ad7ff"))
		if w["id"] == local_id:
			bus.report_pr(nm, "SWOLELORD OF DAY %d" % day, float(w["votes"]), "VOTES")
		if night.get("hungry", false):
			bus.feed_message.emit("Fewest votes. You wake up HUNGRY: +15% gains from training tomorrow.", Color("ff8a1f"))
		if not night.get("weekly", {}).is_empty():
			bus.feed_message.emit("WEEK %d: %s goes on the Wall of Swole!" % [night["weekly"]["week"], night["weekly"]["name"]], Color("ffd166"))


## Judged by the panel from the day's stat cards (players vote only on the crown,
## to keep the night short).
func _side_awards() -> void:
	side_awards.clear()
	var best_grow: Dictionary = {}
	var worst: Dictionary = {}
	var worst_n := 0
	for c in vote.contestants:
		var card: Dictionary = c.get("card", {})
		if best_grow.is_empty() or float(card.get("growth", 0.0)) > float(best_grow.get("card", {}).get("growth", 0.0)):
			best_grow = c
		var n := int(card.get("fails", 0)) + 2 * int(card.get("ragdolls", 0))
		if n > worst_n:
			worst_n = n
			worst = c
	if not best_grow.is_empty() and float(best_grow.get("card", {}).get("growth", 0.0)) > 0.0:
		side_awards.append({"title": "Most Improved", "name": best_grow["name"], "id": best_grow["id"],
			"why": "+%.1f%% muscle overnight" % float(best_grow.get("card", {})["growth"])})
	if not worst.is_empty():
		var why := "%d failed reps, %d faceplants" % [int(worst.get("card", {}).get("fails", 0)), int(worst.get("card", {}).get("ragdolls", 0))]
		side_awards.append({"title": "Biggest Disaster of the Day", "name": worst["name"], "id": worst["id"], "why": why})
	for aw in side_awards:
		for r in standings:
			if r["id"] == aw["id"]:
				r["titles"].append(aw["title"])


# ------------------------------------------------------------------ stage

func _slot_x(i: int) -> float:
	return (i - (vote.contestants.size() - 1) * 0.5) * STAGE_SPACING


func _index_of(id: String) -> int:
	for i in vote.contestants.size():
		if vote.contestants[i]["id"] == id:
			return i
	return 0


func _build_stage() -> void:
	var humans := 0
	for i in vote.contestants.size():
		var c: Dictionary = vote.contestants[i]
		var b := CartoonBody.new()
		b.name = "Contestant_%s" % c["id"]
		add_child(b)
		b.position = Vector3(_slot_x(i), 0, 0)
		b.apply_stats_dict(c["stats"], true)
		b.oil = c["oil"]
		b.pump = c["pump"]
		if c["is_human"]:
			if c["id"] == local_id and _game and _game.get("player"):
				var pb: CartoonBody = _game.player.body
				b.set_colors(pb.skin_color, pb.shorts_color)
			else:
				b.set_colors(b.skin_color, HUMAN_SHORTS[humans % HUMAN_SHORTS.size()])
			humans += 1
		else:
			for r in RIVALS:
				if r["id"] == c["id"]:
					b.set_colors(r["skin"], r["shorts"])
		_bodies[c["id"]] = b
		var name_l := _label(c["name"] + (" (YOU)" if c["id"] == local_id and c["name"] != "You" else ""), 40, Color.WHITE)
		name_l.position = Vector3(_slot_x(i), 0.15, 0.5)
		add_child(name_l)
		var crowns := int(tally.get(c["name"], 0))
		if crowns > 0:
			var cl := _label("%d x SWOLELORD" % crowns, 26, Color("ffd166"))
			cl.position = Vector3(_slot_x(i), -0.05, 0.5)
			add_child(cl)
		var vl := _label("0", 96, Color("ffd166"))
		vl.position = Vector3(_slot_x(i), 2.45, 0)
		vl.visible = false
		add_child(vl)
		_labels[c["id"]] = vl
		var s := SpotLight3D.new()
		s.position = Vector3(_slot_x(i), 3.2, 1.6)
		s.spot_angle = 22.0
		s.spot_range = 6.0
		s.light_energy = 2.0
		s.light_color = Color(1.0, 0.95, 0.8)
		add_child(s)
		s.look_at(to_global(Vector3(_slot_x(i), 1.0, 0)), Vector3.UP)
		_spots[c["id"]] = s
	_crown = make_crown()
	_crown.visible = false
	add_child(_crown)
	_confetti = _make_confetti()
	add_child(_confetti)
	_cam = Camera3D.new()
	_cam.fov = 50
	add_child(_cam)
	_cam_pos = Vector3(0, 2.2, 6.0)
	_cam_target = Vector3(0, 1.1, 0)
	_cam.position = _cam_pos
	_cam.look_at(to_global(_cam_target), Vector3.UP)


func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 7
	add_child(_layer)
	var CrowdScript = load("res://modules/mirror-posing/posing/crowd.gd")
	if CrowdScript:
		_crowd = CrowdScript.new()
		_crowd.width = 1700
		_crowd.count = 22
		_crowd.position = Vector2(110, 1075)
		_crowd.hype = 60.0
		_layer.add_child(_crowd)
	_ui = Node2D.new()
	_ui.draw.connect(_draw_ui)
	_layer.add_child(_ui)


## Dim the gym, hide the walking player and anyone standing on the stage, take the camera.
func _take_over_scene() -> void:
	if _game == null:
		_cam.current = true
		return
	for l in _game.find_children("*", "Light3D", true, false):
		if not is_ancestor_of(l):
			_dimmed.append([l, l.light_energy])
			l.light_energy *= 0.3
	var player = _game.get("player")
	if player:
		_old_cam = player.get("camera")
		player.set("input_locked", true)
		if player.visible:
			player.visible = false
			_hidden.append(player)
	# The regulars watch from the 2D crowd (their rival versions are on stage).
	for npc in get_tree().get_nodes_in_group("gym_npc"):
		if npc is Node3D and npc.visible:
			npc.visible = false
			_hidden.append(npc)
	var hud = _game.get("hud")
	if hud and hud.visible:
		hud.visible = false
		_hidden.append(hud)
	var audio := get_node_or_null("/root/Audio")
	if audio:
		audio.set_music_intensity(1.0, 2.0)
	_cam.current = true


func _restore_scene() -> void:
	for pair in _dimmed:
		if is_instance_valid(pair[0]):
			pair[0].light_energy = pair[1]
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = true
	var player = _game.get("player") if _game else null
	if player:
		player.set("input_locked", false)
	if _old_cam and is_instance_valid(_old_cam):
		_old_cam.current = true
	var audio := get_node_or_null("/root/Audio")
	if audio:
		audio.set_music_intensity(0.0, 2.0)


func _spotlight(id: String) -> void:
	for k in _spots:
		_spots[k].light_energy = 6.0 if k == id else (2.0 if id == "" else 0.4)
	if id != "":
		var x := _slot_x(_index_of(id))
		_cam_pos = Vector3(x * 0.7, 1.6, 3.4)
		_cam_target = Vector3(x, 1.2, 0)
		if state == "showcase":
			_pose(id, POSES[_index_of(id) % POSES.size()])
			_audio(&"pose_flex")
			if _crowd:
				_crowd.react("cheer")


func _pose(id: String, pose: String) -> void:
	var b: CartoonBody = _bodies.get(id)
	if b:
		b.play_pose(pose)


func _head_pos(id: String) -> Vector3:
	var b: CartoonBody = _bodies.get(id)
	if b == null:
		return Vector3(0, 1.9, 0)
	var head = b.get("_head")
	if head is Node3D and head.is_inside_tree():
		return to_local(head.global_position) + Vector3(0, 0.18, 0)
	return b.position + Vector3(0, 1.9, 0)


func _animate(delta: float) -> void:
	var k := minf(1.0, delta * 2.5)
	_cam.position = _cam.position.lerp(_cam_pos + Vector3(sin(_t * 0.5) * 0.15, 0, 0), k)
	var look := to_global(_cam_target)
	if _cam.global_position.distance_to(look) > 0.1:
		_cam.look_at(look, Vector3.UP)
	if _crown.visible:
		_crown.rotate_y(delta * 1.2)
		if state == "results" and not standings.is_empty():
			_crown.position = _head_pos(standings[0]["id"]) + Vector3(0, 0.12, 0)
	# Everyone keeps hitting poses while the votes come in.
	if state in ["intro", "reveal"] and Engine.get_process_frames() % 50 == 0:
		var c: Dictionary = vote.contestants[randi() % vote.contestants.size()]
		_pose(c["id"], POSES[randi() % POSES.size()])
	if _crowd and state != "crown" and state != "results":
		_crowd.hype = lerpf(_crowd.hype, 55.0, delta)


func _label(text: String, size: int, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = 14
	l.modulate = col
	l.pixel_size = 0.004
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	return l


static func make_crown() -> Node3D:
	var root := Node3D.new()
	root.name = "SwolelordCrown"
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("ffc93c")
	gold.metallic = 0.9
	gold.roughness = 0.25
	gold.emission_enabled = true
	gold.emission = Color("ffb000")
	gold.emission_energy_multiplier = 0.6
	var band := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.17
	cm.bottom_radius = 0.15
	cm.height = 0.12
	cm.material = gold
	band.mesh = cm
	root.add_child(band)
	var gem_mat := StandardMaterial3D.new()
	gem_mat.albedo_color = Color("e63946")
	gem_mat.emission_enabled = true
	gem_mat.emission = Color("e63946")
	for i in 5:
		var a := TAU * i / 5.0
		var spike := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.0
		sm.bottom_radius = 0.045
		sm.height = 0.14
		sm.material = gold
		spike.mesh = sm
		spike.position = Vector3(cos(a) * 0.15, 0.13, sin(a) * 0.15)
		root.add_child(spike)
		var gem := MeshInstance3D.new()
		var gm := SphereMesh.new()
		gm.radius = 0.025
		gm.height = 0.05
		gm.material = gem_mat
		gem.mesh = gm
		gem.position = Vector3(cos(a) * 0.165, 0.0, sin(a) * 0.165)
		root.add_child(gem)
	return root


func _make_confetti() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = 220
	p.lifetime = 3.5
	p.explosiveness = 0.85
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.03)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	p.mesh = q
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(2.5, 0.1, 1.0)
	p.direction = Vector3(0, -1, 0)
	p.spread = 30.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 2.0
	p.gravity = Vector3(0, -1.5, 0)
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	g.colors = PackedColorArray([Color("ff5d73"), Color("ffd166"), Color("3ecf8e"), Color("4da3ff"), Color("c77dff")])
	p.color_initial_ramp = g
	return p


# ------------------------------------------------------------------ UI

func _audio(event: StringName) -> void:
	var a := get_node_or_null("/root/Audio")
	if a:
		a.play(event)


func _say(text: String) -> void:
	_msg = text
	_msg_t = 3.0


func _draw_ui() -> void:
	var o := _ui
	var f := ThemeDB.fallback_font
	var title := ("%s POSEDOWN" % theme["title"]) if theme.has("title") else "THE NIGHTLY POSEDOWN"
	if SwoleRank.is_big_show(day):
		title = "THE BIG SHOW: " + title
	var sub := "Day %d: %s. Who is the SWOLELORD?" % [day, theme.get("title", "")]
	match state:
		"vote":
			sub = "VOTE! Who looks the most jacked?  [%s/%s] pick  [%s] vote   %ds" % [_key("vote_prev", "Left"), _key("vote_next", "Right"), _key("vote_confirm", "Enter"), int(ceil(maxf(0.0, VOTE_SEC - _t)))]
			if vote.has_voted(local_id):
				sub = "Vote locked in. The judges are deliberating..."
		"reveal":
			sub = "The votes are in..."
		"crown", "results":
			title = "ALL HAIL THE SWOLELORD"
			sub = "%s, Swolelord of day %d" % [standings[0]["name"], day] if not standings.is_empty() else ""
	_text(o, f, Vector2(960, 90), title, 64, Color("ffd166"), true)
	_text(o, f, Vector2(960, 140), sub, 28, Color.WHITE, true)
	if state == "vote" and not vote.has_voted(local_id):
		var pos := _unproject(_slot_x(_pick), 2.35)
		_text(o, f, pos, "v  VOTE  v", 34, Color("7cff4f"), true)
		var me: bool = vote.contestants[_pick]["id"] == local_id
		_text(o, f, pos + Vector2(0, 40), "(that's you)" if me else vote.contestants[_pick]["name"], 24, Color.WHITE, true)
	if state == "showcase" and _show_i < vote.contestants.size():
		var c: Dictionary = vote.contestants[_show_i]
		_text(o, f, Vector2(960, 900), "Introducing... %s!" % c["name"], 44, Color.WHITE, true)
	if state in ["showcase", "vote"]:
		for i in vote.contestants.size():
			_draw_card(o, f, vote.contestants[i], _unproject(_slot_x(i), -0.25))
	if _msg_t > 0.0:
		var col := Color(1, 1, 1, clampf(_msg_t, 0.0, 1.0))
		_text(o, f, Vector2(960, 960), _msg, 30, col, true)
	if state == "results":
		o.draw_rect(Rect2(1380, 220, 500, 120 + 52 * standings.size()), Color(0, 0, 0, 0.78))
		_text(o, f, Vector2(1400, 270), "TONIGHT", 30, Color("ffd166"))
		var y := 320.0
		for i in standings.size():
			var r: Dictionary = standings[i]
			var line := "%d. %s  %d vote%s" % [i + 1, r["name"], r["votes"], "" if r["votes"] == 1 else "s"]
			_text(o, f, Vector2(1400, y), line, 26, Color("ffd166") if i == 0 else Color.WHITE)
			if not r["titles"].is_empty():
				_text(o, f, Vector2(1430, y + 22), ", ".join(r["titles"]), 18, Color(1, 1, 1, 0.7))
			y += 52.0
		_text(o, f, Vector2(1400, y + 20), "All-time crowns: " + _tally_line(), 20, Color(1, 1, 1, 0.85))
		var sy := y + 60.0
		for aw in side_awards:
			_text(o, f, Vector2(1400, sy), "%s: %s" % [aw["title"], aw["name"]], 22, Color("9ad7ff"))
			_text(o, f, Vector2(1420, sy + 24), aw["why"], 18, Color(1, 1, 1, 0.7))
			sy += 56.0
		if night.get("hungry", false):
			_text(o, f, Vector2(1400, sy + 10), "Underdog: you wake up HUNGRY (+15% gains)", 20, Color("ff8a1f"))
		if prize_paid > 0 and standings[0]["id"] == local_id:
			_text(o, f, Vector2(960, 900), "+$%d prize. Wear the crown all day tomorrow (+10%% posing)." % prize_paid, 32, Color("7cff4f"), true)
		elif standings[0]["id"] != local_id:
			_text(o, f, Vector2(960, 900), "Not tonight. Eat, sleep, lift, come back bigger.", 30, Color.WHITE, true)
		_text(o, f, Vector2(960, 1010), "[%s] start the new day" % _key("vote_confirm", "Enter"), 26, Color(1, 1, 1, 0.7), true)


func _draw_card(o: CanvasItem, f: Font, c: Dictionary, at: Vector2) -> void:
	var card: Dictionary = c.get("card", {})
	if card.is_empty():
		return
	var star := float(c.get("theme", 0.0)) >= 1.0
	var r := Rect2(at + Vector2(-125, 10), Vector2(250, 137 if star else 112))
	o.draw_rect(r, Color(0, 0, 0, 0.7))
	o.draw_rect(r, Color("ffd166"), false, 2.0)
	var lines := [
		"PRs %d   Sets %d" % [int(card.get("prs", 0)), int(card.get("sets", 0))],
		"%s kcal eaten" % _thousands(int(card.get("kcal", 0))),
		"+%.1f%% muscle overnight" % float(card.get("growth", 0.0)),
		"Jacked-o-meter %d" % int(round(vote.jacked(c) * 100.0)),
	]
	if star:
		lines.append("* %s DONE *" % str(theme.get("title", "THEME")))
	for i in lines.size():
		o.draw_string(f, r.position + Vector2(12, 26 + i * 25), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 19,
			Color("ffd166") if i >= 3 else Color.WHITE)


static func _thousands(n: int) -> String:
	var s := str(n)
	return s.substr(0, s.length() - 3) + "," + s.substr(s.length() - 3) if s.length() > 3 else s


func _tally_line() -> String:
	var parts := []
	var names := tally.keys()
	names.sort_custom(func(a, b): return int(tally[a]) > int(tally[b]))
	for n in names.slice(0, 4):
		parts.append("%s %d" % [n, tally[n]])
	return ", ".join(parts)


func _unproject(x: float, y: float) -> Vector2:
	var world := to_global(Vector3(x, y, 0))
	if _cam.is_position_behind(world):
		return Vector2(960, 300)
	var p := _cam.unproject_position(world)
	# The UI is drawn in 1920x1080 canvas units; the viewport may be another size.
	var vs := get_viewport().get_visible_rect().size
	return p * Vector2(1920.0 / maxf(1.0, vs.x), 1080.0 / maxf(1.0, vs.y))


static func _text(o: CanvasItem, font: Font, pos: Vector2, text: String, size: int, col: Color, centered := false) -> void:
	var p := pos
	var w := -1.0
	var align := HORIZONTAL_ALIGNMENT_LEFT
	if centered:
		p = pos - Vector2(700, 0)
		w = 1400.0
		align = HORIZONTAL_ALIGNMENT_CENTER
	o.draw_string_outline(font, p, text, align, w, size, 8, Color(0, 0, 0, col.a))
	o.draw_string(font, p, text, align, w, size, col)


# ------------------------------------------------------------------ co-op (untested online)

func _bind_net() -> void:
	var net := get_node("/root/CoopNet")
	if _is_host:
		net.broadcast_event(&"posedown_start", vote.to_dict())
		net.action_requested.connect(_on_net_action)
	net.game_event.connect(_on_net_event)


func _on_net_action(peer_id: int, action: StringName, data: Dictionary) -> void:
	# Friends' screens run a little ahead or behind, so take votes until the reveal.
	if action != &"posedown_vote" or not (state in ["intro", "showcase", "vote"]):
		return
	var r := vote.cast(str(peer_id), str(data.get("target", "")))
	if r["ok"]:
		get_node("/root/CoopNet").broadcast_event(&"posedown_voted", {"voter": str(peer_id)})


func _on_net_event(event: StringName, data: Dictionary) -> void:
	if _is_host:
		return
	match event:
		&"posedown_start":
			var keep_local := local_id
			vote = PosedownVote.from_dict(data)
			local_id = keep_local
		&"posedown_reveal":
			vote = PosedownVote.from_dict(data)
			_set_state("reveal")


# ------------------------------------------------------------------ crown and Wall of Swole in the gym

## The Swolelord wears the crown all next day: on the player's head, or on the
## gym regular who won. Removes yesterday's crown first.
static func place_crown(game: Node, p: SwolelordPerks) -> void:
	for old in game.get_tree().get_nodes_in_group("swolelord_crown"):
		old.remove_from_group("swolelord_crown")
		old.queue_free()
	if p.crown_holder == "":
		return
	var host: Node3D = null
	var offset := Vector3(0, 0.12, 0)
	if p.crown_is_local and game.get("player"):
		var head = game.player.body.get("_head")
		host = head if head is Node3D else game.player.body
		if host == game.player.body:
			offset = Vector3(0, 1.95, 0)
	else:
		for npc in game.get_tree().get_nodes_in_group("gym_npc"):
			if str(npc.get("display_name")) == p.crown_holder:
				host = npc
				offset = Vector3(0, 1.95, 0)
	if host == null:
		return
	var crown := make_crown()
	crown.add_to_group("swolelord_crown")
	crown.scale = Vector3.ONE * (1.0 if host is CharacterBody3D else 0.9)
	host.add_child(crown)
	crown.position = offset


## Plaques for each week's top Swolelord, on the back wall right of the mirror.
static func build_wall(game: Node, p: SwolelordPerks, at := Transform3D(Basis.IDENTITY, Vector3(3.75, 0, -11.85))) -> Node3D:
	var old := game.get_node_or_null("WallOfSwole")
	if old:
		old.free()
	var root := Node3D.new()
	root.name = "WallOfSwole"
	game.add_child(root)
	root.global_transform = at
	var head := Label3D.new()
	head.text = "WALL OF SWOLE"
	head.font_size = 64
	head.outline_size = 16
	head.modulate = Color("ffd166")
	head.pixel_size = 0.004
	head.position = Vector3(0, 2.75, 0.02)
	root.add_child(head)
	var entries: Array = p.wall.slice(maxi(0, p.wall.size() - 6))
	if entries.is_empty():
		entries = [{"week": 0, "name": "Your face here", "crowns": 0}]
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("c9962b")
	gold.metallic = 0.7
	gold.roughness = 0.35
	for i in entries.size():
		var e: Dictionary = entries[i]
		var pos := Vector3((i % 2) * 1.0 - 0.5, 2.3 - int(i / 2) * 0.55, 0.0)
		var frame := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 0.45, 0.04)
		bm.material = gold
		frame.mesh = bm
		frame.position = pos
		root.add_child(frame)
		var l := Label3D.new()
		l.text = ("WEEK %d\n%s" % [int(e["week"]), e["name"]]) if int(e["week"]) > 0 else "WEEK 1\nYour face here"
		l.font_size = 40
		l.outline_size = 10
		l.pixel_size = 0.0035
		l.position = pos + Vector3(0, 0, 0.03)
		root.add_child(l)
	return root
