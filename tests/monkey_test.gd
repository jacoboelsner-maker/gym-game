extends Node
## Crash hunter: boots the real gym and mashes random keys, mouse clicks and
## controller buttons for a long time, teleporting the player around, with
## the clock sped up. Every engine or script error is caught and counted.
## Run: godot --headless --path . res://tests/monkey_test.tscn -- --steps=20000 --seed=1 --bots=3
## Fails if any SCRIPT ERROR / ERROR shows up (audio driver errors ignored).
## --real-boot: start like the .exe (title, creator, menus, buttons). Add --host or
## --join=LOCAL to mash in co-op. It wipes save_local and restores settings after.

const SAVE := "user://monkey_save.json"
const SHOP_SAVE := "user://monkey_shop.json"
const KEYS := [KEY_E, KEY_E, KEY_E, KEY_R, KEY_R, KEY_SPACE, KEY_SPACE, KEY_SPACE, KEY_N, KEY_N,
	KEY_ENTER, KEY_ESCAPE, KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT,
	KEY_Q, KEY_F, KEY_T, KEY_B, KEY_J, KEY_K, KEY_O, KEY_1, KEY_2, KEY_3, KEY_4,
	KEY_MINUS, KEY_EQUAL, KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_TAB, KEY_SHIFT, KEY_BACKSPACE]

class ErrCatcher extends Logger:
	var errors: Array[String] = []
	var mutex := Mutex.new()
	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		var where := "%s:%d %s" % [file, line, function]
		if file.contains("audio_driver") or where.contains("alsa") or where.contains("pulse"):
			return
		var msg := "%s | %s %s" % [where, code, rationale]
		for bt in script_backtraces:
			msg += "\n" + bt.format(4)
		mutex.lock()
		errors.append(msg)
		mutex.unlock()

var catcher := ErrCatcher.new()
var load_from := ""
## --real-boot: start the way the .exe does (title screen, creator, menus,
## co-op screens, scene changes) instead of dropping straight into the gym.
var real_boot := false
var scenes_seen := {}
var buttons_pressed := {}
var rng := RandomNumberGenerator.new()
var game
var player


## The robot presses settings and keybind buttons; put the real files back after,
## so other tests (and your own game) keep their settings.
const KEEP := ["user://settings.cfg", "user://keybinds.cfg", "user://audio_settings.cfg", "user://character_look.json"]


func _backup(restore: bool) -> void:
	for f in KEEP:
		var a := ProjectSettings.globalize_path(f)
		var b := a + ".monkeybak"
		if not restore:
			DirAccess.remove_absolute(b)
			if FileAccess.file_exists(f):
				DirAccess.copy_absolute(a, b)
		elif FileAccess.file_exists(f + ".monkeybak"):
			DirAccess.copy_absolute(b, a)
			DirAccess.remove_absolute(b)
		else:
			DirAccess.remove_absolute(a)


func _ready() -> void:
	OS.add_logger(catcher)
	_backup(false)
	await get_tree().process_frame
	var steps := 6000
	var bots := 0
	var reboots := true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--steps="): steps = int(a.trim_prefix("--steps="))
		elif a.begins_with("--seed="): rng.seed = int(a.trim_prefix("--seed="))
		elif a.begins_with("--bots="): bots = int(a.trim_prefix("--bots="))
		elif a == "--no-reboot": reboots = false
		elif a.begins_with("--load="): load_from = a.trim_prefix("--load=")
		elif a == "--real-boot": real_boot = true
	_wipe(SAVE.get_basename())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SHOP_SAVE))
	if load_from != "":
		# Start from someone else's save files (e.g. written by an older build).
		for f in DirAccess.get_files_at("user://"):
			if f.begins_with(load_from + "."):
				DirAccess.copy_absolute(ProjectSettings.globalize_path("user://" + f), ProjectSettings.globalize_path(SAVE))
			elif f.begins_with(load_from + "_"):
				DirAccess.copy_absolute(ProjectSettings.globalize_path("user://" + f), ProjectSettings.globalize_path(SAVE.get_basename() + f.trim_prefix(load_from)))
		print("loaded save %s: day %s" % [load_from, "?"])
	if real_boot:
		for f in DirAccess.get_files_at("user://"):
			if f.begins_with("save_local") or f.begins_with("shop_local") or f == "character_look.json":
				DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))
		# Hand "current scene" to a dummy so the scene change frees it, not this robot.
		var dummy := Node.new()
		get_tree().root.add_child(dummy)
		get_tree().current_scene = dummy
		var cmd := OS.get_cmdline_user_args()
		var coop: bool = Array(cmd).any(func(a): return a == "--host" or a.begins_with("--join"))
		# Co-op: start.tscn reads --host / --join=LOCAL like the co-op tests do.
		get_tree().change_scene_to_file("res://game/coop/start.tscn" if coop else ProjectSettings.get_setting("application/run/main_scene"))
		await _frames(10)
		reboots = false
	else:
		await _boot(bots)
	var t0 := Time.get_ticks_msec()
	for i in steps:
		await _random_action()
		if reboots and i > 0 and i % 2500 == 0:
			print("step %d: day %d, reboot (save/load)" % [i, game.sim.day])
			game.queue_free()
			await _frames(3)
			await _boot(bots)
		if i % 1000 == 0:
			print("step %d day %d scene %s errors %d (%ds)" % [i, game.sim.day if is_instance_valid(game) else -1, get_tree().current_scene.name if get_tree().current_scene else "-", catcher.errors.size(), (Time.get_ticks_msec() - t0) / 1000])
	get_tree().paused = false
	Engine.time_scale = 1.0
	await _frames(5)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):   # optional screenshot of the last frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.trim_prefix("--shot="))
	var uniq := {}
	for e in catcher.errors:
		uniq[e] = int(uniq.get(e, 0)) + 1
	for e in uniq:
		print("ERROR x%d: %s" % [uniq[e], e])
	if real_boot:
		print("scenes visited (steps in each): ", scenes_seen)
		print("buttons pressed: ", buttons_pressed.keys())
	print("days reached: %d" % (game.sim.day if is_instance_valid(game) else -1))
	print("RESULT: %s (%d error(s), %d unique)" % ["OK" if uniq.is_empty() else "FAILED", catcher.errors.size(), uniq.size()])
	_backup(true)
	get_tree().quit(0 if uniq.is_empty() else 1)


func _wipe(base: String) -> void:
	for f in DirAccess.get_files_at("user://"):
		if ("user://" + f).begins_with(base):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + f))


func _boot(bots: int) -> void:
	game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = SAVE
	game.shop_save_path = SHOP_SAVE
	game.posedown_instant_headless = false   # mash the real nightly show too
	get_tree().root.add_child(game)
	await _frames(5)
	player = game.player
	if bots > 0 and game.get("mates"):
		game.mates.set_count(bots)
		await _frames(5)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _key(k: int, hold := 1) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = true
	get_viewport().push_input(ev)
	await _frames(hold)
	var up := ev.duplicate()
	up.pressed = false
	get_viewport().push_input(up)
	await get_tree().process_frame


func _pad(b: int) -> void:
	for p in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = b
		ev.pressed = p
		Input.parse_input_event(ev)
		await get_tree().process_frame


func _click() -> void:
	var size := get_viewport().get_visible_rect().size
	var pos := Vector2(rng.randf() * size.x, rng.randf() * size.y)
	for p in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = p
		ev.position = pos
		ev.global_position = pos
		get_viewport().push_input(ev)
		await get_tree().process_frame


func _random_action() -> void:
	if real_boot:
		var cur := get_tree().current_scene
		if cur:
			scenes_seen[cur.scene_file_path.get_file()] = int(scenes_seen.get(cur.scene_file_path.get_file(), 0)) + 1
		game = cur if cur and "sim" in cur else null
		player = game.player if game else null
	elif not is_instance_valid(game):
		await _boot(0)
		return
	var r := rng.randf()
	if real_boot and rng.randf() < 0.12:
		await _press_random_button()
		return
	if r < 0.55:
		await _key(KEYS[rng.randi() % KEYS.size()], 1 + rng.randi() % 8)
	elif r < 0.65:
		await _click()
	elif r < 0.72:
		await _pad(rng.randi() % 15)
	elif r < 0.82:
		var spots := get_tree().get_nodes_in_group("station_use_point")
		if spots.size() > 0 and is_instance_valid(player) and not player.is_ragdoll:
			player.global_position = spots[rng.randi() % spots.size()].global_position + Vector3(0, 0.1, 0)
		await _frames(2)
	elif r < 0.86:
		# Fast-forward the clock: physics/props keep running under it.
		Engine.time_scale = 4.0
		await _frames(30)
		Engine.time_scale = 1.0
	elif r < 0.88:
		if is_instance_valid(player) and player.has_method("ragdoll"):
			player.ragdoll(Vector3(rng.randf_range(-5, 5), 4, rng.randf_range(-5, 5)))
		await _frames(2)
	else:
		await _frames(1 + rng.randi() % 20)


## Presses a random visible, enabled on-screen button (never Quit), so the
## robot walks through every menu, settings page and co-op screen.
func _press_random_button() -> void:
	var buttons: Array = []
	_collect_buttons(get_tree().root, buttons)
	if buttons.is_empty():
		await _frames(1)
		return
	var b: BaseButton = buttons[rng.randi() % buttons.size()]
	var label := str(b.get("text")).to_upper()
	buttons_pressed[label] = int(buttons_pressed.get(label, 0)) + 1
	if b.toggle_mode:
		b.button_pressed = not b.button_pressed
	else:
		b.pressed.emit()
	await _frames(1 + rng.randi() % 6)


func _collect_buttons(n: Node, out: Array) -> void:
	if n is CanvasItem and not n.is_visible_in_tree():
		return
	if n is BaseButton and not n.disabled:
		var t := str(n.get("text")).to_upper()
		if not ("QUIT" in t or "EXIT" in t or "DESKTOP" in t):
			out.append(n)
	for c in n.get_children():
		_collect_buttons(c, out)
