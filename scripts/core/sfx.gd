extends Node
## Autoload `Sfx`: toca efeitos sonoros no barramento SFX a partir de um pool fixo de vozes 2D
## (sem alocação durante o combate). Cada som tem variação leve de pitch e limite de repetição,
## para que uma horda não sature a mixagem com o mesmo som empilhado.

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
}
## Intervalo mínimo (s) entre duas execuções do mesmo som e máximo de cópias simultâneas.
const MIN_INTERVAL: float = 0.035
const MAX_CONCURRENT: int = 4

var _voices: Array[AudioStreamPlayer2D] = []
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
	return n


func has_sound(id: StringName) -> bool:
	return SOUNDS.has(id)


## Libera o limite de repetição (usado pelos testes).
func reset() -> void:
	_last_played.clear()
	for v in _voices:
		v.stop()


func _free_voice() -> AudioStreamPlayer2D:
	for v in _voices:
		if not v.playing:
			return v
	return null
