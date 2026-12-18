extends Node
## Checks the controller-style rep (game/lifting/tap_lift.gd) with fake button mashing.
## Run: godot --headless --path . res://tests/tap_lift_test.tscn

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


## Plays one rep. taps_per_sec on A (or alternating sides), then holds to lower for hold_sec.
func play(d: float, taps_per_sec: float, style := TapLift.Style.MASH, hold_sec := 1.2, same_side := false) -> Dictionary:
	var g := TapLift.new()
	g.style = style
	g.start(d, 3.0)
	var dt := 1.0 / 60.0
	var next_tap := 0.0
	var side := 0
	var lift_time := 0.0
	var guard := 0
	while g.phase != GSRepMinigame.Phase.DONE and guard < 60 * 30:
		guard += 1
		if g.phase == GSRepMinigame.Phase.LIFT:
			lift_time += dt
			next_tap -= dt
			if taps_per_sec > 0.0 and next_tap <= 0.0:
				# A human's mash is a bit uneven.
				next_tap = (1.0 / taps_per_sec) * randf_range(0.85, 1.15)
				if style == TapLift.Style.MASH:
					g.press()
					g.release()
				else:
					g.press_side(side)
					if not same_side:
						side = 1 - side
		elif g.phase == GSRepMinigame.Phase.LOWER and g._phase_t >= TapLift.LOCKOUT_PAUSE and not g.lower_held and g.lower_time == 0.0:
			g.press()
		elif g.phase == GSRepMinigame.Phase.LOWER and g.lower_held and g.lower_time >= hold_sec:
			g.release()
		g.update(dt)
	var r := g.result.duplicate()
	r["lift_time"] = lift_time
	r["fumbles"] = g.fumbles
	r["gassed"] = g.gassed
	return r


func _ready() -> void:
	seed(7)
	var easy := play(0.1, 8.0)
	check(easy["success"] and easy["form"] > 0.75, "warmup at 8 taps/s: clean rep, form %.2f in %.1fs" % [easy["form"], easy["lift_time"]])
	check(easy["lift_time"] < 3.0, "warmups are quick (%.1fs)" % easy["lift_time"])
	var grind := play(0.95, 9.0)
	check(grind["success"], "near failure at 9 taps/s: a long grind still makes it (%.1fs, form %.2f)" % [grind["lift_time"], grind["form"]])
	check(grind["lift_time"] > easy["lift_time"] * 1.4, "heavy reps take longer than warmups")
	var weak := play(0.95, 5.0)
	check(not weak["success"], "near failure at 5 taps/s: the bar wins")
	var none := play(1.0, 0.0)
	check(not none["success"] and none["gassed"], "not tapping at all on a max rep fails")
	var ugly := play(0.4, 2.0)
	check(ugly["success"] and ugly["lift"] <= 0.25, "light weight, lazy tapping: ugly rep that still counts (lift %.2f)" % ugly["lift"])
	var alt := play(0.3, 8.0, TapLift.Style.ALTERNATE)
	check(alt["success"] and alt["fumbles"] == 0, "curl: alternating hands locks out (%.1fs)" % alt["lift_time"])
	var fumble := play(0.3, 8.0, TapLift.Style.ALTERNATE, 1.2, true)
	check(fumble["fumbles"] > 5 and fumble["lift"] <= 0.25, "curl: same hand every time fumbles (%d fumbles)" % fumble["fumbles"])
	var drop := play(0.2, 8.0, TapLift.Style.MASH, 0.05)
	check(drop["success"] and drop["dropped"] and drop["lower"] < 0.2, "letting go right away drops the bar")
	check(TapLift.style_for("curl") == TapLift.Style.ALTERNATE and TapLift.style_for("bench") == TapLift.Style.MASH, "curls/rows alternate, the rest mash")
	var keys := ["success", "form", "brace", "lift", "lower", "dropped", "difficulty"]
	check(keys.all(func(k): return easy.has(k)), "result has the same fields the sim expects")
	print("tuning: time to lockout at 8 taps/s")
	for d in [0.0, 0.25, 0.5, 0.75, 0.9]:
		var r := play(d, 8.0)
		print("  difficulty %.2f -> %s in %.1fs, form %.2f" % [d, "made it" if r["success"] else "FAILED", r["lift_time"], r["form"]])
	print("RESULT: %s (%d failure(s))" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(0 if fails == 0 else 1)
