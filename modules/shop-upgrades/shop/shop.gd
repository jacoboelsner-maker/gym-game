extends Node
## Shop, inventory, crew gym upgrades and save/load.
## Registered as the autoload "Shop" (see project.godot). Other systems talk to it
## only through the public functions and signals in this file.
##
## Player ids are Strings (use the Steam id or peer id as a string).
## Every action returns a result Dictionary: {"ok": bool, "reason": String}.
## Time is in in-game hours; the sim core calls advance_time(hours).

signal money_changed(owner_id: String, new_amount: int)   # owner_id is a player id, or CREW
signal item_bought(player_id: String, item_id: String, quantity: int)
signal crew_item_bought(player_id: String, item_id: String)
signal unlocked(unlock_key: String)                        # e.g. "exercise:leg_press"
signal item_used(player_id: String, item_id: String, action: String, item: Dictionary)
signal effect_started(player_id: String, effect: Dictionary)
signal effect_ended(player_id: String, effect: Dictionary)
signal equipment_changed(player_id: String, slot: String, item_id: String)  # item_id "" = unequipped
signal state_changed()

const CREW := "crew"
const SAVE_VERSION := 1
const DEFAULT_SAVE_PATH := "user://shop_save.json"
const DEFAULT_MAX_STACK := 20

## Share of every personal earn() that goes straight to the crew gym fund (guess: 25%).
@export_range(0.0, 1.0) var crew_cut: float = 0.25

var catalog: ShopCatalog
var clock_hours: float = 0.0
var crew: Dictionary = {}      # {money:int, owned:Array[String]}
var players: Dictionary = {}   # player_id -> player state Dictionary
## Optional extra rule from the game: func(player_id, item_id) -> String.
## "" = allowed, anything else = the reason the shop shows (used for rank unlocks).
var buy_gate: Callable = Callable()


func _ready() -> void:
	if catalog == null:
		load_catalog()
		new_game()


# ---------------------------------------------------------------- setup

func load_catalog(path: String = ShopCatalog.DEFAULT_PATH) -> Array[String]:
	catalog = ShopCatalog.load_from_file(path)
	for e in catalog.errors:
		push_warning("Shop catalog: " + e)
	return catalog.errors


## Wipes everything and starts a fresh crew with the starting garage gym.
func new_game() -> void:
	clock_hours = 0.0
	players.clear()
	crew = {"money": int(catalog.starting.get("crew_money", 0)), "owned": []}
	for id in catalog.starting.get("crew_items", []):
		crew.owned.append(id)
	state_changed.emit()


func add_player(player_id: String, display_name: String = "") -> bool:
	if players.has(player_id):
		return false
	var st: Dictionary = catalog.starting
	var p := {
		"name": display_name if display_name != "" else player_id,
		"money": int(st.get("personal_money", 0)),
		"items": {},
		"equipped": {},
		"effects": [],
		"permanent": {},
		"cooldowns": {},
		"use_log": {},
	}
	for id in st.get("player_items", {}):
		p.items[id] = int(st.player_items[id])
	players[player_id] = p
	for id in st.get("equipped", []):
		equip(player_id, id)
	state_changed.emit()
	return true


func has_player(player_id: String) -> bool:
	return players.has(player_id)


func remove_player(player_id: String) -> void:
	players.erase(player_id)
	state_changed.emit()


# ---------------------------------------------------------------- money

func get_money(player_id: String) -> int:
	return int(players.get(player_id, {}).get("money", 0))


func get_crew_money() -> int:
	return int(crew.money)


## Pay a player (jobs, prizes). crew_cut of it goes to the gym fund automatically.
func earn(player_id: String, amount: int, _reason: String = "") -> Dictionary:
	if not players.has(player_id):
		return _fail("Unknown player")
	if amount <= 0:
		return _fail("Amount must be positive")
	var to_crew := int(round(amount * crew_cut))
	_change_money(player_id, amount - to_crew)
	if to_crew > 0:
		_change_money(CREW, to_crew)
	return _ok()


## Money that goes straight to the gym fund (crew events, team prizes).
func add_crew_money(amount: int, _reason: String = "") -> Dictionary:
	if amount <= 0:
		return _fail("Amount must be positive")
	_change_money(CREW, amount)
	return _ok()


func donate_to_crew(player_id: String, amount: int) -> Dictionary:
	if not players.has(player_id):
		return _fail("Unknown player")
	if amount <= 0:
		return _fail("Amount must be positive")
	if get_money(player_id) < amount:
		return _fail("Not enough money")
	_change_money(player_id, -amount)
	_change_money(CREW, amount)
	return _ok()


# ---------------------------------------------------------------- buying

func can_buy(player_id: String, item_id: String, quantity: int = 1) -> Dictionary:
	if not players.has(player_id):
		return _fail("Unknown player")
	var it := catalog.get_item(item_id)
	if it.is_empty():
		return _fail("Unknown item")
	if not it.buyable:
		return _fail("Not for sale")
	if quantity < 1:
		return _fail("Bad quantity")
	if buy_gate.is_valid():
		var why := str(buy_gate.call(player_id, item_id))
		if why != "":
			return _fail(why)
	for req in it.requires:
		if not (owns_crew_item(req) or get_count(player_id, req) > 0):
			return _fail("Needs %s first" % catalog.get_item(req).name)
	if it.has("requires_unlock") and not has_unlock(it.requires_unlock):
		return _fail("Unlock the %s first" % str(it.requires_unlock).get_slice(":", 1).replace("_", " "))
	var cost: int = it.price * quantity
	if catalog.is_crew_item(item_id):
		if quantity != 1:
			return _fail("Crew items are bought once")
		if owns_crew_item(item_id):
			return _fail("The gym already has this")
		if _is_superseded(item_id):
			return _fail("The gym already has something better")
		if get_crew_money() < cost:
			return _fail("Gym fund is short by $%d" % (cost - get_crew_money()))
	else:
		var have := get_count(player_id, item_id)
		if not it.consumable and have + quantity > 1:
			return _fail("You already have this")
		if have + quantity > int(it.get("max_stack", DEFAULT_MAX_STACK)):
			return _fail("You can't carry more")
		if get_money(player_id) < cost:
			return _fail("You're short by $%d" % (cost - get_money(player_id)))
	return _ok()


func buy(player_id: String, item_id: String, quantity: int = 1) -> Dictionary:
	var check := can_buy(player_id, item_id, quantity)
	if not check.ok:
		return check
	var it := catalog.get_item(item_id)
	if catalog.is_crew_item(item_id):
		_change_money(CREW, -it.price)
		var before := get_unlocks()
		crew.owned.append(item_id)
		crew_item_bought.emit(player_id, item_id)
		for key in get_unlocks():
			if not before.has(key):
				unlocked.emit(key)
	else:
		_change_money(player_id, -it.price * quantity)
		var items: Dictionary = players[player_id].items
		items[item_id] = int(items.get(item_id, 0)) + quantity
		item_bought.emit(player_id, item_id, quantity)
	state_changed.emit()
	return _ok()


# ---------------------------------------------------------------- inventory

func get_count(player_id: String, item_id: String) -> int:
	return int(players.get(player_id, {}).get("items", {}).get(item_id, 0))


## {item_id: count} for one player.
func get_inventory(player_id: String) -> Dictionary:
	return players.get(player_id, {}).get("items", {}).duplicate()


func get_equipped(player_id: String) -> Dictionary:
	return players.get(player_id, {}).get("equipped", {}).duplicate()


func equip(player_id: String, item_id: String) -> Dictionary:
	var it := catalog.get_item(item_id)
	if not players.has(player_id) or it.is_empty():
		return _fail("Unknown player or item")
	if not it.has("slot"):
		return _fail("You can't wear that")
	if get_count(player_id, item_id) < 1:
		return _fail("You don't own that")
	players[player_id].equipped[it.slot] = item_id
	equipment_changed.emit(player_id, it.slot, item_id)
	state_changed.emit()
	return _ok()


func unequip(player_id: String, slot: String) -> Dictionary:
	if not players.has(player_id) or not players[player_id].equipped.has(slot):
		return _fail("Nothing to take off")
	players[player_id].equipped.erase(slot)
	equipment_changed.emit(player_id, slot, "")
	state_changed.emit()
	return _ok()


## Drink, smoke, rub on, honk, place. Consumables are used up.
func can_use(player_id: String, item_id: String) -> Dictionary:
	var it := catalog.get_item(item_id)
	if not players.has(player_id) or it.is_empty():
		return _fail("Unknown player or item")
	if get_count(player_id, item_id) < 1:
		return _fail("You don't have any")
	if not it.consumable and str(it.get("use_action", "")) == "":
		return _fail("Wear it instead" if it.has("slot") else "Nothing to do with it")
	var cd: float = float(players[player_id].cooldowns.get(item_id, 0.0))
	if cd > 0.0:
		return _fail("Ready again in %.1f h" % cd)
	if it.get("no_overlap", false):
		var group: String = it.get("exclusive_group", item_id)
		for e in players[player_id].effects:
			if e.group == group or e.group == group + ":after":
				return _fail("Already on a cycle. Tony says wait it out.")
	return _ok()


func use_item(player_id: String, item_id: String) -> Dictionary:
	var check := can_use(player_id, item_id)
	if not check.ok:
		return check
	var it := catalog.get_item(item_id)
	var p: Dictionary = players[player_id]
	if it.consumable:
		p.items[item_id] = int(p.items[item_id]) - 1
		if p.items[item_id] <= 0:
			p.items.erase(item_id)
	if it.has("cooldown_hours"):
		p.cooldowns[item_id] = float(it.cooldown_hours)
	if it.duration_hours > 0.0 and (not it.effects.is_empty() or not it.flags.is_empty()):
		var targets: Array = players.keys() if it.get("share_effects_with_crew", false) else [player_id]
		for pid in targets:
			_start_effect(pid, item_id, "main", it.effects, it.flags, it.duration_hours,
				float(it.get("delay_hours", 0.0)), it.get("exclusive_group", item_id))
	for perm in it.get("permanent", []):
		p.permanent[perm.stat] = float(p.permanent.get(perm.stat, 0.0)) + float(perm.value)
	_check_overuse(player_id, item_id, it)
	var action: String = str(it.get("use_action", "consume"))
	item_used.emit(player_id, item_id, action, it)
	state_changed.emit()
	return _ok()


# ---------------------------------------------------------------- crew gym

func owns_crew_item(item_id: String) -> bool:
	return crew.owned.has(item_id)


## Crew items that currently count (an upgrade replaces the item it is an upgrade_of).
func get_active_crew_items() -> Array[String]:
	var out: Array[String] = []
	for id in crew.owned:
		if not _is_superseded(id):
			out.append(id)
	return out


## Everything the crew gym unlocks right now: "exercise:x", "chaos:x", "chaos_mode:x", "zone:x", "feature:x".
func get_unlocks() -> Array[String]:
	var out: Array[String] = []
	for id in get_active_crew_items():
		for key in catalog.get_item(id).unlocks:
			if not out.has(key):
				out.append(key)
	return out


func has_unlock(key: String) -> bool:
	return get_unlocks().has(key)


## Fraction of buyable crew items owned (0..1), for a goals board.
func get_gym_completion() -> float:
	var total := 0
	var owned := 0
	for it in catalog.list():
		if it.wallet == "crew" and it.buyable:
			total += 1
			if owns_crew_item(it.id):
				owned += 1
	return float(owned) / total if total > 0 else 1.0


# ---------------------------------------------------------------- stats for other systems

## Combined value of a stat for a player from crew gym, worn clothes, owned gadgets and
## active effects. Stats ending in "_mult" start at 1.0, others at 0.0 unless base is given.
## Example: Shop.get_stat(pid, "muscle_gain_mult") -> 1.5 while on a cycle.
func get_stat(player_id: String, stat: String, base: Variant = null) -> float:
	var add := 0.0
	var mul := 1.0
	for src in _effect_sources(player_id):
		for e in src.effects:
			if e.stat != stat:
				continue
			if e.op == "mul":
				mul *= float(e.value)
			else:
				add += float(e.value)
	var b: float = float(base) if base != null else (1.0 if stat.ends_with("_mult") else 0.0)
	return (b + add) * mul


## [{source, effects}] that feed get_stat, for tooltips and debugging.
func get_stat_breakdown(player_id: String, stat: String) -> Array:
	var out := []
	for src in _effect_sources(player_id):
		for e in src.effects:
			if e.stat == stat:
				out.append({"source": src.source, "op": e.op, "value": e.value})
	return out


## Visual/state flags for other systems: "acne", "hazy_screen", "oiled", "detectable_gear", ...
func get_flags(player_id: String) -> Array[String]:
	var out: Array[String] = []
	for e in players.get(player_id, {}).get("effects", []):
		if e.delay > 0.0:
			continue
		for f in e.flags:
			if not out.has(f):
				out.append(f)
	return out


func has_flag(player_id: String, flag: String) -> bool:
	return get_flags(player_id).has(flag)


## Long-lasting stats such as "long_term_health" (starts at 0, steroids push it down).
func get_permanent_stat(player_id: String, stat: String) -> float:
	return float(players.get(player_id, {}).get("permanent", {}).get(stat, 0.0))


func get_active_effects(player_id: String) -> Array:
	return players.get(player_id, {}).get("effects", []).duplicate(true)


# ---------------------------------------------------------------- time

## Call from the sim clock. Ticks effect timers, delays, cooldowns and after-effects.
func advance_time(hours: float) -> void:
	if hours <= 0.0:
		return
	clock_hours += hours
	for pid in players.keys():
		var p: Dictionary = players[pid]
		for id in p.cooldowns.keys():
			p.cooldowns[id] = float(p.cooldowns[id]) - hours
			if p.cooldowns[id] <= 0.0:
				p.cooldowns.erase(id)
		var still: Array = []
		var follow_ups: Array = []
		for e in p.effects:
			var left := hours
			if e.delay > 0.0:
				var d: float = min(e.delay, left)
				e.delay -= d
				left -= d
				if e.delay <= 0.0:
					effect_started.emit(pid, e)
			e.remaining -= left
			if e.remaining > 0.0:
				still.append(e)
			else:
				effect_ended.emit(pid, e)
				if e.phase == "main":
					var it := catalog.get_item(e.item_id)
					if it.has("after"):
						follow_ups.append([it, e.group])
		p.effects = still
		for fu in follow_ups:
			var a: Dictionary = fu[0].after
			_start_effect(pid, fu[0].id, "after", a.get("effects", []), a.get("flags", []),
				float(a.get("duration_hours", 24.0)), 0.0, fu[1] + ":after")
	state_changed.emit()


# ---------------------------------------------------------------- save and load

func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"clock_hours": clock_hours,
		"crew_cut": crew_cut,
		"crew": crew.duplicate(true),
		"players": players.duplicate(true),
	}


func from_dict(data: Dictionary) -> Dictionary:
	if int(data.get("version", 0)) != SAVE_VERSION:
		return _fail("Unsupported save version")
	clock_hours = float(data.get("clock_hours", 0.0))
	crew_cut = float(data.get("crew_cut", crew_cut))
	crew = data.get("crew", {"money": 0, "owned": []}).duplicate(true)
	crew.money = int(crew.money)
	var owned: Array[String] = []
	for id in crew.get("owned", []):
		if catalog.has_item(id):   # items removed from the catalog are dropped quietly
			owned.append(id)
	crew.owned = owned
	players = {}
	for pid in data.get("players", {}):
		players[pid] = _clean_player(data.players[pid])
	state_changed.emit()
	return _ok()


func save_game(path: String = DEFAULT_SAVE_PATH) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return _fail("Cannot write %s" % path)
	f.store_string(JSON.stringify(to_dict(), "\t"))
	return _ok()


func load_game(path: String = DEFAULT_SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _fail("No save at %s" % path)
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return _fail("Save file is damaged")
	return from_dict(parsed)


## One player's personal state, for a "bring your character to a friend's world" save model.
func export_player(player_id: String) -> Dictionary:
	return players.get(player_id, {}).duplicate(true)


func import_player(player_id: String, data: Dictionary) -> void:
	players[player_id] = _clean_player(data)
	state_changed.emit()


# ---------------------------------------------------------------- internals

func _ok() -> Dictionary:
	return {"ok": true, "reason": ""}


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


func _change_money(owner_id: String, delta: int) -> void:
	if owner_id == CREW:
		crew.money = int(crew.money) + delta
		money_changed.emit(CREW, crew.money)
	else:
		players[owner_id].money = int(players[owner_id].money) + delta
		money_changed.emit(owner_id, players[owner_id].money)


func _is_superseded(item_id: String) -> bool:
	for other in crew.owned:
		if other != item_id and str(catalog.get_item(other).get("upgrade_of", "")) == item_id:
			return true
	return false


func _effect_sources(player_id: String) -> Array:
	var out := []
	for id in get_active_crew_items():
		out.append({"source": id, "effects": catalog.get_item(id).effects})
	var p: Dictionary = players.get(player_id, {})
	if p.is_empty():
		return out
	for slot in p.equipped:
		var cid: String = p.equipped[slot]
		out.append({"source": cid, "effects": catalog.get_item(cid).effects})
	for id in p.items:
		var it := catalog.get_item(id)
		# Owned gadgets (not clothes, not consumables, no timed effect) work just by owning them.
		if not it.is_empty() and not it.consumable and not it.has("slot") and it.duration_hours <= 0.0:
			out.append({"source": id, "effects": it.effects})
	for e in p.effects:
		if e.delay <= 0.0:
			out.append({"source": e.item_id, "effects": e.effects})
	return out


func _start_effect(pid: String, item_id: String, phase: String, effects: Array, flags: Array,
		duration: float, delay: float, group: String) -> void:
	var p: Dictionary = players[pid]
	var kept: Array = []
	for e in p.effects:
		if e.group == group:
			effect_ended.emit(pid, e)   # same group: the new one replaces it (re-use refreshes)
		else:
			kept.append(e)
	var eff := {
		"item_id": item_id, "phase": phase, "group": group,
		"effects": effects.duplicate(true), "flags": flags.duplicate(),
		"remaining": duration, "duration": duration, "delay": delay,
	}
	kept.append(eff)
	p.effects = kept
	if delay <= 0.0:
		effect_started.emit(pid, eff)


func _check_overuse(pid: String, item_id: String, it: Dictionary) -> void:
	if not it.has("overuse"):
		return
	var o: Dictionary = it.overuse
	var log_: Array = players[pid].use_log.get(item_id, [])
	log_.append(clock_hours)
	var window := float(o.get("window_hours", 24.0))
	log_ = log_.filter(func(t): return clock_hours - float(t) <= window)
	players[pid].use_log[item_id] = log_
	if log_.size() >= int(o.get("uses", 3)):
		_start_effect(pid, item_id, "overuse", o.get("effects", []), o.get("flags", []),
			float(o.get("duration_hours", 24.0)), 0.0, item_id + ":overuse")


func _clean_player(raw: Dictionary) -> Dictionary:
	var p := raw.duplicate(true)
	p.money = int(p.get("money", 0))
	var items := {}
	for id in p.get("items", {}):
		if catalog.has_item(id):
			items[id] = int(p.items[id])
	p.items = items
	var eq := {}
	for slot in p.get("equipped", {}):
		if items.has(p.equipped[slot]):
			eq[slot] = p.equipped[slot]
	p.equipped = eq
	for key in ["effects", "permanent", "cooldowns", "use_log"]:
		if not p.has(key):
			p[key] = [] if key == "effects" else {}
	for e in p.effects:
		e.remaining = float(e.remaining)
		e.delay = float(e.get("delay", 0.0))
	return p
