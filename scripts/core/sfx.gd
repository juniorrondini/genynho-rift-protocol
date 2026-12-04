extends Node
## Autoload `Sfx`: toca efeitos sonoros no barramento SFX a partir de um pool fixo de vozes 2D
## (sem alocação durante o combate). Cada som tem variação leve de pitch e limite de repetição,
## para que uma horda não sature a mixagem com o mesmo som empilhado.
## Issue #42: vozes sem posição (`play_flat`/`ui`) para interface e vinhetas; todo botão toca
## "confirmar", troca de foco toca "mover" e cancelar toca "voltar" (barramento UI -> SFX).

const BUS: StringName = &"SFX"
const VOICES: int = 24
const SOUNDS := {
	&"pulse_fire": preload("res://assets/audio/sfx/pulse_fire.wav"),
	&"pulse_hit": preload("res://assets/audio/sfx/pulse_hit.wav"),
	&"enemy_death": preload("res://assets/audio/sfx/enemy_death.wav"),
	&"player_hurt": preload("res://assets/audio/sfx/player_hurt.wav"),
	&"dash": preload("res://assets/audio/sfx/dash.wav"),
	&"xp_pickup": preload("res://assets/audio/sfx/xp_pickup.wav"),
	&"level_up": preload("res://assets/audio/sfx/level_up.wav"),
	&"chain_zap": preload("res://assets/audio/sfx/chain_zap.wav"),
	&"overload": preload("res://assets/audio/sfx/overload.wav"),
	&"unlock": preload("res://assets/audio/sfx/unlock.wav"),
	&"player_death": preload("res://assets/audio/sfx/player_death.wav"),
	&"victory": preload("res://assets/audio/sfx/victory.wav"),
	&"portal": preload("res://assets/audio/sfx/portal.wav"),
	&"chest_open": preload("res://assets/audio/sfx/chest_open.wav"),
	&"boss_roar": preload("res://assets/audio/sfx/boss_roar.wav"),
	&"boss_slam": preload("res://assets/audio/sfx/boss_slam.wav"),
	&"boss_laser": preload("res://assets/audio/sfx/boss_laser.wav"),
	&"ui_move": preload("res://assets/audio/sfx/ui_move.wav"),
	&"ui_confirm": preload("res://assets/audio/sfx/ui_confirm.wav"),
	&"ui_back": preload("res://assets/audio/sfx/ui_back.wav"),
}
const UI_BUS: StringName = &"UI"
const FLAT_VOICES: int = 6
## Logo após um "confirmar", a troca de foco da tela nova não toca "mover" por cima.
const MOVE_AFTER_CONFIRM: float = 0.15
## Intervalo mínimo (s) entre duas execuções do mesmo som e máximo de cópias simultâneas.
const MIN_INTERVAL: float = 0.035
const MAX_CONCURRENT: int = 4

var _voices: Array[AudioStreamPlayer2D] = []
var _flat: Array[AudioStreamPlayer] = []
var _last_confirm: float = -10.0
var _last_played: Dictionary = {}  # id -> tempo (s) da última execução
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var v := AudioStreamPlayer2D.new()
		v.bus = BUS
		v.max_distance = 2400.0
		v.attenuation = 1.4
		add_child(v)
		_voices.append(v)
	for i in FLAT_VOICES:
		var f := AudioStreamPlayer.new()
		f.bus = UI_BUS
		add_child(f)
		_flat.append(f)
	get_tree().node_added.connect(_on_node_added)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)


## Toca `id` sem posição (interface, vinhetas) no barramento `bus`.
func play_flat(id: StringName, bus: StringName = UI_BUS, volume_db: float = 0.0) -> AudioStreamPlayer:
	var stream: AudioStream = SOUNDS.get(id)
	assert(stream != null, "som desconhecido: %s" % id)
	var now := Time.get_ticks_msec() / 1000.0
	if stream == null or now - float(_last_played.get(id, -1.0)) < MIN_INTERVAL:
		return null
	var v: AudioStreamPlayer = null
	for f in _flat:
		if not f.playing:
			v = f
			break
	if v == null:
		return null
	_last_played[id] = now
	v.stream = stream
	v.bus = bus
	v.volume_db = volume_db
	v.pitch_scale = 1.0
	v.play()
	return v


func ui(id: StringName) -> AudioStreamPlayer:
	return play_flat(id, UI_BUS)


func _on_node_added(n: Node) -> void:
	var b := n as BaseButton
	if b != null and not b.pressed.is_connected(_on_button_pressed):
		b.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	_last_confirm = Time.get_ticks_msec() / 1000.0
	ui(&"ui_confirm")


func _on_focus_changed(_c: Control) -> void:
	if Time.get_ticks_msec() / 1000.0 - _last_confirm > MOVE_AFTER_CONFIRM:
		ui(&"ui_move")


func _input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and get_viewport().gui_get_focus_owner() != null:
		ui(&"ui_back")


## Toca `id` em `at` (posição no mundo). Retorna a voz usada ou null se foi limitado.
func play(id: StringName, at: Vector2, volume_db: float = 0.0, pitch_jitter: float = 0.07,
		pitch: float = 1.0) -> AudioStreamPlayer2D:
	var stream: AudioStream = SOUNDS.get(id)
	assert(stream != null, "som desconhecido: %s" % id)
	if stream == null:
		return null
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last_played.get(id, -1.0)) < MIN_INTERVAL or playing_count(id) >= MAX_CONCURRENT:
		return null
	var v := _free_voice()
	if v == null:
		return null
	_last_played[id] = now
	v.stream = stream
	v.global_position = at
	v.volume_db = volume_db
	v.pitch_scale = pitch + _rng.randf_range(-pitch_jitter, pitch_jitter)
	v.play()
	return v


func playing_count(id: StringName) -> int:
	var stream: AudioStream = SOUNDS.get(id)
	var n := 0
	for v in _voices:
		if v.playing and v.stream == stream:
			n += 1
	for f in _flat:
		if f.playing and f.stream == stream:
			n += 1
	return n


func has_sound(id: StringName) -> bool:
	return SOUNDS.has(id)


## Libera o limite de repetição (usado pelos testes).
func reset() -> void:
	_last_played.clear()
	_last_confirm = -10.0
	for v in _voices:
		v.stop()
	for f in _flat:
		f.stop()


func _free_voice() -> AudioStreamPlayer2D:
	for v in _voices:
		if not v.playing:
			return v
	return null
