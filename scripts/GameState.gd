extends Node
class_name GameState

# Mode keys -> seconds
const MODES := {
	"1m": 60,
	"2m": 120,
	"5m": 300,
	"10m": 600,   # "Unlimited" replaced with a 10-minute mode
}

var mode_key: String = "1m"

func set_mode(key: String) -> void:
	if not MODES.has(key):
		push_warning("Unknown mode: %s (fallback to 1m)" % key)
		key = "1m"
	mode_key = key

func seconds_for_mode() -> int:
	return MODES.get(mode_key, 60)
