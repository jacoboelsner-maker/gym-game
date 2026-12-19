## Speed-up: bakes the level's many little static meshes into a few big ones.
##
## The garage is built from ~750 separate boxes, spheres and cylinders, each with
## its own colour. The GPU draws each one separately (twice with the ink outline,
## and again for every shadow), which is what made the game slow. Meshes that never
## move, hide or get looked up by code are copied into one combined mesh per kind
## of material per area of the map, and the originals are removed. Plain toon
## colours are stored in the mesh's vertex colours, so one material covers every
## colour. Collision is untouched (it lives on the StaticBody3D parents, which stay).
##
## Left alone: anything in a group that code moves or hides (barbells, spinning
## fan blades, loose props, upgrade slots, night lamps), anything with a script,
## physics bodies that move, and the subtrees passed in `skip` (roof, upgrade slots).
extends RefCounted

## Groups whose nodes are only read for their position, so their meshes can merge.
const SAFE_GROUPS := ["exercise_station", "mirror", "food_spot", "whiteboard", "music_source"]
## Size of one merge area in metres. Smaller areas keep frustum and shadow
## culling working; bigger ones mean fewer draw calls. The garage is 10 x 12 m.
const CELL := 6.0

static var _shared := {}   # material look (minus colour) -> shared vertex-colour material


## Returns how many mesh nodes were replaced.
static func merge(root: Node3D, skip: Array = []) -> int:
	var found: Array[MeshInstance3D] = []
	_collect(root, root, skip, found)
	var to_root := root.global_transform.affine_inverse()
	var buckets := {}   # key -> {"mat", "shadow", "v", "n", "uv", "col", "idx"}
	for mi in found:
		var xf: Transform3D = to_root * mi.global_transform
		var mesh: Mesh = mi.mesh
		var c := xf * mi.get_aabb().get_center()
		var cell := Vector3i(floori(c.x / CELL), 0, floori(c.z / CELL))
		for si in mesh.get_surface_count():
			var m: Material = mi.material_override
			if m == null:
				m = mi.get_surface_override_material(si)
			if m == null:
				m = mesh.surface_get_material(si)
			if m == null or (mesh is ArrayMesh and (mesh as ArrayMesh).surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES):
				continue
			var tint := Color.WHITE
			var shared := _shared_for(m)
			if shared != null:
				tint = (m as BaseMaterial3D).albedo_color
				m = shared
			var key := "%d|%d|%s" % [m.get_instance_id(), mi.cast_shadow, cell]
			if not buckets.has(key):
				buckets[key] = {"mat": m, "shadow": mi.cast_shadow,
					"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(),
					"col": PackedColorArray(), "idx": PackedInt32Array()}
			_append(buckets[key], mesh.surface_get_arrays(si), xf, tint)
	for mi in found:
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	var holder := Node3D.new()
	holder.name = "MergedStatic"
	root.add_child(holder)
	for key in buckets:
		var b: Dictionary = buckets[key]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = b["v"]
		arr[Mesh.ARRAY_NORMAL] = b["n"]
		arr[Mesh.ARRAY_TEX_UV] = b["uv"]
		arr[Mesh.ARRAY_COLOR] = b["col"]
		arr[Mesh.ARRAY_INDEX] = b["idx"]
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var out := MeshInstance3D.new()
		out.mesh = am
		out.material_override = b["mat"]
		out.cast_shadow = b["shadow"]
		holder.add_child(out)
	return found.size()


static func _append(b: Dictionary, a: Array, xf: Transform3D, tint: Color) -> void:
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals = a[Mesh.ARRAY_NORMAL]
	var uvs = a[Mesh.ARRAY_TEX_UV]
	var cols = a[Mesh.ARRAY_COLOR]
	var idx = a[Mesh.ARRAY_INDEX]
	var vb: PackedVector3Array = b["v"]
	var nb: PackedVector3Array = b["n"]
	var ub: PackedVector2Array = b["uv"]
	var cb: PackedColorArray = b["col"]
	var base: int = vb.size()
	var nbasis := xf.basis.inverse().transposed()
	var has_n: bool = normals != null and normals.size() == verts.size()
	var has_uv: bool = uvs != null and uvs.size() == verts.size()
	var has_c: bool = cols != null and cols.size() == verts.size()
	for i in verts.size():
		vb.append(xf * verts[i])
		nb.append((nbasis * normals[i]).normalized() if has_n else Vector3.UP)
		ub.append(uvs[i] if has_uv else Vector2.ZERO)
		cb.append((cols[i] * tint) if has_c else tint)
	b["v"] = vb
	b["n"] = nb
	b["uv"] = ub
	b["col"] = cb
	var flip := xf.basis.determinant() < 0.0   # mirrored pieces need their triangles turned around
	var ids: PackedInt32Array = idx if (idx != null and idx.size() > 0) else PackedInt32Array(range(verts.size()))
	var out: PackedInt32Array = b["idx"]
	for i in range(0, ids.size() - 2, 3):
		if flip:
			out.append_array([base + ids[i], base + ids[i + 2], base + ids[i + 1]])
		else:
			out.append_array([base + ids[i], base + ids[i + 1], base + ids[i + 2]])
	b["idx"] = out


## Plain solid-colour materials (no texture, see-through or glow) can share one
## material that reads its colour from the mesh. Returns null for anything else.
static func _shared_for(m: Material) -> Material:
	if not (m is StandardMaterial3D):
		return null
	var s := m as StandardMaterial3D
	if s.albedo_texture != null or s.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
			or s.emission_enabled or s.vertex_color_use_as_albedo or s.albedo_color.a < 1.0:
		return null
	var key := "%s|%s|%s|%s|%s|%s|%s|%s|%s" % [s.diffuse_mode, s.specular_mode, s.metallic, s.roughness,
		s.rim_enabled, s.rim, s.rim_tint, s.shading_mode, _pass_key(s.next_pass)]
	if _shared.has(key):
		return _shared[key]
	var d: StandardMaterial3D = s.duplicate()
	d.albedo_color = Color.WHITE
	d.vertex_color_use_as_albedo = true
	d.vertex_color_is_srgb = true
	_shared[key] = d
	return d


## Outline passes are separate copies per colour but look the same, so compare
## them by shader and settings rather than by object.
static func _pass_key(p: Material) -> String:
	if p == null:
		return "-"
	if p is ShaderMaterial and (p as ShaderMaterial).shader != null:
		var sm := p as ShaderMaterial
		var k := str(sm.shader.get_instance_id())
		for u in sm.shader.get_shader_uniform_list():
			k += "|%s" % [sm.get_shader_parameter(u["name"])]
		return k
	return str(p.get_instance_id())


static func _collect(n: Node, root: Node, skip: Array, out: Array[MeshInstance3D]) -> void:
	if n != root:
		if n in skip or (n.get_script() != null) or n is RigidBody3D or n is CharacterBody3D \
				or n is AnimatableBody3D or n is Area3D or n is Skeleton3D:
			return
		for g in n.get_groups():
			if not str(g).begins_with("_") and not (str(g) in SAFE_GROUPS):
				return
		if n is Node3D and not (n as Node3D).visible:
			return
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null and mi.get_child_count() == 0 and mi.skin == null \
				and mi.mesh.get_surface_count() > 0 and not (mi.mesh is ArrayMesh and (mi.mesh as ArrayMesh).get_blend_shape_count() > 0):
			out.append(mi)
		return
	for c in n.get_children():
		_collect(c, root, skip, out)
