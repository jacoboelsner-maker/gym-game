class_name RepMeter
extends Control
## Draws the controller-style rep (TapLift) and adds the feel: button prompts that
## swap between keys and Xbox buttons, a shaking bar at the sticking point,
## controller rumble, red face, camera shake.

const INK := Color(0.08, 0.05, 0.12)
const ZONE := Color(0.3, 0.95, 0.4, 0.85)
const STICK := Color(1.0, 0.45, 0.2, 0.35)
var game: GSRepMinigame
var title := ""
var player: Node3D            # optional: for red face / jiggle while grinding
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
	if game == null or game.phase == GSRepMinigame.Phase.IDLE:
		return
	var tl := game as TapLift
	if tl == null:
		return
	var f := get_theme_default_font()
	var alt := tl.style == TapLift.Style.ALTERNATE
	# Left side, under the stats card: clear of the goals board and the tips box.
	var h := clampf(size.y * 0.36, 220.0, 380.0)
	var origin := Vector2(70, size.y * 0.36)
	var jitter := Vector2(sin(tl.t * 61.0), cos(tl.t * 47.0)) * 6.0 * tl.shake
	var panel := Rect2(origin - Vector2(22, 56), Vector2(350, maxf(h, 330.0) + 90))
	draw_rect(panel, Color(0.1, 0.06, 0.18, 0.78))
	draw_rect(panel, INK, false, 4.0)
	draw_string(f, origin + Vector2(0, -30), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)

	# --- bar path: chest (bottom) to lockout (top)
	var w := 64.0
	var track := Rect2(origin + jitter * 0.5, Vector2(w, h))
	draw_rect(track, Color(0.2, 0.2, 0.25))
	if tl.difficulty > 0.45:
		var sy := track.position.y + h * (1.0 - TapLift.STICK_TO)
		draw_rect(Rect2(track.position.x, sy, w, h * (TapLift.STICK_TO - TapLift.STICK_FROM)), STICK)
	draw_rect(Rect2(track.position.x, track.position.y - 4, w, 10), ZONE)
	draw_string(f, track.position + Vector2(0, -8), "LOCKOUT", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ZONE)
	var by := track.position.y + h * (1.0 - clampf(tl.bar, 0.0, 1.0)) + jitter.y
	var plate_c := Color(1, 0.9, 0.2).lerp(Color(1, 0.35, 0.25), tl.shake)
	draw_rect(Rect2(track.position.x - 16 + jitter.x, by - 8, w + 32, 16), plate_c)
	draw_rect(Rect2(track.position.x - 26 + jitter.x, by - 18, 12, 36), INK)
	draw_rect(Rect2(track.position.x + w + 14 + jitter.x, by - 18, 12, 36), INK)
	draw_rect(track, INK, false, 3.0)

	# --- gas tank (stamina)
	var mx := origin.x + w + 34
	var mw := 200.0
	var y := origin.y + 24
	draw_string(f, Vector2(mx, y - 6), "GAS TANK", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	draw_rect(Rect2(mx, y, mw, 18), Color(0.2, 0.2, 0.25))
	var gas_c := Color(0.95, 0.25, 0.2).lerp(Color(0.35, 0.95, 0.45), clampf(tl.stamina * 1.4, 0.0, 1.0))
	draw_rect(Rect2(mx, y, mw * tl.stamina, 18), gas_c)
	draw_rect(Rect2(mx, y, mw, 18), INK, false, 2.0)

	# --- lowering meter (shown in the lower phase)
	y += 56
	var lt := GSRepMinigame.LOWER_TARGET_SEC
	var lmax := lt + GSRepMinigame.LOWER_TOLERANCE_SEC
	var lower_on := tl.phase == GSRepMinigame.Phase.LOWER
	draw_string(f, Vector2(mx, y - 6), "LOWER", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE if lower_on else Color(1, 1, 1, 0.35))
	draw_rect(Rect2(mx, y, mw, 18), Color(0.2, 0.2, 0.25))
	draw_rect(Rect2(mx + mw * (lt - 0.25) / lmax, y, mw * 0.5 / lmax, 18), ZONE if lower_on else Color(ZONE, 0.3))
	draw_rect(Rect2(mx, y, mw * clampf(tl.lower_time / lmax, 0.0, 1.0), 18), Color(0.4, 0.6, 1.0, 0.85))
	draw_rect(Rect2(mx, y, mw, 18), INK, false, 2.0)

	# --- the big button prompt
	y += 48
	var gh := 58.0 + 10.0 * tl.tap_flash
	var gpos := Vector2(mx, y)
	match tl.phase:
		GSRepMinigame.Phase.LIFT:
			if alt:
				var next := 0 if tl.last_side != 0 else 1
				var wq := Pad.draw_glyph(self, "@lift_left", gpos + (Vector2(0, -8) if next == 0 else Vector2.ZERO), 58.0, next != 0, true)
				Pad.draw_glyph(self, "@lift_right", gpos + Vector2(wq + 16, 0) + (Vector2(0, -8) if next == 1 else Vector2.ZERO), 58.0, next != 1, true)
				_label(f, gpos + Vector2(0, 86), "ALTERNATE!", 20, Color(1, 0.95, 0.6))
			else:
				Pad.draw_glyph(self, "@lift_push", gpos + jitter * 0.6, gh, tl.tap_flash > 0.5)
				_label(f, gpos + Vector2(0, 86), "MASH!" if not tl.struggling else "MASH!!!", 22, Color(1, 0.95, 0.6))
		GSRepMinigame.Phase.LOWER:
			Pad.draw_glyph(self, "@lift_push", gpos, 58.0, tl.lower_held)
			_label(f, gpos + Vector2(0, 86), "HOLD, let go in the green", 18, Color(1, 0.95, 0.6))
		_:
			Pad.draw_glyph(self, "@lift_push", gpos, 58.0, false)
	var hint := tl.hint()
	var hint_size := 34 if tl.struggling else 28
	_label(f, gpos + Vector2(0, 132) + jitter, hint, hint_size, Color(1, 0.4, 0.3) if tl.struggling or tl.stamina < 0.25 else Color.WHITE)
	if tl.fumble_flash > 0.0:
		_label(f, gpos + Vector2(110, 20 - 30 * (1.0 - tl.fumble_flash)), "FUMBLE!", 24, Color(1, 0.5, 0.8, tl.fumble_flash))

	# --- rack it
	var ry := gpos.y + 170
	var rw := Pad.draw_glyph(self, "@lift_rack", Vector2(mx, ry), 30.0)
	draw_string(f, Vector2(mx + rw + 10, ry + 22), "rack it", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.8, 0.8, 0.9))


func _label(f: Font, pos: Vector2, text: String, fs: int, c: Color) -> void:
	draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, INK)
	draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
