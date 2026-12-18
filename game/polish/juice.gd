class_name PolishJuice
extends Node
## Screen juice. Purely visual: floating numbers, sweat, chalk puffs, confetti,
## dust, squash and stretch, a red "strain" vignette during heavy reps and a
## white flash on a PR. Everything listens to sim/UiBus/Chaos signals.

const FORM_WORDS := [[0.9, "PERFECT!", Color("7cff4f")], [0.7, "CLEAN", Color("3fd0ff")], [0.45, "OK", Color("fff6e0")], [0.0, "UGLY", Color("ff8a1f")]]
const CONFETTI := [Color("ff3f8e"), Color("ffd23f"), Color("3fd0ff"), Color("7cff4f"), Color("7a3cff")]

var polish: GamePolish
var sweat: CPUParticles3D
var vignette: ColorRect
var flash: ColorRect
var _strain := 0.0
var _money := -1
var _was_air := false
var _fall_speed := 0.0
var _run_time := 0.0


func _init(p: GamePolish = null) -> void:
	polish = p
	name = "Juice"


func _ready() -> void:
	var sim := polish.sim()
	sim.set_started.connect(_on_set_started)
	sim.rep_committed.connect(_on_rep)
	sim.set_finished.connect(_on_set_finished)
	sim.personal_record.connect(_on_pr)
	sim.food_eaten.connect(_on_eat)
	UiBus.money_changed.connect(_on_money)
	if Engine.has_singleton("Chaos") or get_node_or_null("/root/Chaos"):
		Chaos.player_ragdolled.connect(func(p, _r):
			if p == polish.player():
				polish.camera_fx.shake(0.55)
				_dust(p.global_position, 14))
	_build_sweat()
	_build_overlays()


# ------------------------------------------------------------------ events

func _on_set_started(_lift: String, _w: float) -> void:
	var pl := polish.player()
	_puff(pl.global_position + Vector3(0, 1.1, 0), Color(1, 1, 1, 0.9), 18, 1.2)   # chalk up
	_squash(0.12)


func _on_rep(idx: int, rep: Dictionary) -> void:
	var pl := polish.player()
	var head: Vector3 = pl.global_position + Vector3(0, 2.2, 0)
	var diff := float(rep.get("difficulty", 0.0))
	if rep.get("success", false):
		var form := float(rep.get("form", 0.5))
		var word := ""
		var col := Color.WHITE
		for f in FORM_WORDS:
			if form >= f[0]:
				word = f[1]
				col = f[2]
				break
		float_text("REP %d" % idx, head, Color("ffd23f"), 1.0 + diff * 0.4)
		float_text(word, head + Vector3(0, -0.3, 0), col, 0.6, 0.15)
		_squash(-0.1 - diff * 0.1)
		polish.camera_fx.shake(0.08 + diff * 0.25)
		if diff > 0.75:
			_puff(head + Vector3(0, -0.4, 0), Color("bfe8ff"), 8, 0.6)   # sweat spray
	else:
		float_text("FAIL!", head, Color("ff3b3b"), 1.5)
		polish.camera_fx.shake(0.5)
		_dust(pl.global_position, 16)
		_flash(Color(1, 0.2, 0.2, 0.25))


func _on_set_finished(s: Dictionary) -> void:
	if int(s.get("reps", 0)) <= 0:
		return
	var pl := polish.player()
	float_text("%d REPS  ·  %s" % [s["reps"], s.get("grade", "")], pl.global_position + Vector3(0, 2.6, 0), Color("7cff4f"), 1.2, 0.3)


func _on_pr(_lift: String, kind: String, _value: float) -> void:
	if kind != "weight":
		return
	var pl := polish.player()
	_confetti(pl.global_position + Vector3(0, 2.0, 0))
	polish.camera_fx.shake(0.6)
	polish.camera_fx.fov_kick(9.0)
	_flash(Color(1, 1, 0.85, 0.55))
	_squash(0.25)
	float_text("NEW PR!", pl.global_position + Vector3(0, 2.9, 0), Color("ff3f8e"), 2.0, 0.2)


func _on_eat(_food: String, r: Dictionary) -> void:
	if int(r.get("eaten", 0)) <= 0:
		return
	var pl := polish.player()
	var mouth: Vector3 = pl.global_position + Vector3(0, 1.75, 0)
	_puff(mouth, Color("f3e6c8"), 10, 0.5)
	_squash(-0.12)
	float_text("NOM", mouth + Vector3(0, 0.5, 0), Color("ffd23f"), 0.9)


func _on_money(amount: int) -> void:
	if _money >= 0 and amount != _money and polish.player():
		var d := amount - _money
		float_text(("+$%d" if d > 0 else "-$%d") % absi(d), polish.player().global_position + Vector3(0.5, 2.3, 0), Color("7cff4f") if d > 0 else Color("ff8a1f"), 1.1)
	_money = amount


# ------------------------------------------------------------------ per frame

func _process(delta: float) -> void:
	var pl := polish.player()
	var sim := polish.sim()
	if pl == null or sim == null:
		return
	# Land / jump squash and stretch.
	var air: bool = not pl.is_on_floor()
	if air:
		_fall_speed = minf(_fall_speed, pl.velocity.y)
		if not _was_air and pl.velocity.y > 1.0:
			_squash(0.18)   # stretch on takeoff
	elif _was_air:
		if _fall_speed < -4.0:
			_squash(-0.22)
			_dust(pl.global_position, 8)
			polish.camera_fx.shake(0.12)
		_fall_speed = 0.0
	_was_air = air
	# Sweat: lifting, or sprinting for a while.
	var speed := Vector2(pl.velocity.x, pl.velocity.z).length()
	_run_time = _run_time + delta if speed > 6.0 else maxf(0.0, _run_time - delta * 2.0)
	var mg: GSRepMinigame = polish.game.get("mg")
	var lifting := sim.is_set_active()
	sweat.emitting = (lifting and float(pl.body.pump) > 0.08) or _run_time > 4.0
	# Strain vignette while pushing a rep.
	var target := 0.0
	if lifting and mg and mg.phase == GSRepMinigame.Phase.LIFT:
		target = 0.55
	elif lifting and mg and mg.phase == GSRepMinigame.Phase.BRACE:
		target = 0.25
	_strain = lerpf(_strain, target, 1.0 - exp(-5.0 * delta))
	(vignette.material as ShaderMaterial).set_shader_parameter("strength", _strain)
	vignette.visible = _strain > 0.01


# ------------------------------------------------------------------ helpers

## Pop-up text in the world that floats up and fades.
func float_text(text: String, pos: Vector3, color: Color, size := 1.0, delay := 0.0) -> void:
	if text == "":
		return
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 10
	l.outline_render_priority = 9
	l.font = UiTheme.font()
	l.font_size = 72
	l.outline_size = 22
	l.modulate = color
	l.outline_modulate = Color("1a1033")
	l.pixel_size = 0.0035 * size
	l.position = pos + Vector3(randf_range(-0.2, 0.2), 0, randf_range(-0.2, 0.2))
	l.scale = Vector3.ONE * 0.01
	polish.game.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(l, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "position:y", l.position.y + 0.9, 1.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 0.35)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.35)
	tw.tween_callback(l.queue_free)


## amount > 0 stretches tall, < 0 squashes flat. Springs back.
func _squash(amount: float) -> void:
	var pl := polish.player()
	if pl == null or pl.body == null:
		return
	var b: Node3D = pl.body
	var sy := 1.0 + amount
	var sxz := 1.0 / sqrt(maxf(sy, 0.3))
	b.scale = Vector3(sxz, sy, sxz)
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _flash(c: Color) -> void:
	if Settings.get_value("reduce_flashing"):
		c.a *= 0.3
	flash.color = c
	flash.visible = true
	var tw := flash.create_tween()
	tw.tween_property(flash, "color:a", 0.0, 0.35)
	tw.tween_callback(func(): flash.visible = false)


func _particles(pos: Vector3, color: Color, count: int, life: float, radius: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.vertex_color_use_as_albedo = true
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = m
	p.mesh = mesh
	p.amount = count
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.local_coords = false
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0.2))
	p.scale_amount_curve = shrink
	polish.game.add_child(p)
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.emitting = true
	return p


func _puff(pos: Vector3, color: Color, count: int, spread: float) -> void:
	var p := _particles(pos, color, count, 0.7, 0.07)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = spread * 0.6
	p.initial_velocity_max = spread * 1.6
	p.gravity = Vector3(0, -1.5, 0)
	p.damping_min = 2.0
	p.damping_max = 4.0


func _dust(pos: Vector3, count: int) -> void:
	var p := _particles(pos + Vector3(0, 0.08, 0), Color(0.85, 0.8, 0.72, 0.8), count, 0.6, 0.1)
	p.direction = Vector3.UP
	p.spread = 85.0
	p.flatness = 0.85
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0, -2.0, 0)
	p.damping_min = 4.0
	p.damping_max = 6.0


func _confetti(pos: Vector3) -> void:
	for c in CONFETTI:
		var p := _particles(pos, c, 14, 1.8, 0.045)
		var box := BoxMesh.new()
		box.size = Vector3(0.09, 0.02, 0.05)
		box.material = p.mesh.material
		p.mesh = box
		p.direction = Vector3.UP
		p.spread = 60.0
		p.initial_velocity_min = 4.0
		p.initial_velocity_max = 7.0
		p.gravity = Vector3(0, -6.0, 0)
		p.angular_velocity_min = -400.0
		p.angular_velocity_max = 400.0
		p.damping_min = 1.0
		p.damping_max = 2.0


func _build_sweat() -> void:
	sweat = CPUParticles3D.new()
	sweat.name = "Sweat"
	var mesh := SphereMesh.new()
	mesh.radius = 0.045
	mesh.height = 0.1
	mesh.radial_segments = 6
	mesh.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("aee6ff")
	m.emission_enabled = true
	m.emission = Color("5ab8ff")
	m.emission_energy_multiplier = 0.4
	m.roughness = 0.1
	mesh.material = m
	sweat.mesh = mesh
	sweat.amount = 16
	sweat.lifetime = 0.8
	sweat.local_coords = false
	sweat.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sweat.emission_sphere_radius = 0.22
	sweat.direction = Vector3.UP
	sweat.spread = 70.0
	sweat.initial_velocity_min = 1.0
	sweat.initial_velocity_max = 2.0
	sweat.gravity = Vector3(0, -9.0, 0)
	sweat.emitting = false
	sweat.position = Vector3(0, 1.85, 0)
	polish.player().add_child(sweat)


func _build_overlays() -> void:
	vignette = ColorRect.new()
	vignette.name = "StrainVignette"
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://game/polish/vignette.gdshader")
	vignette.material = sm
	vignette.visible = false
	polish.ui_layer.add_child(vignette)
	flash = ColorRect.new()
	flash.name = "Flash"
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.visible = false
	polish.ui_layer.add_child(flash)


const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
