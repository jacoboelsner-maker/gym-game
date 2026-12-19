class_name RepMeter
extends Control
## Draws the controller-style rep (TapLift) and adds the feel: button prompts that
## swap between keys and Xbox buttons, a shaking bar at the sticking point,
## controller rumble, red face, camera shake.
## One instruction at a time: the button, one big word, one small line.
## Between reps it asks: A another rep, or B finish the set.

const INK := Color(0.08, 0.05, 0.12)
const ZONE := Color(0.3, 0.95, 0.4, 0.85)
const STICK := Color(1.0, 0.45, 0.2, 0.35)
var game: GSRepMinigame
var title := ""
var player: Node3D            # optional: for red face / jiggle while grinding
var reps := 0                 # reps done this set (gym_game sets it)
var reps_left := 3.0          # sim's guess of good reps left (reps in reserve)
var waiting := false          # between reps: A another rep, B finish the set
var _rumble_t := 0.0
var _shake_t := 0.0
var _was_struggling := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if game is TapLift:
		(game as TapLift).tapped.connect(_on_tap)
		(game as TapLift).locked_out.connect(_on_lockout)


func _process(delta: float) -> void:
	queue_redraw()
	var tl := game as TapLift
	if tl == null or tl.phase != GSRepMinigame.Phase.LIFT:
		if _was_struggling:
			Pad.stop_rumble()
		_was_struggling = false
		return
	# Grinding: rumble in pulses, red face, little camera shake.
	_rumble_t -= delta
	if tl.shake > 0.15 and _rumble_t <= 0.0:
		_rumble_t = 0.1
		Pad.rumble(0.25 + 0.5 * tl.shake, 0.6 * tl.shake, 0.14)
	if tl.struggling and not _was_struggling:
		Audio.play(&"max_effort_grunt", null, {"volume_db": -6.0})  # was a typo ("grunt_strain" is not an event), so it never played
	_was_struggling = tl.struggling
	if player and "body" in player and player.body:
		player.body.redness = maxf(player.body.redness, tl.shake)
	_shake_t -= delta
	if tl.shake > 0.3 and _shake_t <= 0.0:
		_shake_t = 0.2
		var pol := _polish()
		if pol:
			pol.camera_fx.shake(0.05 * tl.shake)


func _on_tap(good: bool) -> void:
	if good:
		Pad.rumble(0.18, 0.0, 0.05)
	else:
		Pad.rumble(0.0, 0.4, 0.15)


func _on_lockout() -> void:
	Pad.rumble(0.6, 0.3, 0.18)
	if player and "body" in player and player.body:
		player.body.kick_jiggle(Vector3(0, 1.0, 0))


func _polish() -> Node:
	var g := get_parent().get_parent() if get_parent() else null
	return g.get_node_or_null("Polish") if g else null


func _draw() -> void:
	if game == null:
		return
	var tl := game as TapLift
	if tl == null or (tl.phase == GSRepMinigame.Phase.IDLE and not waiting):
		return
	if get_child_count() > 0:
		return   # the how-to card is up
	var f := get_theme_default_font()
	var alt := tl.style == TapLift.Style.ALTERNATE
	var lift_on := tl.phase == GSRepMinigame.Phase.LIFT
	var lower_on := tl.phase == GSRepMinigame.Phase.LOWER
	# Left side, under the stats card: clear of the goals board and the tips box.
	var h := clampf(size.y * 0.34, 230.0, 360.0)
	var origin := Vector2(70, size.y * 0.36)
	var jitter := Vector2(sin(tl.t * 61.0), cos(tl.t * 47.0)) * 6.0 * tl.shake if lift_on else Vector2.ZERO
	var panel := Rect2(origin - Vector2(22, 70), Vector2(400, h + 150))
	draw_rect(panel, Color(0.1, 0.06, 0.18, 0.82))
	draw_rect(panel, INK, false, 4.0)
	draw_string(f, origin + Vector2(0, -38), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
	_label(f, origin + Vector2(0, -8), "REP %d" % (reps + (0 if waiting else 1)), 26, Color(1, 0.84, 0.4))

	# --- bar path: bottom to the TOP line, the bar rides it up and back down
	var w := 64.0
	var track := Rect2(origin + Vector2(0, 14) + jitter * 0.5, Vector2(w, h))
	draw_rect(track, Color(0.2, 0.2, 0.25))
	if tl.difficulty > 0.45 and lift_on:
		var sy := track.position.y + h * (1.0 - TapLift.STICK_TO)
		draw_rect(Rect2(track.position.x, sy, w, h * (TapLift.STICK_TO - TapLift.STICK_FROM)), STICK)
	draw_rect(Rect2(track.position.x, track.position.y - 4, w, 10), ZONE)
	draw_string(f, track.position + Vector2(w + 6, 8), "TOP", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ZONE)
	var bar_v := 0.0 if waiting else clampf(tl.bar, 0.0, 1.0)
	var by := track.position.y + h * (1.0 - bar_v) + jitter.y
	var plate_c := Color(1, 0.9, 0.2).lerp(Color(1, 0.35, 0.25), tl.shake)
	if lower_on:
		plate_c = Color(0.45, 0.75, 1.0) if tl.lower_held else Color(1, 0.4, 0.3)
	draw_rect(Rect2(track.position.x - 16 + jitter.x, by - 8, w + 32, 16), plate_c)
	draw_rect(Rect2(track.position.x - 26 + jitter.x, by - 18, 12, 36), INK)
	draw_rect(Rect2(track.position.x + w + 14 + jitter.x, by - 18, 12, 36), INK)
	draw_rect(track, INK, false, 3.0)
	# Direction arrow on the track: up while pushing, down while lowering.
	var ax := track.position.x + w * 0.5
	var bob := fmod(tl.t * 1.6, 1.0)
	if lift_on:
		_arrow(Vector2(ax, by - 30 - 20 * bob), -1.0, Color(1, 1, 1, 0.8 * (1.0 - bob)))
	elif lower_on and tl.lower_held:
		_arrow(Vector2(ax, by + 30 + 20 * bob), 1.0, Color(0.6, 0.85, 1.0, 0.9 * (1.0 - bob)))

	# --- one big instruction: the button to press and what to do with it
	var mx := origin.x + w + 50
	var gpos := Vector2(mx, origin.y + 30)
	var verb := ""
	var verb_c := Color(1, 0.95, 0.6)
	var sub := ""
	if waiting:
		_label(f, gpos + Vector2(0, 18), "NICE REP!", 30, Color(0.55, 1, 0.5))
		var y0 := gpos.y + 50
		var gw := Pad.draw_glyph(self, "@lift_push", Vector2(mx, y0), 50.0, false, true)
		_label(f, Vector2(mx + gw + 12, y0 + 36), "ANOTHER REP", 22, Color.WHITE)
		gw = Pad.draw_glyph(self, "@lift_rack", Vector2(mx, y0 + 64), 50.0, false, true)
		_label(f, Vector2(mx + gw + 12, y0 + 100), "FINISH SET", 22, Color.WHITE)
		var how := "Plenty left in you." if reps_left >= 3.0 else ("Maybe %d more in you." % maxi(1, int(round(reps_left))) if reps_left >= 0.5 else "The next one might beat you!")
		_label(f, Vector2(mx, y0 + 160), how, 18, Color(1, 0.6, 0.45) if reps_left < 0.5 else Color(0.85, 0.85, 0.95))
		return
	match tl.phase:
		GSRepMinigame.Phase.BRACE:
			Pad.draw_glyph(self, "@lift_push" if not alt else "@lift_left", gpos, 58.0, false, true)
			verb = "GET SET..."
		GSRepMinigame.Phase.LIFT:
			if alt:
				var next := 0 if tl.last_side != 0 else 1
				var wq := Pad.draw_glyph(self, "@lift_left", gpos + (Vector2(0, -10) if next == 0 else Vector2.ZERO), 58.0 + (8.0 if next == 0 else 0.0), next != 0, true)
				Pad.draw_glyph(self, "@lift_right", gpos + Vector2(wq + 16, 0) + (Vector2(0, -10) if next == 1 else Vector2.ZERO), 58.0 + (8.0 if next == 1 else 0.0), next != 1, true)
				verb = "LEFT, RIGHT!"
				sub = "tap them one after the other"
			else:
				Pad.draw_glyph(self, "@lift_push", gpos + jitter * 0.6, 58.0 + 10.0 * tl.tap_flash, tl.tap_flash > 0.5, true)
				verb = "MASH IT!"
				sub = "tap fast to push it to the TOP"
			if tl.struggling:
				verb = "STUCK! FASTER!"
				verb_c = Color(1, 0.4, 0.3)
			elif tl.stamina < 0.25:
				verb = "OUT OF BREATH!"
				verb_c = Color(1, 0.4, 0.3)
		GSRepMinigame.Phase.LOWER:
			Pad.draw_glyph(self, "@lift_push", gpos, 58.0, tl.lower_held, true)
			if tl._phase_t < TapLift.LOCKOUT_PAUSE:
				verb = "TOP!"
				verb_c = Color(0.55, 1, 0.5)
			elif tl.lower_held:
				verb = "HOLD..."
				sub = "keep holding, it comes down slowly"
				verb_c = Color(0.6, 0.85, 1.0)
			elif tl.drop_time > 0.0:
				verb = "IT'S FALLING!"
				sub = "HOLD the button to catch it"
				verb_c = Color(1, 0.4, 0.3)
			else:
				verb = "NOW HOLD IT"
				sub = "hold the button to lower the bar"
	var vs := 34 if tl.struggling else 30
	_label(f, gpos + Vector2(0, 100) + jitter * 0.4, verb, vs, verb_c)
	if sub != "":
		_label(f, gpos + Vector2(0, 128), sub, 16, Color(0.85, 0.85, 0.95))
	if tl.fumble_flash > 0.0:
		_label(f, gpos + Vector2(150, 20 - 30 * (1.0 - tl.fumble_flash)), "FUMBLE!", 24, Color(1, 0.5, 0.8, tl.fumble_flash))

	# --- breath (rep stamina): runs out while you push
	var y := gpos.y + 170
	var mw := 210.0
	draw_string(f, Vector2(mx, y - 6), "BREATH", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE if lift_on else Color(1, 1, 1, 0.4))
	draw_rect(Rect2(mx, y, mw, 16), Color(0.2, 0.2, 0.25))
	var gas_c := Color(0.95, 0.25, 0.2).lerp(Color(0.35, 0.8, 1.0), clampf(tl.stamina * 1.4, 0.0, 1.0))
	draw_rect(Rect2(mx, y, mw * tl.stamina, 16), gas_c)
	draw_rect(Rect2(mx, y, mw, 16), INK, false, 2.0)

	# --- finish the set any time
	var ry := y + 40
	var rw := Pad.draw_glyph(self, "@lift_rack", Vector2(mx, ry), 30.0, false, true)
	draw_string(f, Vector2(mx + rw + 10, ry + 22), "finish set", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.8, 0.8, 0.9))


func _arrow(tip: Vector2, dir: float, c: Color) -> void:
	var pts := PackedVector2Array([tip, tip + Vector2(-14, -16 * dir), tip + Vector2(14, -16 * dir)])
	draw_colored_polygon(pts, c)


func _label(f: Font, pos: Vector2, text: String, fs: int, c: Color) -> void:
	draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, INK)
	draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
