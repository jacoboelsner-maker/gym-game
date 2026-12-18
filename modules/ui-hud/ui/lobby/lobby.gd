## Host/join lobby: 4 seats, ready-up, gym code, host-only match settings.
## Networking module: call set_players([...]) whenever the lobby changes, and listen
## to UiBus.start_requested. Until then `use_fake_backend` fills seats with bots.
extends Control

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const UiFx = preload("res://modules/ui-hud/ui/theme/ui_fx.gd")
const Backdrop = preload("res://modules/ui-hud/ui/theme/backdrop.gd")

const MAX_PLAYERS := 4
const FAKE_NAMES := ["Big Dave", "Tiny Tim", "Gains Goblin", "Protein Pete", "Sweaty Steph", "Chad Lite"]
## Placeholder gym names until the level module picks real ones.
const GYMS := ["Rusty's Garage Gym", "Muscle Beach Block", "Iron District YMCA"]

@export var use_fake_backend := true

## Array of {name: String, ready: bool, is_host: bool}
var players: Array = []

var _seats: HBoxContainer
var _ready_btn: Button
var _start_btn: Button
var _status: Label
var _chaos_slider: HSlider
var _chaos_label: Label
var _local_ready := false


func _ready() -> void:
	theme = UiTheme.get_theme()
	var bd := Backdrop.new()
	bd.color_a = Color("3a1f8a")
	bd.color_b = Color("4a2aa8")
	add_child(bd)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 20)
	margin.add_child(v)

	# Header: title + gym code
	var header := HBoxContainer.new()
	v.add_child(header)
	var t := UiTheme.title_label("THE LOCKER ROOM", 56, UiTheme.YELLOW)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(t)
	var code_panel := PanelContainer.new()
	code_panel.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.CREAM, UiTheme.INK, 5, 14, 6, 8))
	header.add_child(code_panel)
	var code_row := HBoxContainer.new()
	code_panel.add_child(code_row)
	var code_l := Label.new()
	code_l.name = "CodeLabel"
	code_l.text = "GYM CODE  %s" % (UiBus.lobby_code if UiBus.lobby_code != "" else "------")
	code_l.add_theme_color_override("font_color", UiTheme.INK)
	code_l.add_theme_constant_override("outline_size", 0)
	code_l.add_theme_font_size_override("font_size", 30)
	code_row.add_child(code_l)
	var copy := Button.new()
	copy.text = "COPY"
	copy.add_theme_font_size_override("font_size", 18)
	copy.pressed.connect(func():
		DisplayServer.clipboard_set(UiBus.lobby_code)
		copy.text = "COPIED!")
	UiFx.juice_button(copy)
	code_row.add_child(copy)

	# Seats
	_seats = HBoxContainer.new()
	_seats.name = "Seats"
	_seats.add_theme_constant_override("separation", 18)
	_seats.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_seats)

	# Match settings (host can edit, clients just see them)
	var settings := PanelContainer.new()
	v.add_child(settings)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 22)
	settings.add_child(sh)
	var gl := Label.new()
	gl.text = "GYM"
	sh.add_child(gl)
	var gym := OptionButton.new()
	gym.name = "GymPicker"
	for g in GYMS:
		gym.add_item(g)
	gym.disabled = not UiBus.is_host
	sh.add_child(gym)
	var cl := Label.new()
	cl.text = "CHAOS"
	sh.add_child(cl)
	_chaos_slider = HSlider.new()
	_chaos_slider.name = "ChaosSlider"
	_chaos_slider.min_value = 0.0
	_chaos_slider.max_value = 1.0
	_chaos_slider.step = 0.01
	_chaos_slider.value = UiBus.chaos
	_chaos_slider.editable = UiBus.is_host
	_chaos_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chaos_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_chaos_slider.tooltip_text = "How much physics nonsense: flying plates, ragdolls, slippery floors. Host decides."
	sh.add_child(_chaos_slider)
	_chaos_label = Label.new()
	_chaos_label.custom_minimum_size.x = 170
	sh.add_child(_chaos_label)
	_chaos_slider.value_changed.connect(_on_chaos)
	_on_chaos(_chaos_slider.value)

	# Footer
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 18)
	v.add_child(footer)
	var back := Button.new()
	back.name = "BackButton"
	back.text = "LEAVE"
	back.add_theme_stylebox_override("normal", UiTheme.box(Color("ff9aa8")))
	back.pressed.connect(func():
		UiBus.leave_requested.emit()
		UiBus.go_to("main_menu"))
	footer.add_child(back)
	_status = Label.new()
	_status.name = "Status"
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_child(_status)
	_ready_btn = Button.new()
	_ready_btn.name = "ReadyButton"
	_ready_btn.toggle_mode = true
	_ready_btn.text = "READY UP"
	_ready_btn.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.CYAN))
	_ready_btn.add_theme_stylebox_override("pressed", UiTheme.box(UiTheme.LIME, UiTheme.INK, 5, 16, 1))
	_ready_btn.toggled.connect(_on_ready_toggled)
	footer.add_child(_ready_btn)
	_start_btn = Button.new()
	_start_btn.name = "StartButton"
	_start_btn.text = "HIT THE GYM!"
	_start_btn.visible = UiBus.is_host
	_start_btn.pressed.connect(_on_start)
	footer.add_child(_start_btn)
	for b in [back, _ready_btn, _start_btn]:
		UiFx.juice_button(b)

	# Seed players
	players = [{"name": UiBus.local_name, "ready": false, "is_host": UiBus.is_host, "is_local": true}]
	if not UiBus.is_host:
		players.push_front({"name": FAKE_NAMES[0], "ready": true, "is_host": true})
	set_players(players)
	if use_fake_backend:
		_run_fake_backend()
	_ready_btn.grab_focus.call_deferred()


## Networking entry point. players: Array of {name, ready, is_host, is_local?}
func set_players(new_players: Array) -> void:
	var old_count := players.size()
	players = new_players
	for c in _seats.get_children():
		c.queue_free()
	for i in MAX_PLAYERS:
		var card := _make_seat(i, players[i] if i < players.size() else {})
		_seats.add_child(card)
		if i >= old_count and i < players.size():
			UiFx.pop_in.call_deferred(card)
	_refresh_status()


func _make_seat(i: int, p: Dictionary) -> Control:
	var col: Color = UiTheme.PLAYER_COLORS[i]
	var card := PanelContainer.new()
	card.name = "Seat%d" % (i + 1)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UiTheme.box(col if not p.is_empty() else Color(UiTheme.INK, 0.5), UiTheme.INK, 6, 22, 8, 16))
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var num := UiTheme.title_label("P%d" % (i + 1), 34, UiTheme.CREAM)
	v.add_child(num)
	if p.is_empty():
		var w := UiTheme.title_label("waiting for\na gym bro...", 22, Color(UiTheme.CREAM, 0.7))
		v.add_child(w)
		var inv := Button.new()
		inv.text = "INVITE"
		inv.add_theme_font_size_override("font_size", 20)
		inv.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		inv.pressed.connect(func(): inv.text = "SENT!")  # Steam overlay invite goes here
		UiFx.juice_button(inv)
		v.add_child(inv)
		return card
	# Big round "face" placeholder until the body module gives us a portrait.
	var face := _Face.new()
	face.color = col.darkened(0.2)
	face.custom_minimum_size = Vector2(110, 110)
	face.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(face)
	var n := UiTheme.title_label(p.get("name", "?"), 26, UiTheme.CREAM)
	n.name = "Name"
	v.add_child(n)
	if p.get("is_host", false):
		v.add_child(UiTheme.title_label("HOST", 18, UiTheme.YELLOW))
	var r := UiTheme.title_label("READY!" if p.get("ready", false) else "not ready", 28 if p.get("ready", false) else 20,
		UiTheme.LIME if p.get("ready", false) else Color(UiTheme.CREAM, 0.6))
	r.name = "ReadyLabel"
	v.add_child(r)
	return card


func _refresh_status() -> void:
	var ready_count := 0
	for p in players:
		if p.get("ready", false):
			ready_count += 1
	var all_ready := ready_count == players.size()
	_start_btn.disabled = not all_ready
	if UiBus.is_host:
		_status.text = "Everyone's ready. LIFT!" if all_ready else "%d / %d ready" % [ready_count, players.size()]
	else:
		_status.text = "Waiting for the host to start..." if _local_ready else "Ready up when you're pumped"


func _on_ready_toggled(on: bool) -> void:
	_local_ready = on
	_ready_btn.text = "READY!" if on else "READY UP"
	for p in players:
		if p.get("is_local", false):
			p["ready"] = on
	set_players(players)


func _on_chaos(v: float) -> void:
	_chaos_label.text = UiBus.chaos_label(v)
	_chaos_label.add_theme_color_override("font_color", UiBus.chaos_color(v))
	if UiBus.is_host:
		UiBus.chaos = v
		UiBus.chaos_requested.emit(v)


func _on_start() -> void:
	UiBus.start_requested.emit({"players": players, "chaos": _chaos_slider.value, "code": UiBus.lobby_code})
	UiBus.ui_sound.emit("pr")
	UiBus.go_to("game")


## Fake friends wander in and ready up so the screen can be tested alone.
func _run_fake_backend() -> void:
	var names := FAKE_NAMES.duplicate()
	names.erase(FAKE_NAMES[0])
	names.shuffle()
	for delay in [1.2, 2.6, 4.5]:
		await get_tree().create_timer(delay).timeout
		if not is_inside_tree() or players.size() >= MAX_PLAYERS:
			return
		var p := {"name": names.pop_back(), "ready": false, "is_host": false}
		players.append(p)
		set_players(players)
		get_tree().create_timer(randf_range(1.0, 3.0)).timeout.connect(func():
			if is_inside_tree():
				p["ready"] = true
				set_players(players))


## Tiny cartoon face drawn in code (placeholder portrait).
class _Face extends Control:
	var color := Color.WHITE
	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 4
		draw_circle(c, r + 4, Color("1a1033"))
		draw_circle(c, r, color)
		draw_circle(c + Vector2(-r * 0.35, -r * 0.15), r * 0.14, Color("1a1033"))
		draw_circle(c + Vector2(r * 0.35, -r * 0.15), r * 0.14, Color("1a1033"))
		draw_arc(c + Vector2(0, r * 0.1), r * 0.45, 0.3, PI - 0.3, 16, Color("1a1033"), 5)
