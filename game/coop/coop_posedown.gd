class_name CoopPosedown
extends Node
## Hook for the end-of-day posedown vote (Jacob's idea: at the end of each day
## everyone rates who looks the most jacked). This file only does the network
## part; the vote screen lives with the mirror-posing work.
##
## How to use it (for the vote screen):
##   1. Set CoopPosedown.enabled = true (e.g. at game start). While it is on,
##      the day does NOT flip the moment everyone is done. Instead:
##   2. `started(contestants, seconds)` fires on every computer.
##      contestants = [{peer_id, name, slot}]. Show the vote screen.
##   3. Call `vote(peer_id)` when the local player picks someone.
##   4. `votes_changed(cast, total)` fires as votes come in.
##   5. `finished(result)` fires everywhere: {votes: {peer_id: count}, winners: [peer_id], winner_name}.
##      After `result_hold_seconds` the host flips the day as usual.
## Off (default): the day flips straight away, same as before.
## Guesses (not confirmed by Jacob): no voting for yourself, 30 s to vote,
## ties = shared win, skipped when only 1 player.

signal started(contestants: Array, seconds: float)
signal votes_changed(cast: int, total: int)
signal finished(result: Dictionary)

static var enabled := false
static var vote_seconds := 30.0
static var result_hold_seconds := 5.0

var active := false
var contestants: Array = []
var _votes := {}          # host: voter peer_id -> chosen peer_id
var _timer: SceneTreeTimer


## The latest instance in the gym scene, or null.
static func current(tree: SceneTree) -> CoopPosedown:
	var g := tree.current_scene.get_node_or_null("CoopGame/Posedown") if tree.current_scene else null
	return g as CoopPosedown


func _ready() -> void:
	CoopNet.all_players_done.connect(_host_start)
	CoopNet.action_requested.connect(_on_action)
	CoopNet.game_event.connect(_on_event)
	CoopNet.player_left.connect(func(_p): _host_check_done())


func _process(_d: float) -> void:
	if CoopNet.is_host():
		CoopNet.hold_day_flip = enabled


## Local player votes for someone.
func vote(peer_id: int) -> void:
	if active:
		CoopNet.request_action(&"coop_posedown_vote", {"for": peer_id})


func _host_start(_day: int) -> void:
	if not CoopNet.is_host():
		return
	var players := CoopNet.get_players()
	if players.size() < 2:
		CoopNet.force_next_day()
		return
	var list := []
	for pid in players:
		list.append({"peer_id": pid, "name": players[pid]["name"], "slot": players[pid]["slot"]})
	_votes.clear()
	CoopNet.broadcast_event(&"coop_posedown_start", {"contestants": list, "seconds": vote_seconds})
	_timer = get_tree().create_timer(vote_seconds)
	_timer.timeout.connect(_host_finish)


func _on_action(pid: int, action: StringName, data: Dictionary) -> void:
	if action != &"coop_posedown_vote" or not active or not CoopNet.is_host():
		return
	var target := int(data.get("for", 0))
	if target == pid or not CoopNet.get_players().has(target):
		return
	_votes[pid] = target
	CoopNet.broadcast_event(&"coop_posedown_votes", {"cast": _votes.size(), "total": CoopNet.get_players().size()})
	_host_check_done()


func _host_check_done() -> void:
	if not CoopNet.is_host() or not active:
		return
	for pid in CoopNet.get_players():
		if not _votes.has(pid):
			return
	_host_finish()


func _host_finish() -> void:
	if not CoopNet.is_host() or not active:
		return
	var counts := {}
	for pid in CoopNet.get_players():
		counts[pid] = 0
	for voter in _votes:
		if counts.has(_votes[voter]):
			counts[_votes[voter]] += 1
	var best := 0
	for pid in counts:
		best = maxi(best, counts[pid])
	var winners := []
	for pid in counts:
		if best > 0 and counts[pid] == best:
			winners.append(pid)
	var names := []
	for w in winners:
		names.append(CoopNet.get_players()[w]["name"])
	CoopNet.broadcast_event(&"coop_posedown_result", {"votes": counts, "winners": winners, "winner_name": " & ".join(names)})
	get_tree().create_timer(result_hold_seconds).timeout.connect(func():
		if CoopNet.is_host():
			CoopNet.force_next_day())


func _on_event(event: StringName, data: Dictionary) -> void:
	match event:
		&"coop_posedown_start":
			active = true
			contestants = data.get("contestants", [])
			print("POSEDOWN_START n=%d" % contestants.size())
			started.emit(contestants, float(data.get("seconds", vote_seconds)))
		&"coop_posedown_votes":
			votes_changed.emit(int(data.get("cast", 0)), int(data.get("total", 0)))
		&"coop_posedown_result":
			active = false
			print("POSEDOWN_RESULT winner=%s" % data.get("winner_name", ""))
			if str(data.get("winner_name", "")) != "":
				UiBus.feed_message.emit("POSEDOWN WINNER: %s" % data["winner_name"], Color("ffd23f"))
			finished.emit(data)
