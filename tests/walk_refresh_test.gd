extends Node
## Legs must swing on fast screens. Players move in physics ticks (60/s), but
## a 144 Hz, 240 Hz or uncapped screen draws several frames per tick, so most
## frames see no movement. This fakes those screens and checks the walk/run
## cycle still plays, and that it stops when the player stops.
## Test: godot --headless --path . res://tests/walk_refresh_test.tscn

var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _ready() -> void:
	for fps in [60, 75, 120, 144, 165, 240, 360, 600]:
		for spd in [2.5, 6.0, 8.0]:
			var m := CartoonBodyMotion.new()
			var n := Node3D.new()
			add_child(n)
			var d: float = 1.0 / fps
			var acc := 0.0
			var low := 1.0
			var t := 0.0
			for i in fps * 3:
				t += d
				acc += d
				while acc >= 1.0 / 60.0:
					acc -= 1.0 / 60.0
					n.position.z += spd / 60.0
				m.update(n, d, 1, false, 1.0, 0.3, 0.2)
				if t > 1.0:
					low = minf(low, m.gait)
			check(low > 0.9 and absf(m.speed - spd) < spd * 0.25,
				"%d fps at %.1f m/s: legs keep moving (lowest gait %.2f, speed %.2f)" % [fps, spd, low, m.speed])
			for i in fps:   # stand still for a second
				m.update(n, d, 1, false, 1.0, 0.3, 0.2)
			check(m.gait < 0.05, "%d fps at %.1f m/s: legs stop after stopping (gait %.2f)" % [fps, spd, m.gait])
			n.free()
	print("walk_refresh_test: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)
