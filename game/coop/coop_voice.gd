class_name CoopVoice
extends Node
## Proximity voice chat for co-op. Child of CoopGame ("Voice").
##
## Plain version:
##   - Your mic is recorded through a silent "VoiceMic" sound bus.
##   - Hold T to talk (default), or switch to open mic in the pause menu
##     (it then sends only while you're actually making noise).
##   - Your voice is squeezed with VoiceCodec (free, built in) and sent over
##     the same co-op connection as everything else (Steam or direct).
##   - Friends hear you from where your character stands: loud up close,
##     fading out by about 28 m, and muffled when a wall is between you.
##   - A speaker icon floats over whoever is talking. Each friend can be
##     muted from the pause menu.
##   - GRUNT BONUS: actually grunt into the mic while you finish a rep and
##     the muscle gets extra pump.

const STEAM_VOICE := false     # TODO when on Steam for real: Steam.getVoice/decompressVoice (Opus)
const MAX_DISTANCE := 28.0
const UNIT_SIZE := 3.5         # distance where it starts getting quieter
const OPEN_MIC_LEVEL := 0.025  # RMS that counts as talking on open mic
const HANGOVER := 0.35         # keep sending this long after you go quiet
const GRUNT_LEVEL := 0.18      # RMS that counts as a real grunt
const GRUNT_WINDOW := 0.8      # grunt this close to the rep finishing
const GRUNT_PUMP := 0.05
const TALK_ACTION := &"voice_talk"
const FRIENDS_BUS := "Friends"
const WORLD_MASK := 1          # physics layer 1 = "world" (walls)

## "push" (hold T), "open" (always listening), "off".
static var mode := "push"
static var muted: Dictionary = {}    # peer_id -> true

var game: Node3D
var coop: Node                  # CoopGame
var mic_ok := false
var mic_error := ""
var talking := false            # sending right now
var level := 0.0                # your mic loudness (0..1)
var packets_sent := 0
var packets_heard: Dictionary = {}   # peer_id -> count (tests/report)
var grunt_bonuses := 0
## Tests: a callable that returns FRAME samples instead of the real mic.
var fake_mic: Callable

var _capture: AudioEffectCapture
var _mic_player: AudioStreamPlayer
var _codec := VoiceCodec.new()
var _seq := 0
var _pending := PackedFloat32Array()
var _resample_pos := 0.0
var _last_loud := -100.0
var _last_grunt := -100.0
var _set_lift := ""
var _streams: Dictionary = {}   # peer_id -> {player, playback, last_seq, last_t, icon}
var _hud_icon: Control
var _occlusion_t := 0.0


func _ready() -> void:
	_ensure_talk_key()
	_ensure_friends_bus()
	_setup_mic()
	_build_hud_icon()
	if game and game.sim:
		game.sim.set_started.connect(func(lift, _w): _set_lift = lift)
		game.sim.rep_committed.connect(func(_i, r): if r.get("success", false): try_grunt_bonus())
	if mic_ok and mode == "push":
		UiBus.feed_message.emit("Voice chat on: hold T to talk. Grunt on a rep for bonus pump!", Color("8fe3ff"))
	elif not mic_ok:
		UiBus.feed_message.emit("Voice chat: no microphone found, you can still hear friends.", Color("cccccc"))


func _exit_tree() -> void:
	for pid in _streams.keys():
		_drop_stream(pid)


# ------------------------------------------------------------------ setup

static func _ensure_talk_key() -> void:
	if InputMap.has_action(TALK_ACTION):
		return
	InputMap.add_action(TALK_ACTION)
	var k := InputEventKey.new()
	k.physical_keycode = KEY_T
	InputMap.action_add_event(TALK_ACTION, k)
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_UP
	InputMap.action_add_event(TALK_ACTION, pad)


static func _ensure_friends_bus() -> void:
	if AudioServer.get_bus_index(FRIENDS_BUS) == -1:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, FRIENDS_BUS)
		AudioServer.set_bus_send(idx, "Master")


func _setup_mic() -> void:
	if fake_mic.is_valid():
		mic_ok = true
		return
	if not ProjectSettings.get_setting("audio/driver/enable_input", false):
		mic_error = "microphone input is off in the project settings"
		return
	if AudioServer.get_input_device_list().is_empty() or DisplayServer.get_name() == "headless":
		mic_error = "no microphone"
		return
	var idx := AudioServer.get_bus_index("VoiceMic")
	if idx == -1:
		AudioServer.add_bus()
		idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, "VoiceMic")
		AudioServer.set_bus_mute(idx, true)   # record it, never play it back to yourself
		var cap := AudioEffectCapture.new()
		cap.buffer_length = 0.5
		AudioServer.add_bus_effect(idx, cap)
	_capture = AudioServer.get_bus_effect(idx, 0) as AudioEffectCapture
	_mic_player = AudioStreamPlayer.new()
	_mic_player.name = "Mic"
	_mic_player.stream = AudioStreamMicrophone.new()
	_mic_player.bus = "VoiceMic"
	add_child(_mic_player)
	_mic_player.play()
	mic_ok = _capture != null


## Turn the mic on again after a test injected fake audio (tests only).
func use_fake_mic(f: Callable) -> void:
	fake_mic = f
	mic_ok = true


# ------------------------------------------------------------------ sending

func _process(delta: float) -> void:
	_read_mic()
	while _pending.size() >= VoiceCodec.FRAME:
		var frame := _pending.slice(0, VoiceCodec.FRAME)
		_pending = _pending.slice(VoiceCodec.FRAME)
		_send_frame(frame)
	_update_icons()
	_occlusion_t += delta
	if _occlusion_t > 0.2:
		_occlusion_t = 0.0
		_update_occlusion()


func _read_mic() -> void:
	if fake_mic.is_valid():
		# Fake mic: one frame per 20 ms of game time.
		var need := int(Time.get_ticks_msec() / 20) - int(_resample_pos)
		if _resample_pos == 0.0:
			need = 1
		for i in clampi(need, 0, 3):
			_pending.append_array(fake_mic.call())
		_resample_pos = float(Time.get_ticks_msec() / 20)
		return
	if _capture == null:
		return
	var avail := _capture.get_frames_available()
	if avail <= 0:
		return
	var buf := _capture.get_buffer(avail)
	# Down to 16 kHz mono: average the input samples that fall in each output sample.
	var step := AudioServer.get_mix_rate() / float(VoiceCodec.RATE)
	var acc := 0.0
	var n := 0
	for v in buf:
		acc += (v.x + v.y) * 0.5
		n += 1
		_resample_pos += 1.0
		if _resample_pos >= step:
			_resample_pos -= step
			_pending.append(acc / n)
			acc = 0.0
			n = 0


func _send_frame(frame: PackedFloat32Array) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	level = VoiceCodec.rms(frame)
	var want := false
	match mode:
		"push":
			want = Input.is_action_pressed(TALK_ACTION) or fake_mic.is_valid()
		"open":
			if level > OPEN_MIC_LEVEL:
				_last_loud = now
			want = now - _last_loud < HANGOVER
	if not mic_ok or mode == "off":
		want = false
	talking = want
	if not want:
		return
	if level > GRUNT_LEVEL:
		_last_grunt = now
	var flags := 1 if level > GRUNT_LEVEL else 0
	var pkt := _codec.encode(frame, _seq, flags)
	_seq = (_seq + 1) & 0xffff
	packets_sent += 1
	if CoopSession.current():
		CoopSession.current().send_voice(pkt)


## Called on every successful rep. Returns true if the grunt counted.
func try_grunt_bonus() -> bool:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_grunt > GRUNT_WINDOW or _set_lift == "" or game == null:
		return false
	_last_grunt = -100.0   # one bonus per grunt
	var shares: Dictionary = GSData.lift(_set_lift).get("muscles", {})
	for g in shares:
		if game.sim.muscles.has(g):
			var m: Dictionary = game.sim.muscles[g]
			m["pump"] = minf(1.0, float(m["pump"]) + GRUNT_PUMP * float(shares[g]))
	game.sim.body_changed.emit(game.sim.get_body_snapshot())
	grunt_bonuses += 1
	UiBus.feed_message.emit("GRUNT BONUS! Extra pump.", Color("ffd23f"))
	return true


# ------------------------------------------------------------------ hearing friends

## From CoopSession: a voice packet from another player.
func receive(pid: int, pkt: PackedByteArray) -> void:
	packets_heard[pid] = int(packets_heard.get(pid, 0)) + 1
	if muted.has(pid):
		return
	var st: Dictionary = _stream_for(pid)
	if st.is_empty():
		return
	var playback: AudioStreamGeneratorPlayback = st.playback
	var now := Time.get_ticks_msec() / 1000.0
	var seq := VoiceCodec.seq_of(pkt)
	var samples := VoiceCodec.decode(pkt)
	var frames := PackedVector2Array()
	# Coming back from quiet: a 40 ms cushion so small network hiccups don't stutter.
	if now - float(st.last_t) > 0.25:
		frames.resize(VoiceCodec.FRAME * 2)
		frames.fill(Vector2.ZERO)
	else:
		var gap := ((seq - int(st.last_seq)) & 0xffff) - 1
		if gap > 0x8000:
			return   # older than what we already played
		if gap > 0 and gap <= 3:
			var sil := PackedVector2Array()
			sil.resize(VoiceCodec.FRAME * gap)
			sil.fill(Vector2.ZERO)
			frames.append_array(sil)
	st.last_seq = seq
	st.last_t = now
	var start := frames.size()
	frames.resize(start + samples.size())
	for i in samples.size():
		frames[start + i] = Vector2(samples[i], samples[i])
	if playback and playback.can_push_buffer(frames.size()):
		playback.push_buffer(frames)


func _stream_for(pid: int) -> Dictionary:
	if _streams.has(pid) and is_instance_valid(_streams[pid].player):
		return _streams[pid]
	var remote: Node3D = coop.remotes.get(pid) if coop else null
	if remote == null or not is_instance_valid(remote):
		return {}
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = VoiceCodec.RATE
	gen.buffer_length = 0.5
	var p := AudioStreamPlayer3D.new()
	p.name = "VoiceChat"
	p.stream = gen
	p.bus = FRIENDS_BUS
	p.position = Vector3(0, 1.6, 0)   # mouth height
	p.unit_size = UNIT_SIZE
	p.max_distance = MAX_DISTANCE
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.attenuation_filter_cutoff_hz = 20500.0
	remote.add_child(p)
	p.play()
	var icon := Sprite3D.new()
	icon.name = "TalkingIcon"
	icon.texture = speaker_texture()
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.pixel_size = 0.012
	icon.no_depth_test = true
	icon.position = Vector3(0, 2.6, 0)
	icon.visible = false
	remote.add_child(icon)
	_streams[pid] = {"player": p, "playback": p.get_stream_playback(), "last_seq": 0, "last_t": -100.0, "icon": icon}
	return _streams[pid]


func _drop_stream(pid: int) -> void:
	var st: Dictionary = _streams.get(pid, {})
	for k in ["player", "icon"]:
		if st.has(k) and is_instance_valid(st[k]):
			st[k].queue_free()
	_streams.erase(pid)


func forget(pid: int) -> void:
	_drop_stream(pid)
	packets_heard.erase(pid)


static func set_muted(pid: int, mute: bool) -> void:
	if mute:
		muted[pid] = true
	else:
		muted.erase(pid)


func _update_icons() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for pid in _streams:
		var st: Dictionary = _streams[pid]
		if is_instance_valid(st.icon):
			st.icon.visible = now - float(st.last_t) < 0.25 and not muted.has(pid)
	if _hud_icon:
		_hud_icon.visible = talking


## Walls between you and a friend muffle their voice (cheap: one ray each, 5 times a second).
func _update_occlusion() -> void:
	if game == null or game.player == null:
		return
	var space := game.get_world_3d().direct_space_state
	var ear: Vector3 = game.player.global_position + Vector3(0, 1.6, 0)
	for pid in _streams:
		var p: AudioStreamPlayer3D = _streams[pid].player
		if not is_instance_valid(p):
			continue
		var q := PhysicsRayQueryParameters3D.create(ear, p.global_position, WORLD_MASK)
		var blocked := not space.intersect_ray(q).is_empty()
		p.attenuation_filter_cutoff_hz = 1200.0 if blocked else 20500.0
		p.volume_db = -6.0 if blocked else 0.0


func is_heard_muffled(pid: int) -> bool:
	return _streams.has(pid) and is_instance_valid(_streams[pid].player) and _streams[pid].player.attenuation_filter_cutoff_hz < 5000.0


# ------------------------------------------------------------------ looks

func _build_hud_icon() -> void:
	if game == null:
		return
	var layer := CanvasLayer.new()
	layer.name = "VoiceHud"
	layer.layer = 5
	add_child(layer)
	var box := HBoxContainer.new()
	box.position = Vector2(24, 150)
	box.visible = false
	layer.add_child(box)
	var tex := TextureRect.new()
	tex.texture = speaker_texture()
	box.add_child(tex)
	var l := Label.new()
	l.text = "TALKING"
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color("ffd23f"))
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	box.add_child(l)
	_hud_icon = box


static var _speaker_tex: Texture2D

## A little cartoon speaker with sound waves, drawn in code (no image files).
static func speaker_texture() -> Texture2D:
	if _speaker_tex:
		return _speaker_tex
	var n := 40
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ink := Color(0.08, 0.05, 0.15)
	var yellow := Color("ffd23f")
	for y in n:
		for x in n:
			var c := Color(0, 0, 0, 0)
			var dy := absf(y - n / 2.0)
			var box := x >= 5 and x <= 12 and dy <= 6
			var cone := x > 12 and x <= 21 and dy <= 6 + (x - 12)
			var r := Vector2(x - 16, y - n / 2.0).length()
			var wave := x > 23 and ((r > 11 and r < 14) or (r > 16.5 and r < 19.5)) and dy < (x - 16) * 0.9
			if box or cone or wave:
				c = yellow
			else:
				# ink outline around the shapes
				for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
					var xx: float = x + o.x
					var yy: float = y + o.y
					var ddy := absf(yy - n / 2.0)
					var rr := Vector2(xx - 16, yy - n / 2.0).length()
					if (xx >= 5 and xx <= 12 and ddy <= 6) or (xx > 12 and xx <= 21 and ddy <= 6 + (xx - 12)) \
							or (xx > 23 and ((rr > 11 and rr < 14) or (rr > 16.5 and rr < 19.5)) and ddy < (xx - 16) * 0.9):
						c = ink
						break
			img.set_pixel(x, y, c)
	_speaker_tex = ImageTexture.create_from_image(img)
	return _speaker_tex


# ------------------------------------------------------------------ pause menu

## Adds the VOICE CHAT rows to the pause menu (game/polish/pause_menu.gd).
static func add_pause_rows(menu: Control, v: VBoxContainer) -> void:
	v.add_child(_volume_row(FRIENDS_BUS, "FRIENDS"))
	var mode_btn: Button = menu._button(_mode_text(), Color("8fe3ff"), func(): pass)
	mode_btn.pressed.connect(func():
		mode = {"push": "open", "open": "off", "off": "push"}[mode]
		mode_btn.text = _mode_text())
	v.add_child(mode_btn)
	# Mute buttons, rebuilt each time the menu opens (friends come and go).
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	v.add_child(rows)
	var rebuild := func():
		if not menu.visible:
			return
		for c in rows.get_children():
			c.queue_free()
		for pid in CoopNet.get_players():
			if pid == CoopNet.local_peer_id():
				continue
			var who := str(CoopNet.get_players()[pid].get("name", "Friend")).to_upper()
			var b: Button = menu._button(("UNMUTE " if muted.has(pid) else "MUTE ") + who, Color("ff9aa8"), func(): pass)
			b.pressed.connect(func():
				set_muted(pid, not muted.has(pid))
				b.text = ("UNMUTE " if muted.has(pid) else "MUTE ") + who)
			rows.add_child(b)
	menu.visibility_changed.connect(rebuild)


## FRIENDS volume slider (the pause menu lost its own slider helper when the
## volume sliders moved to the Settings screen).
static func _volume_row(bus: String, label: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 150
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_color", Color("fff6e0"))  # UiTheme.CREAM
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.custom_minimum_size = Vector2(270, 32)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value = Audio.get_bus_volume(bus)
	s.value_changed.connect(func(val):
		Audio.set_bus_volume(bus, val)
		Audio.play(&"ui_click"))
	row.add_child(s)
	return row


static func _mode_text() -> String:
	return {"push": "MIC: HOLD T TO TALK", "open": "MIC: OPEN MIC", "off": "MIC: OFF"}[mode]
