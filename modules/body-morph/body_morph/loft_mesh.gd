## Builds smooth "sausage" meshes by lofting elliptical rings along an axis.
## Each ring can bulge more to the front (+Z) than to the back, which is how
## biceps, bellies, calves and glutes get their cartoon shapes.
class_name CartoonLoftMesh
extends RefCounted

## A profile is an Array of Dictionaries sorted by "t" (0..1 along the length):
## { t, rx, rzf, rzb, cx = 0, cz = 0 }
##   rx  = half width (X), rzf = front depth (+Z), rzb = back depth (-Z)
##   cx/cz = shift of the ring centre.

const FIELDS := ["rx", "rzf", "rzb", "cx", "cz"]


static func sample(profile: Array, t: float) -> Dictionary:
	var n := profile.size()
	if t <= profile[0].t:
		return _ring(profile[0])
	if t >= profile[n - 1].t:
		return _ring(profile[n - 1])
	var i := 0
	while i < n - 2 and t > profile[i + 1].t:
		i += 1
	var a: Dictionary = profile[i]
	var b: Dictionary = profile[i + 1]
	var pa: Dictionary = profile[maxi(i - 1, 0)]
	var pb: Dictionary = profile[mini(i + 2, n - 1)]
	var w := (t - float(a.t)) / maxf(float(b.t) - float(a.t), 0.0001)
	var out := {}
	for f in FIELDS:
		out[f] = cubic_interpolate(float(a.get(f, 0.0)), float(b.get(f, 0.0)), float(pa.get(f, 0.0)), float(pb.get(f, 0.0)), w)
	out.rx = maxf(out.rx, 0.004)
	out.rzf = maxf(out.rzf, 0.004)
	out.rzb = maxf(out.rzb, 0.004)
	return out


static func _ring(p: Dictionary) -> Dictionary:
	return {"rx": p.rx, "rzf": p.rzf, "rzb": p.rzb, "cx": p.get("cx", 0.0), "cz": p.get("cz", 0.0)}


## length: metres. down: true = grows along -Y (limbs), false = +Y (torso, neck).
## t0/t1 build only part of the profile (used for shorts). inflate scales radii.
static func build(length: float, profile: Array, down := false, rings := 20, segments := 18,
		t0 := 0.0, t1 := 1.0, inflate := 1.0, cap0 := true, cap1 := true, dome := 0.7) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sign := -1.0 if down else 1.0
	# Ring list: [y, rx, rzf, rzb, cx, cz]
	var ring_list: Array = []
	var start := sample(profile, t0)
	var finish := sample(profile, t1)
	const CAP_RINGS := 4
	if cap0:
		var r0: float = (start.rx + start.rzf + start.rzb) / 3.0 * inflate
		for k in range(CAP_RINGS, 0, -1):
			var ang := float(k) / float(CAP_RINGS + 1) * PI * 0.5
			var c := cos(ang)
			ring_list.append([t0 * length - sin(ang) * r0 * dome, start.rx * c, start.rzf * c, start.rzb * c, start.cx, start.cz])
	for i in rings + 1:
		var t: float = lerpf(t0, t1, float(i) / float(rings))
		var s := sample(profile, t)
		ring_list.append([t * length, s.rx, s.rzf, s.rzb, s.cx, s.cz])
	if cap1:
		var r1: float = (finish.rx + finish.rzf + finish.rzb) / 3.0 * inflate
		for k in range(1, CAP_RINGS + 1):
			var ang := float(k) / float(CAP_RINGS + 1) * PI * 0.5
			var c := cos(ang)
			ring_list.append([t1 * length + sin(ang) * r1 * dome, finish.rx * c, finish.rzf * c, finish.rzb * c, finish.cx, finish.cz])

	for r in ring_list:
		for j in segments:
			var a := TAU * float(j) / float(segments)
			var ca := cos(a)
			var sa := sin(a)
			var rz: float = r[2] if sa >= 0.0 else r[3]
			st.add_vertex(Vector3(r[4] + r[1] * ca * inflate, r[0] * sign, r[5] + rz * sa * inflate))
	var nr := ring_list.size()
	var flip := down
	for i in nr - 1:
		for j in segments:
			var j1 := (j + 1) % segments
			var a := i * segments + j
			var b := i * segments + j1
			var c := (i + 1) * segments + j
			var d := (i + 1) * segments + j1
			_tri(st, a, b, c, flip)
			_tri(st, b, d, c, flip)
	# Poles
	var first: Array = ring_list[0]
	var last: Array = ring_list[nr - 1]
	var p0 := nr * segments
	var y0: float = first[0] - (0.0 if not cap0 else (start.rx + start.rzf + start.rzb) / 3.0 * inflate * dome * 0.25)
	st.add_vertex(Vector3(first[4], y0 * sign, first[5]))
	var y1: float = last[0] + (0.0 if not cap1 else (finish.rx + finish.rzf + finish.rzb) / 3.0 * inflate * dome * 0.25)
	st.add_vertex(Vector3(last[4], y1 * sign, last[5]))
	var base_last := (nr - 1) * segments
	for j in segments:
		var j1 := (j + 1) % segments
		_tri(st, p0, j1, j, flip)
		_tri(st, p0 + 1, base_last + j, base_last + j1, flip)
	st.generate_normals()
	return st.commit()


static func _tri(st: SurfaceTool, a: int, b: int, c: int, flip: bool) -> void:
	if flip:
		st.add_index(a); st.add_index(c); st.add_index(b)
	else:
		st.add_index(a); st.add_index(b); st.add_index(c)
