## Procedural meshes for chunkier cartoon props: bevelled boxes and lathed
## (spun) shapes like bumper plates, dumbbell heads and collars.
## Meshes are cached by their parameters, so 20 identical plates share one mesh.
extends RefCounted

static var _cache := {}


## Box with chamfered (bevelled) edges and corners. Flat shaded so the bevels
## catch a thin highlight under toon lighting, which reads as "rounded".
static func chamfer_box(size: Vector3, bevel: float) -> ArrayMesh:
	var key := "cb|%s|%s" % [size, bevel]
	if _cache.has(key):
		return _cache[key]
	var h := size * 0.5
	bevel = minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.95)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Corner points: one per (corner, face axis).
	var pt := func(sx: int, sy: int, sz: int, axis: int) -> Vector3:
		var p := Vector3(sx * (h.x - bevel), sy * (h.y - bevel), sz * (h.z - bevel))
		p[axis] = [sx, sy, sz][axis] * h[axis]
		return p
	# 6 faces
	for axis in 3:
		for s in [-1, 1]:
			var n := Vector3.ZERO
			n[axis] = s
			var q := []
			for a in [-1, 1]:
				for b in [-1, 1]:
					var c := [0, 0, 0]
					c[axis] = s
					c[(axis + 1) % 3] = a
					c[(axis + 2) % 3] = b
					q.append(pt.call(c[0], c[1], c[2], axis))
			_quad(st, q[0], q[1], q[3], q[2], n)
	# 12 edge bevels
	for axis in 3:          # edge runs along this axis
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for su in [-1, 1]:
			for sv in [-1, 1]:
				var q := []
				for sa in [-1, 1]:
					var c := [0, 0, 0]
					c[axis] = sa
					c[u] = su
					c[v] = sv
					q.append([pt.call(c[0], c[1], c[2], u), pt.call(c[0], c[1], c[2], v)])
				var n := Vector3.ZERO
				n[u] = su
				n[v] = sv
				_quad(st, q[0][0], q[1][0], q[1][1], q[0][1], n.normalized())
	# 8 corners
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			for sz in [-1, 1]:
				_tri(st, pt.call(sx, sy, sz, 0), pt.call(sx, sy, sz, 1), pt.call(sx, sy, sz, 2), Vector3(sx, sy, sz).normalized())
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh


## Spins a profile of (radius, height) points around the Y axis.
## Smooth around the axis, hard edges between profile segments.
## Points go bottom-to-top along the outside; radius 0 closes a cap.
static func lathe(profile: Array, segments := 24) -> ArrayMesh:
	var key := "la|%s|%d" % [profile, segments]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size() - 1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		var d := b - a
		# Outward normal of this profile segment in (r, y) space.
		var n2 := Vector2(d.y, -d.x).normalized()
		for s in segments:
			var t0 := TAU * s / segments
			var t1 := TAU * (s + 1) / segments
			var c0 := Vector3(cos(t0), 0, sin(t0))
			var c1 := Vector3(cos(t1), 0, sin(t1))
			var p00 := c0 * a.x + Vector3.UP * a.y
			var p01 := c1 * a.x + Vector3.UP * a.y
			var p10 := c0 * b.x + Vector3.UP * b.y
			var p11 := c1 * b.x + Vector3.UP * b.y
			var n0 := (c0 * n2.x + Vector3.UP * n2.y).normalized()
			var n1 := (c1 * n2.x + Vector3.UP * n2.y).normalized()
			_quad_smooth(st, [p00, p01, p11, p10], [n0, n1, n1, n0])
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh


## A bumper plate lying in the XZ plane (hole along Y), centred on the origin:
## rounded rubber rim, recessed face, raised steel-coloured hub drawn separately.
static func plate_profile(radius: float, thick: float) -> Array:
	var r := radius
	var t := thick * 0.5
	var rim := minf(t * 0.7, r * 0.12)
	return [
		Vector2(0.0, -t * 0.7), Vector2(r * 0.62, -t * 0.7), Vector2(r * 0.7, -t),
		Vector2(r - rim, -t), Vector2(r, -t + rim), Vector2(r, t - rim), Vector2(r - rim, t),
		Vector2(r * 0.7, t), Vector2(r * 0.62, t * 0.7), Vector2(0.0, t * 0.7),
	]


## Rounded cylinder (both ends softened), along Y.
static func soft_cylinder(radius: float, height: float, round_frac := 0.25) -> ArrayMesh:
	var h := height * 0.5
	var b := minf(radius * round_frac, h * 0.9)
	return lathe([
		Vector2(0, -h), Vector2(radius - b, -h), Vector2(radius - b * 0.3, -h + b * 0.3),
		Vector2(radius, -h + b), Vector2(radius, h - b), Vector2(radius - b * 0.3, h - b * 0.3),
		Vector2(radius - b, h), Vector2(0, h),
	])


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	# Godot's front faces: (b - a) x (c - a) points away from the normal.
	if (b - a).cross(c - a).dot(n) > 0.0:
		var tmp := b
		b = c
		c = tmp
	for p in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(p)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	_tri(st, a, b, c, n)
	_tri(st, a, c, d, n)


static func _quad_smooth(st: SurfaceTool, p: Array, n: Array) -> void:
	for tri in [[0, 1, 2], [0, 2, 3]]:
		var a: Vector3 = p[tri[0]]
		var b: Vector3 = p[tri[1]]
		var c: Vector3 = p[tri[2]]
		var fn: Vector3 = n[tri[0]] + n[tri[1]] + n[tri[2]]
		if (b - a).cross(c - a).length_squared() < 1e-12:
			continue
		var order: Array = tri
		if (b - a).cross(c - a).dot(fn) > 0.0:
			order = [tri[0], tri[2], tri[1]]
		for i in order:
			st.set_normal(n[i])
			st.add_vertex(p[i])
