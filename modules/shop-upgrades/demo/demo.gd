extends Control
## Demo scene: two fake players, a fake job, a clock, save/load, and the shop screen.
## Stands in for the sim core and networking that other folders build.

const PLAYERS := ["p1", "p2"]

var _current := 0
var _shop_ui: ShopUI
var _stats: Label
var _log: Label


func _ready() -> void:
	for i in PLAYERS.size():
		Shop.add_player(PLAYERS[i], "Player %d" % (i + 1))
	Shop.item_used.connect(func(pid, id, action, _it): _note("%s used %s (%s)" % [pid, id, action]))
	Shop.unlocked.connect(func(key): _note("Unlocked " + key))
	Shop.effect_ended.connect(func(pid, e): _note("%s: %s %s wore off" % [pid, e.item_id, e.phase]))
	Shop.state_changed.connect(_refresh_stats)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var bar := HBoxContainer.new()
	root.add_child(bar)
	_button(bar, "Switch player", _switch)
	_button(bar, "Work a shift (+$300)", func(): Shop.earn(_pid(), 300, "job"))
	_button(bar, "Win crew event (+$1000 gym fund)", func(): Shop.add_crew_money(1000, "event"))
	_button(bar, "Wait 1 hour", func(): Shop.advance_time(1.0))
	_button(bar, "Sleep 1 day", func(): Shop.advance_time(24.0))
	_button(bar, "Save", func(): _note(str(Shop.save_game())))
	_button(bar, "Load", _load)
	_button(bar, "New game", _new_game)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)
	_shop_ui = ShopUI.new()
	_shop_ui.player_id = _pid()
	_shop_ui.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_shop_ui)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 300
	body.add_child(side)
	_stats = Label.new()
	side.add_child(_stats)
	_log = Label.new()
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_log)
	_refresh_stats()


func _load() -> void:
	_note(str(Shop.load_game()))
	_shop_ui.refresh()


func _new_game() -> void:
	Shop.new_game()
	for i in PLAYERS.size():
		Shop.add_player(PLAYERS[i], "Player %d" % (i + 1))
	_shop_ui.refresh()


func _pid() -> String:
	return PLAYERS[_current]


func _switch() -> void:
	_current = (_current + 1) % PLAYERS.size()
	_shop_ui.player_id = _pid()
	_refresh_stats()


func _button(parent: Node, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)


func _refresh_stats() -> void:
	if _stats == null:
		return
	var pid := _pid()
	var lines := ["Playing as %s   (day %d, %02d:00)" % [pid, int(Shop.clock_hours / 24) + 1, int(Shop.clock_hours) % 24], ""]
	for s in ["muscle_gain_mult", "strength_mult", "recovery_mult", "posing_score_mult", "slip_chance_add",
			"form_stability_add", "stamina_add", "mood_add", "injury_risk_mult", "max_load_kg"]:
		lines.append("%s: %.2f" % [s, Shop.get_stat(pid, s)])
	lines.append("long_term_health: %.0f" % Shop.get_permanent_stat(pid, "long_term_health"))
	lines.append("")
	lines.append("Gym unlocks: %d" % Shop.get_unlocks().size())
	_stats.text = "\n".join(lines)


func _note(t: String) -> void:
	var lines := (_log.text + "\n" + t).split("\n")
	_log.text = "\n".join(lines.slice(max(0, lines.size() - 12)))
