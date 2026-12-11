extends RefCounted
## Glass colours, indexed by the glass codes in core/defs.gd.

const Defs = preload("res://src/core/defs.gd")

## Linear-light tints. The glass glows, so these are saturated but never pure:
## a pure channel clips under the tonemapper and loses its hue.
const GLASS: Array[Color] = [
	Color(0.0, 0.0, 0.0),          # 0 none
	Color(0.86, 0.035, 0.05),      # 1 ruby
	Color(0.05, 0.20, 0.92),       # 2 sapphire
	Color(0.02, 0.62, 0.24),       # 3 emerald
	Color(1.00, 0.50, 0.03),       # 4 amber
	Color(0.80, 0.88, 0.96),       # 5 clear
	Color(0.085, 0.10, 0.125),     # 6 cullet
]

const SEAT_NAMES: Array[String] = ["Ruby", "Sapphire", "Emerald", "Amber"]


static func seat_color(seat: int) -> Color:
	return GLASS[Defs.SEAT_COLORS[seat]]


static func glass_vector3() -> PackedVector3Array:
	var out := PackedVector3Array()
	for c in GLASS:
		out.append(Vector3(c.r, c.g, c.b))
	return out
