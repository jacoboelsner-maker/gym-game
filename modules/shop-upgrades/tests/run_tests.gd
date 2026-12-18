extends SceneTree
## Headless tests. Run from the project folder:
##   godot --headless --path . -s tests/run_tests.gd
## Exit code 0 = all passed.

var _fails := 0
var _passes := 0


func _initialize() -> void:
	var shop: Node = load("res://modules/shop-upgrades/shop/shop.gd").new()
	shop.load_catalog()
	shop.new_game()
	root.add_child(shop)
	_test_catalog(shop)
	_test_money(shop)
	_test_crew_buying(shop)
	_test_personal_buying_and_clothes(shop)
	_test_consumables_and_time(shop)
	_test_steroids(shop)
	_test_weed_overuse(shop)
	_test_shared_effects(shop)
	_test_save_load(shop)
	print("\n%d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: " + what)


func near(a: float, b: float) -> bool:
	return abs(a - b) < 0.0001


func fresh(shop: Node) -> void:
	shop.new_game()
	shop.crew_cut = 0.25
	shop.add_player("a", "Alice")
	shop.add_player("b", "Bob")


func _test_catalog(shop: Node) -> void:
	check(shop.catalog.errors.is_empty(), "catalog has no errors: %s" % str(shop.catalog.errors))
	check(shop.catalog.items.size() >= 40, "at least 40 items")


func _test_money(shop: Node) -> void:
	fresh(shop)
	check(shop.get_money("a") == 150, "starting money")
	shop.earn("a", 400)
	check(shop.get_money("a") == 450, "earn keeps 75%")
	check(shop.get_crew_money() == 100, "crew gets 25%")
	check(not shop.donate_to_crew("a", 10000).ok, "cannot donate more than you have")
	check(shop.donate_to_crew("a", 50).ok and shop.get_crew_money() == 150, "donate")
	check(not shop.earn("zzz", 10).ok, "unknown player")


func _test_crew_buying(shop: Node) -> void:
	fresh(shop)
	check(not shop.buy("a", "fixed_lights").ok, "crew item needs gym fund")
	shop.add_crew_money(5000)
	check(not shop.buy("a", "cable_machine").ok, "cable machine requires lights")
	check(shop.buy("a", "fixed_lights").ok, "buy lights")
	check(shop.get_crew_money() == 4750, "lights paid from gym fund")
	check(shop.get_money("a") == 150, "personal money untouched")
	check(not shop.buy("b", "fixed_lights").ok, "crew item bought once, also by other players")
	check(not shop.get_active_crew_items().has("flickering_light"), "upgrade replaces old light")
	check(near(shop.get_stat("b", "mood_add"), 3.0), "lights mood bonus applies to every player")
	check(shop.buy("b", "cable_machine").ok, "cable machine after lights")
	check(shop.has_unlock("exercise:triceps_pushdown"), "unlock from equipment")
	check(shop.has_unlock("exercise:squat"), "starting barbell unlock")
	shop.add_crew_money(900)
	check(shop.buy("a", "proper_barbell_rack").ok, "buy rack")
	check(near(shop.get_stat("a", "max_load_kg"), 250.0), "rack replaces rusty barbell load")
	check(shop.has_unlock("exercise:squat"), "squat still unlocked after upgrade")
	check(not shop.can_buy("a", "rusty_barbell").ok, "starting items not for sale")


func _test_personal_buying_and_clothes(shop: Node) -> void:
	fresh(shop)
	check(shop.get_equipped("a").get("top") == "plain_tshirt", "starting clothes worn")
	check(shop.buy("a", "lifting_belt").ok, "buy belt")
	check(shop.get_money("a") == 70, "belt cost")
	check(not shop.buy("a", "lifting_belt").ok, "can't own two belts")
	check(near(shop.get_stat("a", "form_stability_add"), 0.0), "belt does nothing until worn")
	check(shop.equip("a", "lifting_belt").ok, "wear belt")
	check(near(shop.get_stat("a", "form_stability_add"), 8.0), "worn belt bonus")
	check(near(shop.get_stat("b", "form_stability_add"), 0.0), "belt is personal")
	check(shop.unequip("a", "belt").ok and near(shop.get_stat("a", "form_stability_add"), 0.0), "take off belt")
	check(not shop.buy("a", "posing_trunks").ok, "posing trunks need posing stage")
	check(not shop.equip("a", "gold_chain").ok, "can't wear what you don't own")
	check(shop.buy("a", "banana_peel", 5).ok and shop.get_count("a", "banana_peel") == 5, "buy stack")


func _test_consumables_and_time(shop: Node) -> void:
	fresh(shop)
	shop.buy("a", "body_oil")
	check(shop.use_item("a", "body_oil").ok, "use oil")
	check(shop.get_count("a", "body_oil") == 0, "oil used up")
	check(shop.has_flag("a", "oiled"), "oiled flag")
	check(near(shop.get_stat("a", "posing_score_mult"), 1.15), "oil posing bonus")
	check(shop.get_stat("a", "slip_chance_add") > 0.1, "oil makes you slippery")
	shop.advance_time(3.5)
	check(not shop.has_flag("a", "oiled"), "oil wears off")
	shop.earn("a", 200)
	shop.buy("a", "body_oil")
	shop.buy("a", "baby_oil_gallon")
	shop.use_item("a", "body_oil")
	shop.use_item("a", "baby_oil_gallon")
	check(shop.get_active_effects("a").size() == 1, "oils replace each other, no stacking")
	check(near(shop.get_stat("a", "posing_score_mult"), 1.25), "newest oil wins")
	check(not shop.use_item("a", "lifting_belt").ok, "can't use what you don't have")
	shop.buy("a", "weed_brownie")
	shop.use_item("a", "weed_brownie")
	check(not shop.has_flag("a", "hazy_screen"), "brownie has a delay")
	shop.advance_time(1.0)
	check(shop.has_flag("a", "hazy_screen"), "brownie kicks in")


func _test_steroids(shop: Node) -> void:
	fresh(shop)
	shop.earn("a", 2000)
	check(shop.buy("a", "steroid_starter", 2).ok, "buy cycles")
	check(shop.use_item("a", "steroid_starter").ok, "start cycle")
	check(near(shop.get_stat("a", "muscle_gain_mult"), 1.5), "cycle boosts growth")
	check(shop.has_flag("a", "acne") and shop.has_flag("a", "detectable_gear"), "cycle side effects")
	check(near(shop.get_permanent_stat("a", "long_term_health"), -10.0), "health cost")
	check(not shop.use_item("a", "steroid_starter").ok, "can't stack cycles")
	shop.advance_time(170.0)
	check(shop.has_flag("a", "post_cycle_crash"), "crash after cycle")
	check(not shop.has_flag("a", "acne"), "acne gone after cycle")
	check(shop.get_stat("a", "strength_mult") < 1.0, "crash lowers strength")
	check(not shop.use_item("a", "steroid_starter").ok, "can't skip the crash")
	shop.advance_time(80.0)
	check(shop.get_flags("a").is_empty(), "all side effects fade")
	check(shop.use_item("a", "steroid_starter").ok, "can start a new cycle after crash")


func _test_weed_overuse(shop: Node) -> void:
	fresh(shop)
	shop.earn("a", 200)
	shop.buy("a", "weed_joint", 3)
	for i in 3:
		shop.use_item("a", "weed_joint")
		shop.advance_time(1.0)
	check(shop.has_flag("a", "couch_locked"), "overuse mood dip")
	check(shop.get_stat("a", "mood_add") < -5.0, "overuse lowers mood")


func _test_shared_effects(shop: Node) -> void:
	fresh(shop)
	shop.buy("a", "megaphone")
	var used: Array = []
	shop.item_used.connect(func(pid, id, action, _it): used.append([pid, id, action]))
	check(shop.use_item("a", "megaphone").ok, "use megaphone")
	check(near(shop.get_stat("b", "stamina_add"), 5.0), "megaphone hypes the crew")
	check(shop.get_count("a", "megaphone") == 1, "megaphone is not used up")
	check(used.size() == 1 and used[0][2] == "hype", "item_used signal for other systems")
	shop.buy("a", "infinite_shaker")   # can't afford after megaphone? 150-45=105 < 250
	check(shop.get_count("a", "infinite_shaker") == 0, "can't afford shaker")
	shop.earn("a", 400)
	shop.buy("a", "infinite_shaker")
	check(shop.use_item("a", "infinite_shaker").ok, "use shaker")
	check(not shop.use_item("a", "infinite_shaker").ok, "shaker cooldown")
	shop.advance_time(4.0)
	check(shop.use_item("a", "infinite_shaker").ok, "shaker ready again")


func _test_save_load(shop: Node) -> void:
	fresh(shop)
	shop.add_crew_money(2000)
	shop.buy("a", "fixed_lights")
	shop.earn("b", 500)
	shop.buy("b", "gold_chain")
	shop.equip("b", "gold_chain")
	shop.buy("b", "spray_tan")
	shop.use_item("b", "spray_tan")
	shop.advance_time(10.0)
	var path := "user://test_save.json"
	check(shop.save_game(path).ok, "save")
	var money_b: int = shop.get_money("b")
	var posing_b: float = shop.get_stat("b", "posing_score_mult")
	shop.new_game()
	check(not shop.has_player("b"), "new game wipes players")
	check(shop.load_game(path).ok, "load")
	check(shop.get_money("b") == money_b, "money restored")
	check(shop.owns_crew_item("fixed_lights"), "gym restored")
	check(shop.get_equipped("b").get("neck") == "gold_chain", "clothes restored")
	check(near(shop.get_stat("b", "posing_score_mult"), posing_b), "effects and stats restored")
	shop.advance_time(62.0)
	check(not shop.has_flag("b", "tanned"), "restored effect timer keeps running")
	var exported: Dictionary = shop.export_player("b")
	shop.new_game()
	shop.import_player("b", exported)
	check(shop.get_count("b", "gold_chain") == 1, "export/import a single player")
	check(not shop.load_game("user://nope.json").ok, "missing save fails cleanly")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
