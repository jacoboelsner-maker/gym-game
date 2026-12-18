extends Control
## Playable test bench for the sim core. UI is built in code so there is only
## one tiny .tscn file. Placeholder art lives in stage.gd.
##
## Controls: SPACE (or left mouse on the stage) = the rep button.
##           R = rack the bar (end the set early).

const StageScript := preload("res://modules/sim-core/demo/stage.gd")

var sim := GymSim.new()
var game := GSRepMinigame.new()
var stage: Control

var lift_pick: OptionButton
var weight_box: SpinBox
var food_pick: OptionButton
var diet_pick: OptionButton
var stats_label: RichTextLabel
var log_label: RichTextLabel
var set_label: Label
var lift_ids: Array = []
var food_ids: Array = []
var diet_ids: Array = []
var next_rep_timer := -1.0
# Fake co-op crew to show "the day only flips when everyone is done".
var flow := GSDayFlow.new()
var crew: Dictionary = {}          # name -> {sim, bedtime}
var crew_tick := 0.0
var crew_on := false


func _ready() -> void:
	_build_ui()
	game.rep_finished.connect(_on_rep_finished)
	sim.personal_record.connect(func(l, k, v):
		var label: String = {"weight": "heaviest ever", "e1rm": "est. 1RM", "reps_at_weight": "most reps at this weight"}.get(k, k)
		_log("[color=gold][b]PR![/b] %s: %s %.1f[/color]" % [GSData.lift(l)["name"], label, v])
		stage.show_popup("PR!"))
	sim.comedy_event.connect(func(_id, text): _log("[i]%s[/i]" % text))
	sim.injured.connect(func(m, d): _log("[color=red]Ouch! %s tweaked, out for %d day(s).[/color]" % [m, d]))
	sim.plateau_detected.connect(func(l, hint): _log("[color=orange]Plateau on %s. %s[/color]" % [GSData.lift(l)["name"], hint]))
	sim.day_started.connect(_on_day)
	sim.clock_changed.connect(func(_h, _l): _refresh())
	sim.done_for_day_changed.connect(func(done):
		if done:
			_log("[color=cyan]You're in bed (%s). %.1f h of sleep if the day ends now.[/color]" % [sim.clock_text(), sim.expected_sleep_hours()]))
	flow.add_player("You", sim)
	flow.waiting_changed.connect(func(n, total, w):
		if sim.done_for_day and w.size() > 0:
			_log("Waiting on %s... (%d/%d done)" % [", ".join(w), n, total]))
	flow.day_flipped.connect(func(d, _r):
		stage.show_popup("DAY %d" % d)
		_reset_crew_bedtimes())
	if sim.load_from_file():
		_log("Loaded your save.")
		if sim.done_for_day:
			sim.end_day()
	else:
		_log("New lifter. Pick a lift, set a weight, press Start set, then use SPACE.")
	_suggest_weight()
	_refresh()


func _build_ui() -> void:
	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	# Left: stats
	stats_label = RichTextLabel.new()
	stats_label.bbcode_enabled = true
	stats_label.custom_minimum_size = Vector2(300, 0)
	stats_label.add_theme_font_size_override("normal_font_size", 13)
	stats_label.add_theme_font_size_override("bold_font_size", 13)
	root.add_child(stats_label)

	# Center: stage + log
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(mid)
	stage = StageScript.new()
	stage.sim = sim
	stage.game = game
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.mouse_filter = Control.MOUSE_FILTER_STOP
	stage.gui_input.connect(_on_stage_input)
	mid.add_child(stage)
	set_label = Label.new()
	mid.add_child(set_label)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.custom_minimum_size = Vector2(0, 150)
	mid.add_child(log_label)

	# Right: controls
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(260, 0)
	root.add_child(right)
	right.add_child(_header("TRAIN"))
	lift_pick = OptionButton.new()
	for id in GSData.LIFTS.keys():
		lift_ids.append(id)
		lift_pick.add_item(GSData.LIFTS[id]["name"])
	lift_pick.item_selected.connect(func(_i): _suggest_weight())
	right.add_child(lift_pick)
	weight_box = SpinBox.new()
	weight_box.min_value = 0
	weight_box.max_value = 500
	weight_box.step = 2.5
	weight_box.suffix = "kg"
	right.add_child(weight_box)
	right.add_child(_button("Start set", _start_set))
	right.add_child(_button("Rack it (end set) [R]", _end_set))
	right.add_child(_button("Auto-train this lift: 3 sets", _auto_train))

	right.add_child(_header("EAT"))
	diet_pick = OptionButton.new()
	for id in GSData.DIET_PHASES.keys():
		diet_ids.append(id)
		diet_pick.add_item(GSData.DIET_PHASES[id]["name"])
	diet_pick.item_selected.connect(func(i):
		sim.set_diet_phase(diet_ids[i])
		_refresh())
	right.add_child(diet_pick)
	food_pick = OptionButton.new()
	for id in GSData.FOODS.keys():
		food_ids.append(id)
		food_pick.add_item("%s (%d kcal, %dg P)" % [GSData.FOODS[id]["name"], GSData.FOODS[id]["kcal"], GSData.FOODS[id]["protein"]])
	right.add_child(food_pick)
	right.add_child(_button("Eat 1", func(): _eat(1)))
	right.add_child(_button("Eat 5 (speed eat)", func(): _eat(5)))

	right.add_child(_header("DAY"))
	right.add_child(_button("Nap (1.5 h)", func(): _activity("nap")))
	right.add_child(_button("Work a shift (4 h)", func(): _activity("job_shift")))
	right.add_child(_button("Game with the crew (1 h)", func(): _activity("hang_out")))
	right.add_child(_button("I'm done: go to bed [N]", _go_to_bed))
	right.add_child(_button("Get back up", func():
		if not sim.set_done_for_day(false):
			_log("You passed out. You're not getting up.")
		_refresh()))
	right.add_child(_button("Toggle fake co-op crew (3 bots)", _toggle_crew))

	right.add_child(_header("FILE"))
	var file_row := HBoxContainer.new()
	right.add_child(file_row)
	file_row.add_child(_button("Save", func():
		_log("Saved." if sim.save_to_file() else "Save failed.")))
	file_row.add_child(_button("Load", func():
		_log("Loaded." if sim.load_from_file() else "No save found.")
		if sim.done_for_day:
			sim.end_day()
		_refresh()))
	file_row.add_child(_button("New", func():
		sim.reset_new_character()
		game.phase = GSRepMinigame.Phase.IDLE
		_log("Fresh start.")
		_suggest_weight()
		_refresh()))


func _header(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 15)
	return l


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE  # keep SPACE for the minigame
	b.pressed.connect(cb)
	return b


func _suggest_weight() -> void:
	var id: String = lift_ids[lift_pick.selected]
	var bar: float = GSData.lift(id)["bar"]
	weight_box.value = maxf(bar, snappedf(sim.base_1rm(id) * 0.7, 2.5))


# --- Training flow -----------------------------------------------------------

func _start_set() -> void:
	if sim.is_set_active():
		return
	var id: String = lift_ids[lift_pick.selected]
	var r := sim.start_set(id, weight_box.value)
	if not r["ok"]:
		_log("[color=red]%s[/color]" % r["reason"])
		return
	_log("Set: %s %.1f kg (%.0f%% of today's max)" % [GSData.lift(id)["name"], weight_box.value, 100.0 * r["relative_intensity"]])
	weight_box.release_focus()
	_begin_rep()


func _begin_rep() -> void:
	var p := sim.next_rep_params()
	game.start(p["difficulty"], p["technique"])
	_refresh()


func _end_set() -> void:
	if not sim.is_set_active():
		return
	game.phase = GSRepMinigame.Phase.IDLE
	next_rep_timer = -1.0
	var s := sim.end_set()
	_log("Set done: %d reps, form %s, stimulus %.1f" % [s["reps"], s["grade"], s["stimulus"]])
	_suggest_weight()
	_refresh()


func _on_rep_finished(result: Dictionary) -> void:
	var p := sim.next_rep_params()
	if p.get("impossible", false):
		result["success"] = false
	var c := sim.commit_rep(result)
	if result["success"]:
		_log("Rep %d: form %d%%" % [c["reps"], int(result["form"] * 100.0)])
	else:
		stage.shake = 1.0
	if c["set_over"]:
		_end_set()
	else:
		next_rep_timer = 0.5
	_refresh()


func _auto_train() -> void:
	var id: String = lift_ids[lift_pick.selected]
	for i in range(3):
		var s := sim.auto_set(id, weight_box.value, 10, 0.7)
		if not s["ok"]:
			_log("[color=red]%s[/color]" % s["reason"])
			break
		_log("Auto set: %d reps, form %s" % [s["reps"], s["grade"]])
	_refresh()


func _process(delta: float) -> void:
	game.update(delta)
	_tick_crew(delta)
	if next_rep_timer > 0.0:
		next_rep_timer -= delta
		if next_rep_timer <= 0.0 and sim.is_set_active():
			_begin_rep()
	if Engine.get_process_frames() % 10 == 0:
		_refresh_set_label()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo:
		if event.keycode == KEY_SPACE:
			if event.pressed:
				game.press()
			else:
				game.release()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_R and event.pressed:
			_end_set()
		elif event.keycode == KEY_N and event.pressed:
			_go_to_bed()


func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			game.press()
		else:
			game.release()


# --- Food and sleep ----------------------------------------------------------

func _eat(n: int) -> void:
	var id: String = food_ids[food_pick.selected]
	var r := sim.eat(id, n, 0.6)
	if r["eaten"] > 0:
		_log("Ate %d x %s." % [r["eaten"], GSData.food(id)["name"]])
	else:
		_log("You can't. Not one more bite.")
	_refresh()


func _activity(id: String) -> void:
	var r := sim.do_activity(id)
	if not r["ok"]:
		_log("[color=red]%s[/color]" % r["reason"])
	_refresh()


func _go_to_bed() -> void:
	game.phase = GSRepMinigame.Phase.IDLE
	next_rep_timer = -1.0
	sim.set_done_for_day(true)  # GSDayFlow flips the day once everyone is in bed
	_suggest_weight()
	_refresh()


func _toggle_crew() -> void:
	crew_on = not crew_on
	if crew_on:
		for n in ["Dave", "Mike", "Big Tony"]:
			var bot := GymSim.new()
			crew[n] = {"sim": bot, "bedtime": 0.0}
			flow.add_player(n, bot)
		_reset_crew_bedtimes()
		_log("Crew joined: Dave, Mike, Big Tony. The day only ends when all of you are in bed.")
	else:
		for n in crew.keys():
			flow.remove_player(n)
		crew.clear()
		_log("Crew left.")


func _reset_crew_bedtimes() -> void:
	for n in crew.keys():
		crew[n]["bedtime"] = randf_range(21.0, 25.5)


## Bots live their day only while you are in bed, one hour per half second,
## so you can see the "waiting on..." part of the co-op rule.
func _tick_crew(delta: float) -> void:
	if not crew_on or not sim.done_for_day:
		return
	crew_tick += delta
	if crew_tick < 0.5:
		return
	crew_tick = 0.0
	for n in crew.keys():
		var bot: GymSim = crew[n]["sim"]
		if bot.done_for_day:
			continue
		if bot.hour < sim.hour:
			bot.pass_time(sim.hour - bot.hour)  # catch up to your bedtime
		elif bot.hour >= float(crew[n]["bedtime"]):
			_log("%s goes to bed at %s." % [n, bot.clock_text()])
			bot.set_done_for_day(true)
			return
		else:
			bot.do_activity("set" if randf() < 0.5 else "hang_out")


func _on_day(d: int, rep: Dictionary) -> void:
	var grown := []
	for g in rep["growth"].keys():
		if float(rep["growth"][g]) > 0.002:
			grown.append(g)
	_log("[b]Day %d.[/b] Calories %+.0f vs need, bodyweight %+.2f kg. %s" % [
		d, rep["kcal_balance"], rep["bodyweight_change_kg"],
		("Grew: " + ", ".join(grown)) if grown.size() > 0 else "No growth (train, eat protein, sleep)."])


# --- Read-outs ---------------------------------------------------------------

func _refresh_set_label() -> void:
	if sim.is_set_active():
		var p := sim.next_rep_params()
		var feel := "easy"
		if p["difficulty"] > 0.8:
			feel = "GRINDING"
		elif p["difficulty"] > 0.5:
			feel = "hard"
		elif p["difficulty"] > 0.2:
			feel = "working"
		set_label.text = "  Next rep feels: %s   (SPACE to lift, R to rack)" % feel
	elif sim.done_for_day:
		var w := flow.waiting_on()
		set_label.text = "  In bed. " + ("Waiting on " + ", ".join(w) + "..." if w.size() > 0 else "")
	else:
		set_label.text = "  No set running.  N = go to bed"


func _refresh() -> void:
	var st := sim.get_stats()
	var n: Dictionary = st["nutrition"]
	var t := "[b]Day %d  %s[/b]" % [st["day"], st["clock"]]
	if sim.done_for_day:
		t += "  [color=cyan]IN BED[/color]\n"
	else:
		t += "  %.1f h left (%d sets)\n" % [sim.hours_until_bedtime(), mini(sim.actions_left("set"), int(sim.hours_until_bedtime() / 0.5))]
	t += "Energy %d  Mood %d\n" % [st["energy"], st["mood"]]
	t += "Bodyweight %.1f kg  Fat %.1f%%\n\n" % [st["bodyweight_kg"], st["body_fat_pct"]]
	t += "[b]Food (%s)[/b]\n" % GSData.DIET_PHASES[n["diet_phase"]]["name"]
	t += "kcal %d / %d\nprotein %d / %d g\n" % [n["kcal"], n["kcal_target"], n["protein"], n["protein_target"]]
	t += "stomach %d%% (cap %d%%)  bloat %d\n" % [n["stomach"] * 100, n["stomach_capacity"] * 100, n["bloat"]]
	t += "chicken today %.0f  lifetime %.0f\n\n" % [n["chicken_today"], n["chicken_total"]]
	t += "[b]Muscles[/b]  size / fatigue\n"
	for g in GSData.MUSCLES:
		var m: Dictionary = st["muscles"][g]
		var bar := "|".repeat(int(float(m["mass"]) * 20.0))
		var inj := " [color=red]INJ[/color]" if int(m["injury_days"]) > 0 else ""
		t += "%-10s %3d%% %s  f%d%s\n" % [g, float(m["mass"]) * 100.0, bar, m["fatigue"], inj]
	t += "\n[b]Lifts[/b]  1RM / best\n"
	for id in st["lifts"].keys():
		var L: Dictionary = st["lifts"][id]
		t += "%s: %.0f / %.0f kg  %s\n" % [L["name"], L["1rm"], L["best_e1rm"], "*".repeat(int(L["technique"]))]
	stats_label.text = t
	diet_pick.select(diet_ids.find(sim.diet_phase))
	_refresh_set_label()


func _log(s: String) -> void:
	log_label.append_text(s + "\n")
