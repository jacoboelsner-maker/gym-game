class_name DayLife
extends Node
## Makes the days feel alive: one random funny event per day (from
## data/events.json), weekly goals (data/weekly_goals.json) and plate clubs
## (content-data milestones.json), all shown on the HUD goals board.
##
## Glue (in game/gym_game.gd):
##   life = DayLife.new()
##   life.setup(sim, player, level, save_path, shop_save_path)
##   add_child(life)
##   life.board_changed.connect(_emit_goals)   # board = daily goals + life.board_goals()
##   life.note("pose")                         # things the sim can't see
##
## Co-op: set world_seed to the host's before add_child so every player gets
## the same event, and is_host = false on clients (only the host spawns props).
## The day still flips through GSDayFlow / coop-net; this only listens to
## sim.day_started, so "the day flips when everyone is done" is unchanged.

signal board_changed()
signal event_fired(event: Dictionary)
signal goal_finished(goal: Dictionary)
signal club_reached(club: Dictionary)

const PR_MESSAGES_PATH := "res://modules/content-data/data/pr_messages.json"
const MORNING_DELAY_SEC := 2.5   # let the HUD's "DAY N" banner go first
const MAX_EVENT_PROPS := 30

var sim: GymSim
var player: Node3D
var level: Node3D
var save_path := "user://save_local_events.json"
var shop_save_path := ""       # the game's shop save; "" = don't save the shop here
var player_id := "local"
var is_host := true
var world_seed := 0
var morning_delay_sec := MORNING_DELAY_SEC

var deck := DayEventDeck.new()
var goals := DayGoals.new()
var today: Dictionary = {}      # today's event (copy from the deck), {} on a quiet day
var today_day := 0
var fired := false
var banner: DayEventBanner

var _club_lines: Array = []
var _dimmed: Array = []         # [[light, original_energy], ...]
var _lights_until := -1.0
var _music_until := -1.0
var _trained_day := 0
var _early_bed_day := 0


func setup(game_sim: GymSim, game_player: Node3D = null, game_level: Node3D = null, game_save_path := "", game_shop_save_path := "") -> void:
	sim = game_sim
	player = game_player
	level = game_level
	if game_save_path != "":
		save_path = game_save_path.get_basename() + "_events.json"
	shop_save_path = game_shop_save_path


func _ready() -> void:
	name = "DayLife"
	deck.load_data()
	goals.load_clubs()
	var pm = JSON.parse_string(FileAccess.get_file_as_string(PR_MESSAGES_PATH)) if FileAccess.file_exists(PR_MESSAGES_PATH) else null
	if pm is Dictionary:
		_club_lines = pm.get("plate_club", [])
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	banner = DayEventBanner.new()
	layer.add_child(banner)
	if sim == null:
		push_warning("DayLife: call setup(sim, ...) before add_child")
		return
	_load()
	sim.day_started.connect(_on_day_started)
	sim.clock_changed.connect(_on_clock)
	sim.set_finished.connect(_on_set_finished)
	sim.food_eaten.connect(_on_food)
	sim.personal_record.connect(_on_pr)
	sim.done_for_day_changed.connect(_on_done)
	if today_day != sim.day:
		_start_day(sim.day, true)
	else:
		_check_fire()
	# Old saves may already be past a plate club: award them now.
	_check_clubs()
	board_changed.emit()


# ------------------------------------------------------------------ public

## Goals board entries to add after the daily goals.
func board_goals() -> Array:
	return goals.board(_best())


## Tell DayLife about things the sim can't see: "pose" (a mirror session).
func note(kind: String, amount := 1.0, info := {}) -> void:
	_finish(goals.note(kind, amount, info))
	board_changed.emit()
	_save()


## Fire today's event right now (debug / tests).
func fire_now() -> void:
	if not today.is_empty() and not fired:
		_fire()


## Force a specific event today (debug / tests). Returns false if unknown.
func force_event(id: String) -> bool:
	if not deck.by_id.has(id):
		return false
	today = deck.by_id[id].duplicate(true)
	today["intro_text"] = str(today["intro"][0])
	today["fire_hour"] = sim.hour
	fired = false
	_fire()
	return true


# ------------------------------------------------------------------ day flow

func _on_day_started(day: int, _report: Dictionary) -> void:
	_restore_lights()
	_restore_music()
	_start_day(day, false)
	board_changed.emit()


func _start_day(day: int, first_load: bool) -> void:
	var w := DayGoals.week_of(day)
	if w != goals.week:
		if goals.week > 0 and not first_load:
			var done := goals.week_goals.filter(func(g): return g["done"]).size()
			UiBus.feed_message.emit("Week %d wrapped: %d of %d weekly goals done. New week, new goals." % [goals.week, done, goals.week_goals.size()], UiBus_color("cyan"))
		goals.week = w
		goals.week_goals = deck.pick_weekly(w, world_seed)
	today_day = day
	today = deck.pick_for_day(day, world_seed, GymSim.WAKE_HOUR)
	fired = false
	goals.clear_event_goal()
	_save()
	if today.is_empty():
		return
	if str(today.get("when", "")) == "morning" and morning_delay_sec > 0.0 and is_inside_tree() and not first_load:
		get_tree().create_timer(morning_delay_sec).timeout.connect(_check_fire)
	else:
		_check_fire()


func _on_clock(hour: float, _left: float) -> void:
	_check_fire()
	if _lights_until >= 0.0 and hour >= _lights_until:
		_restore_lights()
		UiBus.feed_message.emit("The lights flicker back on. Civilisation returns.", Color.WHITE)
	if _music_until >= 0.0 and hour >= _music_until:
		_restore_music()


func _check_fire() -> void:
	if fired or today.is_empty() or sim.done_for_day or today_day != sim.day:
		return
	if sim.hour + 0.001 >= float(today.get("fire_hour", 0.0)):
		_fire()


func _fire() -> void:
	fired = true
	var ev := today
	banner.show_event(str(ev.get("name", "SOMETHING HAPPENED")), str(ev.get("intro_text", "")))
	UiBus.feed_message.emit(str(ev.get("name", "")) + ": " + str(ev.get("intro_text", "")), UiBus_color("yellow"))
	for fx in ev.get("effects", []):
		_apply(fx)
	var g: Dictionary = ev.get("goal", {})
	if not g.is_empty():
		var lift := str(g.get("lift", ""))
		goals.set_event_goal(ev, sim.base_1rm(lift) if lift != "" and sim.lifts.has(lift) else 0.0)
		UiBus.feed_message.emit("New bonus goal: " + str(goals.event_goal["text"]).trim_prefix("BONUS: "), UiBus_color("pink"))
	event_fired.emit(ev)
	_save()
	board_changed.emit()


# ------------------------------------------------------------------ effects

func _apply(fx: Dictionary) -> void:
	var amount := float(fx.get("amount", 0.0))
	match str(fx.get("type", "")):
		"energy":
			sim.energy = clampf(sim.energy + amount, 0.0, 100.0)
		"mood":
			sim.mood = clampf(sim.mood + amount, 0.0, 100.0)
		"bloat":
			sim.bloat = clampf(sim.bloat + amount, 0.0, 100.0)
		"money":
			_pay(int(amount))
		"time":
			if not sim.is_set_active():
				sim.pass_time(float(fx.get("hours", 0.5)))
		"pump":
			if player and player.get("body"):
				player.body.add_pump(amount)
		"jiggle":
			if player and player.get("body"):
				player.body.kick_jiggle(Vector3(0, -amount, 0.4))
		"eat":
			if not sim.is_set_active():
				sim.eat(str(fx.get("food", "burger")), int(fx.get("servings", 1)), 0.5)
		"spawn_props":
			if is_host:
				_spawn_props(str(fx.get("item", "Plate_10kg")), int(fx.get("count", 4)))
		"lights":
			_dim_lights(float(fx.get("factor", 0.2)), float(fx.get("hours", 2.0)))
		"music_off":
			var audio := get_node_or_null("/root/Audio")
			if audio and audio.is_music_playing():
				audio.stop_music(1.0)
				_music_until = sim.hour + float(fx.get("hours", 2.0))
		"sound":
			_sound(StringName(str(fx.get("id", "ding"))))
		"npc_chaos":
			var npcs := get_node_or_null("/root/NpcEvents")
			if npcs and player:
				npcs.report_chaos(player.global_position, maxf(amount, 0.5), null)
		"feed":
			UiBus.feed_message.emit(str(fx.get("text", "")), Color.WHITE)


func _sound(id: StringName) -> void:
	var audio := get_node_or_null("/root/Audio")
	if audio and audio.has_event(id):
		audio.play(id)


func _spawn_props(item: String, count: int) -> void:
	if level == null:
		return
	var kg := float(item.get_slice("_", item.get_slice_count("_") - 1).replace("kg", "").replace("_", "."))
	var center := player.global_position if player else Vector3.ZERO
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in count:
		var rb := ArtProps.make_loose(item, maxf(kg, 1.0))
		if rb == null:
			return
		rb.add_to_group("event_prop")
		level.add_child(rb)
		rb.global_position = center + Vector3(rng.randf_range(-1.6, 1.6), 2.6 + i * 0.35, rng.randf_range(-1.6, 1.6))
		rb.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)
		rb.contact_monitor = true
		rb.max_contacts_reported = 2
		rb.body_entered.connect(func(_b):
			if rb.linear_velocity.length() > 2.0:
				var audio := get_node_or_null("/root/Audio")
				if audio:
					audio.play(&"plate_clink", rb.global_position))
	var extra := get_tree().get_nodes_in_group("event_prop")
	while extra.size() > MAX_EVENT_PROPS:
		extra.pop_front().queue_free()


func _dim_lights(factor: float, hours: float) -> void:
	if level == null:
		return
	_restore_lights()
	for l in level.find_children("*", "Light3D", true, false):
		_dimmed.append([l, l.light_energy])
		l.light_energy *= factor
	_lights_until = sim.hour + hours


func _restore_lights() -> void:
	for pair in _dimmed:
		if is_instance_valid(pair[0]):
			pair[0].light_energy = pair[1]
	_dimmed.clear()
	_lights_until = -1.0


func _restore_music() -> void:
	if _music_until < 0.0:
		return
	_music_until = -1.0
	var audio := get_node_or_null("/root/Audio")
	if audio and not audio.is_music_playing():
		audio.play_music(2.0)


# ------------------------------------------------------------------ progress hooks

func _on_set_finished(s: Dictionary) -> void:
	var reps := int(s.get("reps", 0))
	if reps <= 0:
		return
	var info := {"lift": s.get("lift_id", ""), "weight": float(s.get("weight", 0.0))}
	var done: Array = []
	done += goals.note("sets", 1, info)
	done += goals.note("lift_sets", 1, info)
	done += goals.note("reps", reps, info)
	done += goals.note("volume", float(s["weight"]) * reps, info)
	done += goals.note("lift_weight", 1, info)
	if str(s.get("grade", "")) in ["S", "A"]:
		done += goals.note("grade", 1, info)
	if _trained_day != sim.day:
		_trained_day = sim.day
		done += goals.note("days_trained", 1, info)
	_finish(done)
	_check_clubs()
	board_changed.emit()
	_save()


func _on_food(food_id: String, result: Dictionary) -> void:
	var n := int(result.get("eaten", 0))
	if n <= 0:
		return
	var done := goals.note("food", n)
	if "chicken" in food_id:
		done += goals.note("chicken", n)
	_finish(done)
	board_changed.emit()
	_save()


func _on_pr(_lift: String, kind: String, _value: float) -> void:
	if kind == "weight":
		_finish(goals.note("pr", 1))


func _on_done(done: bool) -> void:
	if done and not sim.passed_out and sim.hour < GymSim.BEDTIME_HOUR and _early_bed_day != sim.day:
		_early_bed_day = sim.day
		_finish(goals.note("early_bed", 1))
		board_changed.emit()
		_save()


func _finish(done: Array) -> void:
	for g in done:
		var reward := int(g.get("reward", 0))
		var line := str(g.get("done_text", ""))
		if line == "":
			line = "Goal done: " + str(g["text"]).trim_prefix("BONUS: ")
		UiBus.feed_message.emit(line + ("  +$%d" % reward if reward > 0 else ""), UiBus_color("lime"))
		_pay(reward)
		_sound(&"ding")
		goal_finished.emit(g)


func _best() -> Dictionary:
	var out := {}
	if sim == null:
		return out
	for id in sim.lifts.keys():
		out[id] = float(sim.lifts[id].get("best_weight", 0.0))
	return out


func _check_clubs() -> void:
	for c in goals.check_clubs(_best(), sim.day):
		var rewards: Dictionary = c.get("rewards", {})
		var title := str(rewards.get("title", "")).trim_prefix("title:").replace("_", " ").capitalize()
		var line := "WELCOME TO THE {club}!"
		if not _club_lines.is_empty():
			line = str(_club_lines[randi() % _club_lines.size()])
		line = line.replace("{club}", str(c["name"]).to_upper()).replace("{title}", "'%s'" % title)
		UiBus.report_pr(UiBus.local_name, str(c["name"]).to_upper(), roundf(float(c["kg"]) * 2.2046), "LB")
		UiBus.feed_message.emit(line + ("  +$%d" % int(rewards.get("money", 0)) if int(rewards.get("money", 0)) > 0 else ""), UiBus_color("yellow"))
		_pay(int(rewards.get("money", 0)))
		_sound(&"crowd_cheer")
		club_reached.emit(c)
	_save()


# ------------------------------------------------------------------ money (shop wallet)

func _pay(amount: int) -> void:
	var shop := get_node_or_null("/root/Shop")
	if shop == null or amount <= 0:
		return
	if not shop.has_player(player_id):
		shop.add_player(player_id, UiBus.local_name)
	shop.earn(player_id, amount, "day_life")  # the HUD hears Shop.money_changed
	if shop_save_path != "":
		shop.save_game(shop_save_path)
	_sound(&"cash")


# ------------------------------------------------------------------ save

func _save() -> void:
	var d := {
		"version": 1, "world_seed": world_seed, "today_day": today_day, "fired": fired,
		"today_id": str(today.get("id", "")), "today_intro": str(today.get("intro_text", "")),
		"today_hour": float(today.get("fire_hour", 0.0)), "trained_day": _trained_day,
		"early_bed_day": _early_bed_day, "goals": goals.to_dict(),
	}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d, "\t"))


func _load() -> void:
	if not FileAccess.file_exists(save_path):
		if world_seed == 0:
			world_seed = randi()
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not (d is Dictionary):
		world_seed = randi()
		return
	if world_seed == 0:
		world_seed = int(d.get("world_seed", randi()))
	today_day = int(d.get("today_day", 0))
	fired = bool(d.get("fired", false))
	_trained_day = int(d.get("trained_day", 0))
	_early_bed_day = int(d.get("early_bed_day", 0))
	goals.from_dict(d.get("goals", {}))
	var id := str(d.get("today_id", ""))
	today = {}
	if deck.by_id.has(id):
		today = deck.by_id[id].duplicate(true)
		today["intro_text"] = str(d.get("today_intro", ""))
		today["fire_hour"] = float(d.get("today_hour", 0.0))


static func UiBus_color(n: String) -> Color:
	match n:
		"yellow": return Color("ffd23f")
		"pink": return Color("ff3f8e")
		"cyan": return Color("3fd0ff")
		"lime": return Color("7cff4f")
	return Color.WHITE
