extends Node
## Shares the shop's gym fund and gym upgrades between co-op players.
##
## Each player keeps their OWN wallet and bag on their own computer (it travels
## with them). The host owns the shared part: the gym fund money and which gym
## upgrades the crew owns. When a guest buys a gym upgrade, pays the 25% gym cut
## of a shift, or donates, their game sends "fund changed by X, bought Y" to the
## host. The host applies it and sends the fund + upgrades back to everyone.
## If two people buy the same upgrade at once, the second one gets refunded.

var _crew_seen := 0          # guest: fund amount as of the last host update
var _pending_delta := 0
var _pending_items: Array = []
var _flush_queued := false
var _broadcast_queued := false
var _applying := false


func _ready() -> void:
	_crew_seen = Shop.get_crew_money()
	Shop.money_changed.connect(_on_money_changed)
	Shop.crew_item_bought.connect(_on_crew_item_bought)
	Shop.state_changed.connect(_queue_broadcast)
	CoopNet.action_requested.connect(_on_action)
	CoopNet.game_event.connect(_on_event)
	CoopNet.player_joined.connect(func(_p, _i): _queue_broadcast())
	_queue_broadcast()


# ------------------------------------------------------------------ guest side

func _on_money_changed(owner_id: String, amount: int) -> void:
	if owner_id != Shop.CREW or _applying or CoopNet.is_host():
		return
	_pending_delta += amount - _crew_seen
	_crew_seen = amount
	_queue_flush()


func _on_crew_item_bought(player_id: String, item_id: String) -> void:
	if _applying:
		return
	if CoopNet.is_host():
		var who := UiBus.local_name if player_id == "local" else _name_of_pid(player_id)
		CoopNet.broadcast_event(&"crew_bought", {"who": who, "item": item_id})
	elif player_id == "local":
		_pending_items.append(item_id)
		_queue_flush()


func _queue_flush() -> void:
	if not _flush_queued:
		_flush_queued = true
		_flush.call_deferred()


func _flush() -> void:
	_flush_queued = false
	if _pending_delta == 0 and _pending_items.is_empty():
		return
	CoopNet.request_action(&"shop_crew", {"delta": _pending_delta, "items": _pending_items})
	_pending_delta = 0
	_pending_items = []


# ------------------------------------------------------------------ host side

func _on_action(pid: int, action: StringName, data: Dictionary) -> void:
	if action != &"shop_crew" or not CoopNet.is_host():
		return
	var delta := int(data.get("delta", 0))
	for item_id in data.get("items", []):
		item_id = str(item_id)
		if not Shop.catalog.is_crew_item(item_id):
			continue
		if Shop.owns_crew_item(item_id):
			delta += int(Shop.catalog.get_item(item_id).get("price", 0))  # someone beat them to it: refund
			continue
		var before := Shop.get_unlocks()
		Shop.crew.owned.append(item_id)
		Shop.crew_item_bought.emit("p%d" % pid, item_id)
		for key in Shop.get_unlocks():
			if not before.has(key):
				Shop.unlocked.emit(key)
	if delta != 0:
		Shop._change_money(Shop.CREW, delta)
	Shop.state_changed.emit()


func _queue_broadcast() -> void:
	if CoopNet.is_host() and not _broadcast_queued:
		_broadcast_queued = true
		_broadcast.call_deferred()


func _broadcast() -> void:
	_broadcast_queued = false
	if CoopNet.is_host():
		CoopNet.broadcast_event(&"shop_crew_state", {"money": Shop.get_crew_money(), "owned": Array(Shop.crew.owned)})


func _on_event(event: StringName, data: Dictionary) -> void:
	match event:
		&"shop_crew_state":
			if CoopNet.is_host():
				return
			var owned: Array[String] = []
			for id in data.get("owned", []):
				if Shop.catalog.has_item(str(id)):
					owned.append(str(id))
			_applying = true
			Shop.crew = {"money": int(data.get("money", 0)), "owned": owned}
			_crew_seen = Shop.crew.money
			# Guest's own unsent changes are still on their way to the host; keep showing them.
			Shop.crew.money += _pending_delta
			Shop.state_changed.emit()
			_applying = false
		&"crew_bought":
			var item: Dictionary = Shop.catalog.get_item(str(data.get("item", "")))
			UiBus.feed_message.emit("%s bought %s for the gym!" % [data.get("who", "Someone"), item.get("name", data.get("item", ""))], Color("7cff4f"))
			Audio.play(&"purchase")


func _name_of_pid(player_id: String) -> String:
	var pid := int(player_id.trim_prefix("p"))
	return str(CoopNet.get_players().get(pid, {}).get("name", "Someone"))
