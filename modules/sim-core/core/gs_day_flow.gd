class_name GSDayFlow
extends RefCounted
## "The day doesn't flip until everyone is done" (Jacob's co-op rule).
##
## Two ways to use it:
## 1) Local / offline / tests: add every player's GymSim with add_player().
##    When all of them are done_for_day, every sim runs end_day() and
##    day_flipped fires. Works for solo too (one player).
## 2) Online with coop-net: each client owns only its own GymSim. Call
##    GSDayFlow.bind_coop_net(coop_net_node, my_sim) once. It forwards
##    "I'm done" to coop-net (set_day_done) and runs my_sim.end_day() when
##    coop-net emits day_flipped. coop-net keeps the flags and decides the flip.
##    The HUD's done button should call my_sim.set_done_for_day(done).

signal waiting_changed(done_count: int, total: int, waiting_on: Array)
signal day_flipped(day: int, reports: Dictionary)

var players: Dictionary = {}   # player id -> GymSim
var _flipping := false


func add_player(id: Variant, sim: GymSim) -> void:
	players[id] = sim
	sim.done_for_day_changed.connect(_on_done_changed.bind(id))
	_emit_waiting()


func remove_player(id: Variant) -> void:
	if not players.has(id):
		return
	var sim: GymSim = players[id]
	if sim.done_for_day_changed.is_connected(_on_done_changed):
		sim.done_for_day_changed.disconnect(_on_done_changed)
	players.erase(id)
	_check()  # the last holdout may have just left


func waiting_on() -> Array:
	var w := []
	for id in players.keys():
		if not players[id].done_for_day:
			w.append(id)
	return w


func _on_done_changed(_done: bool, _id: Variant) -> void:
	_emit_waiting()
	_check()


func _emit_waiting() -> void:
	var w := waiting_on()
	waiting_changed.emit(players.size() - w.size(), players.size(), w)


func _check() -> void:
	if _flipping or players.is_empty() or not waiting_on().is_empty():
		return
	_flipping = true
	var reports := {}
	var new_day := 0
	for id in players.keys():
		reports[id] = players[id].end_day()
		new_day = maxi(new_day, players[id].day)
	_flipping = false
	day_flipped.emit(new_day, reports)
	_emit_waiting()


## Online glue for the coop-net module (duck-typed so this folder has no hard
## dependency on it). Needs: set_day_done(bool), signal day_flipped(day).
static func bind_coop_net(net: Object, local_sim: GymSim) -> void:
	if net.has_method("set_day_done"):
		local_sim.done_for_day_changed.connect(func(done: bool): net.call("set_day_done", done))
	if net.has_signal("day_flipped"):
		net.connect("day_flipped", func(_day: int): local_sim.end_day())
