## Simple planar mirror: a SubViewport camera mirrored across the mirror plane,
## using an off-axis frustum so the reflection lines up exactly.
## The mirror faces its local +Z. Self-contained; any camera can be the viewer.
extends Node3D

@export var size := Vector2(2.4, 2.0)
@export var resolution_height := 720
## The camera whose view is being reflected. Defaults to the active camera.
@export var viewer: Camera3D

const MIRROR_LAYER := 1 << 19  # render layer 20: hidden from the mirror camera

var _vp: SubViewport
var _cam: Camera3D
var _quad: MeshInstance3D


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(int(resolution_height * size.x / size.y), resolution_height)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.msaa_3d = Viewport.MSAA_2X
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_FRUSTUM
	_cam.cull_mask = 0xFFFFF & ~MIRROR_LAYER
	_vp.add_child(_cam)

	_quad = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	_quad.mesh = q
	_quad.layers = MIRROR_LAYER
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = _vp.get_texture()
	mat.uv1_scale = Vector3(-1, 1, 1)
	mat.uv1_offset = Vector3(1, 0, 0)
	mat.albedo_color = Color(0.92, 0.97, 1.0)
	_quad.material_override = mat
	add_child(_quad)

	# Frame
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.2, 0.2, 0.24)
	for e in [[Vector3(0, size.y / 2 + 0.04, -0.02), Vector3(size.x + 0.16, 0.08, 0.06)],
			[Vector3(0, -size.y / 2 - 0.04, -0.02), Vector3(size.x + 0.16, 0.08, 0.06)],
			[Vector3(size.x / 2 + 0.04, 0, -0.02), Vector3(0.08, size.y, 0.06)],
			[Vector3(-size.x / 2 - 0.04, 0, -0.02), Vector3(0.08, size.y, 0.06)]]:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = e[1]
		b.mesh = bm
		b.material_override = frame_mat
		b.position = e[0]
		b.layers = MIRROR_LAYER
		add_child(b)


func _process(_delta: float) -> void:
	var view := viewer if viewer else get_viewport().get_camera_3d()
	if view == null or view == _cam:
		return
	var mt := global_transform
	var inv := mt.affine_inverse()
	var p_local := inv * view.global_position   # viewer in mirror space
	if p_local.z <= 0.01:
		_quad.visible = false
		return
	_quad.visible = true
	var d := p_local.z
	# Reflected camera sits behind the mirror, looking through it (+Z in mirror space).
	var cam_local := Transform3D(Basis(Vector3.UP, PI), Vector3(p_local.x, p_local.y, -d))
	_cam.global_transform = mt * cam_local
	_cam.near = d
	_cam.far = 60.0
	_cam.size = size.y
	_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	# Mirror centre (0,0) in camera space: right = -X(mirror), up = +Y.
	_cam.frustum_offset = Vector2(p_local.x, -p_local.y)
