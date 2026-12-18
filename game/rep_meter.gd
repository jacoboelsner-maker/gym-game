class_name RepMeter
extends Control
## Draws the sim-core rep minigame (brace / lift / lower) as a chunky side meter.

const ZONE := Color(0.3, 0.95, 0.4, 0.85)
const INK := Color(0.08, 0.05, 0.12)
var game: GSRepMinigame
var title := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	if game == null or game.phase == GSRepMinigame.Phase.IDLE:
		return
	var f := get_theme_default_font()
	var w := 60.0
	var h := size.y * 0.45
	var pos := Vector2(size.x * 0.7, size.y * 0.22)
	draw_rect(Rect2(pos - Vector2(14, 44), Vector2(320, h + 200)), Color(0.1, 0.06, 0.18, 0.75))
	draw_string(f, pos + Vector2(0, -16), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
	# Lift bar
	draw_rect(Rect2(pos, Vector2(w, h)), Color(0.2, 0.2, 0.25))
	var zc := GSRepMinigame.LIFT_ZONE_CENTER
	var zw := game.lift_zone_width
	draw_rect(Rect2(pos.x, pos.y + h * (1.0 - (zc + zw * 0.5)), w, h * zw), ZONE)
	var my := pos.y + h * (1.0 - clampf(game.marker_pos(), 0.0, 1.0))
	draw_rect(Rect2(pos.x - 10, my - 6, w + 20, 12), Color(1, 0.9, 0.2))
	draw_rect(Rect2(pos, Vector2(w, h)), INK, false, 3.0)
	# Brace + lower meters
	var mx := pos.x + w + 24
	var mw := 200.0
	var by := pos.y + 20
	var bt := GSRepMinigame.BRACE_TARGET
	var btol := GSRepMinigame.BRACE_TOLERANCE * 0.5
	draw_string(f, Vector2(mx, by - 6), "BRACE", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	draw_rect(Rect2(mx, by, mw, 18), Color(0.2, 0.2, 0.25))
	draw_rect(Rect2(mx + mw * (bt - btol) / 1.3, by, mw * btol * 2.0 / 1.3, 18), ZONE)
	draw_rect(Rect2(mx, by, mw * clampf(game.brace_meter / 1.3, 0.0, 1.0), 18), Color(1, 0.5, 0.3, 0.85))
	var ly := by + 60
	var lt := GSRepMinigame.LOWER_TARGET_SEC
	var lmax := lt + GSRepMinigame.LOWER_TOLERANCE_SEC
	draw_string(f, Vector2(mx, ly - 6), "LOWER", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	draw_rect(Rect2(mx, ly, mw, 18), Color(0.2, 0.2, 0.25))
	draw_rect(Rect2(mx + mw * (lt - 0.25) / lmax, ly, mw * 0.5 / lmax, 18), ZONE)
	draw_rect(Rect2(mx, ly, mw * clampf(game.lower_time / lmax, 0.0, 1.0), 18), Color(0.4, 0.6, 1.0, 0.85))
	var hints := ["", "HOLD SPACE...\nlet go in the green", "TAP SPACE\nin the green!", "HOLD SPACE\nto lower slowly", "nice"]
	var y := ly + 60
	for line in hints[game.phase].split("\n"):
		draw_string(f, Vector2(mx, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 0.95, 0.6))
		y += 28
	draw_string(f, Vector2(mx, y + 20), "R = rack it", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.8, 0.8, 0.9))
