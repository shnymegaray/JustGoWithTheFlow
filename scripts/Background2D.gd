extends Sprite2D
class_name Background2D

@export var texture_path: String = "res://assets/CombinedBackground.png"
@export var keep_aspect_covered: bool = true
@export_range(0.0, 1.0, 0.01) var lighten_amount: float = 0.45

func _ready() -> void:
	if texture == null:
		var tex := load(texture_path)
		if tex is Texture2D:
			texture = tex
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = -100
	centered = false
	_fit_to_view()
	get_viewport().size_changed.connect(_fit_to_view)

func _fit_to_view() -> void:
	if texture == null:
		return
	var vp := Vector2(float(get_viewport_rect().size.x), float(get_viewport_rect().size.y))
	var ts := texture.get_size()
	if ts.x <= 0 or ts.y <= 0:
		return
	var sx: float = vp.x / ts.x
	var sy: float = vp.y / ts.y
	var s: float = maxf(sx, sy) if keep_aspect_covered else minf(sx, sy)
	scale = Vector2(s, s)
	position = Vector2.ZERO

func _process(_delta: float) -> void:
	var cc := get_node_or_null("/root/ColorCycle")
	if cc != null:
		modulate = (cc.call("get_lightened", lighten_amount) as Color)
