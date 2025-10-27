extends Control

@onready var bg: TextureRect       = $BG
@onready var scrim: ColorRect      = $Scrim
@onready var card: PanelContainer  = $Center/Card
@onready var vbox: VBoxContainer   = $Center/Card/VBox
@onready var title: Label          = $Center/Card/VBox/Title
@onready var grid: GridContainer   = $Center/Card/VBox/ButtonsGrid
@onready var btn_1m: Button        = $Center/Card/VBox/ButtonsGrid/Btn1m
@onready var btn_2m: Button        = $Center/Card/VBox/ButtonsGrid/Btn2m
@onready var btn_5m: Button        = $Center/Card/VBox/ButtonsGrid/Btn5m
@onready var btn_free: Button      = $Center/Card/VBox/ButtonsGrid/BtnFree  # repurposed to 10m

func _ready() -> void:
	# Repurpose the "Unlimited" button to 10 minutes
	btn_free.text = "10 minutes"

	# Wire buttons to pass a REQUIRED number of seconds + label
	btn_1m.pressed.connect(_on_select_secs.bind(60,  "1m"))
	btn_2m.pressed.connect(_on_select_secs.bind(120, "2m"))
	btn_5m.pressed.connect(_on_select_secs.bind(300, "5m"))
	btn_free.pressed.connect(_on_select_secs.bind(600, "10m"))

	_remove_card_background()
	if is_instance_valid(scrim):
		scrim.visible = false

	_style_title()
	_style_buttons()
	_layout()
	resized.connect(_layout)

	var AD := get_node_or_null("/root/AudioDirector") as audioDirector
	if AD != null:
		AD.stop_all()             # ensure silence on Home

func _process(_dt: float) -> void:
	var cc := get_node_or_null("/root/ColorCycle")
	if cc != null:
		var col: Color = (cc.call("get_lightened", 0.55) as Color).darkened(0.05)
		_set_button_font_colors(col)

	if cc != null:
		title.modulate = (cc.call("get_lightened", 0.60) as Color).darkened(0.20)
	else:
		title.modulate = Color(0.85, 1.0, 0.95)

# ---------------------------------------------------------------------------
# Selection: ding + set REQUIRED seconds on the SceneTree and go to Main
func _on_select_secs(secs: int, label: String) -> void:
	# Play a short UI ding via the AudioDirector autoload (lowercase class)
	var AD := get_node_or_null("/root/AudioDirector") as audioDirector
	if AD != null:
		AD.ui_click()

	get_tree().set_meta("start_seconds", secs)   # REQUIRED by Main.gd
	get_tree().set_meta("mode_label", label)     # pretty label for HUD
	get_tree().change_scene_to_file("res://scenes/Main.tscn")

# ---------------------------------------------------------------------------
# Styling

func _remove_card_background() -> void:
	var empty := StyleBoxEmpty.new()
	card.add_theme_stylebox_override("panel", empty)

func _style_title() -> void:
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
	title.autowrap_mode        = TextServer.AUTOWRAP_OFF
	title.clip_text            = false
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.add_theme_constant_override("outline_size", 8)

func _style_buttons() -> void:
	grid.columns = 2
	var buttons: Array[Button] = [btn_1m, btn_2m, btn_5m, btn_free]
	for b in buttons:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(360, 104)

		var normal  := _make_button_style(Color(0, 0, 0, 0.58), 3, 12, Color.BLACK)
		var hover   := _make_button_style(Color(0, 0, 0, 0.66), 3, 12, Color.BLACK)
		var pressed := _make_button_style(Color(0, 0, 0, 0.74), 3, 12, Color.BLACK)
		var focus   := _make_button_style(Color(0, 0, 0, 0.66), 3, 12, Color.BLACK)
		var disabled:= _make_button_style(Color(0, 0, 0, 0.38), 3, 12, Color.BLACK)

		b.add_theme_stylebox_override("normal",   normal)
		b.add_theme_stylebox_override("hover",    hover)
		b.add_theme_stylebox_override("pressed",  pressed)
		b.add_theme_stylebox_override("focus",    focus)
		b.add_theme_stylebox_override("disabled", disabled)

		b.add_theme_color_override("font_outline_color", Color.BLACK)
		b.add_theme_constant_override("outline_size", 6)

func _set_button_font_colors(col: Color) -> void:
	var hover  := col.lightened(0.10)
	var press  := col.darkened(0.10)
	var focus  := col
	var dis    := col.darkened(0.45)
	var buttons: Array[Button] = [btn_1m, btn_2m, btn_5m, btn_free]
	for b in buttons:
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_hover_color", hover)
		b.add_theme_color_override("font_pressed_color", press)
		b.add_theme_color_override("font_focus_color", focus)
		b.add_theme_color_override("disabled_font_color", dis)

func _make_button_style(bg: Color, border_w: int, corner_r: int, border_col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.corner_radius_top_left = corner_r
	sb.corner_radius_top_right = corner_r
	sb.corner_radius_bottom_left = corner_r
	sb.corner_radius_bottom_right = corner_r
	return sb

# ---------------------------------------------------------------------------
# Layout

func _layout() -> void:
	var vrect := get_viewport_rect()
	var vw: float = float(vrect.size.x)
	var vh: float = float(vrect.size.y)

	var card_w: float = clampf(vw * 0.70, 720.0, 1100.0)
	var card_h: float = clampf(vh * 0.52, 360.0, 620.0)
	card.custom_minimum_size = Vector2(card_w, card_h)

	var fs_title: int = int(clampf(vw * 0.09, 58.0, 130.0))
	title.add_theme_font_size_override("font_size", fs_title)

	var fs_btn: int = int(clampf(vw * 0.042, 34.0, 84.0))
	_set_button_font_size(fs_btn)

	grid.columns = 2

func _set_button_font_size(size_px: int) -> void:
	var buttons: Array[Button] = [btn_1m, btn_2m, btn_5m, btn_free]
	for b in buttons:
		b.add_theme_font_size_override("font_size", size_px)
