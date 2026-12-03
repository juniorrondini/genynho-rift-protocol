class_name CameraRig
extends Camera2D
## Câmera de jogo (Issue #10, Skill camera-pan-zoom-controls): segue o alvo com suavização,
## antecipa o movimento (look-ahead), aplica zoom limitado e nunca mostra fora de `bounds`.
##
## O zoom mínimo é recalculado para que a área visível caiba sempre dentro dos limites;
## o próprio Camera2D faz o clamp da posição pelos `limit_*`.

@export var look_ahead_time: float = 0.35
@export var look_ahead_max: float = 140.0
@export var look_ahead_smoothing: float = 3.0
@export var zoom_min: float = 0.75
@export var zoom_max: float = 1.4
@export var zoom_step: float = 0.1
@export var zoom_smoothing: float = 10.0

var target: Node2D
var bounds: Rect2 = Rect2()
var _zoom_target: float = 1.0
var _ahead: Vector2 = Vector2.ZERO
var _shake_strength: float = 0.0
var _shake_left: float = 0.0
var _shake_total: float = 0.0
var _shake_rng := RandomNumberGenerator.new()


func _init() -> void:
	position_smoothing_enabled = true
	position_smoothing_speed = 6.0
	limit_smoothed = false  # clamp rígido: nem durante a suavização a câmera mostra o vazio


func _ready() -> void:
	EventBus.screen_shake_requested.connect(shake)


## Tremor de câmera escalado pela configuração "game/screen_shake" (0 desliga).
func shake(strength: float, duration: float) -> void:
	var k := float(Settings.get_value("game/screen_shake"))
	if k <= 0.0:
		return
	_shake_strength = maxf(_shake_strength, strength * k)
	_shake_left = maxf(_shake_left, duration)
	_shake_total = maxf(_shake_left, 0.001)


func setup(follow: Node2D, area: Rect2) -> void:
	target = follow
	bounds = area
	limit_left = floori(area.position.x)
	limit_top = floori(area.position.y)
	limit_right = ceili(area.end.x)
	limit_bottom = ceili(area.end.y)
	global_position = follow.global_position
	set_zoom_level(1.0, true)
	reset_smoothing()


## Menor zoom em que a área visível ainda cabe inteira nos limites.
func min_allowed_zoom() -> float:
	var view := get_viewport_rect().size
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return zoom_min
	return maxf(zoom_min, maxf(view.x / bounds.size.x, view.y / bounds.size.y))


func set_zoom_level(z: float, instant: bool = false) -> void:
	_zoom_target = clampf(z, min_allowed_zoom(), maxf(zoom_max, min_allowed_zoom()))
	if instant:
		zoom = Vector2(_zoom_target, _zoom_target)


func zoom_level() -> float:
	return _zoom_target


## Retângulo do mundo efetivamente visível (centro real após clamp e suavização).
func visible_world_rect() -> Rect2:
	var size := get_viewport_rect().size / zoom
	return Rect2(get_screen_center_position() - size * 0.5, size)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		set_zoom_level(_zoom_target + zoom_step)
	elif event.is_action_pressed("zoom_out"):
		set_zoom_level(_zoom_target - zoom_step)


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var vel := Vector2.ZERO
	if target is CharacterBody2D:
		vel = (target as CharacterBody2D).velocity
	var want := (vel * look_ahead_time).limit_length(look_ahead_max)
	_ahead = _ahead.lerp(want, clampf(delta * look_ahead_smoothing, 0.0, 1.0))
	global_position = target.global_position + _ahead
	var z := lerpf(zoom.x, _zoom_target, clampf(delta * zoom_smoothing, 0.0, 1.0))
	zoom = Vector2(z, z)
	if _shake_left > 0.0:
		_shake_left -= delta
		var amp := _shake_strength * clampf(_shake_left / _shake_total, 0.0, 1.0)
		offset = Vector2(_shake_rng.randf_range(-amp, amp), _shake_rng.randf_range(-amp, amp) * 0.6)
		if _shake_left <= 0.0:
			offset = Vector2.ZERO
			_shake_strength = 0.0
