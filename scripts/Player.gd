extends CharacterBody2D
class_name player

@export var base_speed: float = 240.0
@export var steering_strength: float = 4.0   # kept for compat
@export var max_speed: float = 420.0         # kept for compat
@export var max_spin_rps: float = 1.8
@export var control_enabled: bool = true

@export var use_custom_bounds: bool = true
@export var min_y_px: float = -142.0
@export var max_y_px: float = 504.0
@export var respect_sprite_size: bool = true

@export var texture_path: String = "res://assets/Ball.png"
@export var target_px: int = 64

# --- movement smoothing ---
@export var accel_time_s: float = 0.350  # seconds to reach/stop from full speed

# --- damage flash (red) ---
@export var damage_flash_duration_s: float = 0.20
@export var damage_flash_color: Color = Color(1.0, 0.15, 0.15, 1.0)
@export var damage_flash_strength: float = 0.85  # 0..1

# --- pickup flash (yellow) ---
@export var pickup_flash_duration_s: float = 0.50
@export var pickup_flash_color: Color = Color(1.0, 0.95, 0.2, 1.0)
@export var pickup_flash_strength: float = 0.85  # 0..1

var _damage_flash_t: float = 0.0
var _pickup_flash_t: float = 0.0

@onready var sprite: Sprite2D = $Sprite2D

func _ready() -> void:
	_apply_texture()
	rotation = 0.0

func set_control_enabled(v: bool) -> void:
	control_enabled = v
	if not control_enabled:
		velocity = Vector2.ZERO

func _physics_process(delta: float) -> void:
	# --- Smoothed vertical control ---
	var target_vel_y: float = 0.0
	if control_enabled:
		var up: bool = Input.is_action_pressed("ui_up")
		var down: bool = Input.is_action_pressed("ui_down")
		if up and not down:
			target_vel_y = -base_speed
		elif down and not up:
			target_vel_y =  base_speed
	# acceleration so 0 -> base_speed happens in ~accel_time_s
	var a: float = base_speed / maxf(accel_time_s, 0.001)
	velocity.y = move_toward(velocity.y, target_vel_y, a * delta)

	move_and_slide()

	# Clamp vertically
	var half_h := 0.0
	if respect_sprite_size and sprite.texture:
		var size: Vector2 = sprite.texture.get_size() * sprite.scale
		half_h = abs(size.y) * 0.5

	var min_y := 0.0
	var max_y := float(get_viewport_rect().size.y)
	if use_custom_bounds:
		min_y = min_y_px
		max_y = max_y_px
	position.y = clampf(position.y, min_y + half_h, max_y - half_h)

	# Subtle spin based on smoothed vertical speed
	var denom: float = maxf(base_speed, 0.001)
	var spin_rate: float = max_spin_rps * TAU * (velocity.y / denom)
	sprite.rotation += spin_rate * delta

	# Pixel snap
	position = position.round()

	# --- Color cycle + flashes (damage red + pickup yellow) ---
	# timers
	if _damage_flash_t > 0.0:
		_damage_flash_t = maxf(0.0, _damage_flash_t - delta)
	if _pickup_flash_t > 0.0:
		_pickup_flash_t = maxf(0.0, _pickup_flash_t - delta)

	# base color from ColorCycle
	var base_col: Color = Color.WHITE
	var cc := get_node_or_null("/root/ColorCycle")
	if cc != null:
		base_col = (cc.call("get_color") as Color)

	# quadratic fade for both flashes (same as before)
	var kd: float = 0.0
	if damage_flash_duration_s > 0.0:
		kd = _damage_flash_t / damage_flash_duration_s
		kd = kd * kd
	kd = clampf(kd * damage_flash_strength, 0.0, 1.0)

	var kp: float = 0.0
	if pickup_flash_duration_s > 0.0:
		kp = _pickup_flash_t / pickup_flash_duration_s
		kp = kp * kp
	kp = clampf(kp * pickup_flash_strength, 0.0, 1.0)

	# apply both flashes; order does not matter much—both are short overlays
	var col := base_col
	if kd > 0.0:
		col = col.lerp(damage_flash_color, kd)
	if kp > 0.0:
		col = col.lerp(pickup_flash_color, kp)
	sprite.modulate = col

# Called when score decreases (e.g., rock hit)
func pulse_damage() -> void:
	_damage_flash_t = damage_flash_duration_s

# Called when a pickup is collected
func pulse_pickup() -> void:
	_pickup_flash_t = pickup_flash_duration_s

# --- Art helpers ------------------------------------------------------------
func _apply_texture() -> void:
	var tex := load(texture_path)
	if tex is Texture2D:
		sprite.texture = tex
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_scale_to_px(sprite, target_px)
	else:
		_make_circle_texture(sprite, 32, Color.WHITE, 3)

static func _scale_to_px(s: Sprite2D, px: int) -> void:
	if s.texture == null: return
	var size: Vector2i = s.texture.get_size()
	if size.x <= 0 or size.y <= 0: return
	var largest: int = maxi(size.x, size.y)
	var m: float = float(px) / float(largest)
	s.scale = Vector2(m, m)

static func _make_circle_texture(s: Sprite2D, size_px: int, color: Color, edge_smooth_px: int) -> void:
	var w: int = maxi(8, size_px)
	var img := Image.create(w, w, false, Image.FORMAT_RGBA8)
	img.lock()
	var c := Vector2(w * 0.5, w * 0.5)
	var r := float(w) * 0.5
	for y in range(w):
		for x in range(w):
			var d := (Vector2(x, y) - c).length()
			if d <= r:
				var a := 1.0
				var b := r - d
				if b < float(edge_smooth_px):
					a = clampf(b / float(edge_smooth_px), 0.0, 1.0)
				img.set_pixel(x, y, Color(color.r, color.g, color.b, a))
			else:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
	img.unlock()
	s.texture = ImageTexture.create_from_image(img)
