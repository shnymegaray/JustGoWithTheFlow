extends CharacterBody2D
class_name Player

@export var base_speed: float = 140.0
@export var steering_strength: float = 6.0
@export var max_speed: float = 420.0
@export var max_spin_rps: float = 1.2
@export var control_enabled: bool = true

# Bounds (manual; defaults to screen edges)
@export var use_custom_bounds: bool = false
@export var min_y_px: float = 0.0
@export var max_y_px: float = 720.0
@export var respect_sprite_size: bool = true

@onready var sprite: Sprite2D = $Sprite2D

func _ready() -> void:
	# 32x32 crisp dot without assets.
	_ensure_circle_texture(sprite, 32, Color.WHITE, 3)
	# Nearest-neighbor so it stays pixelated even if scaled.
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rotation = 0.0

func set_control_enabled(v: bool) -> void:
	control_enabled = v
	if not control_enabled:
		velocity = Vector2.ZERO

func _physics_process(delta: float) -> void:
	if control_enabled:
		var accel: float = base_speed * steering_strength
		if Input.is_action_pressed("ui_up"):
			velocity.y -= accel * delta
		elif Input.is_action_pressed("ui_down"):
			velocity.y += accel * delta
		else:
			velocity.y = move_toward(velocity.y, 0.0, accel * 0.6 * delta)
		velocity.y = clamp(velocity.y, -max_speed, max_speed)
	else:
		velocity = Vector2.ZERO

	move_and_slide()

	# Clamp to bounds.
	var half_h: float = 0.0
	if respect_sprite_size and sprite.texture:
		var size := sprite.texture.get_size() * sprite.scale
		half_h = abs(size.y) * 0.5

	var min_y: float = 0.0
	var max_y: float = float(get_viewport_rect().size.y)
	if use_custom_bounds:
		min_y = min_y_px
		max_y = max_y_px
	position.y = clamp(position.y, min_y + half_h, max_y - half_h)

	# Spin based on vertical velocity.
	var spin_rate: float = max_spin_rps * TAU * (velocity.y / max_speed)
	sprite.rotation += spin_rate * delta

	# Snap to whole pixels (prevents shimmer)
	position = position.round()

# --- Helpers ---------------------------------------------------------------

static func _ensure_circle_texture(s: Sprite2D, size_px: int, color: Color, edge_smooth_px: int) -> void:
	if s.texture != null:
		return
	var w := max(8, size_px)
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	img.lock()
	var c := Vector2(w * 0.5, w * 0.5)
	var r := float(w) * 0.5
	for y in range(w):
		for x in range(w):
			var d := (Vector2(x, y) - c).length()
			if d <= r:
				var alpha: float = 1.0
				var border := r - d
				if border < float(edge_smooth_px):
					alpha = clamp(border / float(edge_smooth_px), 0.0, 1.0)
				img.set_pixel(x, y, Color(color.r, color.g, color.b, alpha))
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	img.unlock()
	var tex := ImageTexture.create_from_image(img)
	s.texture = tex
