class_name PolishSoundTouches
extends Node
## Small, quiet, slightly goofy sounds for moments that used to be silent.
## Jacob's brief (2026-12-19): "subtle, slightly funny, nothing overstimulating".
##
## Rules this file keeps:
##   - only listens to signals; changes no rules or numbers
##   - every sound here is quiet (see the "Soft comedy layer" block in
##     modules/audio/audio/audio_events.gd, which is where loudness is tuned)
##   - long cooldowns there, so mashing never stacks into noise
##
##   bar comes off the rack ........ low, quiet clink
##   bar goes back in the rack ..... soft clunk
##   wrong-side tap (fumble) ....... tiny rubber squeak
##   failed rep .................... little "wah-wahh"
##   got hurt ...................... slide whistle down
##   new random event / goal done .. soft "boo-boop"
##   plate club reached ............ small kazoo "doot-doot-doo"
##   picked something up / got up .. soft pop
##   heavy landing ................. muffled thud
##   "done for the day" (N) ........ a yawn
##   sleeping (polish sleep screen) . snores (played by PolishSleepSequence)

var polish: GamePolish


func _init(owner_polish: GamePolish = null) -> void:
	polish = owner_polish
	name = "SoundTouches"


func _ready() -> void:
	var game: Node = polish.game if polish else get_parent()
	if game == null:
		return
	var sim = game.get("sim")
	if sim is GymSim:
		sim.set_started.connect(func(_l, _w): _play(&"bar_unrack", true))
		sim.set_finished.connect(func(s: Dictionary):
			if int(s.get("reps", 0)) > 0:
				_play(&"bar_rack", true))
		sim.injured.connect(func(_m, _d): _play(&"ouch_slide", true))
	var mg = game.get("mg")
	if mg is TapLift:
		(mg as TapLift).tapped.connect(func(good: bool):
			if not good:
				_play(&"tap_fumble"))
	if mg is GSRepMinigame:
		(mg as GSRepMinigame).rep_finished.connect(func(r: Dictionary):
			if not bool(r.get("success", true)):
				_play(&"sad_womp"))
	var life = game.get("life")
	if life is DayLife:
		life.event_fired.connect(func(_e): _play(&"notice_boop"))
		life.club_reached.connect(func(_c): _play(&"small_win_toot"))
	var pl = game.get("player")
	if pl is ChaosPlayer:
		pl.recovered.connect(func(): _play(&"soft_pop", true))
		pl.picked_up.connect(func(_p): _play(&"soft_pop", true))
		var body = pl.get("body")
		if body and body.get("motion") and body.motion.has_signal("landed"):
			body.motion.landed.connect(func(speed: float):
				if speed > 5.5 and not pl.is_ragdoll:
					_play(&"soft_land", true))
	UiBus.ui_sound.connect(func(kind: String):
		if kind == "goal":
			_play(&"notice_boop"))
	UiBus.day_done_requested.connect(func(done: bool):
		if done:
			_play(&"yawn", true))


func _play(event: StringName, at_player := false) -> void:
	var pos: Variant = null
	if at_player and polish:
		var p := polish.player()
		if p is Node3D and p.is_inside_tree():
			pos = (p as Node3D).global_position
	Audio.play(event, pos)
