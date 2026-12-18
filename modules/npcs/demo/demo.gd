extends Node3D
## Demo gym: a floor, some spots, the six caricatures and a stand-in player.
## Everything is built in code so there is nothing to wire up in the editor.

const Spot = preload("res://modules/npcs/npcs/gym_spot.gd")
const Player = preload("res://modules/npcs/demo/test_player.gd")
const ARCHETYPES := {
	"mirror_hog": preload("res://modules/npcs/npcs/archetypes/mirror_hog.gd"),
	"grunter": preload("res://modules/npcs/npcs/archetypes/grunter.gd"),
	"plate_hoarder": preload("res://modules/npcs/npcs/archetypes/plate_hoarder.gd"),
	"advice_guy": preload("res://modules/npcs/npcs/archetypes/advice_guy.gd"),
	"squat_rack_curler": preload("res://modules/npcs/npcs/archetypes/squat_rack_curler.gd"),
	"influencer": preload("res://modules/npcs/npcs/archetypes/influencer.gd"),
}

## Tests turn these off.
@export var player_input := true
@export var show_hud := true
## Non-zero gives every NPC a fixed seed so runs repeat exactly.
@export var seed_base := 0

var player: CharacterBody3D
var npcs := {}
var _log: Array[String] = []
var _log_label: Label
var _state_label: Label


func _ready() -> void:
	_build_world()
	_spawn_spots()
	var i := 0
	for id in ARCHETYPES:
		var npc: CharacterBody3D = ARCHETYPES[id].new()
		npc.name = id
		if seed_base != 0:
			npc.rng_seed = seed_base + i
		npc.position = Vector3(-4.0 + i * 1.6, 0.05, 6.5)
		add_child(npc)
		npcs[id] = npc
		i += 1
	player = Player.new()
	player.use_input = player_input
	player.position = Vector3(0, 0.05, 0)
	add_child(player)
	if show_hud:
		_build_hud()
		NpcEvents.npc_barked.connect(_on_bark)


func _process(_delta: float) -> void:
	if _state_label:
		var lines: Array[String] = []
		for id in npcs:
			var n = npcs[id]
			lines.append("%s: %s  (annoyed %.1f)" % [n.display_name, n.state_name(), n.annoyance])
		_state_label.text = "\n".join(lines)


func _on_bark(npc: Node, text: String, _kind: String) -> void:
	_log.push_front("%s: %s" % [npc.display_name, text])
	if _log.size() > 8:
		_log.pop_back()
	_log_label.text = "\n".join(_log)


func _add_spot(type: String, pos: Vector3, yaw_deg := 0.0) -> Node3D:
	var s: Node3D = Spot.new()
	s.spot_type = type
	s.position = pos
	s.rotation_degrees.y = yaw_deg
	add_child(s)
	return s


func _spawn_spots() -> void:
	_add_spot("mirror", Vector3(-3, 0, -8))
	_add_spot("mirror", Vector3(-1.4, 0, -8))
	_add_spot("bench", Vector3(4, 0, -3), 90)
	_add_spot("bench", Vector3(4, 0, 1), 90)
	_add_spot("squat_rack", Vector3(-6, 0, -2), 90)
	_add_spot("squat_rack", Vector3(-6, 0, 2), 90)
	_add_spot("fountain", Vector3(7, 0, 6), -90)
	_add_spot("phone_spot", Vector3(1, 0, 3))
	_add_spot("open_floor", Vector3(-2, 0, 4))


func _build_world() -> void:
	var floor_body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(24, 1, 20)
	col.shape = box
	col.position.y = -0.5
	floor_body.add_child(col)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box.size
	mesh.mesh = bm
	mesh.position.y = -0.5
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.5, 0.45)
	mesh.material_override = m
	floor_body.add_child(mesh)
	add_child(floor_body)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.15, 0.15, 0.2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	add_child(env)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 13, 13)
	add_child(cam)
	cam.look_at(Vector3(0, 0, -0.5))


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var help := Label.new()
	help.text = "WASD move   SPACE shove   Q drop dumbbell   E re-rack plates"
	help.position = Vector2(12, 8)
	layer.add_child(help)
	_state_label = Label.new()
	_state_label.position = Vector2(12, 36)
	layer.add_child(_state_label)
	_log_label = Label.new()
	_log_label.position = Vector2(12, 520)
	layer.add_child(_log_label)
