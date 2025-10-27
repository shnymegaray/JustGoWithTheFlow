extends Node
class_name audioDirector

# -------- Scene filenames used to auto start/stop ----------
@export var home_scene_filename: String = "Home.tscn"
@export var game_scene_filename: String = "Main.tscn"

# -------- Main tone (sweep) --------------------------------
@export var min_hz: float = 1800.0
@export var max_hz: float = 2500.0
@export var sweep_up_s: float = 10.0     # 1800 -> 2500
@export var sweep_down_s: float = 10.0   # 2500 -> 1800
@export var nudge_time_s: float = 2.0    # time to reach nudge target
@export var base_gain: float = 0.12      # overall loudness
@export var sample_rate: float = 48000.0
@export var buffer_len_s: float = 0.20
@export var bus: StringName = &"Master"  # change to your music bus if needed

# -------- UI click -----------------------------------------
@export var click_hz: float = 200.0
@export var click_gain: float = 0.4
@export var click_len_s: float = 0.08

# -------- Internal state -----------------------------------
enum Mode { IDLE, SWEEP, NUDGE }
var _mode: Mode = Mode.IDLE

var _tone_player: AudioStreamPlayer
var _tone_pb: AudioStreamGeneratorPlayback = null
var _phase: float = 0.0
var _current_freq: float = 1800.0

var _sweep_dir: int = 1     # +1 up, -1 down
var _sweep_t: float = 0.0

var _nudge_start: float = 0.0
var _nudge_target: float = 0.0
var _nudge_t: float = 0.0

var _click_player: AudioStreamPlayer
var _click_pb: AudioStreamGeneratorPlayback = null

var _sr: float = 48000.0

# Track last scene file path to detect changes without signals
var _last_scene_path: String = ""

func _ready() -> void:
	_sr = maxf(sample_rate, 8000.0)

	# Main tone player (generator)
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = _sr
	gen.buffer_length = buffer_len_s

	_tone_player = AudioStreamPlayer.new()
	_tone_player.stream = gen
	_tone_player.bus = bus
	add_child(_tone_player)

	# UI click player (separate generator)
	var cgen := AudioStreamGenerator.new()
	cgen.mix_rate = _sr
	cgen.buffer_length = 0.2

	_click_player = AudioStreamPlayer.new()
	_click_player.stream = cgen
	_click_player.bus = bus
	add_child(_click_player)

	# Initialize state based on whatever scene is already loaded
	_refresh_scene_state()

func _process(_dt: float) -> void:
	# --- Poll for scene changes (works across Godot 4.x) ---
	var cs := get_tree().current_scene
	if cs != null:
		var p := cs.scene_file_path
		if p != _last_scene_path:
			_on_scene_changed(cs)  # updates _last_scene_path internally

	# --- Generate audio only when playing ---
	if not _tone_player.playing:
		return
	if _tone_pb == null:
		_tone_pb = _tone_player.get_stream_playback() as AudioStreamGeneratorPlayback
		if _tone_pb == null:
			return

	var frames_av := _tone_pb.get_frames_available()
	if frames_av <= 0:
		return

	var inv_sr := 1.0 / _sr
	while frames_av > 0:
		var dt := inv_sr
		_step_freq(dt)
		_phase = fmod(_phase + TAU * _current_freq * dt, TAU)
		var s := sin(_phase) * base_gain
		_tone_pb.push_frame(Vector2(s, s))
		frames_av -= 1

# Move frequency toward the current goal (sweep or nudge)
func _step_freq(dt: float) -> void:
	min_hz = maxf(20.0, min_hz)
	max_hz = maxf(min_hz, max_hz)

	if _mode == Mode.NUDGE:
		var T := maxf(0.0001, nudge_time_s)
		_nudge_t = minf(_nudge_t + dt, T)
		var k := _nudge_t / T
		_current_freq = lerpf(_nudge_start, _nudge_target, k)
		if _nudge_t >= T:
			# resume sweeping AWAY from whichever edge we nudged toward
			_mode = Mode.SWEEP
			_sweep_t = 0.0
			_sweep_dir = -1 if _nudge_target >= ((min_hz + max_hz) * 0.5) else 1

	elif _mode == Mode.SWEEP:
		var T_cur := sweep_up_s if _sweep_dir > 0 else sweep_down_s
		T_cur = maxf(0.0001, T_cur)
		_sweep_t += dt
		var r := _sweep_t / T_cur
		if r >= 1.0:
			_sweep_t -= T_cur
			_sweep_dir *= -1
			T_cur = sweep_up_s if _sweep_dir > 0 else sweep_down_s
			r = _sweep_t / T_cur

		_current_freq = (lerpf(min_hz, max_hz, r) if _sweep_dir > 0 else lerpf(max_hz, min_hz, r))
	else:
		_current_freq = clampf(_current_freq, min_hz, max_hz)

# ------------------- Public API --------------------------------------------

func start_game() -> void:
	_mode = Mode.SWEEP
	_sweep_dir = 1
	_sweep_t = 0.0
	_phase = 0.0
	_current_freq = clampf(_current_freq, min_hz, max_hz)
	if not _tone_player.playing:
		_tone_player.play()
		_tone_pb = null

func stop_all() -> void:
	_mode = Mode.IDLE
	_sweep_t = 0.0
	_tone_player.stop()
	_tone_pb = null
	_phase = 0.0

# Nudge the tone toward a target frequency in (seconds) time, default = nudge_time_s
func nudge_to(target_hz: float, seconds: float = -1.0) -> void:
	if seconds > 0.0:
		nudge_time_s = seconds
	_nudge_start = _current_freq
	_nudge_target = clampf(target_hz, min_hz, max_hz)
	_nudge_t = 0.0
	_mode = Mode.NUDGE
	if not _tone_player.playing:
		_tone_player.play()
		_tone_pb = null

# Small UI click (short, soft sine)
func ui_click() -> void:
	var pb := _click_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		_click_player.play()
		pb = _click_player.get_stream_playback() as AudioStreamGeneratorPlayback
		if pb == null:
			return

	var frames := int(clampf(click_len_s, 0.01, 0.25) * _sr)
	var phase := 0.0
	var dphi := TAU * click_hz / _sr
	for i in range(frames):
		var t := float(i) / float(frames - 1)
		var env := sin(t * PI)
		env *= env
		var s := sin(phase) * click_gain * env
		phase += dphi
		pb.push_frame(Vector2(s, s))

# ------------------- Scene change helpers ----------------------------------

func _refresh_scene_state() -> void:
	var cs := get_tree().current_scene
	if cs == null:
		stop_all()
		_last_scene_path = ""
		return
	_on_scene_changed(cs)

func _on_scene_changed(root: Node) -> void:
	if root == null:
		return
	_last_scene_path = root.scene_file_path
	var p: String = _last_scene_path
	if p.ends_with("/" + game_scene_filename):
		start_game()
	elif p.ends_with("/" + home_scene_filename):
		stop_all()
	# else: unknown scene -> keep current state
