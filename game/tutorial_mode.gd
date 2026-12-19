class_name GymTutorialMode
extends Node
## Guided tutorial: picked from the title menu (TUTORIAL). It walks a new player
## through day 1 one mechanic at a time and keeps them on the rails:
##   walk -> bench set (rep, rack) -> eat at the fridge -> pose at the mirror
##   -> open the shop -> call it a day -> Swolelord vote -> sleep.
## Until a step is done, the other stations, the shop and N are locked, and a
## bouncing yellow arrow points at where to go. After the first night it lets
## go and the same save just carries on as the regular game.
##
## TUTORIAL is the menu's default pick only the very first time you play
## (see is_first_play / mark_played).
##
## gym_game.gd asks it: allows(target), allows_action("shop" | "day"), prompt(target, text).
## It hears game events through GymTutorial.event_happened (the first-day tips' notify calls).

const UiTheme = preload("res://modules/ui-hud/ui/theme/ui_theme.gd")
const UiFx = preload("res://modules/ui-hud/ui/theme/ui_fx.gd")
const PROGRESS_PATH := "user://tutorial_progress.json"

## Each step: what to do, where the arrow points ("bench" / "food" / "pose" / ""),
## and the game event that ticks it off. [KEY] tokens follow the player's binds.
const STEPS := [
	{id = "walk", target = "", title = "WALK AROUND",
		text = "[WASD] to walk, hold Shift to run.\nMove the mouse to look around.\n(Click the window first if the mouse doesn't turn you.)"},
	{id = "bench", target = "bench", title = "GO TO THE BENCH",
		text = "Follow the yellow arrow to the BENCH.\nStand at it and press [E] to start a set.\n([UP/DOWN] changes the weight. Leave it for now.)"},
	{id = "rep", target = "", title = "DO A REP",
		text = "1. MASH [@lift_push] fast. The bar goes up to the green TOP line.\n2. At the top, HOLD [@lift_push]. The bar comes down slowly.\nThe rep counts when the bar is back down."},
	{id = "rack", target = "", title = "FINISH THE SET",
		text = "Nice! After every rep you choose:\n[@lift_push] another rep, or [@lift_rack] finish the set.\n(The last hard reps grow you the most. Fail one and the set ends.)"},
	{id = "eat", target = "food", title = "EAT SOMETHING",
		text = "Follow the arrow to the FRIDGE and press [E].\n[UP/DOWN] picks the food. Protein (20 g or more)\nis what makes muscles grow overnight."},
	{id = "pose", target = "pose", title = "POSE IN THE MIRROR",
		text = "Follow the arrow to the MIRROR and press [E].\nHOLD [@solo_pose_0] [@solo_pose_1] [@solo_pose_2] [@solo_pose_3] to flex, let go in the GOLD.\nDon't over-flex! Good posing helps at tonight's vote."},
	{id = "shop", target = "", title = "GO SHOPPING",
		text = "Your daily goals are top right: LIFT 3 sets, EAT 3 protein meals, POSE once.\nEvery goal pays cash. Press [B] to open the shop and look around,\nthen press [B] again to leave. (A shop trip costs 1 hour of your day.)"},
	{id = "day", target = "", title = "CALL IT A DAY",
		text = "Everything is unlocked now. Train more if you want.\nWhen you're done, press [N] (or the green button).\nTonight the crew votes for the SWOLELORD, then you sleep and grow."},
]
const DONE_TEXT := "That's the whole loop: LIFT, EAT, POSE, vote, sleep, grow.\nThe tutorial is over. From here on it's the real game,\nand this lifter is yours to keep. Go get swole."

var game: Node
var active := false
var step := 0
var _card: PanelContainer
var _head: Label
var _title: Label
var _body: Label
var _foot: Label
var _arrow: MeshInstance3D
var _t := 0.0
var _last_pos := Vector3.ZERO
var _walked := 0.0
var _shop_seen := false
var _finishing := false
var _shown_done := false
var _finish_wait := 0.0
var _last_nag_ms := -100000


func _init(g: Node = null) -> void:
	game = g
	name = "TutorialMode"


# ------------------------------------------------------------------ saved progress

static func load_progress() -> Dictionary:
	if not FileAccess.file_exists(PROGRESS_PATH):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(PROGRESS_PATH))
	return d if d is Dictionary else {}


static func save_progress(d: Dictionary) -> void:
	var f := FileAccess.open(PROGRESS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))


static func _patch(changes: Dictionary) -> void:
	var d := load_progress()
	d.merge(changes, true)
	save_progress(d)


## True until the player has started a game once (tutorial or not).
static func is_first_play() -> bool:
	return not bool(load_progress().get("played", false))


static func mark_played() -> void:
	_patch({played = true})


## The title menu picked TUTORIAL: the next gym load (this one, or after the
## character creator) starts the guided day for this save.
static func request(save_path: String) -> void:
	_patch({played = true, active = true, step = 0, save = save_path})


# ------------------------------------------------------------------ setup

func _ready() -> void:
	game.tutorial.event_happened.connect(_on_event)
	var p := load_progress()
	if not bool(p.get("active", false)) or str(p.get("save", "")) != str(game.save_path):
		return
	if game.sim.day != 1 or CoopNet.is_online():
		_patch({active = false})   # the first night already happened, or we're in co-op
		return
	begin(int(p.get("step", 0)))


## Start (or resume) the guided day at `from_step`.
func begin(from_step := 0) -> void:
	if active:
		return
	active = true
	step = clampi(from_step, 0, STEPS.size() - 1)
	# A set can't be resumed after a reload: go back to the bench.
	if STEPS[step].id in ["rep", "rack"] and not game.sim.is_set_active():
		step = 1
	_patch({active = true, step = step, save = str(game.save_path)})
	game.tutorial.finish()   # the guided card replaces the loose first-day tips
	_last_pos = game.player.global_position
	_build_ui()
	_show_step()


func _build_ui() -> void:
	if _card:
		return
	_card = PanelContainer.new()
	_card.name = "TutorialModeCard"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.INK.lightened(0.08), UiTheme.YELLOW, 5, 16, 6, 18))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 6)
	_card.add_child(v)
	_head = _label(v, 15, UiTheme.YELLOW)
	_title = _label(v, 32, UiTheme.YELLOW)
	_body = _label(v, 21, UiTheme.CREAM)
	_foot = _label(v, 14, Color(1, 1, 1, 0.6))
	# Same layer as the HUD, so it hides with it (title screen, mirror, vote).
	game.tutorial.get_parent().add_child(_card)

	_arrow = MeshInstance3D.new()
	_arrow.name = "TutorialArrow"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.32
	cone.bottom_radius = 0.0
	cone.height = 0.6
	_arrow.mesh = cone
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = UiTheme.YELLOW
	m.no_depth_test = true   # seen through the squat rack and walls
	m.render_priority = 10
	_arrow.material_override = m
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.visible = false
	game.add_child(_arrow)


func _label(parent: Control, size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


# ------------------------------------------------------------------ what's allowed

## May the player use this station / fridge / mirror right now?
func allows(target: Dictionary) -> bool:
	if not active or _finishing or target.is_empty():
		return true
	if _target_ok(target):
		return true
	_nag()
	return false


## "shop" (B) and "day" (N, the green button). Locked until their step.
func allows_action(what: String) -> bool:
	if not active or _finishing:
		return true
	var need := STEPS.size() - 1 if what == "day" else _index_of(what)
	if step >= need:
		return true
	_nag()
	return false


## The interaction prompt: the normal one, or a pointer to the right spot.
func prompt(target: Dictionary, normal: String) -> String:
	if not active or _finishing or target.is_empty() or _target_ok(target):
		return normal
	return "[TUTORIAL] " + _where().to_upper()


func _target_ok(target: Dictionary) -> bool:
	if STEPS[step].id == "day":
		return true
	match STEPS[step].target:
		"bench":
			return target.get("kind", "") == "station" and target.get("station", "") == "bench"
		"food":
			return target.get("kind", "") == "food"
		"pose":
			return target.get("kind", "") == "pose"
	return false


func _where() -> String:
	match STEPS[step].target:
		"bench": return "follow the arrow to the BENCH first"
		"food": return "follow the arrow to the FRIDGE first"
		"pose": return "follow the arrow to the MIRROR first"
	return "%s first (see the card up top)" % str(STEPS[step].title).to_lower()


func _nag() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_nag_ms < 2500:
		return
	_last_nag_ms = now
	UiBus.feed_message.emit("TUTORIAL: " + _where() + ".", UiTheme.YELLOW)
	Audio.play(&"ui_click")


func _index_of(id: String) -> int:
	for i in STEPS.size():
		if STEPS[i].id == id:
			return i
	return 0


# ------------------------------------------------------------------ progress

func _on_event(event: String) -> void:
	if not active:
		return
	if event == "day":
		_begin_finish()
		return
	var id: String = STEPS[step].id
	if id == "rep" and event == "set_ended":
		# Racked before a single rep: try that again.
		UiBus.feed_message.emit("TUTORIAL: do at least one rep before you rack it!", UiTheme.YELLOW)
		_go(_index_of("bench"))
		return
	var want := {"bench": "set_started", "rep": "rep", "rack": "set_ended", "eat": "ate", "pose": "posed"}
	if want.get(id, "") == event:
		_advance()


func _advance() -> void:
	Audio.play(&"purchase")
	UiBus.feed_message.emit("TUTORIAL: %s, done!" % str(STEPS[step].title).to_lower(), Color("7cff4f"))
	_go(step + 1)


func _go(i: int) -> void:
	step = clampi(i, 0, STEPS.size() - 1)
	_shop_seen = false
	_patch({step = step})
	_show_step()


func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	if _finishing:
		_tick_finish(delta)
		return
	var id: String = STEPS[step].id
	if id == "walk" and not game.player.input_locked:
		var p: Vector3 = game.player.global_position
		_walked += Vector2(p.x - _last_pos.x, p.z - _last_pos.z).length()
		_last_pos = p
		if _walked > 4.0:
			_advance()
	elif id == "shop":
		if game.get("shop_ui") != null:
			_shop_seen = true
		elif _shop_seen:
			_advance()
	# Out of time before the lesson is over (it's late, the day can't fit a
	# shop trip): skip ahead so the player can still call it a day.
	if STEPS[step].id != "day" and not game.sim.is_set_active() and game.sim.hours_left_today() <= 1.0:
		UiBus.feed_message.emit("TUTORIAL: it's getting late. Let's wrap up the day.", UiTheme.YELLOW)
		_go(STEPS.size() - 1)
	_place_arrow()


func _place_arrow() -> void:
	var node := _target_node(STEPS[step].target)
	var show: bool = node != null and not game.sim.is_set_active() and game.get("mirror") == null
	_arrow.visible = show
	if show:
		_arrow.global_position = node.global_position + Vector3(0, 2.3 + sin(_t * 4.0) * 0.18, 0)
		_arrow.rotation.y = _t * 2.0


func _target_node(kind: String) -> Node3D:
	match kind:
		"bench":
			for n in get_tree().get_nodes_in_group("station_use_point"):
				if n.get_meta("station", "") == "bench":
					return n
		"food":
			var f := get_tree().get_nodes_in_group("food_spot")
			return f[0] if not f.is_empty() else null
		"pose":
			var m := get_tree().get_nodes_in_group("pose_spot")
			return m[0] if not m.is_empty() else null
	return null


func _show_step() -> void:
	if _card == null:
		return
	_head.text = "TUTORIAL  ·  STEP %d OF %d" % [step + 1, STEPS.size()]
	_title.text = STEPS[step].title
	_body.text = Keybinds.translate(STEPS[step].text)
	_foot.text = "%s > Skip tutorial" % Keybinds.label("ui_pause", "kb")
	_layout()


func _layout() -> void:
	_card.visible = true
	_card.reset_size()
	_card.anchor_left = 0.5
	_card.anchor_right = 0.5
	_card.offset_left = -_card.size.x / 2.0
	_card.offset_right = _card.size.x / 2.0
	var top := 84.0 if DailyLoop.SHOW_CHAOS_SLIDER else 16.0
	_card.offset_top = top
	_card.offset_bottom = top + _card.size.y
	UiFx.pop_in(_card)


# ------------------------------------------------------------------ the end

## The day flipped: the lesson is over. Wait for the vote and the sleep
## sequence to finish, then say goodbye and let go.
func _begin_finish() -> void:
	if _finishing:
		return
	_finishing = true
	_finish_wait = 0.0
	_patch({active = false, done = true})
	if _card:
		_card.visible = false
	if _arrow:
		_arrow.visible = false


func _tick_finish(delta: float) -> void:
	if _card == null:
		_end()
		return
	if game.get("posedown") != null:
		return
	var layer := _card.get_parent() as CanvasLayer
	if layer and not layer.visible:
		return   # sleep sequence / menus still own the screen
	_finish_wait += delta
	if not _shown_done and _finish_wait >= 1.5:
		_shown_done = true
		_head.text = "TUTORIAL COMPLETE"
		_title.text = "YOU'RE READY"
		_body.text = DONE_TEXT
		_foot.text = ""
		_layout()
		Audio.play(&"crowd_cheer")
	elif _shown_done and _finish_wait > 11.5:
		_end()


## Skip the rest (pause menu > SKIP TUTORIAL). Everything unlocks at once.
func skip() -> void:
	if not active:
		return
	_patch({active = false, done = true})
	UiBus.feed_message.emit("Tutorial skipped. Everything's unlocked. Press F1 any time for the controls.", Color.WHITE)
	_end()


func _end() -> void:
	active = false
	_finishing = false
	if _card:
		_card.queue_free()
		_card = null
	if _arrow:
		_arrow.queue_free()
		_arrow = null
