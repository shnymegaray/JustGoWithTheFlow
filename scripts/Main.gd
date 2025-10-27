extends Node2D

# ------------------- Tuning -------------------
@export var spawn_interval: float = 0.5
@export var spawn_interval_multiplier: float = 1.0
@export var pickup_chance: float = 0.40

@export var obstacle_speed: float = 150.0
@export var speed_global_mult: float = 2.67      # world speed scalar
@export var spin_global_mult: float = 0.2        # calm spin

@export var spawn_offset_x: float = 700.0        # how far to the RIGHT of the player to spawn
@export var spawn_y_min_px: float = -300.0
@export var spawn_y_max_px: float =  300.0

# Optional magnet (OFF so spawns are independent of player)
@export var enable_pickup_magnet: bool = false
@export var magnet_radius_px: float = 36.0
@export var magnet_pull_pxps: float = 240.0

# Flow exit penalty (top/bottom rule)
@export var flow_penalty_interval_s: float = 0.2
@export var flow_penalty_amount: int = 1
@export var flow_tolerance_px: float = 2.0       # small leeway to avoid edge flicker
var _flow_accum: float = 0.0

# End screen options (background + UI)
@export var end_screen_texture: Texture2D
@export var end_screen_texture_path: String = "res://assets/ScoreBackground.png"

# === MOBILE BUTTONS (edit in Inspector) ====================================
@export var mobile_buttons_enabled: bool = true
@export var mobile_btn_size_px: float = 148.0        # square size for each button
@export var mobile_btn_spacing_px: float = 16.0      # space between up & down squares
@export var mobile_btn_margin_right_px: float = 32.0 # distance from right edge
@export var mobile_btn_margin_bottom_px: float = 32.0# distance from bottom edge (to bottom button)
@export var mobile_btn_opacity: float = 0.70         # 0..1 background opacity
@export var mobile_arrow_font_ratio: float = 0.65    # fontsize = ratio * button size
@export var mobile_arrow_outline_px: int = 6         # black outline thickness for arrow glyphs

# ------------------- Nodes -------------------
@onready var player: Node2D     = $Player
@onready var hitbox: Area2D     = $Player/Hitbox
@onready var hud: CanvasLayer   = $HUD
@onready var score_label: Label = $HUD/ScoreLabel
@onready var timer_label: Label = $HUD/TimerLabel
@onready var mode_label: Label  = $HUD/ModeLabel
@onready var status_label: Label= $HUD/StatusLabel
@onready var GSNode: GameState  = get_node_or_null("/root/GameState") as GameState
var ribbon: FlowRibbon

# ------------------- State -------------------
var running: bool = true
var score: int = 0
var time_left: float = 60.0
var _spawn_accum: float = 0.0
var _rng := RandomNumberGenerator.new()
var _time: float = 0.0

# End screen overlay
var _score_layer: CanvasLayer = null

# Mobile buttons
var _btn_up: Button = null
var _btn_down: Button = null
var _mobile_root: Control = null

# ------------------- Scenes -------------------
const SC_ADD10 : PackedScene = preload("res://+10.tscn")
const SC_ADD20 : PackedScene = preload("res://+20.tscn")
const SC_ADD50 : PackedScene = preload("res://+50.tscn")
const SC_X2    : PackedScene = preload("res://2x.tscn")
const SC_X3    : PackedScene = preload("res://3x.tscn")
const SC_OBS10 : PackedScene = preload("res://obstacle1.tscn")
const SC_OBS25 : PackedScene = preload("res://obstacle2.tscn")
const SC_OBS50 : PackedScene = preload("res://obstacle3.tscn")

const PICKUP_SCENES := [SC_ADD10, SC_ADD20, SC_ADD50, SC_X2, SC_X3]
const OBSTACLE_SCENES := [SC_OBS10, SC_OBS25, SC_OBS50]

# ------------------- Ribbon helpers ----------------------------------------
func _ribbon_center_y_world_at_x(x_world: float) -> float:
	if ribbon == null:
		return player.global_position.y
	var x_local := ribbon.to_local(Vector2(x_world, 0.0)).x
	var cy_local := ribbon.center_y_for_x(x_local)
	return ribbon.to_global(Vector2(0.0, cy_local)).y

func _ribbon_edges_y_world_at_x(x_world: float) -> Vector2:
	var cy := _ribbon_center_y_world_at_x(x_world)
	return Vector2(cy - ribbon.half_width, cy + ribbon.half_width) # (top, bottom)

# ------------------- Lifecycle ---------------------------------------------
func _ready() -> void:
	randomize()
	_rng.randomize()
	ribbon = (get_tree().get_first_node_in_group("ribbon") as FlowRibbon)

	# Read the mode from the autoloaded instance
	if GSNode != null:
		time_left = float(GSNode.seconds_for_mode())
		mode_label.text = "Mode: %s" % String(GSNode.mode_key)

	timer_label.text = "%0.1fs" % time_left if time_left > 0.0 else "Free"
	_update_hud()

	# >>> STYLE the score & timer labels (150% bigger, slightly darker text, thin white outline)
	_style_score_and_timer()
	# <<<

	# Hide any old disclaimer text
	if is_instance_valid(status_label):
		status_label.visible = false
		status_label.text = ""

	# Inputs
	if not InputMap.has_action("restart"):
		InputMap.add_action("restart")
		var ev := InputEventKey.new()
		ev.physical_keycode = Key.KEY_R
		InputMap.action_add_event("restart", ev)
	if not InputMap.has_action("ui_cancel"):
		InputMap.add_action("ui_cancel")
		var ev2 := InputEventKey.new()
		ev2.physical_keycode = Key.KEY_ESCAPE
		InputMap.action_add_event("ui_cancel", ev2)

	# Build mobile buttons (under HUD) and react to size/orientation change
	_build_mobile_controls()
	if get_viewport():
		get_viewport().size_changed.connect(_layout_mobile_buttons)

func _physics_process(delta: float) -> void:
	_time += delta

	var cc := get_node_or_null("/root/ColorCycle")
	if cc != null:
		var hud_col: Color = cc.call("get_darkened", 0.60)
		score_label.modulate = hud_col
		timer_label.modulate = hud_col
		mode_label.modulate  = hud_col

	if Input.is_action_just_pressed("ui_cancel"):
		_go_home(); return
	if not running:
		if Input.is_action_just_pressed("restart"):
			_restart()
		return

	# Timer
	if time_left > 0.0:
		time_left = maxf(0.0, time_left - delta)
		timer_label.text = "%0.1fs" % time_left
		if time_left <= 0.0:
			_end_and_show_score()
			return

	# Spawns
	_spawn_accum += delta
	var effective_interval: float = spawn_interval * spawn_interval_multiplier
	if _spawn_accum >= effective_interval:
		_spawn_accum = 0.0
		_spawn_to_right_of_player()

	# Motion & collisions
	_update_entities(delta)
	_apply_flow_penalty(delta)
	_check_collisions()

# ------------------- Spawner (no ternary; clean if/else) -------------------
func _spawn_to_right_of_player() -> void:
	var scene: PackedScene
	if _rng.randf() < pickup_chance:
		scene = PICKUP_SCENES[_rng.randi_range(0, PICKUP_SCENES.size() - 1)]
	else:
		scene = OBSTACLE_SCENES[_rng.randi_range(0, OBSTACLE_SCENES.size() - 1)]

	var n := scene.instantiate() as Node2D
	if n == null:
		return

	# Same X offset, random Y in range
	var rand_y: float = _rng.randf_range(spawn_y_min_px, spawn_y_max_px)
	n.global_position = Vector2(player.global_position.x + spawn_offset_x, rand_y)

	# Groups
	if PICKUP_SCENES.has(scene):
		if not n.is_in_group("pickups"):
			n.add_to_group("pickups")
	else:
		if not n.is_in_group("obstacles"):
			n.add_to_group("obstacles")

	# Per‑scene motion profile
	_configure_motion_meta(n, scene)

	# Osc bookkeeping (triangle oscillator)
	n.set_meta("osc_t", -1.0)         # randomize first period start
	n.set_meta("osc_period", 1.0)     # set from bob_freq below
	n.set_meta("osc_sign", 1.0)       # ±1 random per cycle in update
	n.set_meta("prev_bob", 0.0)

	add_child(n)

# ------------------- Per-scene motion profiles -----------------------------
func _configure_motion_meta(n: Node2D, scene: PackedScene) -> void:
	# Defaults (pure left travel)
	n.set_meta("speed_mult", 1.0)
	n.set_meta("spin_rps",   0.0)
	n.set_meta("bob_amp_px", 0.0)
	n.set_meta("bob_freq_hz", 0.12)   # calm base
	n.set_meta("upright_sprite", false)
	n.set_meta("orbit", false)

	# +10/+20/+50: medium/fast + very slow, balanced up/down
	if scene == SC_ADD10 or scene == SC_ADD20 or scene == SC_ADD50:
		n.set_meta("speed_mult", 1.15)
		n.set_meta("bob_amp_px", 8.0)
		n.set_meta("bob_freq_hz", _rng.randf_range(0.06, 0.10))

	# x2/x3: orbit like −25, readable (no self‑spin)
	if scene == SC_X2 or scene == SC_X3:
		n.set_meta("speed_mult", 1.35)
		n.set_meta("upright_sprite", true)  # keep glyph readable
		n.set_meta("spin_rps", 0.0)         # do NOT spin on own axis
		n.set_meta("orbit", true)
		n.set_meta("orbit_radius_px", _rng.randf_range(48.0, 76.0))
		n.set_meta("orbit_ang_rps", _rng.randf_range(0.08, 0.12))
		n.set_meta("orbit_ang", _rng.randf() * TAU)
		n.set_meta("orbit_center", n.global_position)

	# obstacle2 (−25): orbit + self spin, smaller radius
	if scene == SC_OBS25:
		n.set_meta("speed_mult", 1.35)
		n.set_meta("spin_rps",   0.40)
		n.set_meta("orbit", true)
		n.set_meta("orbit_radius_px", _rng.randf_range(44.0, 64.0))
		n.set_meta("orbit_ang_rps", _rng.randf_range(0.08, 0.12))
		n.set_meta("orbit_ang", _rng.randf() * TAU)
		n.set_meta("orbit_center", n.global_position)

	# obstacle1 (−10): fast + very slow wobble
	if scene == SC_OBS10:
		n.set_meta("speed_mult", 1.35)
		n.set_meta("bob_amp_px", 6.0)
		n.set_meta("bob_freq_hz", 0.04)

	# obstacle3 (−50): slow drift
	if scene == SC_OBS50:
		n.set_meta("speed_mult", 0.75)

	# Cache oscillator period
	var f: float = maxf(0.001, float(n.get_meta("bob_freq_hz")))
	n.set_meta("osc_period", 1.0 / f)

# ------------------- Movement helpers --------------------------------------
func _tri(norm_t: float) -> float:
	var x: float = norm_t * 2.0
	if x > 1.0: x = 2.0 - x
	return x * 2.0 - 1.0

# ------------------- Movement / animation ----------------------------------
func _update_entities(delta: float) -> void:
	var base_speed: float = obstacle_speed * speed_global_mult
	var magnet_pull: float = magnet_pull_pxps * speed_global_mult

	var despawn_x: float = -200.0
	if ribbon != null:
		despawn_x = -ribbon.offscreen_margin

	# PICKUPS
	for node in get_tree().get_nodes_in_group("pickups"):
		var a := node as Area2D
		if a == null: continue

		if bool(a.get_meta("orbit", false)):
			var c: Vector2 = a.get_meta("orbit_center")
			var speed: float = base_speed * float(a.get_meta("speed_mult"))
			c.x -= speed * delta
			var ang: float = float(a.get_meta("orbit_ang"))
			var ang_rps: float = float(a.get_meta("orbit_ang_rps"))
			ang += ang_rps * spin_global_mult * TAU * delta
			var r: float = float(a.get_meta("orbit_radius_px"))
			a.position = (c + Vector2(cos(ang), sin(ang)) * r).round()
			a.set_meta("orbit_center", c)
			a.set_meta("orbit_ang", ang)
		else:
			var pos: Vector2 = a.position
			pos.y -= float(a.get_meta("prev_bob"))
			var speed := base_speed * float(a.get_meta("speed_mult"))
			pos.x -= speed * delta

			if enable_pickup_magnet:
				var d: float = pos.distance_to(player.global_position)
				if d <= magnet_radius_px:
					var dirv: Vector2 = (player.global_position - pos).normalized()
					pos += dirv * magnet_pull * delta

			var per: float = float(a.get_meta("osc_period"))
			var tacc: float = float(a.get_meta("osc_t"))
			if tacc < 0.0:
				tacc = _rng.randf() * per
				if _rng.randf() < 0.5:
					a.set_meta("osc_sign", -1.0)
				else:
					a.set_meta("osc_sign", 1.0)
			tacc += delta
			if tacc >= per:
				tacc = fmod(tacc, per)
				if _rng.randf() < 0.5:
					a.set_meta("osc_sign", -1.0)
				else:
					a.set_meta("osc_sign", 1.0)
			a.set_meta("osc_t", tacc)

			var amp: float = float(a.get_meta("bob_amp_px"))
			var tri: float = _tri(tacc / per)
			var bob: float = tri * amp * float(a.get_meta("osc_sign"))
			pos.y += bob
			a.set_meta("prev_bob", bob)

			a.position = pos.round()

		a.rotation += float(a.get_meta("spin_rps")) * spin_global_mult * TAU * delta
		if bool(a.get_meta("upright_sprite")):
			var spr := a.get_node_or_null("Sprite2D") as Sprite2D
			if spr != null:
				spr.rotation = -a.rotation

		if a.position.x < despawn_x:
			a.queue_free()

	# OBSTACLES
	for node in get_tree().get_nodes_in_group("obstacles"):
		var o := node as Area2D
		if o == null: continue

		if bool(o.get_meta("orbit", false)):
			var c2: Vector2 = o.get_meta("orbit_center")
			var speed2: float = base_speed * float(o.get_meta("speed_mult"))
			c2.x -= speed2 * delta
			var ang2: float = float(o.get_meta("orbit_ang"))
			var ang_rps2: float = float(o.get_meta("orbit_ang_rps"))
			ang2 += ang_rps2 * spin_global_mult * TAU * delta
			var r2: float = float(o.get_meta("orbit_radius_px"))
			o.position = (c2 + Vector2(cos(ang2), sin(ang2)) * r2).round()
			o.set_meta("orbit_center", c2)
			o.set_meta("orbit_ang", ang2)
		else:
			var pos2: Vector2 = o.position
			pos2.y -= float(o.get_meta("prev_bob"))
			var speed2 := base_speed * float(o.get_meta("speed_mult"))
			pos2.x -= speed2 * delta

			var per2: float = float(o.get_meta("osc_period"))
			var tacc2: float = float(o.get_meta("osc_t"))
			if tacc2 < 0.0:
				tacc2 = _rng.randf() * per2
				if _rng.randf() < 0.5:
					o.set_meta("osc_sign", -1.0)
				else:
					o.set_meta("osc_sign", 1.0)
			tacc2 += delta
			if tacc2 >= per2:
				tacc2 = fmod(tacc2, per2)
				if _rng.randf() < 0.5:
					o.set_meta("osc_sign", -1.0)
				else:
					o.set_meta("osc_sign", 1.0)
			o.set_meta("osc_t", tacc2)

			var amp2: float = float(o.get_meta("bob_amp_px"))
			var tri2: float = _tri(tacc2 / per2)
			var bob2: float = tri2 * amp2 * float(o.get_meta("osc_sign"))
			pos2.y += bob2
			o.set_meta("prev_bob", bob2)

			o.position = pos2.round()

		o.rotation += float(o.get_meta("spin_rps")) * spin_global_mult * TAU * delta

		if o.position.x < despawn_x:
			o.queue_free()

# ------------------- Collisions & scoring ----------------------------------
func _check_collisions() -> void:
	# PICKUPS
	for node in get_tree().get_nodes_in_group("pickups"):
		var a := node as Area2D
		if a == null: continue
		if a.get_overlapping_areas().has(hitbox):
			if a.has_method("apply_to"):
				score = int(a.call("apply_to", score))
			score = maxi(0, score)
			_update_hud()

			# Flash yellow on pickup (requires Player.pulse_pickup())
			if player.has_method("pulse_pickup"):
				player.pulse_pickup()

			a.queue_free()

	# OBSTACLES
	for node in get_tree().get_nodes_in_group("obstacles"):
		var o := node as Area2D
		if o == null: continue
		if o.get_overlapping_areas().has(hitbox):
			var pen: int = 10
			if o.has_method("get_penalty"):
				pen = int(o.call("get_penalty"))
			else:
				var maybe = o.get("penalty")
				if maybe != null:
					pen = int(maybe)
			score = maxi(0, score - pen)
			_update_hud()
			if player.has_method("pulse_damage"):
				player.pulse_damage()
			o.queue_free()

func _update_hud() -> void:
	score_label.text = "Score: %d" % score

# ------------------- Flow exit penalty (robust, left/right sample) ---------
func _apply_flow_penalty(delta: float) -> void:
	if ribbon == null:
		return

	var b := _hitbox_bounds_world()  # {x_left, x_right, y_top, y_bottom}
	var x_left: float  = b["x_left"]
	var x_right: float = b["x_right"]
	var y_top: float   = b["y_top"]
	var y_bottom: float= b["y_bottom"]

	# Sample ribbon at both left and right X; use the most restrictive band.
	var eL: Vector2 = _ribbon_edges_y_world_at_x(x_left)
	var eR: Vector2 = _ribbon_edges_y_world_at_x(x_right)
	var band_top: float    = maxf(eL.x, eR.x)
	var band_bottom: float = minf(eL.y, eR.y)

	var tol: float = maxf(0.0, flow_tolerance_px)
	var inside: bool = (y_top >= band_top - tol) and (y_bottom <= band_bottom + tol)

	if inside:
		_flow_accum = 0.0
	else:
		_flow_accum += delta
		while _flow_accum >= flow_penalty_interval_s:
			score = maxi(0, score - flow_penalty_amount)
			_flow_accum -= flow_penalty_interval_s
			_update_hud()
			if player.has_method("pulse_damage"):
				player.pulse_damage()

# ---- Hitbox world AABB: returns {x_left, x_right, y_top, y_bottom} --------
func _hitbox_bounds_world() -> Dictionary:
	var minx: float =  INF
	var maxx: float = -INF
	var miny: float =  INF
	var maxy: float = -INF

	# 1) CollisionShape2D (Circle / Rectangle)
	var cs: CollisionShape2D = hitbox.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if cs != null and cs.shape != null:
		if cs.shape is CircleShape2D:
			var c: Vector2 = cs.global_position
			var rx: float = (cs.shape as CircleShape2D).radius * absf(cs.global_scale.x)
			var ry: float = (cs.shape as CircleShape2D).radius * absf(cs.global_scale.y)
			minx = minf(minx, c.x - rx)
			maxx = maxf(maxx, c.x + rx)
			miny = minf(miny, c.y - ry)
			maxy = maxf(maxy, c.y + ry)
			return {"x_left":minx, "x_right":maxx, "y_top":miny, "y_bottom":maxy}
		elif cs.shape is RectangleShape2D:
			# Use rectangle corners transformed by global_transform (handles rotation/scale)
			var gt: Transform2D = cs.global_transform
			var hx: float = (cs.shape as RectangleShape2D).size.x * 0.5
			var hy: float = (cs.shape as RectangleShape2D).size.y * 0.5
			var corners := [
				Vector2(-hx, -hy), Vector2(hx, -hy),
				Vector2(hx,  hy),  Vector2(-hx,  hy)
			]
			for p in corners:
				var wp: Vector2 = gt * p
				minx = minf(minx, wp.x)
				maxx = maxf(maxx, wp.x)
				miny = minf(miny, wp.y)
				maxy = maxf(maxy, wp.y)
			return {"x_left":minx, "x_right":maxx, "y_top":miny, "y_bottom":maxy}

	# 2) CollisionPolygon2D (transform all points)
	var cp: CollisionPolygon2D = hitbox.get_node_or_null("CollisionPolygon2D") as CollisionPolygon2D
	if cp != null and cp.polygon.size() > 0:
		var gt2: Transform2D = cp.global_transform
		for p2 in cp.polygon:
			var wp2: Vector2 = gt2 * (p2 as Vector2)
			minx = minf(minx, wp2.x)
			maxx = maxf(maxx, wp2.x)
			miny = minf(miny, wp2.y)
			maxy = maxf(maxy, wp2.y)
		return {"x_left":minx, "x_right":maxx, "y_top":miny, "y_bottom":maxy}

	# 3) Fallback: use the player's sprite bounds if no collider found
	var half_w: float = 16.0
	var half_h: float = 16.0
	if player.has_node("Sprite2D"):
		var spr: Sprite2D = player.get_node("Sprite2D") as Sprite2D
		if spr.texture != null:
			var sz: Vector2 = spr.texture.get_size() * spr.scale
			half_w = absf(sz.x) * 0.5
			half_h = absf(sz.y) * 0.5
	var c3: Vector2 = hitbox.global_position
	return {"x_left":c3.x - half_w, "x_right":c3.x + half_w, "y_top":c3.y - half_h, "y_bottom":c3.y + half_h}

# ------------------- End screen + Navigation --------------------------------
func _end_and_show_score() -> void:
	running = false
	# Ensure virtual keys aren't left pressed if user ends while holding
	Input.action_release("ui_up")
	Input.action_release("ui_down")
	if player.has_method("set_control_enabled"):
		player.call("set_control_enabled", false)
	_show_score_screen()

func _show_score_screen() -> void:
	if _score_layer != null:
		return
	# Hide HUD so we only see the end screen
	if is_instance_valid(hud):
		hud.visible = false

	_score_layer = CanvasLayer.new()
	_score_layer.layer = 100
	add_child(_score_layer)

	var root := Control.new()
	root.name = "ScoreOverlayRoot"
	root.anchor_left = 0.0
	root.anchor_top = 0.0
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_score_layer.add_child(root)

	# ---- Fullscreen background image ----
	var tex: Texture2D = end_screen_texture
	if tex == null and end_screen_texture_path != "":
		var res := load(end_screen_texture_path)
		if res is Texture2D:
			tex = res

	var bg := TextureRect.new()
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.anchor_left = 0.0; bg.anchor_top = 0.0
	bg.anchor_right = 1.0; bg.anchor_bottom = 1.0
	bg.texture = tex
	root.add_child(bg)

	# ---- Centered Score label ----
	var lbl := Label.new()
	lbl.text = "Score: %d" % score
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_color_override("font_outline_color", Color(1.0, 0.85, 0.0))  # yellow outline
	var vw: float = float(get_viewport_rect().size.x)
	var fs: int = int(clampf(vw * 0.085, 42.0, 240.0))       # fits even 9 digits
	var outline_px: int = int(clampf(vw * 0.006, 3.0, 16.0))
	lbl.add_theme_font_size_override("font_size", fs)
	lbl.add_theme_constant_override("outline_size", outline_px)
	lbl.anchor_left = 0.0; lbl.anchor_top = 0.0
	lbl.anchor_right = 1.0; lbl.anchor_bottom = 1.0
	root.add_child(lbl)

	# ---- Top-right red X button ----
	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# Anchor to top-right corner
	close_btn.anchor_left = 1.0
	close_btn.anchor_right = 1.0
	close_btn.anchor_top = 0.0
	close_btn.anchor_bottom = 0.0
	var btn_size := maxf(64.0, get_viewport_rect().size.x * 0.05)  # responsive size
	close_btn.custom_minimum_size = Vector2(btn_size, btn_size)
	close_btn.offset_right = -24.0
	close_btn.offset_top = 24.0
	close_btn.offset_left = close_btn.offset_right - btn_size
	close_btn.offset_bottom = close_btn.offset_top + btn_size

	# Style: red background + border + rounded corners
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.85, 0.1, 0.1, 0.95)
	sb.border_color = Color(0, 0, 0, 0.9)
	sb.set_border_width_all(3)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	close_btn.add_theme_stylebox_override("normal", sb)
	var sb_hover := sb.duplicate() as StyleBoxFlat
	sb_hover.bg_color = sb.bg_color.lightened(0.08)
	close_btn.add_theme_stylebox_override("hover", sb_hover)
	var sb_pressed := sb.duplicate() as StyleBoxFlat
	sb_pressed.bg_color = sb.bg_color.darkened(0.10)
	close_btn.add_theme_stylebox_override("pressed", sb_pressed)
	close_btn.add_theme_color_override("font_color", Color.WHITE)
	close_btn.add_theme_color_override("font_outline_color", Color.BLACK)
	close_btn.add_theme_constant_override("outline_size", 4)
	close_btn.add_theme_font_size_override("font_size", int(btn_size * 0.55))

	close_btn.pressed.connect(func ():
		get_tree().change_scene_to_file("res://scenes/Home.tscn")
	)
	root.add_child(close_btn)

# ------------------- Mobile buttons (build & layout) -----------------------
func _build_mobile_controls() -> void:
	if not mobile_buttons_enabled:
		return
	if not is_instance_valid(hud):
		return

	_mobile_root = Control.new()
	_mobile_root.name = "MobileControls"
	_mobile_root.anchor_left = 0.0
	_mobile_root.anchor_top = 0.0
	_mobile_root.anchor_right = 1.0
	_mobile_root.anchor_bottom = 1.0
	_mobile_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mobile_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hud.add_child(_mobile_root)  # live under HUD so they hide at end screen

	# Create buttons
	_btn_up = Button.new()
	_btn_down = Button.new()

	for b in [_btn_up, _btn_down]:
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = false
		# Style background squares (dark gray, 70% opacity, with a black border)
		var base := StyleBoxFlat.new()
		base.bg_color = Color(0.15, 0.15, 0.15, clampf(mobile_btn_opacity, 0.0, 1.0))
		base.border_color = Color(0, 0, 0, 0.9)
		base.set_border_width_all(3)
		for r in ["normal", "focus", "disabled"]:
			b.add_theme_stylebox_override(r, base)
		var hov := base.duplicate() as StyleBoxFlat
		hov.bg_color = base.bg_color.lightened(0.05)
		b.add_theme_stylebox_override("hover", hov)
		var prs := base.duplicate() as StyleBoxFlat
		prs.bg_color = base.bg_color.darkened(0.08)
		b.add_theme_stylebox_override("pressed", prs)

		# Thick white arrows with black outlines
		b.add_theme_color_override("font_color", Color.WHITE)
		b.add_theme_color_override("font_outline_color", Color.BLACK)

		_mobile_root.add_child(b)

	# Big arrow glyphs
	_btn_up.text = "^"
	_btn_down.text = "v"

	# Press/hold behavior -> simulate the same input actions the Player already uses
	_btn_up.button_down.connect(func (): Input.action_press("ui_up"))
	_btn_up.button_up.connect(func (): Input.action_release("ui_up"))

	_btn_down.button_down.connect(func (): Input.action_press("ui_down"))
	_btn_down.button_up.connect(func (): Input.action_release("ui_down"))

	_layout_mobile_buttons()

func _layout_mobile_buttons() -> void:
	if _btn_up == null or _btn_down == null:
		return

	var S := maxf(44.0, mobile_btn_size_px) # keep a sensible minimum
	var sp := maxf(0.0, mobile_btn_spacing_px)

	# Font sizes & outline thickness for the arrow glyphs
	var fs := int(maxf(10.0, S * mobile_arrow_font_ratio))
	for b in [_btn_up, _btn_down]:
		b.custom_minimum_size = Vector2(S, S)
		b.add_theme_font_size_override("font_size", fs)
		b.add_theme_constant_override("outline_size", mobile_arrow_outline_px)

	# Anchor both to bottom-right and place with offsets
	for b in [_btn_up, _btn_down]:
		b.anchor_left = 1.0
		b.anchor_right = 1.0
		b.anchor_top = 1.0
		b.anchor_bottom = 1.0

	# Down button sits at the bottom-right
	_btn_down.offset_right = -mobile_btn_margin_right_px
	_btn_down.offset_bottom = -mobile_btn_margin_bottom_px
	_btn_down.offset_left = _btn_down.offset_right - S
	_btn_down.offset_top = _btn_down.offset_bottom - S

	# Up button directly above it
	_btn_up.offset_right = -mobile_btn_margin_right_px
	_btn_up.offset_bottom = _btn_down.offset_top - sp
	_btn_up.offset_left = _btn_up.offset_right - S
	_btn_up.offset_top = _btn_up.offset_bottom - S

# ------------------- Restart / Home ----------------------------------------
func _restart() -> void:
	for n in get_tree().get_nodes_in_group("pickups"): (n as Node).queue_free()
	for n in get_tree().get_nodes_in_group("obstacles"): (n as Node).queue_free()
	score = 0
	time_left = float(GSNode.seconds_for_mode()) if GSNode != null else 60.0
	timer_label.text = "%0.1fs" % time_left if time_left > 0.0 else "Free"
	_update_hud()
	Input.action_release("ui_up")
	Input.action_release("ui_down")
	if player.has_method("set_control_enabled"):
		player.call("set_control_enabled", true)
	running = true
	if _score_layer != null:
		_score_layer.queue_free()
		_score_layer = null
	if is_instance_valid(hud):
		hud.visible = true
	_layout_mobile_buttons()

func _go_home() -> void:
	get_tree().change_scene_to_file("res://scenes/Home.tscn")

# ------------------- Score/Timer styling helper -------------------
func _style_score_and_timer() -> void:
	# 150% bigger
	var size_mult := 1.5

	# Use current theme sizes as base (fallback if unset)
	var base_score := score_label.get_theme_font_size("font_size")
	var base_timer := timer_label.get_theme_font_size("font_size")
	if base_score <= 0: base_score = 28
	if base_timer <= 0: base_timer = 28

	# Slightly darker text + thin white outline
	var text_col := Color.WHITE.darkened(0.95)   # a touch darker than pure white
	var outline_col := Color.WHITE
	var outline_px := 6

	score_label.add_theme_font_size_override("font_size", int(round(base_score * size_mult)))
	score_label.add_theme_color_override("font_color", text_col)
	score_label.add_theme_color_override("font_outline_color", outline_col)
	score_label.add_theme_constant_override("outline_size", outline_px)

	timer_label.add_theme_font_size_override("font_size", int(round(base_timer * size_mult)))
	timer_label.add_theme_color_override("font_color", text_col)
	timer_label.add_theme_color_override("font_outline_color", outline_col)
	timer_label.add_theme_constant_override("outline_size", outline_px)
