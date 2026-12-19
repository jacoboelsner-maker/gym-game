class_name WorldLight
extends Node3D
## Light that makes the block feel lived in, kept cheap for low-end PCs:
##  - warmer garage strip lights (no new real lights)
##  - street lamps all the way down the street, house windows and porch lights
##    that glow at night (emissive materials + the existing glow, no real lights)
##  - fake light pools on the ground under lamps, porches and the open garage
##    door: additive decals, one draw call per kind, no shadows
## Everything fades with the polish layer's day/night (GameWorld.night_amount()).

const B := preload("res://modules/gym-level/level/builder.gd")
const P := preload("res://modules/gym-level/level/palette.gd")
const POOL_SHADER := preload("res://game/world/light_pool.gdshader")

const GARAGE_WARM := Color("ffdcae")

var world: GameWorld
var bulb_mat: StandardMaterial3D
var lamp_pools: ShaderMaterial
var porch_pools: ShaderMaterial
var door_pool: ShaderMaterial
var _night := -1.0


func _init(w: GameWorld = null) -> void:
	world = w
	name = "WorldLight"


func _ready() -> void:
	_warm_garage()
	var lamp_spots := _far_street_lamps()
	# The two real street lamps from the gym-level get pools too.
	for l in get_tree().get_nodes_in_group("night_light"):
		if l is Node3D:
			var p: Vector3 = l.global_position
			lamp_spots.append(Vector3(p.x, 0.0, p.z))
	lamp_pools = _pool_material(Color("ffd98a"))
	_pools(lamp_spots, 4.2, lamp_pools, 0.07, "LampPools")
	porch_pools = _pool_material(Color("ffc870"))
	_pools(world.backdrop.porch_spots, 2.4, porch_pools, 0.05, "PorchPools")
	# Warm light spilling out of the open garage door onto the driveway.
	door_pool = _pool_material(GARAGE_WARM)
	var spill := _pools([Vector3(0, 0, 2.2)], 1.0, door_pool, 0.03, "DoorSpill")
	spill.scale = Vector3(5.2, 1, 3.4)
	_apply(0.0)


func _process(_delta: float) -> void:
	_tint_clouds()
	var n := world.night_amount()
	if absf(n - _night) > 0.002:
		_apply(n)


func _apply(n: float) -> void:
	_night = n
	var bd := world.backdrop
	bd.window_mat.emission_energy_multiplier = lerpf(0.0, 1.8, n)
	bd.window_mat.albedo_color = Color("9fd3ff").lerp(Color("5a4a3a"), n)
	bd.porch_mat.emission_energy_multiplier = lerpf(0.0, 3.5, n)
	bulb_mat.emission_energy_multiplier = lerpf(0.3, 4.0, n)
	lamp_pools.set_shader_parameter("strength", 0.9 * n)
	porch_pools.set_shader_parameter("strength", 0.6 * n)
	door_pool.set_shader_parameter("strength", lerpf(0.08, 0.95, n))


## Clouds pick up the sky's horizon colour (pink at sunset) and go dim at night.
func _tint_clouds() -> void:
	var level = world.game.get("level")
	var cm := world.backdrop.cloud_mat
	if level == null or cm == null or not ("env" in level) or level.env == null:
		return
	var sky = level.env.sky.sky_material if level.env.sky else null
	if not (sky is ProceduralSkyMaterial):
		return
	var hz: Color = sky.sky_horizon_color
	var n := _night if _night >= 0.0 else 0.0
	cm.albedo_color = Color.WHITE.lerp(hz, 0.35).lerp(Color("5d6a9a"), 0.7 * n)
	cm.emission = Color("dde8ff").lerp(hz, 0.5)
	cm.emission_energy_multiplier = lerpf(0.35, 0.15, n)


func _warm_garage() -> void:
	# Cosy, slightly golden garage light instead of office white.
	var level = world.game.get("level")
	if level == null:
		return
	for n in level.find_children("StripOmni", "OmniLight3D", true, false):
		n.light_color = GARAGE_WARM
		n.light_energy = 1.45
		n.omni_attenuation = 0.8


## Street lamps down both directions of the street (cheap: MultiMesh, emissive bulbs).
func _far_street_lamps() -> Array[Vector3]:
	var spots: Array[Vector3] = []
	var xs: Array[float] = []
	var x := 36.0
	while x < 230.0:
		xs.append(x)
		xs.append(-x)
		x += 24.0
	var pole := CylinderMesh.new()
	pole.top_radius = 0.08
	pole.bottom_radius = 0.08
	pole.height = 5.0
	pole.radial_segments = 8
	var arm := BoxMesh.new()
	arm.size = Vector3(0.12, 0.12, 1.2)
	var bulb := SphereMesh.new()
	bulb.radius = 0.22
	bulb.height = 0.44
	bulb.radial_segments = 10
	bulb.rings = 5
	bulb_mat = P.mat(Color("fff3b0"), false).duplicate()
	bulb_mat.emission_enabled = true
	bulb_mat.emission = Color("ffe8a8")
	var steel := P.mat(P.STEEL_DARK, false)
	var poles := _mm(pole, xs.size(), steel)
	var arms := _mm(arm, xs.size(), steel)
	var bulbs := _mm(bulb, xs.size(), bulb_mat)
	for i in xs.size():
		var base := Vector3(xs[i], 0, 9.6)
		poles.multimesh.set_instance_transform(i, Transform3D(Basis(), base + Vector3(0, 2.5, 0)))
		arms.multimesh.set_instance_transform(i, Transform3D(Basis(), base + Vector3(0, 5.0, 0.6)))
		bulbs.multimesh.set_instance_transform(i, Transform3D(Basis(), base + Vector3(0, 4.85, 1.15)))
		spots.append(base + Vector3(0, 0, 1.4))
	for m in [poles, arms, bulbs]:
		add_child(m)
	return spots


func _pool_material(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = POOL_SHADER
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("strength", 0.0)
	return m


func _pools(spots: Array, radius: float, mat: ShaderMaterial, y: float, node_name: String) -> MultiMeshInstance3D:
	var quad := PlaneMesh.new()
	quad.size = Vector2(2, 2)
	var mm := _mm(quad, spots.size(), mat)
	mm.name = node_name
	for i in spots.size():
		var p: Vector3 = spots[i]
		mm.multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(radius, 1, radius)), Vector3(p.x, y, p.z)))
	add_child(mm)
	return mm


func _mm(mesh: Mesh, count: int, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
