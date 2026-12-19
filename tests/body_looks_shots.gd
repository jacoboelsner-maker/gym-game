extends Node
## In-game screenshots of the cartoon body: body types up close, and the
## player running, jumping and carrying in the real gym lighting.
## Run: xvfb-run godot --path . --rendering-driver opengl3 res://tests/body_looks_shots.tscn -- <out_dir>

var game
var out := "/tmp/body_looks"


func _ready() -> void:
	await get_tree().process_frame
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	game = load("res://game/gym_game.tscn").instantiate()
	game.save_path = "user://body_looks_save.json"
	game.shop_save_path = "user://body_looks_shop.json"
	for p in [game.save_path, game.shop_save_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	get_tree().root.add_child(game)
	await _frames(90)
	var pl = game.player
	pl.global_position = Vector3(0, 0.2, 5.0)
	pl.rotation.y = 0.0
	await _wait(1.0)
	# Body types, front three-quarter view.
	pl.spring.spring_length = 2.4
	var imgs := []
	for preset in ["skinny", "average", "dad_bod", "gym_bro", "bodybuilder", "strongman"]:
		pl.body.apply_preset(preset, true)
		pl.set_camera_yaw(pl.rotation.y + 0.5)
		pl._pitch = -0.12
		pl._apply_cam()
		await _wait(0.8)
		imgs.append(await _grab(0.5))
	_sheet("looks_ingame", imgs)
	# Running past the camera, then a jump.
	pl.body.apply_preset("gym_bro", true)
	pl.spring.spring_length = 3.6
	pl.set_camera_yaw(PI)
	await _wait(0.5)
	imgs = []
	Input.action_press(&"move_right")
	for i in 4:
		await _wait(0.11)
		imgs.append(await _grab(0.6))
	pl.want_jump = true
	await _wait(0.2)
	imgs.append(await _grab(0.6))
	await _wait(0.45)
	imgs.append(await _grab(0.6))
	Input.action_release(&"move_right")
	_sheet("moves_ingame", imgs)
	await _wait(1.0)
	# Each station: set position, then the hard part of a rep.
	pl.body.apply_preset("gym_bro", true)
	imgs = []
	for station in ["bench", "squat", "deadlift", "dumbbell", "pullup"]:
		for n in get_tree().get_nodes_in_group("station_use_point"):
			if n.get_meta("station", "") != station:
				continue
			pl.global_position = n.global_position + Vector3(0, 0.1, 0)
			await _frames(5)
			game._interact()
			await _wait(0.8)
			pl.set_camera_yaw(pl.rotation.y + PI * 0.5 + 0.35)
			pl.spring.spring_length = 2.6
			pl._pitch = -0.2
			pl._apply_cam()
			await _wait(0.3)
			imgs.append(await _grab(0.6))
			var lift: String = pl.body.current_lift()
			pl.body.do_rep(lift if lift != "" else "curl")
			var L: Dictionary = CartoonBodyPoses.LIFTS.get(lift, CartoonBodyPoses.LIFTS["curl"])
			await _wait(float(L["go"]) + 0.08)
			imgs.append(await _grab(0.6))
			await _wait(1.2)
			game._end_set()
			await _wait(0.4)
			break
	_sheet("lifts_ingame", imgs)
	get_tree().quit()


func _grab(frac: float) -> Image:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	var cw := int(h * frac)
	img = img.get_region(Rect2i(w / 2 - cw / 2, 0, cw, h))
	img.resize(int(400 * frac), 400)
	return img


func _sheet(sheet_name: String, imgs: Array) -> void:
	var iw: int = (imgs[0] as Image).get_width()
	var sheet := Image.create(iw * imgs.size(), 400, false, Image.FORMAT_RGBA8)
	for i in imgs.size():
		var im: Image = imgs[i]
		im.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(im, Rect2i(0, 0, iw, 400), Vector2i(i * iw, 0))
	sheet.save_png(out + "/" + sheet_name + ".png")
	print("wrote ", out + "/" + sheet_name + ".png")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
