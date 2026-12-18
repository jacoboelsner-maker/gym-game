class_name ShopUI
extends PanelContainer
## Placeholder shop screen built in code, so it needs no scene file.
## Usage: var ui := ShopUI.new(); ui.player_id = "steam_123"; add_child(ui)
## It reads and writes only through the Shop autoload, so restyling it later is safe.

signal closed()

@export var player_id: String = "":
	set(v):
		player_id = v
		if is_inside_tree():
			refresh()

var _money_label: Label
var _tabs: TabContainer
var _inventory_box: VBoxContainer
var _status: Label


func _ready() -> void:
	custom_minimum_size = Vector2(900, 560)
	_build()
	Shop.state_changed.connect(refresh)
	refresh()


func _build() -> void:
	var root := VBoxContainer.new()
	add_child(root)

	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = "GAINZ MART"
	title.add_theme_font_size_override("font_size", 28)
	header.add_child(title)
	_money_label = Label.new()
	_money_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	header.add_child(_money_label)
	var donate := Button.new()
	donate.text = "Give $100 to gym fund"
	donate.pressed.connect(func(): _show(Shop.donate_to_crew(player_id, 100), "Donated $100. The gym thanks you."))
	header.add_child(donate)
	var close := Button.new()
	close.text = "Close"
	close.pressed.connect(func(): hide(); closed.emit())
	header.add_child(close)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_stretch_ratio = 2.0
	body.add_child(_tabs)
	for cat_id in Shop.catalog.categories:
		var scroll := ScrollContainer.new()
		scroll.name = Shop.catalog.categories[cat_id].get("name", cat_id)
		scroll.set_meta("category", cat_id)
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var list := VBoxContainer.new()
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(list)
		_tabs.add_child(scroll)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var inv_title := Label.new()
	inv_title.text = "Your bag"
	inv_title.add_theme_font_size_override("font_size", 20)
	right.add_child(inv_title)
	var inv_scroll := ScrollContainer.new()
	inv_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(inv_scroll)
	_inventory_box = VBoxContainer.new()
	_inventory_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inv_scroll.add_child(_inventory_box)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_status)


func refresh() -> void:
	if _tabs == null or not Shop.has_player(player_id):
		return
	_money_label.text = "You: $%d    Gym fund: $%d    Gym %d%% done   " % [
		Shop.get_money(player_id), Shop.get_crew_money(), int(Shop.get_gym_completion() * 100)]
	for scroll in _tabs.get_children():
		var list: VBoxContainer = scroll.get_child(0)
		for c in list.get_children():
			c.queue_free()
		for it in Shop.catalog.list(scroll.get_meta("category")):
			if it.buyable:
				list.add_child(_shop_row(it))
	_refresh_inventory()


func _shop_row(it: Dictionary) -> Control:
	var row := HBoxContainer.new()
	var info := Label.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var owned := ""
	if it.wallet == "crew" and Shop.owns_crew_item(it.id):
		owned = "  [IN THE GYM]"
	elif Shop.get_count(player_id, it.id) > 0:
		owned = "  [have %d]" % Shop.get_count(player_id, it.id)
	var payer := "gym fund" if it.wallet == "crew" else "you"
	info.text = "%s  $%d (%s)%s\n%s" % [it.name, it.price, payer, owned, it.description]
	info.tooltip_text = _effects_text(it)
	row.add_child(info)
	var btn := Button.new()
	var check := Shop.can_buy(player_id, it.id)
	btn.text = "Buy" if check.ok else check.reason
	btn.disabled = not check.ok
	btn.custom_minimum_size.x = 190
	btn.pressed.connect(func(): _show(Shop.buy(player_id, it.id), "Bought %s!" % it.name))
	row.add_child(btn)
	return row


func _refresh_inventory() -> void:
	for c in _inventory_box.get_children():
		c.queue_free()
	var equipped := Shop.get_equipped(player_id)
	var inv := Shop.get_inventory(player_id)
	if inv.is_empty():
		_add_inv_label("Empty. Go buy something silly.")
	for id in inv:
		var it := Shop.catalog.get_item(id)
		var row := HBoxContainer.new()
		var l := Label.new()
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.text = "%s x%d" % [it.name, inv[id]]
		l.tooltip_text = _effects_text(it)
		row.add_child(l)
		if it.has("slot"):
			var worn: bool = equipped.get(it.slot, "") == id
			var b := Button.new()
			b.text = "Take off" if worn else "Wear"
			if worn:
				b.pressed.connect(func(): _show(Shop.unequip(player_id, it.slot), ""))
			else:
				b.pressed.connect(func(): _show(Shop.equip(player_id, id), "Looking good."))
			row.add_child(b)
		else:
			var can := Shop.can_use(player_id, id)
			var b := Button.new()
			b.text = "Use" if can.ok else can.reason
			b.disabled = not can.ok
			b.pressed.connect(func(): _show(Shop.use_item(player_id, id), "Used %s." % it.name))
			row.add_child(b)
		_inventory_box.add_child(row)
	var effects := Shop.get_active_effects(player_id)
	if not effects.is_empty():
		_add_inv_label("\nActive right now:")
		for e in effects:
			var nm: String = Shop.catalog.get_item(e.item_id).get("name", e.item_id)
			var phase := "" if e.phase == "main" else " (%s)" % ("comedown" if e.phase == "after" else e.phase)
			var when := "starts in %.1f h" % e.delay if e.delay > 0.0 else "%.1f h left" % e.remaining
			_add_inv_label("- %s%s: %s" % [nm, phase, when])
	var flags := Shop.get_flags(player_id)
	if not flags.is_empty():
		_add_inv_label("Status: " + ", ".join(flags))


func _add_inv_label(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inventory_box.add_child(l)


func _effects_text(it: Dictionary) -> String:
	var parts: PackedStringArray = []
	for e in it.effects:
		if e.op == "mul":
			parts.append("%s x%.2f" % [e.stat, e.value])
		else:
			parts.append("%s %+.2f" % [e.stat, e.value])
	if it.duration_hours > 0.0:
		parts.append("lasts %.0f h" % it.duration_hours)
	for u in it.unlocks:
		parts.append("unlocks " + u)
	if it.has("after"):
		parts.append("then a comedown for %.0f h" % float(it.after.get("duration_hours", 0)))
	return "\n".join(parts)


func _show(result: Dictionary, ok_text: String) -> void:
	_status.text = ok_text if result.ok else result.reason
