extends Node
## Checks the quiet "sound touches" (game/polish/sound_touches.gd): every new
## sound is generated, stays quiet, and the game moments really trigger them.
## Run: godot --headless --path . res://tests/sound_touches_test.tscn

const NEW_EVENTS := [&"bar_unrack", &"bar_rack", &"tap_fumble", &"sad_womp", &"ouch_slide",
	&"soft_pop", &"notice_boop", &"small_win_toot", &"yawn", &"snore", &"soft_land"]

var fails := 0
var heard: Array[StringName] = []


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	for ev in NEW_EVENTS:
		var cfg: Dictionary = Audio.events.get(ev, {})
		check(not cfg.is_empty(), "%s is in the sound table" % ev)
		check(float(cfg.get("volume_db", 0.0)) <= -12.0, "%s is quiet (%.0f dB)" % [ev, cfg.get("volume_db", 0.0)])
		check(not (Audio._streams.get(ev, []) as Array).is_empty(), "%s was generated" % ev)
	for s in [&"squeak", &"womp", &"slide_up", &"slide_down", &"pop", &"boop", &"toot", &"yawn", &"snore", &"clunk"]:
		var buf := GymSfxSynth.generate(s, 1)
		check(buf.size() > 100 and buf.size() < GymDsp.RATE * 2, "%s is short (%.2fs)" % [s, buf.size() / float(GymDsp.RATE)])

	var game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://sound_touches_test.json"
	game.shop_save_path = "user://sound_touches_test_shop.json"
	for p in [game.save_path, game.shop_save_path, "user://sound_touches_test_swolelord.json", "user://sound_touches_test_events.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().root.add_child(game)
	for i in 10:
		await get_tree().process_frame
	check(game.find_child("SoundTouches", true, false) != null, "sound touches are hooked into the gym")
	Audio.event_played.connect(func(e): heard.append(e))

	# A real little set: unrack, one good rep, one failed rep, rack it.
	game._set_lift = "curl"
	game._set_anim = "curl"
	await _expect(&"bar_unrack", func(): game.sim.start_set("curl", 10.0))
	await _expect(&"tap_fumble", func(): (game.mg as TapLift).tapped.emit(false))
	game.mg.rep_finished.emit({"success": true, "form": 0.9, "difficulty": 0.3})
	heard.clear()
	game.mg.rep_finished.emit({"success": false, "form": 0.4, "difficulty": 0.9})
	game._end_set()   # (a failed rep may already have ended the set)
	await get_tree().process_frame
	check(heard.has(&"sad_womp"), "sad_womp plays")
	check(heard.has(&"bar_rack"), "bar_rack plays (%s reps)" % game.last_set.get("reps", "?"))
	await _expect(&"ouch_slide", func(): game.sim.injured.emit("chest", 2))
	await _expect(&"notice_boop", func(): UiBus.ui_sound.emit("goal"))
	await _expect(&"small_win_toot", func(): game.life.club_reached.emit({}))
	await _expect(&"soft_pop", func(): game.player.recovered.emit())
	await _expect(&"soft_land", func(): game.player.body.motion.landed.emit(8.0))
	heard.clear()
	game.player.body.motion.landed.emit(2.0)
	check(not heard.has(&"soft_land"), "a normal little hop does not thud")
	# Mashing the wrong button does not stack squeaks.
	heard.clear()
	for i in 10:
		(game.mg as TapLift).tapped.emit(false)
	check(heard.count(&"tap_fumble") <= 1, "10 fast fumbles make at most one squeak (%d)" % heard.count(&"tap_fumble"))

	# Last, because calling it a day flips the day.
	await _expect(&"yawn", func(): UiBus.day_done_requested.emit(true))

	print("RESULT: ", "OK" if fails == 0 else "FAILED", " (%d failure(s))" % fails)
	get_tree().quit(1 if fails > 0 else 0)


func _expect(ev: StringName, trigger: Callable) -> void:
	heard.clear()
	trigger.call()
	await get_tree().process_frame
	check(heard.has(ev), "%s plays" % ev)
