extends Area2D
class_name Obstacle3

## How many points are removed when the player hits this obstacle.
@export var penalty: int = 50

## If your game clamps score at 0, leave this true.
@export var clamp_score_to_zero: bool = true

func _ready() -> void:
	# Ensure Main.gd can find obstacles via group lookup or type cast.
	if not is_in_group("obstacles"):
		add_to_group("obstacles")


# --- Optional helper you can call from Main.gd (or anywhere) ----------------
# Example usage in your Main:
#     score = o.apply_to(score)
#     o.queue_free()
func apply_to(current_score: int) -> int:
	var new_score := current_score - penalty
	return max(0, new_score) if clamp_score_to_zero else new_score
