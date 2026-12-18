extends Node2D
## Placeholder cartoon bodybuilder, drawn in code (no art needed).
##
## Swap this for the real character later: anything with set_pose(id),
## punch() and the body values below will plug into the minigame.
## Origin is at the hips. Feet are at y = 120.

const PoseLibrary = preload("res://modules/mirror-posing/posing/pose_library.gd")

signal pose_changed(pose_id: String)

const PARAM_KEYS := ["ua_l", "fa_l", "ua_r", "fa_r", "lean", "stance", "chest", "twist", "lats", "crunch"]
const FEET_Y := 120.0

## Body values, 0..1. The body-change system should drive these.
@export_range(0.0, 1.0) var muscle := 0.5
@export_range(0.0, 1.0) var fat := 0.2
@export_range(0.0, 1.0) var oil := 0.0
@export var skin_color := Color(0.96, 0.74, 0.58)
@export var trunks_color := Color(0.88, 0.16, 0.22)
## False draws the back (the player seen from behind, facing the mirror).
@export var show_face := true
@export var outline_color := Color(0.12, 0.08, 0.1)

## -1 embarrassed .. 1 smug. Changes the face.
var mood := 0.0
var current_pose_id := "relax"
var _cur := {}
var _vel := {}
var _target := {}
var _punch := 0.0
var _time := 0.0


func _init() -> void:
	set_pose("relax", true)


func set_pose(pose_id: String, instant: bool = false) -> void:
	var p: Dictionary = PoseLibrary.get_pose(pose_id)
	for k in PARAM_KEYS:
		_target[k] = float(p.get(k, 0.0))
		if instant or not _cur.has(k):
			_cur[k] = _target[k]
			_vel[k] = 0.0
	current_pose_id = pose_id
	pose_changed.emit(pose_id)


## Squash-and-stretch bounce, for a good hit.
func punch(amount: float = 1.0) -> void:
	_punch = maxf(_punch, amount)


func body_multiplier() -> float:
	# Guess: bigger and shinier bodies score a bit more. Tune with the body system.
	return 1.0 + muscle * 0.3 + oil * 0.1


func _process(delta: float) -> void:
	_time += delta
	# Underdamped spring so poses snap in with a cartoon overshoot.
	var stiffness := 260.0
	var damp := exp(-16.0 * delta)
	for k in PARAM_KEYS:
		var v: float = (float(_vel[k]) + (float(_target[k]) - float(_cur[k])) * stiffness * delta) * damp
		_vel[k] = v
		_cur[k] = float(_cur[k]) + v * delta
	_punch = move_toward(_punch, 0.0, delta * 3.5)
	mood = move_toward(mood, 0.0, delta * 0.4)
	queue_redraw()


func _draw() -> void:
	var m := muscle
	var f := fat
	var sx := 1.0 + _punch * 0.14
	var sy := 1.0 / sx
	draw_set_transform(Vector2(0, FEET_Y - FEET_Y * sy), 0.0, Vector2(sx, sy))

	var twist: float = _cur["twist"]
	var crunch: float = _cur["crunch"]
	var lean := deg_to_rad(float(_cur["lean"]))
	var up := Vector2(0, -1).rotated(lean)
	var right := Vector2(1, 0).rotated(lean)
	var breathe := sin(_time * 2.4) * 1.5
	var torso_len := 108.0 - crunch * 16.0 + breathe
	var half_w := (26.0 + 16.0 * m + 10.0 * f + float(_cur["lats"]) * 18.0 * (0.4 + m)) \
		* (1.0 - 0.35 * absf(twist)) + float(_cur["chest"]) * 4.0
	var waist_w := (19.0 + 6.0 * m + 24.0 * f) * (1.0 - 0.2 * absf(twist))
	var hip := Vector2.ZERO
	var shoulder_c := hip + up * torso_len
	var skin := skin_color
	var arm_th := 11.0 + 15.0 * m + 5.0 * f
	var leg_th := 15.0 + 11.0 * m + 7.0 * f

	# Legs
	var stance: float = _cur["stance"]
	for side: float in [-1.0, 1.0]:
		var knee := Vector2(side * (14.0 + stance * 18.0), 60.0)
		var foot := Vector2(side * (16.0 + stance * 30.0), FEET_Y)
		_limb(Vector2(side * 12.0, 0), knee, leg_th, skin)
		_limb(knee, foot, leg_th * 0.8, skin)
		draw_circle(knee + Vector2(side * 3.0, -18.0), leg_th * 0.45 * (0.6 + m), skin.lightened(0.05))
		_blob(foot + Vector2(side * 8.0, 4.0), Vector2(16, 7), Color(0.2, 0.2, 0.25))

	# Torso
	var sl := shoulder_c - right * half_w
	var sr := shoulder_c + right * half_w
	var shift := right * twist * 10.0
	var wl := hip - right * waist_w + shift
	var wr := hip + right * waist_w + shift
	var torso := PackedVector2Array([sl, sr, wr, wl])
	draw_colored_polygon(torso, skin)
	draw_polyline(PackedVector2Array([sl, sr, wr, wl, sl]), outline_color, 3.0, true)

	if f > 0.05:
		var belly_c := hip + up * 28.0 + shift
		draw_circle(belly_c, 10.0 + f * 30.0, skin.darkened(0.04))
		draw_arc(belly_c, 10.0 + f * 30.0, 0.2, PI - 0.2, 16, outline_color, 2.0, true)

	var chest_amt: float = _cur["chest"]
	if show_face:
		# Pecs and abs
		var pec_r := (9.0 + 13.0 * m) * (1.0 + chest_amt * 0.25)
		for side: float in [-1.0, 1.0]:
			var pc := shoulder_c - up * (pec_r + 6.0) + right * side * pec_r * 0.85 * (1.0 - 0.4 * absf(twist)) + shift * 0.5
			draw_circle(pc, pec_r, skin.lightened(0.06))
			draw_arc(pc, pec_r, 0.3, PI - 0.3, 14, outline_color, 2.0, true)
		if f < 0.45 and m > 0.25:
			var abs_top := shoulder_c - up * (pec_r * 2.0 + 14.0)
			for row in 3:
				for side: float in [-1.0, 1.0]:
					var ac := abs_top - up * (row * 14.0) + right * side * 7.0 + shift * 0.6
					draw_arc(ac, 5.0, 0, TAU, 10, outline_color.lerp(skin, 0.5), 1.5, true)
	else:
		# Back: spine and shoulder blades
		draw_line(shoulder_c - up * 8.0, hip + up * 6.0, outline_color.lerp(skin, 0.4), 2.0, true)
		for side: float in [-1.0, 1.0]:
			var bc := shoulder_c - up * 26.0 + right * side * half_w * 0.45
			draw_arc(bc, 8.0 + 10.0 * m, 0, TAU, 14, outline_color.lerp(skin, 0.5), 2.0, true)

	# Trunks
	var tr := PackedVector2Array([wl, wr, wr + Vector2(4, 26), hip + Vector2(0, 18) + shift * 0.5, wl + Vector2(-4, 26)])
	draw_colored_polygon(tr, trunks_color)
	draw_polyline(PackedVector2Array([wl, wr, wr + Vector2(4, 26), hip + Vector2(0, 18) + shift * 0.5, wl + Vector2(-4, 26), wl]),
		outline_color, 3.0, true)

	# Traps, neck, head
	var neck_w := 9.0 + 12.0 * m
	var head_c := shoulder_c + up * (26.0 - crunch * 6.0) + right * twist * 6.0
	draw_colored_polygon(PackedVector2Array([shoulder_c - right * (neck_w + 14.0 * m), shoulder_c + right * (neck_w + 14.0 * m),
		head_c + right * neck_w * 0.6, head_c - right * neck_w * 0.6]), skin)
	draw_circle(head_c, 23.0, outline_color)
	draw_circle(head_c, 20.0, skin)
	if show_face:
		_face(head_c, right, up)
	else:
		draw_arc(head_c, 20.0, PI + 0.4, TAU - 0.4, 12, Color(0.25, 0.15, 0.1), 6.0, true)

	# Arms on top
	for side: float in [-1.0, 1.0]:
		var suffix := "l" if side < 0.0 else "r"
		var a := deg_to_rad(float(_cur["ua_" + suffix]))
		var fr := deg_to_rad(float(_cur["fa_" + suffix]))
		var sh := shoulder_c + right * side * (half_w - 4.0)
		var elbow := sh + Vector2(sin(a) * side, cos(a)).rotated(lean) * 46.0
		var hand := elbow + Vector2(sin(a + fr) * side, cos(a + fr)).rotated(lean) * 42.0
		draw_circle(sh, arm_th * 0.85, outline_color)
		draw_circle(sh, arm_th * 0.85 - 2.5, skin.lightened(0.04))  # delt
		_limb(sh, elbow, arm_th, skin)
		_limb(elbow, hand, arm_th * 0.85, skin)
		var flex := clampf(absf(fr) / 1.6, 0.0, 1.0)
		var bulge := sh.lerp(elbow, 0.55) + (hand - elbow).normalized() * arm_th * 0.25 * flex
		draw_circle(bulge, arm_th * (0.55 + 0.35 * flex * (0.5 + m)), outline_color)
		draw_circle(bulge, arm_th * (0.55 + 0.35 * flex * (0.5 + m)) - 2.5, skin.lightened(0.08))
		draw_circle(hand, arm_th * 0.55, outline_color)
		draw_circle(hand, arm_th * 0.55 - 2.5, skin)

	# Oil shine
	if oil > 0.01:
		var shine := Color(1, 1, 1, 0.65 * oil * (0.7 + 0.3 * sin(_time * 6.0)))
		draw_arc(shoulder_c - up * 30.0 + right * half_w * 0.4, 14.0, -2.4, -1.2, 8, shine, 3.0, true)
		draw_arc(shoulder_c - up * 30.0 - right * half_w * 0.4, 14.0, -2.0, -0.8, 8, shine, 3.0, true)
		draw_arc(hip + up * 30.0, 10.0, -2.2, -1.0, 8, shine, 2.5, true)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _face(c: Vector2, right: Vector2, up: Vector2) -> void:
	var eye_y := -up * 4.0
	for side: float in [-1.0, 1.0]:
		var e := c + right * side * 7.0 - eye_y
		draw_circle(e, 2.6, outline_color)
		# Brows: raised when smug, worried slant when embarrassed
		var tilt := side * (0.25 * mood)
		var b := e + up * 7.0
		draw_line(b - right.rotated(tilt) * 5.0, b + right.rotated(tilt) * 5.0, outline_color, 2.5, true)
	var mouth_c := c - up * 8.0
	if mood > 0.2:
		draw_arc(mouth_c, 7.0, 0.3, PI - 0.3, 10, outline_color, 2.5, true)  # grin
		draw_line(mouth_c + Vector2(-5, 2), mouth_c + Vector2(5, 2), Color.WHITE, 2.0)
	elif mood < -0.2:
		draw_arc(mouth_c + up * -6.0, 6.0, PI + 0.4, TAU - 0.4, 10, outline_color, 2.5, true)  # frown
		draw_circle(c + right * 15.0 + up * 6.0, 2.5, Color(0.6, 0.85, 1.0))  # sweat drop
	else:
		draw_line(mouth_c - right * 5.0, mouth_c + right * 5.0, outline_color, 2.5, true)


func _limb(a: Vector2, b: Vector2, th: float, col: Color) -> void:
	draw_line(a, b, outline_color, th + 5.0, true)
	draw_circle(a, (th + 5.0) * 0.5, outline_color)
	draw_circle(b, (th + 5.0) * 0.5, outline_color)
	draw_line(a, b, col, th, true)
	draw_circle(a, th * 0.5, col)
	draw_circle(b, th * 0.5, col)


func _blob(c: Vector2, half: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 16:
		var ang := TAU * i / 16.0
		pts.append(c + Vector2(cos(ang) * half.x, sin(ang) * half.y))
	draw_colored_polygon(pts, col)
