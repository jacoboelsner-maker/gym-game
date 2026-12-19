extends Node
## Headless check for the character creator and the look system.
## Run: godot --headless --path . res://tests/creator_test.tscn

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	await get_tree().process_frame
	# Data: sanitize throws away junk from saves / the network.
	var junk := {"head": "lol", "hair": "mullet", "tattoos": ["mom", "mom", "nope", 5], "skin": 999, "acc": "x"}
	var clean := CharacterLook.sanitize(junk)
	check(clean.head == "normal" and clean.hair == "mullet", "sanitize keeps good ids, drops bad ones")
	check(clean.tattoos == ["mom"], "sanitize de-dupes and filters tattoos")
	check(clean.skin == CharacterLook.SKINS.size() - 1, "sanitize clamps colour index")
	check(clean.acc == ["headband"], "sanitize ignores non-list accessories")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var r := CharacterLook.random_look(rng, true)
	check(CharacterLook.sanitize(r) == r, "random looks are already valid")
	check(CharacterLook.title_for(clean).begins_with("THE "), "title generator works: " + CharacterLook.title_for(clean))

	# Every single option dresses a body without errors.
	var body := CartoonBody.new()
	add_child(body)
	await get_tree().process_frame
	var look := CharacterLook.default_look()
	for key in CharacterLook.SINGLE:
		for e in CharacterLook.SINGLE[key]:
			look[key] = e[0]
			LookDresser.dress(body, look)
		look[key] = CharacterLook.default_look()[key]
	look.tattoos = CharacterLook.TATTOOS.map(func(e): return e[0])
	look.acc = CharacterLook.ACCESSORIES.map(func(e): return e[0])
	look.top = "stringer"
	look.hair = "spikes"
	look.eyes = "googly"
	var d := LookDresser.dress(body, look)
	for i in 5:
		await get_tree().process_frame
	var tats := body.find_children("*Tattoo*", "Label3D", true, false)
	check(tats.size() == CharacterLook.TATTOOS.size(), "all tattoos placed")
	check(body.find_child("*Chain*", true, false) != null and body.find_child("*Propeller*", true, false) != null, "accessories built")
	check(body.find_child("*Shirt*", true, false) != null, "stringer vest built")
	# Tattoo follows the bicep as it grows.
	var mom: Label3D
	for t in body.find_children("*Tattoo*", "Label3D", true, false):
		if "MOM" in t.text:
			mom = t
	var x0 := mom.position.x
	body.apply_preset("bodybuilder", true)
	for i in 5:
		await get_tree().process_frame
	check(mom.position.x > x0 + 0.01, "MOM tattoo moves out as the arm grows (%.3f -> %.3f)" % [x0, mom.position.x])
	# Re-dressing cleans up the old bits.
	LookDresser.dress(body, CharacterLook.default_look())
	await get_tree().process_frame
	await get_tree().process_frame
	check(body.find_children("*Tattoo*", "Label3D", true, false).is_empty(), "re-dress removes old tattoos")
	check(body._m.hair.visible and body._head.scale.is_equal_approx(Vector3.ONE * body.head_size), "re-dress resets hair and head")
	check(d == body.get_node("LookDresser"), "one dresser per body")

	# Creator scene loads, randomize works, done saves.
	var creator: Node = load("res://game/creator/character_creator.tscn").instantiate()
	creator.set("next_scene", "")
	add_child(creator)
	for i in 5:
		await get_tree().process_frame
	creator._randomize(true)
	check(creator.body.get_node_or_null("LookDresser") != null, "creator dresses its preview body")
	creator._cycle("head", 1)
	check(creator._value_labels.head.text == CharacterLook.display_name("head", creator.look.head), "cycling a row updates its label")
	Looks.set_local_look(creator.look, false)
	check(Looks.local_look == CharacterLook.sanitize(creator.look), "creator look reaches Looks")
	creator.queue_free()

	# Starting build feeds the sim.
	var sim := GymSim.new()
	Looks.local_look.build = "dad_bod"
	Looks.apply_start_build(sim)
	var fat_dad: float = sim.get_body_snapshot().body_fat
	Looks.local_look.build = "skinny"
	Looks.apply_start_build(sim)
	var fat_skinny: float = sim.get_body_snapshot().body_fat
	check(fat_dad > 0.6 and fat_skinny < 0.25, "dad bod starts fat (%.2f), noodle starts lean (%.2f)" % [fat_dad, fat_skinny])

	print("\n%s (%d failed)" % ["ALL PASSED" if fails == 0 else "FAILURES", fails])
	get_tree().quit(1 if fails else 0)
