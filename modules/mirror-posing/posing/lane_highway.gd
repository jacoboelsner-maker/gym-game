extends Node2D
## Scrolling strip of upcoming poses. Notes slide right to left into the hit line.

const PoseLibrary = preload("res://modules/mirror-posing/posing/pose_library.gd")
const RhythmChart = preload("res://modules/mirror-posing/posing/rhythm_chart.gd")

const LANE_COLORS := [Color("ff5d73"), Color("ffb02e"), Color("3ecf8e"), Color("4da3ff")]

var chart: RhythmChart
var size := Vector2(600, 260)
var song_time := 0.0
var lookahead := 2.4
var label_width := 170.0
## Text shown before each lane name, such as the key to press.
var lane_hints: Array = ["", "", "", ""]
## Optional PoseScorer: hit notes disappear and missed ones go grey.
var scorer: RefCounted = null
var _flash := [0.0, 0.0, 0.0, 0.0]
var _flash_col := [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]


func flash_lane(lane: int, col: Color) -> void:
	_flash[lane] = 1.0
	_flash_col[lane] = col


func _process(delta: float) -> void:
	for i in 4:
		_flash[i] = move_toward(_flash[i], 0.0, delta * 4.0)
	queue_redraw()


func hit_x() -> float:
	return label_width + 34.0


func _draw() -> void:
	if chart == null:
		return
	var font := ThemeDB.fallback_font
	var lanes := chart.lane_count
	var lane_h := size.y / lanes
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.04, 0.08, 0.75))
	var hx := hit_x()
	var px_per_sec := (size.x - hx) / lookahead

	# Beat lines
	var beat := chart.beat_length()
	var first_beat := int(floor(song_time / beat))
	for b in range(first_beat, first_beat + int(lookahead / beat) + 2):
		var x := hx + (b * beat - song_time) * px_per_sec
		if x < hx or x > size.x:
			continue
		var strong := b % 4 == 0
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(1, 1, 1, 0.18 if strong else 0.07), 2.0 if strong else 1.0)

	for l in lanes:
		var y := l * lane_h
		var col: Color = LANE_COLORS[l]
		draw_rect(Rect2(0, y, label_width, lane_h - 2), col.darkened(0.55))
		var label := "%s %s" % [lane_hints[l], PoseLibrary.pose_name(PoseLibrary.lane_pose_id(l))]
		draw_string(font, Vector2(10, y + lane_h * 0.5 + 7), label.strip_edges(), HORIZONTAL_ALIGNMENT_LEFT,
			label_width - 14, 18, Color.WHITE)
		var fl: float = _flash[l]
		if fl > 0.0:
			var fc: Color = _flash_col[l]
			fc.a = fl * 0.6
			draw_rect(Rect2(label_width, y, size.x - label_width, lane_h - 2), Color(fc, fc.a * 0.25))
			draw_circle(Vector2(hx, y + lane_h * 0.5), lane_h * 0.42 + 10.0 * fl, fc)

	# Hit line
	draw_line(Vector2(hx, 0), Vector2(hx, size.y), Color(1, 1, 1, 0.9), 4.0)
	for l in lanes:
		draw_arc(Vector2(hx, (l + 0.5) * lane_h), lane_h * 0.38, 0, TAU, 24, Color(1, 1, 1, 0.6), 3.0, true)

	# Notes
	for i in chart.notes.size():
		var n: Dictionary = chart.notes[i]
		var dt: float = float(n["time"]) - song_time
		if dt > lookahead or dt < -0.4:
			continue
		var state := 0
		if scorer != null:
			state = scorer.judged[i]
			if state == 1:
				continue
		var lane: int = n["lane"]
		var x := hx + dt * px_per_sec
		var cy := (lane + 0.5) * lane_h
		var col: Color = LANE_COLORS[lane]
		if state == 2:
			col = Color(0.4, 0.4, 0.4)
		var r := lane_h * 0.36
		draw_circle(Vector2(x, cy), r + 3.0, Color.BLACK)
		draw_circle(Vector2(x, cy), r, col)
		draw_string(font, Vector2(x - 40, cy + (6 if lane_h > 60.0 else 4)), PoseLibrary.short_name(PoseLibrary.lane_pose_id(lane)),
			HORIZONTAL_ALIGNMENT_CENTER, 80, 15 if lane_h > 60.0 else 11, Color.BLACK)
