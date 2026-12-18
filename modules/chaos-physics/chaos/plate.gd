## ChaosPlate — a loose weight plate. Stands on its edge and rolls when nudged.
class_name ChaosPlate
extends ChaosProp

const SIZES := { 25.0: [0.225, 0.06], 20.0: [0.225, 0.05], 15.0: [0.2, 0.045],
	10.0: [0.17, 0.04], 5.0: [0.13, 0.035], 2.5: [0.1, 0.03] }
const COLORS := { 25.0: Color(0.9, 0.15, 0.15), 20.0: Color(0.15, 0.35, 0.95),
	15.0: Color(1.0, 0.85, 0.1), 10.0: Color(0.2, 0.8, 0.3), 5.0: Color(0.95, 0.95, 0.95),
	2.5: Color(0.15, 0.15, 0.15) }


static func dims_for(kg: float) -> Array:
	var best := 20.0
	for k in SIZES:
		if absf(k - kg) < absf(best - kg):
			best = k
	return SIZES[best]


static func color_for(kg: float) -> Color:
	var d := dims_for(kg)
	for k in SIZES:
		if SIZES[k] == d:
			return COLORS[k]
	return Color.GRAY


func _ready() -> void:
	var d := dims_for(weight_kg)
	placeholder_shape = Shape.CYLINDER
	placeholder_size = Vector3(d[0], d[1], 0)
	placeholder_color = color_for(weight_kg)
	super._ready()
	angular_damp = 0.05   # keep rolling for a long, comedic time
	linear_damp = 0.02
	physics_material_override.friction = 0.8
	physics_material_override.rough = false
