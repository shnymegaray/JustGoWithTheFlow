extends Node
# Do NOT use `class_name` here since this script is autoloaded as "ColorCycle".

# Seconds to blend between palette colors
@export var seconds_per_step: float = 6.666666666

# Cycle: green → light green → light blue → blue → dark blue → purple → blue → green
@export var palette: Array[Color] = [
	Color(0.0, 0.857, 0.622, 1.0),        # green
	Color(0.0, 0.908, 0.788, 1.0),  # light green
	Color(0.492, 0.73, 0.804, 1.0),  # light blue
	Color(0.352, 0.553, 1.0, 1.0),        # blue
	Color(0.078, 0.316, 1.0, 1.0),      # dark blue
	Color(0.582, 0.315, 1.0, 1.0),        # purple
	Color(0.603, 0.545, 1.0, 1.0),        # blue again
	Color(0.348, 0.536, 0.995, 1.0),        # back to green
	Color(0.039, 0.747, 0.789, 1.0),        # back to green
]

var _elapsed: float = 0.0

func _process(delta: float) -> void:
	_elapsed += delta

func get_color() -> Color:
	var n: int = palette.size()
	if n <= 0:
		return Color.WHITE
	if n == 1:
		return palette[0]

	var t: float = _elapsed / maxf(seconds_per_step, 0.0001)
	var idx: int = int(floor(t)) % n
	var next: int = (idx + 1) % n
	var f: float = t - floor(t)  # 0..1 fraction between idx → next
	return palette[idx].lerp(palette[next], f)

# Convenience helpers (typed)
func get_lightened(amount: float) -> Color:
	return get_color().lightened(clampf(amount, 0.0, 1.0))

func get_darkened(amount: float) -> Color:
	return get_color().darkened(clampf(amount, 0.0, 1.0))
