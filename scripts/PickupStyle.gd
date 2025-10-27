extends Node
# NOTE: Do NOT add `class_name` here. Leaving it out avoids the
# "Class 'X' hides an autoload singleton" error when used as an Autoload.

## === Tuning ================================================================
@export var seconds_per_step: float = 0.8   # lower = faster cycling
@export var size_multiplier:   float = 1.10 # 1.10 = +10% once; set 1.0 to disable
@export var enabled: bool = true            # quick on/off switch

## Black -> yellow -> black palette (smoothly interpolated)
@export var palette: Array[Color] = [
	Color(0.00, 0.00, 0.00),  # black
	Color(0.20, 0.20, 0.00),
	Color(0.40, 0.40, 0.00),
	Color(0.60, 0.60, 0.00),
	Color(0.80, 0.80, 0.00),  # yellow
	Color(1.00, 1.00, 0.00),
	Color(0.80, 0.80, 0.00),
	Color(0.40, 0.40, 0.00),
	Color(0.20, 0.20, 0.00),
	Color(0.00, 0.00, 0.00)   # back toward black
]

var _elapsed: float = 0.0

func _ready() -> void:
	# Make sure our tint runs AFTER regular node scripts so our color wins
	# even if Pickup.gd also changes modulate in _process().
	process_priority = 10000
	set_process(true)

func _process(delta: float) -> void:
	if not enabled:
		return

	_elapsed += delta
	var tint: Color = _get_color()

	# Tint and (optionally) size-bump every instance in the "pickups" group.
	for n in get_tree().get_nodes_in_group("pickups"):
		var a := n as Node
		if a == null:
			continue

		var s := _find_sprite(a)
		if s == null:
			continue

		# Color (overrides earlier modulate this frame).
		s.modulate = tint

		# One-time size bump (store a flag on the instance so we don't repeat).
		if size_multiplier != 1.0 and not a.has_meta("pickup_size_bumped"):
			s.scale *= Vector2(size_multiplier, size_multiplier)
			a.set_meta("pickup_size_bumped", true)

# --- Helpers ---------------------------------------------------------------

func _get_color() -> Color:
	var n := palette.size()
	if n <= 0: return Color.WHITE
	if n == 1: return palette[0]

	var t: float = _elapsed / maxf(seconds_per_step, 0.0001)
	var idx: int = int(floor(t)) % n
	var next: int = (idx + 1) % n
	var f: float = t - floor(t)   # 0..1 fraction between idx -> next

	return palette[idx].lerp(palette[next], f)

func _find_sprite(root: Node) -> Sprite2D:
	if root is Sprite2D:
		return root as Sprite2D
	for c in root.get_children():
		if c is Sprite2D:
			return c as Sprite2D
	return null
