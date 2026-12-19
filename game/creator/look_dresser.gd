class_name LookDresser
extends Node
## Puts a CharacterLook (head shape, hair, mustache, tattoos, tan lines,
## accessories...) onto a body-morph CartoonBody.
##
##   LookDresser.dress(body, look)     # call again any time to change the look
##
## Lives as a child node of the body. Things that sit on the skin (tattoos,
## chains, belts, socks, shirts) are re-fitted whenever the body grows, so a
## tattoo stays on the bicep as the bicep gets huge.
## Only reads body-morph internals; never changes the body-morph module.

const SHIRT_SHADER := preload("res://game/creator/shirt.gdshader")
const INK := Color(0.1, 0.17, 0.32)

var body: CartoonBody
var look: Dictionary = {}

var _made: Array[Node] = []
var _skin_parts: Array[String] = []
var _fitters: Array[Callable] = []     # re-run after every body rebuild
var _googly: Array[Dictionary] = []    # pupils that wobble
var _spinners: Array[Node3D] = []
var _shirt: MeshInstance3D
var _t := 0.0


## Dress a body. Returns the dresser so callers can keep it.
static func dress(target: CartoonBody, new_look: Dictionary) -> LookDresser:
	var d: LookDresser = target.get_node_or_null("LookDresser")
	if d == null:
		d = LookDresser.new()
		d.name = "LookDresser"
		d.body = target
		target.add_child(d)
		target.body_rebuilt.connect(d._refit)
	d.apply(new_look)
	return d


func apply(new_look: Dictionary) -> void:
	if body._mat_skin == null:
		# Body not built yet (not in the tree). Dress once it is.
		look = CharacterLook.sanitize(new_look)
		if not body.ready.is_connected(_apply_later):
			body.ready.connect(_apply_later, CONNECT_ONE_SHOT)
		return
	look = CharacterLook.sanitize(new_look)
	_reset()
	_colors()
	_head_shape()
	_hair()
	_stache()
	_brows()
	_eyes()
	_nose()
	_tan()
	_top()
	_tattoos()
	_accessories()
	body.tag_render_layers()
	_refit()


func _apply_later() -> void:
	apply.call_deferred(look)


func _process(delta: float) -> void:
	_t += delta
	for g in _googly:
		var p: Node3D = g.node
		if not is_instance_valid(p):
			continue
		g.cd -= delta
		if g.cd <= 0.0:
			g.cd = randf_range(0.15, 0.6)
			g.target = Vector3(randf_range(-0.28, 0.28), randf_range(-0.32, 0.1), 0.42)
		g.vel = g.vel * 0.86 + (g.target - p.position) * 0.9
		p.position += g.vel * delta * 6.0
	for s in _spinners:
		if is_instance_valid(s):
			s.rotation.y += delta * 18.0
	if _shirt and is_instance_valid(_shirt):
		var torso: MeshInstance3D = body._m.torso
		_shirt.transform = torso.transform.scaled_local(Vector3(1.04, 1.0, 1.06))


# ----------------------------------------------------------------- reset

func _reset() -> void:
	for n in _made:
		if is_instance_valid(n):
			n.queue_free()
	_made.clear()
	_fitters.clear()
	_googly.clear()
	_spinners.clear()
	_shirt = null
	var m: Dictionary = body._m
	if _skin_parts.is_empty():
		for k in m:
			if m[k].material_override == body._mat_skin:
				_skin_parts.append(k)
	for k in _skin_parts:
		m[k].material_override = body._mat_skin
	body._head.scale = Vector3.ONE * body.head_size
	m.head_mesh.mesh = body._unit_sphere
	m.hair.visible = true
	m.headband.visible = true
	for side in ["l", "r"]:
		m["eye_" + side].visible = true
		m["pupil_" + side].material_override = body._mats.black
		m["brow_" + side].visible = true
		m["brow_" + side].scale = Vector3(0.07, 0.016, 0.02)
	m.nose.position = Vector3(0, -0.01, 0.16)
	m.nose.scale = Vector3(0.06, 0.055, 0.06)
	m.nose.material_override = body._mat_skin


# ----------------------------------------------------------------- helpers

func _mat(c: Color, outline := true, extra := {}) -> ShaderMaterial:
	return body._toon(c, outline, extra)


func _sphere(parent: Node3D, pos: Vector3, scale: Vector3, mat: Material, nm := "Look") -> MeshInstance3D:
	return _mesh(parent, body._unit_sphere, pos, scale, mat, nm)


func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3, scale: Vector3, mat: Material, nm := "Look") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale
	parent.add_child(mi, true)
	_made.append(mi)
	return mi


func _face() -> Node3D:
	return body._head.get_node("face")


func _gear() -> Color:
	return CharacterLook.color_of("gear_color", look.gear_color)


## Vertices of a body part mesh in a horizontal slice at fraction t (0 = bottom of
## the part, 1 = top), in the part's own mesh space.
func _slice(mi: MeshInstance3D, t: float, half := 0.04) -> PackedVector3Array:
	var out := PackedVector3Array()
	if mi == null or mi.mesh == null or mi.mesh.get_surface_count() == 0:
		return out
	var aabb := mi.mesh.get_aabb()
	var y := aabb.position.y + aabb.size.y * t
	var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var band := aabb.size.y * half
	for v in verts:
		if absf(v.y - y) <= band:
			out.append(v)
	return out


## Point on a part's skin in direction dir at height fraction t, in the space
## of the part's parent (so a child of the parent sits on the skin).
func _skin_point(mi: MeshInstance3D, t: float, dir: Vector3) -> Vector3:
	var pts := _slice(mi, t)
	if pts.is_empty():
		return mi.position
	var best := pts[0]
	var bd := -INF
	for v in pts:
		var d := v.dot(dir)
		if d > bd:
			bd = d
			best = v
	return mi.transform * (best + dir * 0.004)


## Ring around a part at height fraction t: {center (parent space), rx, rz}.
func _ring(mi: MeshInstance3D, t: float) -> Dictionary:
	var pts := _slice(mi, t)
	if pts.is_empty():
		return {"center": mi.position, "rx": 0.1, "rz": 0.1}
	var x0 := INF; var x1 := -INF; var z0 := INF; var z1 := -INF; var ys := 0.0
	for v in pts:
		x0 = minf(x0, v.x); x1 = maxf(x1, v.x); z0 = minf(z0, v.z); z1 = maxf(z1, v.z); ys += v.y
	var c := Vector3((x0 + x1) * 0.5, ys / pts.size(), (z0 + z1) * 0.5)
	var s := mi.scale
	return {"center": mi.transform * c, "rx": (x1 - x0) * 0.5 * s.x, "rz": (z1 - z0) * 0.5 * s.z}


func _refit() -> void:
	for f in _fitters:
		f.call()


# ----------------------------------------------------------------- pieces

func _colors() -> void:
	var skin := CharacterLook.color_of("skin", look.skin)
	body.skin_color = skin
	body._mat_skin.set_shader_parameter("albedo", skin)
	body._mats.shorts.set_shader_parameter("albedo", CharacterLook.color_of("shorts_color", look.shorts_color))
	body._mats.hair.set_shader_parameter("albedo", CharacterLook.color_of("hair_color", look.hair_color))
	body._mats.band.set_shader_parameter("albedo", _gear())


func _head_shape() -> void:
	var s := {
		"normal": Vector3.ONE, "bobble": Vector3(1.55, 1.55, 1.55), "pea": Vector3(0.62, 0.62, 0.62),
		"egg": Vector3(0.92, 1.42, 0.92), "melon": Vector3(1.45, 0.85, 1.15),
		"long": Vector3(0.8, 1.75, 0.85), "cube": Vector3(1.05, 1.05, 1.05),
	}
	body._head.scale = s.get(look.head, Vector3.ONE) * body.head_size
	if look.head == "cube":
		var box := BoxMesh.new()
		box.size = Vector3.ONE * 0.92
		body._m.head_mesh.mesh = box


func _hair() -> void:
	var f := _face()
	var hm: Material = body._mats.hair
	var hair: MeshInstance3D = body._m.hair
	match look.hair:
		"bald", "afro", "combover", "flattop":
			hair.visible = false
	match look.hair:
		"mohawk":
			hair.visible = false
			for i in 6:
				var th := lerpf(-0.75, 1.5, i / 5.0)
				var fin := _mesh(f, BoxMesh.new(), Vector3(0, 0.15 * cos(th), -0.15 * sin(th)),
					Vector3(0.035, 0.14 - absf(th - 0.3) * 0.03, 0.07), hm, "Mohawk")
				fin.rotation.x = -th
		"mullet":
			_sphere(f, Vector3(0, -0.07, -0.135), Vector3(0.27, 0.26, 0.11), hm, "Mullet")
			_sphere(f, Vector3(0, -0.18, -0.13), Vector3(0.2, 0.14, 0.08), hm, "Mullet")
		"afro":
			_sphere(f, Vector3(0, 0.1, -0.03), Vector3(0.5, 0.44, 0.47), hm, "Afro")
		"bun":
			_sphere(f, Vector3(0, 0.15, -0.12), Vector3(0.11, 0.1, 0.11), hm, "Bun")
		"spikes":
			var tips := _mat(Color(1.0, 0.92, 0.55))
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.035
			cone.height = 0.13
			for i in 9:
				var a := i * TAU / 9.0
				var tilt := 0.55 if i > 0 else 0.0
				var dir := Vector3(sin(a) * sin(tilt), cos(tilt), cos(a) * sin(tilt) - 0.25).normalized()
				var sp := _mesh(f, cone, Vector3(0, 0.04, -0.02) + dir * 0.15, Vector3.ONE, tips, "Spike")
				sp.basis = Basis(Quaternion(Vector3.UP, dir))
		"combover":
			for i in 4:
				var strand := _mesh(f, BoxMesh.new(), Vector3(-0.02 + i * 0.02, 0.163 - absf(i - 1.5) * 0.004, 0.04 - i * 0.04),
					Vector3(0.28, 0.01, 0.018), hm, "Combover")
				strand.rotation = Vector3(0.2 * (i - 1.5), 0.15, 0.12)
		"flattop":
			_mesh(f, BoxMesh.new(), Vector3(0, 0.12, -0.01), Vector3(0.3, 0.16, 0.29), hm, "FlatTop")
		"rattail":
			var tail := CylinderMesh.new()
			tail.top_radius = 0.018
			tail.bottom_radius = 0.008
			tail.height = 0.34
			var t := _mesh(f, tail, Vector3(0, -0.2, -0.17), Vector3.ONE, hm, "RatTail")
			t.rotation.x = 0.25


func _stache() -> void:
	var f := _face()
	var hm: Material = body._mats.hair
	match look.stache:
		"handlebar":
			_sphere(f, Vector3(0, -0.045, 0.148), Vector3(0.11, 0.032, 0.04), hm, "Stache")
			for sgn in [-1.0, 1.0]:
				var arm := _sphere(f, Vector3(0.068 * sgn, -0.035, 0.138), Vector3(0.05, 0.025, 0.03), hm, "Stache")
				arm.rotation.z = 0.5 * sgn
				_sphere(f, Vector3(0.088 * sgn, -0.01, 0.128), Vector3(0.026, 0.03, 0.026), hm, "Stache")
		"walrus":
			_sphere(f, Vector3(0, -0.062, 0.146), Vector3(0.18, 0.075, 0.065), hm, "Stache")
		"pencil":
			_mesh(f, BoxMesh.new(), Vector3(0, -0.05, 0.152), Vector3(0.09, 0.008, 0.012), hm, "Stache")
		"beard":
			_sphere(f, Vector3(0, -0.13, 0.02), Vector3(0.3, 0.21, 0.26), hm, "Beard")
			_sphere(f, Vector3(0, -0.048, 0.146), Vector3(0.12, 0.035, 0.04), hm, "Stache")
		"goatee":
			_sphere(f, Vector3(0, -0.12, 0.12), Vector3(0.06, 0.085, 0.05), hm, "Goatee")
		"chops":
			for sgn in [-1.0, 1.0]:
				_sphere(f, Vector3(0.135 * sgn, -0.06, 0.05), Vector3(0.05, 0.13, 0.09), hm, "Chops")
		"soul":
			_sphere(f, Vector3(0, -0.104, 0.138), Vector3(0.022, 0.026, 0.016), hm, "SoulPatch")


func _brows() -> void:
	var m: Dictionary = body._m
	match look.brows:
		"unibrow":
			for s in ["l", "r"]:
				m["brow_" + s].visible = false
			_mesh(_face(), BoxMesh.new(), Vector3(0, 0.083, 0.144), Vector3(0.17, 0.022, 0.022), body._mats.hair, "Unibrow")
		"bushy":
			for s in ["l", "r"]:
				m["brow_" + s].scale = Vector3(0.09, 0.034, 0.034)
		"none":
			for s in ["l", "r"]:
				m["brow_" + s].visible = false


func _googly_eye(parent: Node3D, pos: Vector3, size: float) -> void:
	var white := _sphere(parent, pos, Vector3(size, size, size * 0.4), body._mats.white, "Googly")
	var pupil := MeshInstance3D.new()
	pupil.mesh = body._unit_sphere
	pupil.material_override = body._mats.black
	pupil.scale = Vector3(0.42, 0.42, 0.3)
	pupil.position = Vector3(0, -0.2, 0.42)
	white.add_child(pupil)
	_googly.append({"node": pupil, "vel": Vector3.ZERO, "target": pupil.position, "cd": 0.0})


func _eyes() -> void:
	var m: Dictionary = body._m
	var f := _face()
	match look.eyes:
		"googly":
			for sgn in [1.0, -1.0]:
				_googly_eye(f, Vector3(0.058 * sgn, 0.03, 0.15), 0.1)
		"cyclops":
			for s in ["l", "r"]:
				m["eye_" + s].visible = false
			_googly_eye(f, Vector3(0, 0.035, 0.155), 0.14)
		"laser":
			var red := _mat(Color(1.0, 0.1, 0.05), false, {"rim_amount": 0.0, "unlit": 1.0})
			for s in ["l", "r"]:
				m["pupil_" + s].material_override = red


func _nose() -> void:
	var n: MeshInstance3D = body._m.nose
	match look.nose:
		"honker":
			n.position = Vector3(0, -0.02, 0.17)
			n.scale = Vector3(0.11, 0.1, 0.12)
		"clown":
			n.position = Vector3(0, -0.01, 0.175)
			n.scale = Vector3(0.08, 0.08, 0.08)
			n.material_override = _mat(Color(1.0, 0.12, 0.12), true, {"unlit": 0.2})
		"button":
			n.scale = Vector3(0.035, 0.03, 0.035)
		"pointy":
			n.position = Vector3(0, -0.01, 0.23)
			n.scale = Vector3(0.04, 0.04, 0.2)


func _tan() -> void:
	if look.tan == "none":
		return
	var skin := CharacterLook.color_of("skin", look.skin)
	var pale := _mat(skin.lerp(Color(1.0, 0.93, 0.88), 0.4))
	var parts: Array[String] = []
	var m: Dictionary = body._m
	match look.tan:
		"farmer":
			for k in m:
				if k == "torso" or k == "belly" or k.begins_with("pec_") or k.begins_with("ab_") \
						or k.begins_with("delt_") or k.begins_with("upper_arm_") or k.begins_with("trap_") \
						or k.begins_with("thigh_"):
					parts.append(k)
		"tank":
			for k in m:
				if k == "torso" or k == "belly" or k.begins_with("pec_") or k.begins_with("ab_"):
					parts.append(k)
		"goggle":
			for sgn in [1.0, -1.0]:
				_sphere(_face(), Vector3(0.058 * sgn, 0.028, 0.128), Vector3(0.105, 0.085, 0.05), pale, "GoggleTan")
	for k in parts:
		m[k].material_override = pale


func _top() -> void:
	if look.top == "none":
		return
	var c := CharacterLook.color_of("top_color", look.top_color)
	var mat := ShaderMaterial.new()
	mat.shader = SHIRT_SHADER
	mat.set_shader_parameter("albedo", c)
	var torso: MeshInstance3D = body._m.torso
	var top := CartoonBody.TORSO_LEN * 0.94
	var ranges := {"stringer": [0.17, top], "crop": [0.43, top], "tank": [0.15, top]}
	var r: Array = ranges[look.top]
	mat.set_shader_parameter("y_min", r[0])
	mat.set_shader_parameter("y_max", r[1])
	mat.set_shader_parameter("holes", 1.0 if look.top == "stringer" else 0.0)
	_shirt = _mesh(torso.get_parent(), torso.mesh, torso.position, Vector3.ONE, mat, "Shirt")
	# Pecs (and the belly, unless it's a crop top) are separate blobs: dye them.
	var cloth := _mat(c)
	var m: Dictionary = body._m
	for k in m:
		if k.begins_with("pec_") or k.begins_with("ab_") or (k == "belly" and look.top != "crop"):
			m[k].material_override = cloth
	_fitters.append(func():
		if is_instance_valid(_shirt):
			_shirt.mesh = body._m.torso.mesh)


func _tattoo(parent: Node3D, text: String, size: float, place: Callable) -> void:
	var l := Label3D.new()
	l.name = "Tattoo"
	l.text = text
	l.font_size = 64
	l.pixel_size = size / 64.0
	l.outline_size = 0
	l.modulate = INK
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.line_spacing = -8
	parent.add_child(l, true)
	_made.append(l)
	_fitters.append(func():
		if is_instance_valid(l):
			var tf: Array = place.call()
			var dir: Vector3 = tf[1]
			l.position = tf[0]
			l.basis = Basis.looking_at(-dir, Vector3.UP)
	)


func _on_skin(part: String, t: float, dir: Vector3) -> Callable:
	return func() -> Array:
		var mi: MeshInstance3D = body._m[part]
		var d := dir.normalized()
		return [_skin_point(mi, t, d), d]


func _tattoos() -> void:
	var m: Dictionary = body._m
	for id in look.tattoos:
		match id:
			"mom":
				_tattoo(m.upper_arm_l.get_parent(), "I <3\nMOM", 0.04, _on_skin("upper_arm_l", 0.55, Vector3(1, 0, 0.25)))
			"chest":
				_tattoo(m.torso.get_parent(), "NO PAIN\nNO GAIN", 0.045, _on_skin("torso", 0.87, Vector3(0, 0.15, 1)))
			"cardio":
				_tattoo(m.forearm_r.get_parent(), "CARDIO\nIS A LIE", 0.028, _on_skin("forearm_r", 0.55, Vector3(-0.3, 0, 1)))
			"barcode":
				_tattoo(m.neck_mesh.get_parent(), "|| ||| | ||", 0.035, _on_skin("neck_mesh", 0.45, Vector3(0.8, 0, -0.6)))
			"eagle":
				_tattoo(m.torso.get_parent(), "~EAGLE~", 0.09, _on_skin("torso", 0.8, Vector3(0, 0, -1)))
			"stamp":
				_tattoo(m.torso.get_parent(), "GAINZ", 0.06, _on_skin("torso", 0.47, Vector3(0, 0, -1)))
			"legday":
				_tattoo(m.shin_l.get_parent(), "LEG\nDAY?", 0.035, _on_skin("shin_l", 0.62, Vector3(0, 0, -1)))
			"swole":
				var f := _face()
				_tattoo(f, "SWOLE", 0.022, func() -> Array:
					var d := Vector3(0.75, 0, 0.66).normalized()
					return [Vector3(0.105, -0.045, 0.118), d])


func _accessories() -> void:
	var m: Dictionary = body._m
	var acc: Array = look.acc
	m.headband.visible = acc.has("headband")
	var gold := _mat(Color(1.0, 0.8, 0.2), true, {"unlit": 0.25, "rim_amount": 0.8})
	var f := _face()
	if acc.has("chain"):
		var neck: MeshInstance3D = m.neck_mesh
		var torus := TorusMesh.new()
		torus.inner_radius = 0.88
		torus.outer_radius = 1.0
		var chain := _mesh(neck.get_parent(), torus, Vector3.ZERO, Vector3.ONE, gold, "Chain")
		var medal := CylinderMesh.new()
		medal.top_radius = 0.035
		medal.bottom_radius = 0.035
		medal.height = 0.008
		var med := _mesh(chain.get_parent(), medal, Vector3.ZERO, Vector3.ONE, gold, "Medallion")
		med.rotation.x = PI / 2
		_fitters.append(func():
			var r := _ring(neck, 0.5)
			var rad: float = maxf(r.rx, r.rz) + 0.03
			chain.position = r.center + Vector3(0, -0.02, 0.01)
			chain.scale = Vector3(rad, rad * 0.9, rad * 1.1)
			chain.rotation.x = deg_to_rad(-22)
			med.position = chain.position + Vector3(0, -0.05 - rad * 0.4, rad * 1.1 + 0.015))
	if acc.has("sweatbands"):
		for s in ["l", "r"]:
			var fa: MeshInstance3D = m["forearm_" + s]
			var torus := TorusMesh.new()
			torus.inner_radius = 0.75
			torus.outer_radius = 1.0
			var band := _mesh(fa.get_parent(), torus, Vector3.ZERO, Vector3.ONE, body._mats.band, "Sweatband")
			_fitters.append(func():
				var r := _ring(fa, 0.1)
				var rad: float = maxf(r.rx, r.rz) + 0.012
				band.position = r.center
				band.scale = Vector3(rad, rad * 2.2, rad))
	if acc.has("belt") or acc.has("fannypack"):
		var torso: MeshInstance3D = m.torso
		var torus := TorusMesh.new()
		torus.inner_radius = 0.9
		torus.outer_radius = 1.0
		var is_belt := acc.has("belt")
		var leather: Material = _mat(Color(0.3, 0.16, 0.08)) if is_belt else body._mats.band
		var ring := _mesh(torso.get_parent(), torus, Vector3.ZERO, Vector3.ONE, leather, "Belt")
		var buckle := _mesh(torso.get_parent(), BoxMesh.new(), Vector3.ZERO, Vector3(0.08, 0.07, 0.02), gold, "Buckle")
		buckle.visible = is_belt
		var pack: MeshInstance3D
		if acc.has("fannypack"):
			pack = _mesh(torso.get_parent(), body._unit_sphere, Vector3.ZERO, Vector3(0.22, 0.12, 0.09), _mat(_gear().lerp(Color(1, 0.4, 0.8), 0.5)), "FannyPack")
		_fitters.append(func():
			var r := _ring(torso, 0.34)
			ring.position = r.center
			ring.scale = Vector3(r.rx + 0.012, 1.6 if is_belt else 0.5, r.rz + 0.012)
			var front: float = r.center.z + r.rz + 0.01
			var belly: MeshInstance3D = m.belly
			if belly.visible:
				var b_anchor: Node3D = belly.get_parent()
				var bz: float = b_anchor.position.z + belly.scale.z * 0.5
				if absf(b_anchor.position.y - r.center.y) < 0.14:
					front = maxf(front, bz)
			buckle.position = Vector3(0, r.center.y, front)
			if pack:
				pack.position = Vector3(0, r.center.y - 0.03, front + 0.04))
	if acc.has("shades"):
		var lens := _mat(Color(0.05, 0.05, 0.08), true, {"rim_amount": 1.0})
		for sgn in [1.0, -1.0]:
			_sphere(f, Vector3(0.058 * sgn, 0.025, 0.16), Vector3(0.095, 0.075, 0.03), lens, "Shades")
			var arm := _mesh(f, BoxMesh.new(), Vector3(0.12 * sgn, 0.04, 0.07), Vector3(0.008, 0.01, 0.16), gold, "Shades")
			arm.rotation.y = -0.45 * sgn
		_mesh(f, BoxMesh.new(), Vector3(0, 0.045, 0.165), Vector3(0.04, 0.01, 0.01), gold, "Shades")
	if acc.has("socks"):
		var white := _mat(Color(0.97, 0.97, 1.0))
		for s in ["l", "r"]:
			var shin: MeshInstance3D = m["shin_" + s]
			var sock := _mesh(shin.get_parent(), body._unit_sphere, Vector3.ZERO, Vector3.ONE, white, "Sock")
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.5
			cyl.bottom_radius = 0.5
			cyl.height = 1.0
			sock.mesh = cyl
			var stripe := _mesh(shin.get_parent(), cyl, Vector3.ZERO, Vector3.ONE, body._mats.band, "SockStripe")
			_fitters.append(func():
				var top := _ring(shin, 0.62)
				var low := _ring(shin, 0.12)
				var rx: float = maxf(top.rx, low.rx) + 0.008
				var rz: float = maxf(top.rz, low.rz) + 0.008
				var y0: float = low.center.y - 0.05
				var y1: float = top.center.y
				sock.position = Vector3(top.center.x, (y0 + y1) * 0.5, (top.center.z + low.center.z) * 0.5)
				sock.scale = Vector3(rx * 2.0, y1 - y0, rz * 2.0)
				stripe.position = Vector3(sock.position.x, y1 - 0.03, sock.position.z)
				stripe.scale = Vector3(rx * 2.0 + 0.006, 0.025, rz * 2.0 + 0.006))
	if acc.has("partyhat"):
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.075
		cone.height = 0.22
		var hat := _mesh(f, cone, Vector3(0.04, 0.25, 0.0), Vector3.ONE, _mat(Color(0.65, 0.3, 1.0)), "PartyHat")
		hat.rotation.z = -0.3
		_sphere(hat, Vector3(0, 0.12, 0), Vector3(0.05, 0.05, 0.05), _mat(Color(1, 0.9, 0.2)), "Pompom")
	if acc.has("propeller"):
		_sphere(f, Vector3(0, 0.075, -0.01), Vector3(0.335, 0.22, 0.325), body._mats.band, "Beanie")
		var stalk := CylinderMesh.new()
		stalk.top_radius = 0.008
		stalk.bottom_radius = 0.008
		stalk.height = 0.06
		_mesh(f, stalk, Vector3(0, 0.205, -0.01), Vector3.ONE, gold, "Stalk")
		var prop := Node3D.new()
		prop.name = "Propeller"
		prop.position = Vector3(0, 0.24, -0.01)
		f.add_child(prop)
		_made.append(prop)
		for c in [Color(1, 0.2, 0.2), Color(0.2, 0.5, 1)]:
			var blade := _sphere(prop, Vector3.ZERO, Vector3(0.24, 0.008, 0.045), _mat(c), "Blade")
			blade.rotation.y = 0.0 if c.r > 0.5 else PI / 2
		_spinners.append(prop)
