extends Node2D
class_name FlowRibbon

# --- Visual look & motion ---------------------------------------------------
@export var tile_px: int = 1
@export var half_width: float = 150.0
@export var amplitude: float = 600.0
@export var scale_x: float = 0.030
@export var speed_px_per_sec: float = 200.0
@export var sample_step: float = 1.0
@export var offscreen_margin: float = 900.0

# --- Noise detail -----------------------------------------------------------
@export var octaves: int = 4
@export var gain: float = 0.55
@export var lacunarity: float = 2.30

var _noise: FastNoiseLite
var _offset: float = 0.0

func _ready() -> void:
	z_index = -10
	add_to_group("ribbon")
	_noise = FastNoiseLite.new()
	_noise.seed = randi()
	_noise.fractal_octaves = octaves
	_noise.fractal_gain = gain
	_noise.fractal_lacunarity = lacunarity
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH

func _process(delta: float) -> void:
	_offset += speed_px_per_sec * delta
	queue_redraw()

func _draw() -> void:
	var vrect := get_viewport_rect()
	var w: float = float(vrect.size.x)
	var left_x: float = -offscreen_margin
	var right_x: float = w + offscreen_margin

	var x: float = left_x
	while x <= right_x:
		var cy: float = center_y_for_x(x) # LOCAL x for drawing
		var topy: float = floor((cy - half_width) / float(tile_px)) * float(tile_px)
		var boty: float = ceil((cy + half_width) / float(tile_px)) * float(tile_px)

		# Body column
		var col := Rect2(Vector2(x, topy), Vector2(sample_step, boty - topy))
		draw_rect(col, Color(0.20, 0.22, 0.35, 0.85), true)
		# Borders (1 tile thick)
		draw_rect(Rect2(Vector2(x, topy), Vector2(sample_step, float(tile_px))), Color(0.12, 0.14, 0.22, 0.95), true)
		draw_rect(Rect2(Vector2(x, boty - float(tile_px)), Vector2(sample_step, float(tile_px))), Color(0.12, 0.14, 0.22, 0.95), true)

		x += sample_step

# -----------------------
# LOCAL helpers (drawing space)
# -----------------------
func center_y_for_x(x_local: float) -> float:
	var h: float = float(get_viewport_rect().size.y)
	var n: float = _noise.get_noise_1d((x_local + _offset) * scale_x)
	return round(((h * 0.5) + (amplitude * n)) / float(tile_px)) * float(tile_px)

func tangent_at_x(x_local: float) -> Vector2:
	var step: float = float(tile_px)
	var cy1: float = center_y_for_x(x_local)
	var cy2: float = center_y_for_x(x_local + step)
	var sy: float = 0.0
	if cy2 > cy1: sy = 1.0
	elif cy2 < cy1: sy = -1.0
	return Vector2(1.0, sy).normalized()

# -----------------------
# GLOBAL helpers (world space) — used by Main.gd
# -----------------------
# Returns (top_y, bottom_y) in WORLD coords for a given WORLD X,
# snapped to the same grid the ribbon is drawn on.
func edges_y_for_x_global(x_global: float) -> Vector2:
	var x_local: float = to_local(Vector2(x_global, 0.0)).x

	# Snap to draw grid just like _draw()
	var step_f: float = maxf(float(sample_step), 1.0)
	var xq: float = floor(x_local / step_f) * step_f

	var cy_local: float = center_y_for_x(xq)
	var top_local: float = floor((cy_local - half_width) / float(tile_px)) * float(tile_px)
	var bot_local: float = ceil((cy_local + half_width) / float(tile_px)) * float(tile_px)

	var top_world_y: float = to_global(Vector2(xq, top_local)).y
	var bot_world_y: float = to_global(Vector2(xq, bot_local)).y

	var top_y: float = minf(top_world_y, bot_world_y)
	var bottom_y: float = maxf(top_world_y, bot_world_y)
	return Vector2(top_y, bottom_y)

func center_y_for_x_global(x_global: float) -> float:
	var e: Vector2 = edges_y_for_x_global(x_global)
	return (e.x + e.y) * 0.5

func tangent_at_x_global(x_global: float) -> Vector2:
	var step: float = float(tile_px)
	var y1: float = center_y_for_x_global(x_global)
	var y2: float = center_y_for_x_global(x_global + step)
	var sy: float = 0.0
	if y2 > y1: sy = 1.0
	elif y2 < y1: sy = -1.0
	return Vector2(1.0, sy).normalized()

# -----------------------
# Back‑compat no‑ops (safe if Main ever calls them)
# -----------------------
func update_flow_collider_for_x_world(_x_world: float) -> void:
	pass

func get_flow_area() -> Area2D:
	return null
