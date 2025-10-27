extends Area2D
class_name threeX

enum Mode { ADD, MULTIPLY }

## Choose how this pickup changes score:
##  - ADD:       score += amount      (use 10 / 20 / 50)
##  - MULTIPLY:  score = round(score * amount)  (use 2 or 3)
@export var mode: Mode = Mode.MULTIPLY

## The value used by the selected mode (see above).
@export var amount: int = 3

func _ready() -> void:
	# Ensure color cycling sees this node.
	if not is_in_group("pickups"):
		add_to_group("pickups")


# --- Optional helper you can call from Main.gd (or anywhere) ----------------
# Example usage in your Main:
#     score = p.apply_to(score)
#     p.queue_free()
func apply_to(current_score: int) -> int:
	match mode:
		Mode.ADD:
			return current_score + amount
		Mode.MULTIPLY:
			return int(round(current_score * float(amount)))
	return current_score
