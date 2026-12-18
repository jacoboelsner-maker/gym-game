## Cartoon "juice": wobbly hovers, pop-ins and shakes. All tweens, no assets.
extends RefCounted


## Makes a button bounce on hover and squash on press. Also pings UiBus for sounds.
static func juice_button(b: BaseButton) -> void:
	b.resized.connect(func(): b.pivot_offset = b.size / 2.0)
	b.pivot_offset = b.size / 2.0
	b.mouse_entered.connect(func(): _hover(b, true))
	b.focus_entered.connect(func(): _hover(b, true))
	b.mouse_exited.connect(func(): _hover(b, false))
	b.focus_exited.connect(func(): _hover(b, false))
	b.button_down.connect(func():
		_tween(b).tween_property(b, "scale", Vector2(1.12, 0.86), 0.06)
		UiBus.ui_sound.emit("click"))
	b.button_up.connect(func():
		var tw := _tween(b)
		tw.tween_property(b, "scale", Vector2(1.08, 1.08), 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT))


static func _hover(b: Control, on: bool) -> void:
	if not b.is_inside_tree():
		return
	var tw := _tween(b)
	if on:
		UiBus.ui_sound.emit("hover")
		tw.tween_property(b, "scale", Vector2(1.08, 1.08), 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(b, "rotation", deg_to_rad(randf_range(-2.5, 2.5)), 0.2)
	else:
		tw.tween_property(b, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(b, "rotation", 0.0, 0.2)


static func _tween(n: Node) -> Tween:
	if n.has_meta("_fx_tween"):
		var old: Tween = n.get_meta("_fx_tween")
		if old != null and old.is_valid():
			old.kill()
	var tw := n.create_tween()
	n.set_meta("_fx_tween", tw)
	return tw


## Scale from 0 with an elastic overshoot. Call after the node is in the tree.
static func pop_in(c: Control, delay: float = 0.0) -> void:
	c.pivot_offset = c.size / 2.0
	c.scale = Vector2(0.01, 0.01)
	var tw := c.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(c, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Quick position shake (respects the screen-shake setting).
static func shake(c: CanvasItem, strength: float = 10.0, duration: float = 0.3) -> void:
	strength *= Settings.get_value("screen_shake")
	if strength <= 0.01:
		return
	var base: Vector2 = c.position
	var tw := c.create_tween()
	var steps := 8
	for i in steps:
		var f := 1.0 - float(i) / steps
		tw.tween_property(c, "position", base + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength * f, duration / steps)
	tw.tween_property(c, "position", base, 0.03)


## Gentle forever bob, for titles and idle stuff.
static func idle_bob(c: Control, amount: float = 6.0, period: float = 1.6) -> void:
	var base := c.position.y
	var tw := c.create_tween().set_loops()
	tw.tween_property(c, "position:y", base - amount, period / 2).set_trans(Tween.TRANS_SINE)
	tw.tween_property(c, "position:y", base + amount, period / 2).set_trans(Tween.TRANS_SINE)


## Gentle forever wobble (rotation).
static func idle_wobble(c: Control, degrees: float = 3.0, period: float = 2.0) -> void:
	c.pivot_offset = c.size / 2.0
	var tw := c.create_tween().set_loops()
	tw.tween_property(c, "rotation", deg_to_rad(degrees), period / 2).set_trans(Tween.TRANS_SINE)
	tw.tween_property(c, "rotation", deg_to_rad(-degrees), period / 2).set_trans(Tween.TRANS_SINE)
