extends Node3D
## Proximity voice chat checks without a network or a real mic:
## compression quality, grunt bonus, wall muffling, mute and the talking icon.
## Run: godot --headless --path . res://tests/voice_test.tscn

var sim: GymSim          # CoopVoice reads game.sim / game.player
var player: Node3D
var remotes := {}        # CoopVoice reads coop.remotes
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func tone(n: int, offset: int, amp: float) -> PackedFloat32Array:
	var f := PackedFloat32Array()
	f.resize(n)
	for i in n:
		var t := float(offset + i) / VoiceCodec.RATE
		f[i] = amp * (0.7 * sin(TAU * 300.0 * t) + 0.3 * sin(TAU * 1170.0 * t))
	return f


func _ready() -> void:
	# 1) Compression: 1 second of "voice", frame by frame.
	var codec := VoiceCodec.new()
	var sig := 0.0
	var err := 0.0
	var size := 0
	for k in 50:
		var f := tone(VoiceCodec.FRAME, k * VoiceCodec.FRAME, 0.5)
		var pkt := codec.encode(f, k)
		size = pkt.size()
		var back := VoiceCodec.decode(pkt)
		for i in f.size():
			sig += f[i] * f[i]
			err += (f[i] - back[i]) * (f[i] - back[i])
	var snr := 10.0 * log(sig / maxf(err, 1e-9)) / log(10.0)
	check(snr > 15.0, "voice survives compression (%.1f dB clean)" % snr)
	check(size == VoiceCodec.HEADER + VoiceCodec.FRAME / 2, "20 ms of voice = %d bytes (about 8 KB/s)" % size)
	check(VoiceCodec.decode(PackedByteArray([1, 2])).is_empty(), "broken packets are ignored")

	# 2) Grunt bonus.
	sim = GymSim.new()
	player = Node3D.new()
	add_child(player)
	var v := CoopVoice.new()
	v.game = self
	v.coop = self
	var loud := [0.6]
	v.fake_mic = func(): return tone(VoiceCodec.FRAME, 0, loud[0])
	add_child(v)
	v._process(0.016)
	check(v.talking and v.packets_sent > 0, "fake mic talking is sent (%d packets)" % v.packets_sent)
	var before := float(sim.muscles["chest"]["pump"])
	sim.start_set("bench", 20.0)
	var bonus_before := v.grunt_bonuses
	sim.commit_rep({"success": true, "form": 0.9})
	check(v.grunt_bonuses == bonus_before + 1 and float(sim.muscles["chest"]["pump"]) > before,
		"grunt on a rep gives extra chest pump (%.3f -> %.3f)" % [before, sim.muscles["chest"]["pump"]])
	sim.commit_rep({"success": true, "form": 0.9})
	check(v.grunt_bonuses == bonus_before + 1, "one grunt = one bonus")
	loud[0] = 0.02
	v._last_grunt = -100.0
	await get_tree().create_timer(0.1).timeout
	sim.commit_rep({"success": true, "form": 0.9})
	check(v.grunt_bonuses == bonus_before + 1, "quiet talking is not a grunt")
	sim.end_set()

	# 3) Hearing a friend, through a wall and not.
	var friend := Node3D.new()
	friend.position = Vector3(10, 0, 0)
	add_child(friend)
	remotes[7] = friend
	var c2 := VoiceCodec.new()
	v.receive(7, c2.encode(tone(VoiceCodec.FRAME, 0, 0.4), 0))
	check(v.packets_heard.get(7, 0) == 1 and friend.get_node_or_null("VoiceChat") != null, "friend's voice plays from their character")
	var p3: AudioStreamPlayer3D = friend.get_node("VoiceChat")
	check(p3.max_distance >= 20.0 and p3.unit_size > 1.0, "voice fades with distance (gone by %d m)" % p3.max_distance)
	v._update_icons()
	check(friend.get_node("TalkingIcon").visible, "talking icon shows over the friend")
	await get_tree().physics_frame
	v._update_occlusion()
	check(not v.is_heard_muffled(7), "clear line of sight = clear voice")
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 4, 6)
	cs.shape = box
	wall.add_child(cs)
	wall.position = Vector3(5, 1.5, 0)
	add_child(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame
	v._update_occlusion()
	check(v.is_heard_muffled(7), "a wall in between muffles the voice")

	# 4) Mute.
	CoopVoice.set_muted(7, true)
	v._update_icons()
	check(not friend.get_node("TalkingIcon").visible, "muted friend: no icon")
	CoopVoice.set_muted(7, false)
	check(CoopVoice.speaker_texture().get_width() == 40, "speaker icon drawn")

	# 5) Pause menu rows build (offline: just the volume + mic mode rows).
	var menu := PolishPauseMenu.new()
	var rows_box := VBoxContainer.new()
	menu.add_child(rows_box)   # not added to the scene: its _ready needs the whole game
	CoopVoice.add_pause_rows(menu, rows_box)
	check(rows_box.get_child_count() == 3, "pause menu gets FRIENDS volume, mic mode and mute rows")
	var mode_btn: Button = rows_box.get_child(1)
	mode_btn.pressed.emit()
	check(CoopVoice.mode == "open" and mode_btn.text.contains("OPEN"), "mic mode button switches to open mic")
	CoopVoice.mode = "push"
	menu.free()

	print("RESULT: ", "OK" if fails == 0 else "%d failure(s)" % fails)
	get_tree().quit(1 if fails else 0)
