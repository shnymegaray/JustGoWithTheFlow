extends Area2D
class_name Obstacle

@export var penalty: int = 10
@export var speed_mult: float = 1.0
@export var spin_rps: float = 0.0
@export var bob_amp_px: float = 0.0
@export var bob_freq_hz: float = 1.0

# Scene-respecting options
@export var auto_scale_to_px: bool = false  # leave false; your scenes are hand-tuned
@export var target_side_px: int = 64
@export var collider_type_is_rect: bool = false
@export var collider_radius_px: float = 18.0
@export var collider_rect_size_px: Vector2 = Vector2(36, 36)
@export var collider_offset_px: Vector2 = Vector2.ZERO
@export var texture_path: String = ""  # only used if Sprite2D has no texture

@onready var sprite: Sprite2D = $Sprite2D
@onready var col: CollisionShape2D = $CollisionShape2D

func _ready() -> void:
	add_to_group("obstacles")
	monitoring = true
	monitorable = true
	_ensure_nodes()

func _ensure_nodes() -> void:
	# Sprite
	if sprite == null:
		sprite = Sprite2D.new()
		sprite.name = "Sprite2D"
		add_child(sprite)
	if sprite.texture == null and texture_path != "":
		var tex := load(texture_path)
		if tex is Texture2D:
			sprite.texture = tex
			sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if auto_scale_to_px and sprite.texture != null:
		_scale_to_px(sprite, target_side_px)

	# Collider (only create if missing)
	if col == null:
		col = CollisionShape2D.new()
		col.name = "CollisionShape2D"
		add_child(col)
	if col.shape == null:
		if collider_type_is_rect:
			var r := RectangleShape2D.new()
			r.size = collider_rect_size_px
			col.shape = r
		else:
			var c := CircleShape2D.new()
			c.radius = collider_radius_px
			col.shape = c
	col.position = collider_offset_px

static func _scale_to_px(s: Sprite2D, px: int) -> void:
	if s.texture == null: return
	var size: Vector2i = s.texture.get_size()
	if size.x <= 0 or size.y <= 0: return
	var m: float = float(px) / float(maxi(size.x, size.y))
	s.scale = Vector2(m, m)
