extends Control
## Placeholder art: a blob-person whose shapes follow the body snapshot, plus
## the rep minigame meters. Everything is drawn with primitives, no assets.

var sim: GymSim
var game: GSRepMinigame
var popup_text := ""
var popup_time := 0.0
var shake := 0.0

const SKIN := Color(0.96, 0.76, 0.6)
const OUTLINE := Color(0.15, 0.1, 0.1)
const SHORTS := Color(0.2, 0.35, 0.8)
const ZONE := Color(0.3, 0.9, 0.4, 0.8)


func show_popup(text: String) -> void:
	popup_text = text
	popup_time = 1.6


func _process(delta: float) -> void:
	popup_time = maxf(0.0, popup_time - delta)
	shake = maxf(0.0, shake - delta * 3.0)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.93, 0.9, 0.84))
	draw_rect(Rect2(0, size.y * 0.82, size.x, size.y * 0.18), Color(0.55, 0.5, 0.45))
	if sim == null:
		return
	var snap := sim.get_body_snapshot()
	var center := Vector2(size.x * 0.36, size.y * 0.5)
	if game and game.phase == GSRepMinigame.Phase.LIFT:
		center.x += sin(game.t * 40.0) * 6.0 * game.difficulty * game.difficulty
	center.x += sin(Time.get_ticks_msec() * 0.05) * 8.0 * shake
	_draw_body(center, snap)
	_draw_minigame(Vector2(size.x - 80, size.y * 0.08), Vector2(50, size.y * 0.55))
	if popup_time > 0.0:
		var f := get_theme_default_font()
		var s := 56 + int(20.0 * popup_time)
		var col := Color(1, 0.85, 0.1, minf(1.0, popup_time))
		draw_string_outline(f, Vector2(size.x * 0.12, size.y * 0.18), popup_text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, 8, OUTLINE)
		draw_string(f, Vector2(size.x * 0.12, size.y * 0.18), popup_text, HORIZONTAL_ALIGNMENT_LEFT, -1, s, col)


func _m(snap: Dictionary, g: String) -> float:
	return float(snap["muscle"][g]) + 0.35 * float(snap["pump"][g])


func _draw_body(c: Vector2, snap: Dictionary) -> void:
	var fat: float = snap["body_fat"]
	var bloat: float = snap["bloat"]
	var shoulders := 70.0 + 70.0 * _m(snap, "shoulders") + 40.0 * _m(snap, "back")
	var waist := 55.0 + 60.0 * fat + 20.0 * _m(snap, "core")
	var belly := 110.0 * maxf(0.0, fat - 0.3) + 90.0 * bloat
	var arm := 12.0 + 28.0 * _m(snap, "arms")
	var chest := 18.0 + 30.0 * _m(snap, "chest")
	var thigh := 18.0 + 30.0 * _m(snap, "quads") + 10.0 * _m(snap, "hamstrings")
	var calf := 9.0 + 16.0 * _m(snap, "calves")
	var glute := 30.0 + 25.0 * _m(snap, "glutes")
	var torso_top := c.y - 120.0
	var hip_y := c.y + 40.0

	# Legs
	for side in [-1.0, 1.0]:
		var hip := Vector2(c.x + side * glute * 0.6, hip_y)
		var knee := Vector2(c.x + side * (glute * 0.7), hip_y + 90.0)
		var foot := Vector2(c.x + side * (glute * 0.75), hip_y + 170.0)
		_limb(hip, knee, thigh)
		_limb(knee, foot, calf)
		draw_rect(Rect2(foot + Vector2(-14, -4), Vector2(28 + side * 6, 12)), OUTLINE)
	# Shorts
	draw_rect(Rect2(c.x - glute * 1.25, hip_y - 10, glute * 2.5, 45), SHORTS)
	# Torso: trapezoid shoulders -> waist, plus belly.
	var pts := PackedVector2Array([
		Vector2(c.x - shoulders, torso_top), Vector2(c.x + shoulders, torso_top),
		Vector2(c.x + waist, hip_y), Vector2(c.x - waist, hip_y),
	])
	draw_colored_polygon(pts, SKIN)
	draw_polyline(pts + PackedVector2Array([pts[0]]), OUTLINE, 3.0)
	if belly > 3.0:
		_ellipse(Vector2(c.x, hip_y - 30), Vector2(waist * 0.5 + belly * 0.6, 12 + belly * 0.7), SKIN)
	# Pecs
	for side in [-1.0, 1.0]:
		_ellipse(Vector2(c.x + side * shoulders * 0.4, torso_top + 35), Vector2(shoulders * 0.38, chest), SKIN.darkened(0.06))
	# Arms
	for side in [-1.0, 1.0]:
		var sh := Vector2(c.x + side * shoulders, torso_top + 12)
		var elbow := sh + Vector2(side * (25 + arm * 0.5), 80)
		var hand := elbow + Vector2(side * 5, 75)
		_ellipse(sh, Vector2(14 + 30 * _m(snap, "shoulders"), 14 + 26 * _m(snap, "shoulders")), SKIN)
		_limb(sh, elbow, arm)
		_limb(elbow, hand, arm * 0.75)
	# Head
	var head := Vector2(c.x, torso_top - 40)
	var face := SKIN
	if game and game.phase == GSRepMinigame.Phase.BRACE and game.brace_held:
		face = SKIN.lerp(Color(0.85, 0.2, 0.3), clampf(game.brace_meter, 0.0, 1.0))
	draw_circle(head, 34, face)
	draw_arc(head, 34, 0, TAU, 32, OUTLINE, 3.0)
	draw_circle(head + Vector2(-11, -5), 4, OUTLINE)
	draw_circle(head + Vector2(11, -5), 4, OUTLINE)
	draw_line(head + Vector2(-10, 14), head + Vector2(10, 14), OUTLINE, 3.0)
	# Sweat drops when muscles are pumped
	var pump_total := 0.0
	for g in snap["pump"].keys():
		pump_total += float(snap["pump"][g])
	if pump_total > 0.5:
		draw_circle(head + Vector2(40, -10), 6, Color(0.4, 0.7, 1.0))


func _limb(a: Vector2, b: Vector2, w: float) -> void:
	draw_line(a, b, OUTLINE, w + 4.0)
	draw_line(a, b, SKIN, w)
	draw_circle(a, w * 0.5, SKIN)
	draw_circle(b, w * 0.5, SKIN)


func _ellipse(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(24):
		var a := TAU * i / 24.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	draw_colored_polygon(pts, col)
	pts.append(pts[0])
	draw_polyline(pts, OUTLINE, 2.0)


func _draw_minigame(pos: Vector2, sz: Vector2) -> void:
	var f := get_theme_default_font()
	if game == null or game.phase == GSRepMinigame.Phase.IDLE:
		draw_string(f, Vector2(size.x - 170, sz.y * 0.5), "Pick a lift,", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, OUTLINE)
		draw_string(f, Vector2(size.x - 170, sz.y * 0.5 + 22), "then Start set", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, OUTLINE)
		return
	# Lift path (vertical, bottom -> top)
	draw_rect(Rect2(pos, sz), Color(0.2, 0.2, 0.25))
	var zc := GSRepMinigame.LIFT_ZONE_CENTER
	var zw := game.lift_zone_width
	var zone_top := pos.y + sz.y * (1.0 - (zc + zw * 0.5))
	draw_rect(Rect2(pos.x, zone_top, sz.x, sz.y * zw), ZONE)
	var my := pos.y + sz.y * (1.0 - clampf(game.marker_pos(), 0.0, 1.0))
	draw_rect(Rect2(pos.x - 10, my - 5, sz.x + 20, 10), Color(1, 0.9, 0.2))
	draw_string(f, pos + Vector2(-10, -12), "LIFT", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, OUTLINE)
	# Brace meter
	var mx := size.x - 200.0
	var by := pos.y + sz.y + 30
	draw_rect(Rect2(mx, by, 180, 16), Color(0.2, 0.2, 0.25))
	var bt := GSRepMinigame.BRACE_TARGET
	var btol := GSRepMinigame.BRACE_TOLERANCE * 0.5
	draw_rect(Rect2(mx + 180 * (bt - btol) / 1.3, by, 180 * btol * 2.0 / 1.3, 16), ZONE)
	draw_rect(Rect2(mx, by, 180 * clampf(game.brace_meter / 1.3, 0.0, 1.0), 16), Color(1, 0.5, 0.3, 0.8))
	draw_string(f, Vector2(mx, by - 4), "BRACE (hold, release in green)", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, OUTLINE)
	# Lower meter
	var ly := by + 40
	var lt := GSRepMinigame.LOWER_TARGET_SEC
	var lmax := lt + GSRepMinigame.LOWER_TOLERANCE_SEC
	draw_rect(Rect2(mx, ly, 180, 16), Color(0.2, 0.2, 0.25))
	draw_rect(Rect2(mx + 180 * (lt - 0.25) / lmax, ly, 180 * 0.5 / lmax, 16), ZONE)
	draw_rect(Rect2(mx, ly, 180 * clampf(game.lower_time / lmax, 0.0, 1.0), 16), Color(0.4, 0.6, 1.0, 0.8))
	draw_string(f, Vector2(mx, ly - 4), "LOWER (hold, release in green)", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, OUTLINE)
	# Phase label
	var names := ["", "BRACE: hold SPACE", "LIFT: tap SPACE in the green", "LOWER: hold SPACE", "rep done"]
	draw_string(f, Vector2(size.x * 0.05, size.y - 20), names[game.phase], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, OUTLINE)
