class_name ShopCatalog
extends RefCounted
## Loads and validates the item list from a JSON file (shop/data/items.json).
## Items are plain Dictionaries so designers can add fields without code changes.

const DEFAULT_PATH := "res://modules/shop-upgrades/shop/data/items.json"
const VALID_OPS := ["add", "mul"]

var items: Dictionary = {}        # id -> item Dictionary
var order: Array[String] = []     # ids in file order (shop display order)
var categories: Dictionary = {}   # category id -> {name, wallet}
var starting: Dictionary = {}
var errors: Array[String] = []


static func load_from_file(path: String = DEFAULT_PATH) -> ShopCatalog:
	var cat := ShopCatalog.new()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		cat.errors.append("Cannot open item file: %s" % path)
		return cat
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		cat.errors.append("Item file is not valid JSON: %s" % path)
		return cat
	cat.load_from_dict(parsed)
	return cat


func load_from_dict(data: Dictionary) -> void:
	categories = data.get("categories", {})
	starting = data.get("starting", {})
	for raw in data.get("items", []):
		var item: Dictionary = _normalize(raw)
		var id: String = item.id
		if id == "":
			errors.append("An item has no id")
			continue
		if items.has(id):
			errors.append("Duplicate item id: %s" % id)
			continue
		items[id] = item
		order.append(id)
	_validate()


func get_item(id: String) -> Dictionary:
	return items.get(id, {})


func has_item(id: String) -> bool:
	return items.has(id)


func wallet_of(id: String) -> String:
	return get_item(id).get("wallet", "personal")


func is_crew_item(id: String) -> bool:
	return wallet_of(id) == "crew"


## Items in display order, optionally filtered by category id.
func list(category: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in order:
		var it: Dictionary = items[id]
		if category == "" or it.category == category:
			out.append(it)
	return out


func _normalize(raw: Dictionary) -> Dictionary:
	var it := raw.duplicate(true)
	it["id"] = str(it.get("id", ""))
	it["category"] = str(it.get("category", "funny"))
	it["name"] = str(it.get("name", it.id))
	it["price"] = int(it.get("price", 0))
	it["description"] = str(it.get("description", ""))
	it["buyable"] = bool(it.get("buyable", true))
	it["consumable"] = bool(it.get("consumable", false))
	it["duration_hours"] = float(it.get("duration_hours", 0.0))
	it["effects"] = it.get("effects", [])
	it["flags"] = it.get("flags", [])
	it["unlocks"] = it.get("unlocks", [])
	it["requires"] = it.get("requires", [])
	var cat_info: Dictionary = categories.get(it.category, {})
	it["wallet"] = str(it.get("wallet", cat_info.get("wallet", "personal")))
	return it


func _validate() -> void:
	for id in order:
		var it: Dictionary = items[id]
		if not categories.has(it.category):
			errors.append("%s: unknown category '%s'" % [id, it.category])
		if it.price < 0:
			errors.append("%s: negative price" % id)
		for req in it.requires:
			if not items.has(req):
				errors.append("%s: requires unknown item '%s'" % [id, req])
		if it.has("upgrade_of") and not items.has(it.upgrade_of):
			errors.append("%s: upgrade_of unknown item '%s'" % [id, it.upgrade_of])
		var effect_lists: Array = [it.effects]
		if it.has("after"):
			effect_lists.append(it.after.get("effects", []))
		if it.has("overuse"):
			effect_lists.append(it.overuse.get("effects", []))
		for list_ in effect_lists:
			for e in list_:
				if not e.has("stat") or not VALID_OPS.has(e.get("op", "")):
					errors.append("%s: bad effect %s" % [id, str(e)])
		if it.wallet == "personal" and it.category == "clothes" and not it.has("slot"):
			errors.append("%s: clothes need a slot" % id)
		if it.consumable and it.duration_hours <= 0.0 and it.get("use_action", "") == "":
			errors.append("%s: consumable needs duration_hours or use_action" % id)
	for sid in starting.get("crew_items", []):
		if not items.has(sid):
			errors.append("starting crew item unknown: %s" % sid)
	for sid in starting.get("player_items", {}).keys():
		if not items.has(sid):
			errors.append("starting player item unknown: %s" % sid)
