## Spinning cartoon sunburst + polka dots behind menus. Pure _draw, no textures.
extends Control

@export var color_a := Color("ff3f8e")
@export var color_b := Color("ff6fae")
@export var rays := 18
@export var speed := 0.12

var _angle := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_angle += delta * speed
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), color_a)
	var c := size * Vector2(0.5, 0.42)
	var r := size.length()
	var step := TAU / rays
	for i in rays:
		if i % 2 == 0:
			continue
		var a0 := _angle + i * step
		var pts := PackedVector2Array([c, c + Vector2.from_angle(a0) * r, c + Vector2.from_angle(a0 + step) * r])
		draw_colored_polygon(pts, color_b)
	# polka dots
	var dot := Color(1, 1, 1, 0.08)
	var g := 48.0
	var off := fmod(Time.get_ticks_msec() / 60.0, g)
	var y := -g
	var row := 0
	while y < size.y + g:
		var x := -g + (g / 2.0 if row % 2 == 1 else 0.0)
		while x < size.x + g:
			draw_circle(Vector2(x + off, y + off), 6, dot)
			x += g
		y += g
		row += 1
