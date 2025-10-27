# res://scripts/PickupStyle.gd
extends Node
class_name PickupStyle

## === Tuning ===============================================================
@export var seconds_per_step: float = 0.   # lower = faster cycling
@export var size_multiplier: float = 1.10   # 1.10 = +10% once; set 1.0 to disable

# Black → yellow → black palette (smoothly interpolated)
@export var palette: Array[Color] = [
	Color(0.00, 0.00, 0.00),   # black
	Color(0.20, 0.20, 0.00),
	Color(0.40, 0.40, 0.00),
	Color(0.60, 0.60, 0.00),
	Color(0.80, 0.80, 0.00),
	Color(1.00, 1.00, 0.00),   # yellow
	Color(0.80, 0.80, 0.00),
	Color(0.60, 0.60, 0.00),
	Color(0.40, 0.40, 0.00),
	Color(0.20, 0.20, 0.00)    # back toward black
]

var _elapsed: float = 0.0

func _process(delta: float) -> void:
	_elapsed += delta
	var col := _get_color()

	# Tint & (optionally) size‑bump all nodes in the "pickups" group.
	for n in get_tree().get_nodes_in_group("pickups"):
		var a := n as Node
		if a == null: continue

		var s := _find_sprite(a)
		if s != null:
			# Apply the black→yellow cycle
			s.modulate = col

			# One‑time size bump (if enabled)
			if size_multiplier != 1.0 and not a.has_meta("pickup_size_bumped"):
				s.scale *= Vector2(size_multiplier, size_multiplier)
				a.set_meta("pickup_size_bumped", true)

# --- Helpers ---------------------------------------------------------------

func _get_color() -> Color:
	var n := palette.size()
	if n <= 0:
		return Color.WHITE
	if n == 1:
		return palette[0]

	# Map time to palette index (with fraction) and lerp to next color.
	var t := _elapsed / maxf(seconds_per_step, 0.0001)
	var idx := int(floor(t)) % n
	var next := (idx + 1) % n
	var f: float = t - floor(t)  # 0..1
	return palette[idx].lerp(palette[next], f)

static func _find_sprite(owner: Node) -> Sprite2D:
	# Try direct child named "Sprite2D" first (your scenes already use this name).
	var s := owner.get_node_or_null("Sprite2D") as Sprite2D
	if s != null:
		return s
	# Otherwise, find the first Sprite2D in the subtree.
	for c in owner.get_children():
		if c is Sprite2D:
			return c
	return null
