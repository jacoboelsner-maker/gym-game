extends Node
## Autoload "Looks": the local player's character-creator look, saved to disk,
## plus everyone else's looks in co-op.
##
##   Looks.local_look                 # Dictionary (see CharacterLook)
##   Looks.set_local_look(look)       # saves and, when online, sends it to the crew
##   Looks.get_look(peer_id)          # someone's look (default look if unknown)
##   Looks.look_changed(peer_id, look)  # fires when anyone's look arrives/changes
##   Looks.grunt(hard, pos)           # plays a grunt in the local player's chosen voice
##   Looks.grunt_for(look, hard, pos) # ... in anyone's voice
##   Looks.apply_start_build(sim)     # new save: skinny noodle or dad bod
##
## Co-op uses only public CoopNet calls: clients request_action("set_look"),
## the host checks it and broadcast_event("look") to everyone. When someone
## joins, the host resends every look ("looks_all").

signal look_changed(peer_id: int, look: Dictionary)

const SAVE_PATH := "user://character_look.json"
## Starting body fat % for the sim when a new save is made.
const START_FAT_PCT := {"skinny": 11.0, "dad_bod": 31.0}

var local_look: Dictionary = CharacterLook.default_look()
var has_saved_look := false
## peer_id -> look. Filled while online.
var looks: Dictionary = {}
## Set by the creator so the gym skips its title screen right after dressing up.
var skip_title_once := false


func _ready() -> void:
	load_look()
	var net := get_node_or_null("/root/CoopNet")
	if net:
		net.action_requested.connect(_on_action_requested)
		net.game_event.connect(_on_game_event)
		net.player_joined.connect(_on_player_joined)
		net.player_left.connect(func(pid): looks.erase(pid))
		net.joined_lobby.connect(_publish)
		net.hosting_started.connect(func(_code): _publish())


## Go to the character creator; "LET'S LIFT!" comes back to the gym.
func open_creator() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred("res://game/creator/character_creator.tscn")


func set_local_look(look: Dictionary, save := true) -> void:
	local_look = CharacterLook.sanitize(look)
	if save:
		save_look()
	_publish()
	look_changed.emit(_local_id(), local_look)


func get_look(peer_id: int) -> Dictionary:
	if peer_id == _local_id() or not looks.has(peer_id):
		return local_look if peer_id == _local_id() else CharacterLook.default_look()
	return looks[peer_id]


func save_look() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"look": local_look, "name": UiBus.local_name}, "  "))
		has_saved_look = true


func load_look() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if data is Dictionary:
		local_look = CharacterLook.sanitize(data.get("look", {}))
		has_saved_look = true
		var n := str(data.get("name", ""))
		if n != "" and n != "You" and UiBus.local_name == "You":
			UiBus.local_name = n


## Grunt in the local player's voice. hard = max-effort strain.
func grunt(hard: bool, pos: Variant = null) -> void:
	grunt_for(local_look, hard, pos)


func grunt_for(look: Dictionary, hard: bool, pos: Variant = null) -> void:
	var fx: Dictionary = CharacterLook.VOICE_FX.get(look.get("voice", "bro"), CharacterLook.VOICE_FX.bro)
	var event := &"max_effort_grunt" if hard else &"rep_grunt"
	var base := randf_range(0.9, 1.1)
	var cfg: Dictionary = Audio.events.get(event, {})
	Audio.play(event, pos, {"pitch": base * float(fx.pitch), "volume_db": float(cfg.get("volume_db", 0.0)) + float(fx.db)})


## Call on a brand new sim (no save file yet) so the starting body matches the
## creator's pick. Muscle starts untrained either way; only fat differs.
func apply_start_build(sim: Object) -> void:
	var pct: float = START_FAT_PCT.get(local_look.get("build", "skinny"), 22.0)
	sim.body_fat_pct = pct
	sim.fat_kg = sim.lean_mass_kg() * pct / (100.0 - pct)


## Body-morph preset for the creator preview.
static func build_preset(build: String) -> String:
	return "dad_bod" if build == "dad_bod" else "skinny"


# ------------------------------------------------------------------ co-op

func _local_id() -> int:
	var net := get_node_or_null("/root/CoopNet")
	return net.local_peer_id() if net and net.is_online() else 1


func _publish() -> void:
	var net := get_node_or_null("/root/CoopNet")
	if net and net.is_online():
		net.request_action(&"set_look", {"look": local_look})


func _on_action_requested(peer_id: int, action: StringName, data: Dictionary) -> void:
	if action != &"set_look":
		return
	var look := CharacterLook.sanitize(data.get("look", {}))
	CoopNet.broadcast_event(&"look", {"peer": peer_id, "look": look})


func _on_player_joined(_peer_id: int, _info: Dictionary) -> void:
	if CoopNet.is_host():
		var all := {}
		for pid in looks:
			all[pid] = looks[pid]
		all[1] = local_look
		CoopNet.broadcast_event(&"looks_all", {"looks": all})


func _on_game_event(event: StringName, data: Dictionary) -> void:
	match event:
		&"look":
			_store(int(data.get("peer", 0)), data.get("look", {}))
		&"looks_all":
			var all: Variant = data.get("looks", {})
			if all is Dictionary:
				for pid in all:
					_store(int(pid), all[pid])


func _store(pid: int, look: Variant) -> void:
	if pid <= 0:
		return
	var clean := CharacterLook.sanitize(look)
	if pid != _local_id() and looks.get(pid) == clean:
		return
	if pid != _local_id():
		looks[pid] = clean
	look_changed.emit(pid, clean)
