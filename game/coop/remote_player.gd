class_name CoopRemotePlayer
extends AnimatableBody3D
## Another player in the co-op session, as seen on this computer.
## Their own computer runs their real character (movement, ragdolls, sets);
## this is a "puppet" that follows the state they send 20 times a second,
## drawn a little in the past so it moves smoothly. Solid, so you bump into them.

const INTERP_DELAY := 0.12     # seconds behind the newest state
## Same colours as the crew list in the HUD, so you can tell who is who.
const SLOT_SHORTS: Array = preload("res://modules/ui-hud/ui/theme/ui_theme.gd").PLAYER_COLORS

var peer_id := 0
var slot := 0
var display_name := ""
var body: CartoonBody
var body_stats: Dictionary = {}
## Newest received state, for tests and the crew HUD.
var pump := 0.0
var is_ragdoll := false
var states_received := 0
var first_position := Vector3.INF

var _visual: Node3D
var _label: Label3D
var _buf: Array = []           # [local_time, pos, yaw, ragdoll_center]
var _last_pos := Vector3.ZERO
var _step_t := 0.0


func _ready() -> void:
	sync_to_physics = false
	collision_layer = Chaos.LAYER_PLAYERS
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	body = CartoonBody.new()
	body.name = "Body"
	body.rotation.y = PI   # same as GymPlayer: CartoonBody faces +Z
	_visual.add_child(body)
	# Their character-creator look (skin, hair, stache, outfit...). Until it
	# arrives, wear the slot colour so you can still tell players apart.
	if Looks.looks.has(peer_id):
		LookDresser.dress(body, Looks.get_look(peer_id))
	else:
		body.set_colors(body.skin_color, SLOT_SHORTS[slot % SLOT_SHORTS.size()])
	Looks.look_changed.connect(_on_look_changed)
	if not body_stats.is_empty():
		body.apply_stats_dict(body_stats, true)
	_label = Label3D.new()
	_label.text = display_name
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position = Vector3(0, 2.25, 0)
	_label.font_size = 48
	_label.outline_size = 12
	_label.modulate = SLOT_SHORTS[slot % SLOT_SHORTS.size()].lightened(0.3)
	add_child(_label)


func _on_look_changed(pid: int, look: Dictionary) -> void:
	if pid == peer_id and body:
		LookDresser.dress(body, look)


## Grunt in the voice they picked in the creator.
func grunt(hard: bool) -> void:
	if not Looks.looks.has(peer_id):
		Audio.play(&"max_effort_grunt" if hard else &"rep_grunt", global_position, {"volume_db": -6.0})
	else:
		Looks.grunt_for(Looks.get_look(peer_id), hard, global_position)


func apply_body_stats(stats: Dictionary) -> void:
	body_stats = stats
	if body:
		body.apply_stats_dict(stats)


## state = [pos, yaw, flags, pump, oil, redness, ragdoll_center]
func push_state(state: Array) -> void:
	if state.size() < 7:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var flags := int(state[2])
	is_ragdoll = flags & 1 != 0
	pump = float(state[3])
	if body:
		body.pump = pump
		body.oil = float(state[4])
		body.redness = maxf(body.redness, float(state[5]))
	if first_position == Vector3.INF:
		first_position = state[0]
		global_position = state[0]
	states_received += 1
	_buf.append([now, state[0], float(state[1]), state[6]])
	if _buf.size() > 20:
		_buf.pop_front()


func _process(delta: float) -> void:
	if _buf.is_empty():
		return
	var t := Time.get_ticks_msec() / 1000.0 - INTERP_DELAY
	while _buf.size() > 2 and _buf[1][0] <= t:
		_buf.pop_front()
	var a: Array = _buf[0]
	var pos: Vector3 = a[1]
	var yaw: float = a[2]
	var rag: Vector3 = a[3]
	if _buf.size() >= 2 and t >= a[0]:
		var b: Array = _buf[1]
		var w := clampf((t - a[0]) / maxf(b[0] - a[0], 0.001), 0.0, 1.0)
		pos = (a[1] as Vector3).lerp(b[1], w)
		yaw = lerp_angle(a[2], b[2], w)
		rag = (a[3] as Vector3).lerp(b[3], w)
	global_position = pos
	_visual.rotation.y = yaw
	# Ragdolled: lie the body down where their ragdoll is.
	if is_ragdoll:
		_visual.global_position = rag - Vector3(0, 0.25, 0)
		_visual.rotation.x = lerpf(_visual.rotation.x, -PI / 2.0, minf(1.0, delta * 10.0))
	else:
		_visual.position = Vector3.ZERO
		_visual.rotation.x = 0.0
	# Walking bounce and footsteps, like the local player.
	var speed := Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length() / maxf(delta, 0.001)
	_last_pos = pos
	if speed > 0.5 and not is_ragdoll and speed < 20.0:
		body.position.y = absf(sin(Time.get_ticks_msec() * 0.012)) * 0.06
		_step_t += delta * speed
		if _step_t > 1.6:
			_step_t = 0.0
			Audio.play(&"footstep", global_position, {"volume_db": -14.0})
	else:
		body.position.y = lerpf(body.position.y, 0.0, minf(1.0, delta * 10.0))
