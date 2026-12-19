extends Node3D
## The playable gym: wires the modules together for one local player.
##   gym-level   -> the garage, stations, spawn points, fridge, mirror
##   body-morph  -> the player's cartoon body (grows from the sim)
##   sim-core    -> sets, reps minigame, food, sleep, PRs
##   ui-hud      -> HUD (stats, clock, PR flash, feed, "done for today")
## Co-op, shop, NPCs, chaos and posing get wired in next.

const LevelScene := preload("res://modules/gym-level/main.tscn")
const HudScene := preload("res://modules/ui-hud/ui/hud/hud.tscn")
var save_path := "user://save_local.json"
var shop_save_path := "user://shop_local.json"
const PID := "local"
var shop_ui: Control
var _shop_layer: CanvasLayer
var _last_hour := -1.0
var mirror: MirrorRoutine        # mirror posing routine while it runs
const MIRROR_PAY := {"S": 80, "A": 50, "B": 30, "C": 15, "D": 5}
## Nightly Swolelord vote (game/posedown.gd) after every day flip.
var posedown_enabled := true
## The NPC regulars (npcs module). Off by default: Jacob wants an empty gym. F4 brings them in.
var npcs_enabled := false
var posedown: Posedown
## Headless runs (robot playtest) settle the vote at once instead of playing the show.
var posedown_instant_headless := true
var _posedown_day := 0
var mirror_grade_today := ""    # best mirror grade today, gives a small posedown bonus
var mirror_score_today := 0     # best mirror score today, breaks posedown ties
## Crown tally, Hungry buff, stat-card counters, Wall of Swole (game/swolelord_perks.gd).
var swole := SwolelordPerks.new()

## Gym-level station id -> sim lift id + body animation.
const STATIONS := {
	"squat": {"lift": "squat", "anim": "squat"},
	"bench": {"lift": "bench", "anim": "bench"},
	"deadlift": {"lift": "deadlift", "anim": "deadlift"},
	"dumbbell": {"lift": "curl", "anim": "curl"},
	"pullup": {"lift": "row", "anim": "pullup"},
}
const USE_RANGE := 1.6
## What's in the fridge: the daily loop picks (game/daily_loop.gd). Up/Down picks.
const FRIDGE := DailyLoop.FRIDGE
var _fridge_pick := 0

var level: Node3D
var player: GymPlayer
var sim: GymSim
var hud: Control
var meter: RepMeter
var tutorial: GymTutorial
## Guided tutorial picked from the title menu (game/tutorial_mode.gd); locks steps in order.
var guide: GymTutorialMode
var mg: GSRepMinigame = TapLift.new()   # controller-style rep (game/lifting/tap_lift.gd)
var day_flow := GSDayFlow.new()
var life: DayLife                # random daily events, weekly goals, plate clubs (modules/day-events)
var mates: SwoleMates            # AI swole mates (game/swole_mates/)

var _target: Dictionary = {}     # what the player can interact with right now
var _weights := {}               # lift id -> chosen weight (kg)
var _set_lift := ""
var _set_anim := ""
var _next_rep_in := -1.0
var _rep_ready := false          # between reps: waiting for A (another rep) or B (done)
var _howto: HowToCard            # "how to lift" card before the first sets (game/lifting/how_to_card.gd)
var last_set: Dictionary = {}
var _ragdoll_after_fail := false
var _last_bark_ms := -100000
## Today's LIFT / EAT / POSE goals; each one pays cash (game/daily_loop.gd).
var loop: DailyLoop
var _goals: Array = DailyLoop.fresh_goals()
## Tonight's posedown theme and its goal (game/night_theme.gd).
var night_theme: NightTheme
## Your rank right now (index into SwoleRank.RANKS), for rank-up messages.
var _rank_i := -1


func _ready() -> void:
	level = LevelScene.instantiate()
	level.preview_mode = false
	add_child(level)
	level.set_upgrade_slots_visible(false)
	_spawn_art_props()
	if npcs_enabled:
		_spawn_npcs()

	sim = GymSim.new()
	if FileAccess.file_exists(save_path):
		sim.load_from_file(save_path)
		if sim.done_for_day:
			# Quit while in bed: nothing would ever flip the day (N only toggles). Sleep now.
			sim.end_day()
	else:
		Looks.apply_start_build(sim)   # creator pick: skinny noodle or dad bod
	sim.body_changed.connect(_on_body_changed)
	loop = DailyLoop.new(save_path.get_basename() + "_loop.json")
	if FileAccess.file_exists(save_path):
		loop.load_for(sim.day)
	else:
		loop.reset(sim.day)   # new game: no leftover goals from an old save
	_goals = loop.goals
	night_theme = NightTheme.new(save_path.get_basename() + "_theme.json")
	if FileAccess.file_exists(save_path):
		night_theme.load_for(sim.day)
	else:
		night_theme.reset(sim.day)
	_setup_shop()
	sim.personal_record.connect(_on_pr)
	UiBus.ui_sound.connect(func(kind): if kind in ["click", "hover", "back"]: Audio.play(&"ui_click"))
	sim.comedy_event.connect(func(_id, text): UiBus.feed_message.emit(text, Color("ffd23f")))
	mg.rep_finished.connect(_on_rep_finished)
	# Offline day flip: one player here; coop-net replaces this with GSDayFlow.bind_coop_net.
	day_flow.add_player("local", sim)
	day_flow.day_flipped.connect(_on_day_flipped)
	sim.done_for_day_changed.connect(_on_done_changed)

	player = GymPlayer.new()
	player.name = "Player"
	add_child(player)
	swole.load_file(save_path.get_basename() + "_swolelord.json")
	Posedown.build_wall(self, swole)
	Posedown.place_crown.call_deferred(self, swole)
	player.ragdolled.connect(func(_r): swole.today["ragdolls"] = int(swole.today["ragdolls"]) + 1)
	var spawns: Array = level.get_player_spawns()
	if spawns.size() > 0:
		var s: Node3D = spawns[0]
		player.global_position = s.global_position + Vector3(0, 0.1, 0)
		player.set_camera_yaw(s.global_rotation.y + PI)
	_on_body_changed(sim.get_body_snapshot(), true)
	_setup_swole_mates()

	var ui := CanvasLayer.new()
	add_child(ui)
	hud = HudScene.instantiate()
	ui.add_child(hud)
	hud.set_chaos_visible(DailyLoop.SHOW_CHAOS_SLIDER)
	meter = RepMeter.new()
	meter.game = mg
	meter.player = player
	ui.add_child(meter)
	tutorial = GymTutorial.new()
	ui.add_child(tutorial)
	if sim.day == 1:
		tutorial.begin()
	guide = GymTutorialMode.new(self)
	add_child(guide)

	UiBus.day_done_requested.connect(_on_day_done)
	# Chaos: HUD slider <-> Chaos autoload, gag lines -> feed.
	UiBus.chaos_requested.connect(func(v): Chaos.level = v)
	Chaos.chaos_changed.connect(func(v): UiBus.chaos_changed.emit(v))
	Chaos.level = UiBus.chaos
	Chaos.gag.connect(func(text): UiBus.feed_message.emit(text, Color("ff9aa8")))
	Chaos.player_ragdolled.connect(func(p, _r): NpcEvents.report_chaos(p.global_position, 1.0, p))
	NpcEvents.npc_barked.connect(_on_npc_bark)
	_emit_crew()
	life = DayLife.new()
	life.setup(sim, player, level, save_path, shop_save_path)
	add_child(life)
	life.board_changed.connect(_emit_goals)
	_emit_goals()
	UiBus.money_changed.emit(Shop.get_money(PID))
	UiBus.feed_message.emit("Welcome to the garage. Walk up to a station and press E.", Color.WHITE)
	UiBus.feed_message.emit(night_theme.banner(), Color("ffd166"))
	if SwoleRank.is_big_show(sim.day):
		UiBus.feed_message.emit(SwoleRank.big_show_banner(sim.day), Color("ff5d73"))
	_check_rank()
	_push_stats()
	# Camera feel, lighting, juice, prompts, start screen, sleep sequence, pause menu.
	add_child(GamePolish.new(self))
	add_child(GameWorld.new(self))   # backdrop, light and life around the garage (game/world/)
	add_child(GraphicsQuality.new(self))   # Settings > Video: lighting effects level + FPS counter
	CoopGame.attach_if_online(self)   # co-op glue (game/coop/), solo does nothing


# ------------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	mg.update(delta)
	if _next_rep_in > 0.0:
		_next_rep_in -= delta
		if _next_rep_in <= 0.0 and sim.is_set_active():
			_rep_ready = true    # the player picks: A another rep, B finish the set
			meter.waiting = true
	if not sim.is_set_active() and mirror == null and posedown == null and not player.is_ragdoll:
		_find_target()
	player.interact_claimed = not _target.is_empty()
	player.strength_kg = sim.base_1rm("deadlift")
	if Engine.get_process_frames() % 15 == 0:
		_push_stats()
	if tutorial.active and not player.input_locked and Vector2(player.velocity.x, player.velocity.z).length() > 1.0:
		tutorial.notify("moved")


func _find_target() -> void:
	var best := {}
	var best_d := USE_RANGE
	var p := player.global_position
	for n in get_tree().get_nodes_in_group("station_use_point"):
		var st := str(n.get_meta("station", ""))
		var d := _flat_dist(p, n.global_position)
		if d < best_d and STATIONS.has(st) and not (mates and mates.spot_busy(n)):
			best_d = d
			best = {kind = "station", station = st, node = n}
	for n in get_tree().get_nodes_in_group("food_spot"):
		var d := _flat_dist(p, n.global_position)
		if d < best_d + 0.6:
			best_d = d
			best = {kind = "food", node = n}
	for n in get_tree().get_nodes_in_group("pose_spot"):
		var d := _flat_dist(p, n.global_position)
		if d < best_d:
			best_d = d
			best = {kind = "pose", node = n}
	# A loose plate or dumbbell right in front of you beats the fridge's
	# generous range, so E picks it up instead of eating chicken.
	if best.get("kind", "") == "food" and player.held == null:
		var prop: Node3D = player._nearest_prop(1.7)
		if prop and _flat_dist(p, prop.global_position) < best_d:
			best = {}
	_target = best
	hud.set_prompt(guide.prompt(_target, _prompt_text()))


func _prompt_text() -> String:
	match _target.get("kind", ""):
		"station":
			var lift: String = STATIONS[_target.station].lift
			return "[E] %s  %.1f KG    %s    [UP/DOWN] weight" % [GSData.lift(lift)["name"].to_upper(), _weight_for(lift), GasTank.station_tag(sim, lift, _weight_for(lift))]
		"food":
			var f := GSData.food(FRIDGE[_fridge_pick])
			return "[E] EAT %s  %d KCAL %d G PROTEIN    [UP/DOWN] fridge" % [str(f["name"]).to_upper(), int(f["kcal"]), int(f["protein"])]
		"pose":
			return "[E] FLEX IN THE MIRROR"
	return ""


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# ------------------------------------------------------------------ input

var _push_down := false


func _unhandled_input(event: InputEvent) -> void:
	# Every control is a named action (FlatBurrito Custom Keybinds), so keys and
	# pad buttons both land here. F2 / F3 / F4 are fixed debug keys.
	if event.is_echo() or player.is_ragdoll:
		return
	if sim.is_set_active():
		if (_howto or _rep_ready) and event.is_action(&"lift_push") and event.is_pressed():
			# A on the how-to card, or A between reps: start the (next) rep.
			if _howto and not _howto.can_dismiss():
				return
			if _howto:
				_howto.dismiss()
				_howto = null
			_push_down = true
			_begin_rep()
			mg.press()
			get_viewport().set_input_as_handled()
			return
		if event.is_action(&"lift_push"):
			var down := event.is_pressed()   # edge only, so a trigger bind works too
			if down != _push_down:
				_push_down = down
				if down:
					mg.press()
				else:
					mg.release()
			get_viewport().set_input_as_handled()
		elif Keybinds.pressed(event, &"lift_left") or Keybinds.pressed(event, &"lift_right"):
			(mg as TapLift).press_side(0 if Keybinds.pressed(event, &"lift_left") else 1)
			get_viewport().set_input_as_handled()
		elif Keybinds.pressed(event, &"lift_rack") and not (mirror or posedown):
			_end_set()
			player.no_flop_until = Time.get_ticks_msec() + 300   # same button as flop by default
			get_viewport().set_input_as_handled()
		return
	if not event.is_pressed() or mirror or posedown:
		return
	if shop_ui:
		if Keybinds.pressed(event, &"open_shop") or Keybinds.pressed(event, &"ui_cancel") or Keybinds.pressed(event, &"ui_pause"):
			_close_shop()
			get_viewport().set_input_as_handled()
		return
	if Keybinds.pressed(event, &"open_shop"):
		if guide.allows_action("shop"):
			_open_shop()
	elif Keybinds.pressed(event, &"work_shift"):
		if DailyLoop.JOB_SHIFT:
			_work_shift()
	elif Keybinds.pressed(event, &"interact"):
		if not _target.is_empty():
			_interact()
	elif Keybinds.pressed(event, &"weight_up") or Keybinds.pressed(event, &"weight_down"):
		var up := Keybinds.pressed(event, &"weight_up")
		if _target.get("kind", "") == "food":
			_fridge_pick = posmod(_fridge_pick + (-1 if up else 1), FRIDGE.size())
			hud.set_prompt(_prompt_text())
		elif _target.get("kind", "") == "station":
			var lift: String = STATIONS[_target.station].lift
			var min_w := maxf(2.5, float(GSData.lift(lift).get("bar", 0.0)))  # never below the empty bar
			_weights[lift] = maxf(min_w, _weight_for(lift) + (2.5 if up else -2.5))
	elif event is InputEventKey and event.keycode == KEY_F3:
		var n := mates.cycle_count()
		UiBus.feed_message.emit("Swole mates in the crew: %d  (F3 to change)" % n, Color.WHITE)
	elif event is InputEventKey and event.keycode == KEY_F4:
		_toggle_npcs()
	elif event is InputEventKey and event.keycode == KEY_F2:
		player.toggle_blender_character()
		UiBus.feed_message.emit("Character: " + ("Blender model" if player.using_blender else "cartoon body") + " (F2 to swap)", Color.WHITE)


func _interact() -> void:
	if guide and not guide.allows(_target):
		return
	match _target.get("kind", ""):
		"station":
			_start_set(_target.station, _target.node)
		"food":
			var food_id: String = FRIDGE[_fridge_pick]
			var f := GSData.food(food_id)
			var gas_before := sim.energy
			var r := sim.eat(food_id, 1, 0.5)
			var gas := GasTank.after_meal(gas_before, sim.energy)
			if not r.get("ok", true) and r["eaten"] == 0 and r.has("reason"):
				UiBus.feed_message.emit(str(r["reason"]), Color("ff8a1f"))
			elif r["eaten"] > 0:
				if food_id == "boiled_chicken":
					UiBus.feed_message.emit("*chews boiled chicken sadly* (+31 g protein%s)" % gas, Color.WHITE)
				else:
					UiBus.feed_message.emit("*eats %s* (+%d kcal, +%d g protein%s)" % [str(f["name"]).to_lower(), int(f["kcal"]), int(f["protein"]), gas], Color.WHITE)
				player.body.kick_jiggle(Vector3(0, -0.5, 0.3))
				Audio.play(&"eat_chomp", player.global_position)
				player.anim_event(&"eat")
				if DailyLoop.is_protein_meal(f):
					_bump_goal("eat")
					if night_theme.on_protein_meal():
						_theme_stepped()
				tutorial.notify("ate")
			else:
				UiBus.feed_message.emit("Your stomach says no. Not one more bite.", Color("ff8a1f"))
		"pose":
			_start_mirror_session()


# ------------------------------------------------------------------ training

func _weight_for(lift: String) -> float:
	if not _weights.has(lift):
		var bar: float = GSData.lift(lift).get("bar", 0.0)
		_weights[lift] = maxf(maxf(bar, 2.5), snappedf(sim.current_1rm(lift) * 0.7, 2.5))
	return _weights[lift]


func _start_set(station: String, use_point: Node3D) -> void:
	_push_down = false
	var info: Dictionary = STATIONS[station]
	var w := _weight_for(info.lift)
	var r := sim.start_set(info.lift, w)
	if not r["ok"]:
		var why := str(r["reason"])
		if sim.energy < 5.0 or sim.hours_left_today() <= 0.0:
			why += "  Press N to sleep."
		UiBus.feed_message.emit(why, Color("ff6b6b"))
		return
	tutorial.notify("set_started")
	_set_lift = info.lift
	_set_anim = info.anim
	var station_node := use_point.get_parent() as Node3D
	var d := station_node.global_position - use_point.global_position
	var face := atan2(d.x, d.z) if d.length() > 0.05 else use_point.global_rotation.y
	player.lock_to(use_point.global_position, face)
	if station == "squat":
		# The rack's posts box the lifter in, so a camera left behind them ends
		# up inside the cage. Point it straight out of the rack's open front.
		var out := station_node.global_basis.z
		player.set_camera_yaw(atan2(-out.x, -out.z))
	player.anim_event(&"set_start", station)
	meter.title = "%s  %.1f kg" % [GSData.lift(info.lift)["name"], w]
	meter.reps = 0
	meter.waiting = false
	hud.set_prompt("")
	UiBus.ui_sound.emit("click")
	_howto = HowToCard.for_lift(info.lift)
	if _howto:
		meter.add_child(_howto)   # A starts the first rep
	else:
		_begin_rep()


func _begin_rep() -> void:
	_rep_ready = false
	meter.waiting = false
	var p := sim.next_rep_params()
	meter.reps_left = float(p.get("reps_in_reserve_hint", 3.0))
	(mg as TapLift).style = TapLift.style_for(_set_lift)
	mg.start(p["difficulty"], p["technique"])


func _on_rep_finished(result: Dictionary) -> void:
	var p := sim.next_rep_params()
	if p.get("impossible", false):
		result["success"] = false
	var c := sim.commit_rep(result)
	meter.reps = int(c.get("reps", meter.reps))
	meter.reps_left = float(sim.next_rep_params().get("reps_in_reserve_hint", 3.0)) if not c["set_over"] else 0.0
	tutorial.notify("rep")
	if result["success"]:
		player.body.do_rep(_set_anim)
		player.anim_event(&"rep")
		player.body.add_pump(0.05)
		var hard := float(result.get("difficulty", 0.0)) > 0.75
		Looks.grunt(hard, player.global_position)   # creator voice pick
		NpcEvents.report_noise(player.global_position, 1.0 if hard else 0.4, player)
		Audio.set_music_intensity(clampf(float(result.get("difficulty", 0.0)) * 1.2, 0.0, 1.0))
		if (mg as TapLift).gassed:
			UiBus.feed_message.emit((mg as TapLift).fail_line(), Color("ffd23f"))
	else:
		UiBus.feed_message.emit(TapLift.FAIL_LINES.pick_random(), Color("ff9aa8"))
		Pad.rumble(0.8, 1.0, 0.6)
		player.body.kick_jiggle(Vector3(0, -2.0, 0.5))
		player.body.redness = 1.0
		swole.today["fails"] = int(swole.today["fails"]) + 1
		Audio.play(&"plate_drop", player.global_position)
		player.anim_event(&"rep_fail")
		# Failed a heavy rep: the bar wins. Ragdoll more the higher the chaos.
		if Chaos.roll(0.3, 1.0):
			_ragdoll_after_fail = true
	if c["set_over"]:
		_end_set()
	else:
		_next_rep_in = 0.45


func _end_set() -> void:
	if not sim.is_set_active():
		return
	mg.phase = GSRepMinigame.Phase.IDLE
	_next_rep_in = -1.0
	_rep_ready = false
	meter.waiting = false
	if _howto:
		_howto.dismiss()
		_howto = null
	tutorial.notify("set_ended")
	var day_before := sim.day
	var s := sim.end_set()
	last_set = s
	UiBus.feed_message.emit("%s: %d reps, form %s" % [GSData.lift(_set_lift)["name"], s["reps"], s["grade"]], Color("7cff4f"))
	for line in GasTank.after_set(sim, s):
		UiBus.feed_message.emit(line.text, line.color)
	if s["reps"] > 0 and sim.day == day_before:  # passing out flips the day inside end_set
		_bump_goal("sets")
		swole.today["sets"] = int(swole.today["sets"]) + 1
		swole.apply_hungry(sim, s)
		if night_theme.on_set(s):
			_theme_stepped()
		_check_rank()
		Audio.play(&"rep_complete")
	Audio.set_music_intensity(0.0)
	_weights.erase(_set_lift)
	player.unlock()
	if _ragdoll_after_fail:
		_ragdoll_after_fail = false
		var back := player.global_basis.z
		player.ragdoll(back * 3.0 * Chaos.launch_mult() + Vector3.UP * 1.5, &"faceplant")
		Chaos.gag.emit("%s got folded by %s" % [UiBus.local_name, GSData.lift(_set_lift)["name"]])
	sim.save_to_file(save_path)


func _on_pr(lift_id: String, kind: String, value: float) -> void:
	if kind == "weight":
		swole.today["prs"] = int(swole.today["prs"]) + 1
		Audio.play(&"personal_record")
		Audio.play(&"crowd_cheer")
		UiBus.report_pr(UiBus.local_name, GSData.lift(lift_id)["name"], roundf(value * 2.2046), "LB")


# ------------------------------------------------------------------ day / body / HUD

func _on_day_done(done: bool) -> void:
	if done and guide and not guide.allows_action("day"):
		_emit_crew()   # puts the HUD's done button back
		return
	if done:
		_end_set()
	if not sim.set_done_for_day(done):
		UiBus.feed_message.emit("Too late to get up. You're out cold.", Color("ff8a1f"))


func _on_done_changed(_done: bool) -> void:
	# Read the sim, not the signal: in solo the day flips *inside* this same signal,
	# so by the time we get "done = true" the new day has already started. Using the
	# stale value left the HUD showing "done" and N had to be pressed twice next day.
	var done := sim.done_for_day
	_emit_crew()
	if done:
		sim.save_to_file(save_path)
		if mates:
			mates.local_went_to_bed()  # bots finish their day off-screen so it can flip


func _on_day_flipped(day: int, reports: Dictionary) -> void:
	var report: Dictionary = reports.get("local", {})
	# Passing out at 2 AM can end the day mid-set: free the player.
	mg.phase = GSRepMinigame.Phase.IDLE
	_next_rep_in = -1.0
	_rep_ready = false
	if _howto:
		_howto.dismiss()
		_howto = null
	if shop_ui == null and mirror == null:
		player.unlock()
	tutorial.notify("day")
	player.anim_event(&"sleep")
	sim.save_to_file(save_path)
	Shop.save_game(shop_save_path)
	if not posedown_enabled:
		UiBus.day_flipped.emit(day)   # with the posedown on, this waits for the crowning
	if mates:
		mates.on_day_flipped()
	var grown := []
	swole.last_growth = 0.0
	for g in report.get("growth", {}).keys():
		swole.last_growth += float(report["growth"][g]) * 100.0
		if float(report["growth"][g]) > 0.002:
			grown.append(g)
	if report.get("passed_out", false):
		UiBus.feed_message.emit("You woke up on the gym floor. Bad sleep.", Color("ff8a1f"))
	if grown.is_empty():
		UiBus.feed_message.emit("You slept. Nothing grew. Train, eat protein, sleep.", Color.WHITE)
	else:
		UiBus.feed_message.emit("Overnight gains: " + ", ".join(grown), Color("7cff4f"))
	loop.reset(sim.day)
	_goals = loop.goals
	night_theme.reset(sim.day)   # tonight's posedown still reads yesterday's score
	UiBus.feed_message.emit(night_theme.banner(), Color("ffd166"))
	if SwoleRank.is_big_show(sim.day):
		UiBus.feed_message.emit(SwoleRank.big_show_banner(sim.day), Color("ff5d73"))
	_check_rank()   # overnight growth can rank you up
	_emit_goals()
	_on_done_changed(false)
	if posedown_enabled:
		_start_posedown(day)   # the night's climax, then the sleep sequence (UiBus.day_flipped)


func _on_body_changed(snap: Dictionary, instant := false) -> void:
	var m: Dictionary = snap.get("muscle", {})
	var g := func(k): return float(m.get(k, 0.0))
	var stats := {
		"fat": clampf(float(snap.get("body_fat", 0.2)) + float(snap.get("bloat", 0.0)) * 0.3, 0.0, 1.0),
		"chest": g.call("chest"), "shoulders": g.call("shoulders"), "back": g.call("back"),
		"arms": g.call("arms"), "forearms": g.call("arms") * 0.8, "core": g.call("core"),
		"glutes": g.call("glutes"), "quads": maxf(g.call("quads"), g.call("hamstrings") * 0.8),
		"calves": g.call("calves"), "neck": (g.call("back") + g.call("shoulders")) * 0.4,
	}
	player.body.apply_stats_dict(stats, instant)
	player.apply_blender_stats(stats)


func _push_stats() -> void:
	var st := sim.get_stats()
	var big := 0.0
	var elite := 0.0
	for id in ["squat", "bench", "deadlift"]:
		big += sim.base_1rm(id)
		elite += float(GSData.lift(id)["elite_1rm"])
	UiBus.stat_changed.emit("strength", 100.0 * big / elite, 100.0)
	UiBus.stat_changed.emit("energy", float(st["energy"]), 100.0)
	var n: Dictionary = st["nutrition"]
	swole.today["kcal"] = maxf(float(swole.today["kcal"]), float(n["kcal"]))
	UiBus.stat_changed.emit("hunger", clampf(100.0 * float(n["kcal"]) / maxf(1.0, float(n["kcal_target"])), 0.0, 100.0), 100.0)
	UiBus.stat_changed.emit("pump", player.body.pump * 100.0, 100.0)
	var h := float(st["hour"])
	UiBus.clock_changed.emit(int(st["day"]), int(h) % 24, int(fmod(h, 1.0) * 60.0))


func _bump_goal(id: String) -> void:
	var r := loop.bump(id)
	if int(r.pay) > 0:
		Shop.earn(PID, int(r.pay), "daily goal")
		Audio.play(&"purchase")
		UiBus.feed_message.emit(str(r.text), Color("7cff4f"))
		tutorial.notify("money")
	_emit_goals()


## Daily goals plus today's event bonus and the next plate club from DayLife.
func _emit_goals() -> void:
	var extra: Array = life.board_goals() if life else []
	if life and not DailyLoop.SHOW_WEEKLY_GOALS:
		var weekly := life.goals.week_goals.map(func(g): return str(g["id"]))
		extra = extra.filter(func(g): return not (str(g["id"]) in weekly))
	var theme_note: Array = [night_theme.board_goal()] if night_theme else []
	var rank_note: Array = [SwoleRank.board_goal(SwoleRank.big3_total(sim))] if sim else []
	UiBus.goals_changed.emit(_goals + theme_note + extra + rank_note)


## Shop rule: some items wait for a rank (SwoleRank.RANKS). Only for our own player.
func _shop_gate(pid: String, item_id: String) -> String:
	if pid != PID or sim == null:
		return ""
	return SwoleRank.gate(item_id, SwoleRank.big3_total(sim))


## Rank up? Tell the player once, with fanfare. The first call only remembers.
func _check_rank() -> void:
	var i := SwoleRank.index_for(SwoleRank.big3_total(sim))
	if _rank_i >= 0 and i > _rank_i:
		var r: Dictionary = SwoleRank.RANKS[i]
		UiBus.feed_message.emit(SwoleRank.rank_up_text(r), Color("ffd166"))
		Audio.play(&"personal_record")
		Audio.play(&"crowd_cheer")
	_rank_i = i
	_emit_goals()


## The theme goal moved: tell the player, and send the new score to the crew.
func _theme_stepped() -> void:
	if night_theme.done():
		UiBus.feed_message.emit("THEME DONE: %s. The judges will notice tonight." % night_theme.theme.get("title", ""), Color("ffd166"))
		Audio.play(&"purchase")
	_emit_goals()
	var cg := get_node_or_null("CoopGame")
	if cg and cg.has_method("_send_body_stats"):
		cg._send_body_stats()


## Loose Blender-made plates and dumbbells on the floor, as rigid bodies for chaos.
func _spawn_art_props() -> void:
	var items := [
		# Kept against the walls (stacked by the plate tree, beside the dumbbell rack)
		# so the middle of the floor stays clear.
		["Plate_20kg", 20.0, Vector3(3.6, 0.35, -3.9)], ["Plate_10kg", 10.0, Vector3(3.6, 0.45, -3.9)],
		["Plate_5kg", 5.0, Vector3(3.6, 0.55, -3.9)], ["Dumbbell_10kg", 10.0, Vector3(-4.45, 0.2, -1.95)],
		["Dumbbell_15kg", 15.0, Vector3(-4.45, 0.2, -4.85)], ["Kettlebell_16kg", 16.0, Vector3(-1.3, 0.3, -11.55)],
	]
	for it in items:
		var rb := ArtProps.make_loose(it[0], it[1])
		if rb == null:
			continue
		rb.position = it[2]
		if str(it[0]).begins_with("Plate"):
			rb.rotation_degrees = Vector3(0, 0, 90)  # lie flat
		level.add_child(rb)
		rb.body_entered.connect(_on_prop_hit.bind(rb))
		rb.contact_monitor = true
		rb.max_contacts_reported = 2


func _on_prop_hit(other: Node, prop: ChaosProp) -> void:
	var v := prop.prev_velocity
	if v.length() < 2.0:
		return
	Audio.play(&"plate_clink", prop.global_position)
	NpcEvents.report_chaos(prop.global_position, clampf(v.length() / 6.0, 0.2, 1.0), prop)
	if other.is_in_group("gym_npc") and other.has_method("apply_hit"):
		other.apply_hit(v * prop.mass * 0.05, prop.last_touched_by)
		Audio.play(&"ragdoll_hit", other.global_position)


## NPC regulars (npcs module). Their "spots" sit on the level's stations.
const NpcSpot := preload("res://modules/npcs/npcs/gym_spot.gd")
const NPC_TYPES := [
	preload("res://modules/npcs/npcs/archetypes/mirror_hog.gd"),
	preload("res://modules/npcs/npcs/archetypes/grunter.gd"),
	preload("res://modules/npcs/npcs/archetypes/squat_rack_curler.gd"),
	preload("res://modules/npcs/npcs/archetypes/advice_guy.gd"),
	preload("res://modules/npcs/npcs/archetypes/plate_hoarder.gd"),
]
const SPOT_FOR_STATION := {"squat": "squat_rack", "bench": "bench", "deadlift": "open_floor", "dumbbell": "open_floor"}


func _spawn_npcs() -> void:
	for st in get_tree().get_nodes_in_group("exercise_station"):
		var kind: String = SPOT_FOR_STATION.get(str(st.get_meta("station", "")), "")
		var use_point: Node3D = null
		for c in st.get_children():
			if c.is_in_group("station_use_point"):
				use_point = c
		if kind == "" or use_point == null:
			continue
		_add_npc_spot(kind, st.global_transform, st.to_local(use_point.global_position))
	for ps in get_tree().get_nodes_in_group("pose_spot"):
		_add_npc_spot("mirror", (ps as Node3D).global_transform, Vector3.ZERO)
	for fs in get_tree().get_nodes_in_group("food_spot"):
		_add_npc_spot("fountain", (fs as Node3D).global_transform, Vector3(0, 0, 0.9))
	var spawns: Array = level.get_player_spawns()
	for i in NPC_TYPES.size():
		var npc: CharacterBody3D = NPC_TYPES[i].new()
		npc.position = Vector3(-2.0 + i * 1.0, 0.1, -3.0 - (i % 2) * 1.5)
		add_child(npc)


func _add_npc_spot(kind: String, xform: Transform3D, stand: Vector3) -> void:
	var s: Node3D = NpcSpot.new()
	s.spot_type = kind
	s.show_placeholder = false
	s.stand_offset = Vector3(stand.x, 0, stand.z)
	add_child(s)
	s.global_transform = xform


## NPCs talk a lot; show at most one line every 5 s (knockdowns always show).
func _on_npc_bark(npc: Node, text: String, kind: String) -> void:
	var now := Time.get_ticks_msec()
	var important := kind in ["knocked_down", "hit_again", "angry", "pr", "bed"]
	if not important and now - _last_bark_ms < 5000:
		return
	_last_bark_ms = now
	UiBus.feed_message.emit("%s: %s" % [npc.display_name, text], Color("9ad7ff"))


# ------------------------------------------------------------------ shop and money

func _setup_shop() -> void:
	if FileAccess.file_exists(shop_save_path):
		Shop.load_game(shop_save_path)
	else:
		Shop.new_game()
	if not Shop.has_player(PID):
		Shop.add_player(PID, UiBus.local_name)
	Shop.money_changed.connect(func(owner, amount): if owner == PID: UiBus.money_changed.emit(amount))
	Shop.item_bought.connect(func(pid, item_id, _q):
		if pid == PID:
			Audio.play(&"purchase")
			UiBus.feed_message.emit("Bought: " + item_id.replace("_", " "), Color("7cff4f")))
	Shop.item_used.connect(_on_item_used)
	Shop.buy_gate = Callable(self, "_shop_gate")   # rank unlocks (game/swole_rank.gd)
	# Supplements, gear and gym upgrades change the sim (strength, recovery, form...).
	sim.modifier = func(stat: String, base: float) -> float: return Shop.get_stat(PID, stat, base)
	# Shop timers (supplements, effects) follow the sim's clock.
	_last_hour = sim.hour
	sim.clock_changed.connect(func(hour, _left):
		if hour > _last_hour:
			Shop.advance_time(hour - _last_hour)
			_last_hour = hour)
	# Overnight: the hours asleep count too, so a 7-day steroid cycle is 7 days, not
	# 7 days of awake time. Runs after growth, so effects still count for that night.
	sim.day_started.connect(func(_d, _r):
		Shop.advance_time(maxf(0.0, 24.0 + sim.hour - _last_hour))
		_last_hour = sim.hour)


func _open_shop() -> void:
	var c := sim.can_do("shop_trip")
	if not c["ok"]:
		UiBus.feed_message.emit(str(c["reason"]), Color("ff8a1f"))
		return
	sim.do_activity("shop_trip")
	tutorial.notify("money")
	_shop_layer = CanvasLayer.new()
	_shop_layer.layer = 5
	add_child(_shop_layer)
	shop_ui = ShopUI.new()
	shop_ui.player_id = PID
	_shop_layer.add_child(shop_ui)
	shop_ui.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	shop_ui.closed.connect(_close_shop)
	player.input_locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.set_prompt("")
	UiBus.feed_message.emit("Shop trip (1 hour). %s or %s to leave." % [Keybinds.label("open_shop"), "B" if Pad.using_pad else "Esc"], Color.WHITE)


func _close_shop() -> void:
	if _shop_layer:
		_shop_layer.queue_free()
	shop_ui = null
	_shop_layer = null
	player.input_locked = false
	player.no_flop_until = Time.get_ticks_msec() + 300   # B leaves the shop and is also flop
	Shop.save_game(shop_save_path)


func _work_shift() -> void:
	var r := sim.do_activity("job_shift")
	if not r["ok"]:
		UiBus.feed_message.emit(str(r["reason"]), Color("ff8a1f"))
		return
	var pay := 120
	Shop.earn(PID, pay, "job shift")
	Audio.play(&"purchase")
	tutorial.notify("money")
	UiBus.feed_message.emit("Worked a 4-hour shift stacking protein tubs. +$%d (25%% to the gym fund)" % pay, Color("7cff4f"))
	Shop.save_game(shop_save_path)


## Food bought in the shop is eaten through the sim so it counts for growth.
func _on_item_used(pid: String, item_id: String, action: String, _item: Dictionary) -> void:
	if pid != PID:
		return
	if action == "consume" and not GSData.food(item_id).is_empty():
		sim.eat(item_id, 1, 0.5)
	elif action == "consume":
		# Non-food supplements (protein powder): their protein/calories land today.
		for e in _item.get("effects", []):
			if e.get("stat", "") == "protein_g_add":
				sim.protein_today += float(e["value"])
			elif e.get("stat", "") == "calories_add":
				sim.kcal_today += float(e["value"])
	Audio.play(&"drink_gulp" if action == "drink" else &"eat_chomp")


# ------------------------------------------------------------------ mirror posing

func _start_mirror_session() -> void:
	var c := sim.can_do("posing")
	if not c["ok"]:
		UiBus.feed_message.emit(str(c["reason"]), Color("ff8a1f"))
		return
	# The routine (game/mirror_routine.gd) uses your real 3D body, oil and gear,
	# a front camera, the gym regulars as the crowd, and hides the HUD itself.
	var spot: Node3D = _target.get("node")
	mirror = MirrorRoutine.new()
	mirror.shop_pid = PID
	mirror.setup(self, spot)
	mirror.finished.connect(_on_mirror_finished)
	add_child(mirror)
	hud.set_prompt("")
	Audio.play(&"pose_flex")


func _close_mirror_for_posedown() -> void:
	if mirror:
		mirror.close()


func _on_mirror_finished(result: Dictionary) -> void:
	mirror = null
	player.unlock()
	if result.is_empty():
		UiBus.feed_message.emit("You walked away from the mirror mid-routine. Coward.", Color.WHITE)
		return
	sim.do_activity("posing")
	var grade := str(result.get("grade", "D"))
	mirror_score_today = maxi(mirror_score_today, int(result.get("score", 0)))
	if mirror_grade_today == "" or "SABCD".find(grade) < "SABCD".find(mirror_grade_today):
		mirror_grade_today = grade
	var pay: int = MIRROR_PAY.get(grade, 5)
	Shop.earn(PID, pay, "posing tips")
	player.body.play_pose("double_biceps")
	player.body.add_pump(0.2)
	_bump_goal("pose")
	life.note("pose")
	tutorial.notify("posed")
	if grade in ["S", "A"]:
		Audio.play(&"crowd_cheer")
	UiBus.feed_message.emit("Mirror routine: grade %s, %d points. Strangers tipped you $%d." % [grade, int(result.get("score", 0)), pay], Color("ffd23f"))


# ------------------------------------------------------------------ AI swole mates

func _setup_swole_mates() -> void:
	mates = SwoleMates.new()
	mates.name = "SwoleMates"
	add_child(mates)
	mates.mate_barked.connect(func(m, text, kind): _on_npc_bark(m, text, "angry" if kind == "fail" else kind))
	mates.mates_changed.connect(_emit_crew)
	mates.start(level, day_flow, -1, save_path.get_basename() + "_mates.json")


func _emit_crew() -> void:
	var crew := [{name = UiBus.local_name, color_index = 0, pump = player.body.pump if player else 0.0, is_host = true, done_for_day = sim.done_for_day, is_local = true}]
	if mates:
		crew.append_array(mates.crew_entries())
	UiBus.crew_changed.emit(crew)


# ------------------------------------------------------------------ nightly Swolelord vote

## Everyone's done for the day: line up at the mirror and vote for the Swolelord.
func _start_posedown(day: int) -> void:
	if posedown:
		posedown.close()
	if mirror:
		_close_mirror_for_posedown()
	if shop_ui:
		_close_shop()
	var stage := Transform3D(Basis.IDENTITY, Vector3(0, 0, -10.3))
	var spots := get_tree().get_nodes_in_group("pose_spot")
	if not spots.is_empty():
		stage.origin = (spots[0] as Node3D).global_position + Vector3(0, 0, 0.3)
	_posedown_day = day
	posedown = Posedown.new()
	posedown.setup(self, day - 1, stage)
	posedown.finished.connect(_on_posedown_finished)
	add_child(posedown)
	mirror_grade_today = ""
	mirror_score_today = 0
	if posedown_instant_headless and DisplayServer.get_name() == "headless":
		posedown.close()


func _on_posedown_finished(_standings: Array) -> void:
	posedown = null
	Posedown.place_crown(self, swole)
	Posedown.build_wall(self, swole)
	UiBus.day_flipped.emit(_posedown_day)   # now the sleep sequence and new-day banner
	Shop.save_game(shop_save_path)


## F4: bring the NPC regulars into the gym, or send them home.
func _toggle_npcs() -> void:
	npcs_enabled = not npcs_enabled
	if npcs_enabled:
		_spawn_npcs()
		UiBus.feed_message.emit("The regulars showed up. Good luck getting the squat rack.", Color.WHITE)
	else:
		for n in get_tree().get_nodes_in_group("gym_npc") + get_tree().get_nodes_in_group("gym_spot"):
			n.queue_free()
		UiBus.feed_message.emit("Empty gym. Just you and the iron.", Color.WHITE)
