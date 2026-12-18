extends Node2D
## A row of gym-goers who bounce, cheer, laugh and boo.
## Set hype (0..100) every frame and call react() on events.

const CHEERS := ["YEAH!", "LIGHTWEIGHT!", "OIL 'EM UP", "MONSTER!", "LOOK AT THOSE LATS", "SHEESH", "HUGE!"]
const LAUGHS := ["HAHA", "lol", "was that a wave?", "skipped leg day", "my nan poses better"]
const BOOS := ["boo", "pump fading...", "eat more chicken", "nooo"]
const ROARS := ["THE MIRROR IS FOGGING UP", "VEINS ACTIVATED", "CALL THE JUDGES", "PROTEIN SHAKE WORTHY", "UNREAL!"]

var width := 1200.0
var count := 18
var hype := 50.0
var _members: Array = []
var _popups: Array = []
var _excite := 0.0
var _laugh := 0.0
var _time := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_build()


func _build() -> void:
	_members.clear()
	var shirts := [Color("e63946"), Color("457b9d"), Color("2a9d8f"), Color("f4a261"), Color("8d99ae"), Color("6a4c93"), Color("1d3557")]
	var skins := [Color(0.98, 0.8, 0.65), Color(0.85, 0.62, 0.45), Color(0.6, 0.42, 0.3), Color(0.42, 0.28, 0.2)]
	for i in count:
		_members.append({
			"x": (i + 0.5) * width / count + _rng.randf_range(-10, 10),
			"size": _rng.randf_range(0.85, 1.2),
			"phase": _rng.randf() * TAU,
			"shirt": shirts[_rng.randi() % shirts.size()],
			"skin": skins[_rng.randi() % skins.size()],
		})


## kind: "cheer", "clap", "laugh", "boo", "roar". at_x places the popup (local x).
func react(kind: String, at_x: float = -1.0) -> void:
	var x := at_x if at_x >= 0.0 else _rng.randf_range(0.1, 0.9) * width
	match kind:
		"cheer":
			_excite = minf(_excite + 0.5, 1.0)
			_pop(CHEERS, x, Color("ffd166"))
		"clap":
			_excite = minf(_excite + 0.2, 1.0)
		"laugh":
			_laugh = 1.0
			_pop(LAUGHS, x, Color("bde0fe"))
		"boo":
			_pop(BOOS, x, Color("adb5bd"))
		"roar":
			_excite = 1.0
			_pop(ROARS, width * 0.5, Color("ff6b6b"), 30)


func _pop(lines: Array, x: float, col: Color, font_size: int = 22) -> void:
	if _popups.size() >= 3:
		_popups.pop_front()
	_popups.append({"text": lines[_rng.randi() % lines.size()], "pos": Vector2(x, _rng.randf_range(-95, -70)),
		"life": 1.4, "col": col, "size": font_size, "drift": _rng.randf_range(-20, 20)})


func _process(delta: float) -> void:
	_time += delta
	_excite = move_toward(_excite, 0.0, delta * 0.8)
	_laugh = move_toward(_laugh, 0.0, delta * 1.2)
	for p in _popups:
		p["life"] = float(p["life"]) - delta
		p["pos"] = p["pos"] + Vector2(float(p["drift"]), -40.0) * delta
	_popups = _popups.filter(func(p): return p["life"] > 0.0)
	queue_redraw()


func _draw() -> void:
	var h := clampf(hype / 100.0, 0.0, 1.0)
	var energy := clampf(h * 0.8 + _excite, 0.0, 1.5)
	for mem in _members:
		var sz: float = mem["size"]
		var phase: float = mem["phase"]
		var speed := 4.0 + 8.0 * energy
		var bounce := absf(sin(_time * speed + phase)) * (2.0 + 16.0 * energy)
		var jitter := sin(_time * 40.0 + phase) * 3.0 * _laugh
		var base := Vector2(float(mem["x"]) + jitter, -bounce)
		var shirt: Color = mem["shirt"]
		var skin: Color = mem["skin"]
		if h < 0.25:
			shirt = shirt.darkened(0.35)
		var body_top := base + Vector2(0, -34 * sz)
		draw_rect(Rect2(base + Vector2(-18 * sz, -34 * sz), Vector2(36 * sz, 40 * sz)), shirt)
		draw_circle(body_top + Vector2(0, -14 * sz), 15 * sz, skin)
		# Arms up when the crowd is going wild
		if energy > 0.75:
			for side: float in [-1.0, 1.0]:
				var sh := body_top + Vector2(side * 16 * sz, 6 * sz)
				var wave := sin(_time * 10.0 + phase) * 0.3
				draw_line(sh, sh + Vector2(side * 10, -30).rotated(wave) * sz, skin, 6 * sz, true)
		# Eyes and mouth
		var face := body_top + Vector2(0, -14 * sz)
		draw_circle(face + Vector2(-5, -2) * sz, 2 * sz, Color.BLACK)
		draw_circle(face + Vector2(5, -2) * sz, 2 * sz, Color.BLACK)
		if _laugh > 0.2 or energy > 0.6:
			draw_circle(face + Vector2(0, 6) * sz, 4 * sz, Color(0.3, 0.05, 0.05))
		elif h < 0.25:
			draw_arc(face + Vector2(0, 9) * sz, 4 * sz, PI + 0.5, TAU - 0.5, 8, Color.BLACK, 2.0)
		else:
			draw_line(face + Vector2(-4, 6) * sz, face + Vector2(4, 6) * sz, Color.BLACK, 2.0)
	var font := ThemeDB.fallback_font
	for p in _popups:
		var a := clampf(float(p["life"]) / 0.5, 0.0, 1.0)
		var col: Color = p["col"]
		col.a = a
		var size_i: int = p["size"]
		var pos: Vector2 = p["pos"]
		draw_string_outline(font, pos - Vector2(200, 0), p["text"], HORIZONTAL_ALIGNMENT_CENTER, 400, size_i, 6, Color(0, 0, 0, a))
		draw_string(font, pos - Vector2(200, 0), p["text"], HORIZONTAL_ALIGNMENT_CENTER, 400, size_i, col)
