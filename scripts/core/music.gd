extends Node
## Autoload `Music` (Issue #42): música por tela/bioma no barramento Music e ambiente no
## barramento Ambience, com transição cruzada. Faixas sintetizadas em `tools/audio/music.py`
## (WAV com laço marcado no arquivo). Reage ao EventBus: run começa -> faixa do bioma; chefe
## aparece -> faixa do chefe; fim da run -> a música sai (a vinheta de vitória/derrota é SFX).

const TRACKS := {
	&"hub": "res://assets/audio/music/hub.wav",
	&"forest": "res://assets/audio/music/forest.wav",
	&"boss": "res://assets/audio/music/boss.wav",
	&"ruins": "res://assets/audio/music/ruins.wav",
}
const AMBIENCES := {
	&"forest": "res://assets/audio/music/forest_amb.wav",
	&"ruins": "res://assets/audio/music/ruins_amb.wav",
}
const FADE: float = 1.2
const TRACK_DB: float = -4.0       ## música abaixo dos efeitos
const AMBIENCE_DB: float = -2.0
const SILENT_DB: float = -60.0

var current: StringName = &""
var ambience: StringName = &""
var biome: StringName = &""
var _music: Array[AudioStreamPlayer] = []
var _active: int = 0
var _amb: AudioStreamPlayer
var _tweens: Dictionary = {}   # player -> Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # a música continua na pausa e nos menus
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.name = "Music%d" % i
		p.bus = &"Music"
		p.volume_db = SILENT_DB
		add_child(p)
		_music.append(p)
	_amb = AudioStreamPlayer.new()
	_amb.name = "Ambience"
	_amb.bus = &"Ambience"
	_amb.volume_db = SILENT_DB
	add_child(_amb)
	EventBus.run_started.connect(func(_s: int) -> void:
		enter_biome(GameState.run.biome if GameState.run != null else &"forest"))
	EventBus.boss_spawned.connect(func(_b: Node2D) -> void: play(&"boss", 0.6))
	EventBus.run_ended.connect(func(_v: bool, _t: float, _k: int) -> void:
		stop(2.0)
		stop_ambience(3.0))


## Troca para a faixa `id` (vazio = silêncio) com transição cruzada de `fade` segundos.
func play(id: StringName, fade: float = FADE) -> void:
	if id == current:
		return
	assert(id == &"" or TRACKS.has(id), "faixa desconhecida: %s" % id)
	current = id
	var old := _music[_active]
	_fade(old, SILENT_DB, fade, true)
	if id == &"":
		return
	_active = 1 - _active
	var p := _music[_active]
	p.stream = stream_for(id)
	p.volume_db = SILENT_DB
	p.play()
	_fade(p, TRACK_DB, fade, false)


func stop(fade: float = FADE) -> void:
	play(&"", fade)


func play_ambience(id: StringName, fade: float = FADE) -> void:
	if id == ambience:
		return
	assert(id == &"" or AMBIENCES.has(id), "ambiente desconhecido: %s" % id)
	ambience = id
	if id == &"":
		_fade(_amb, SILENT_DB, fade, true)
		return
	_amb.stream = load(AMBIENCES[id])
	_amb.volume_db = SILENT_DB
	_amb.play()
	_fade(_amb, AMBIENCE_DB, fade, false)


func stop_ambience(fade: float = FADE) -> void:
	play_ambience(&"", fade)


## Música e ambiente do bioma da run (`BiomeDef`, #43).
func enter_biome(id: StringName) -> void:
	var b := BiomeDef.get_def(id)
	if b == null:
		b = BiomeDef.get_def(&"forest")
	biome = b.id
	play(b.music)
	play_ambience(b.ambience)


## Telas fora da run (menu, HUB): faixa do Núcleo, sem ambiente de bioma.
func enter_hub() -> void:
	biome = &""
	play(&"hub")
	stop_ambience()


## Stream da faixa com laço garantido (o WAV traz o bloco `smpl`; isto cobre reimportações).
static func stream_for(id: StringName) -> AudioStream:
	var s := load(TRACKS[id]) as AudioStream
	var wav := s as AudioStreamWAV
	if wav != null and wav.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	return s


func active_player() -> AudioStreamPlayer:
	return _music[_active]


func ambience_player() -> AudioStreamPlayer:
	return _amb


func _fade(p: AudioStreamPlayer, to_db: float, time: float, stop_after: bool) -> void:
	var old: Tween = _tweens.get(p)
	if old != null and old.is_valid():
		old.kill()
	if time <= 0.0:
		p.volume_db = to_db
		if stop_after:
			p.stop()
		return
	var tw := create_tween()
	tw.tween_property(p, ^"volume_db", to_db, time).set_trans(Tween.TRANS_SINE)
	if stop_after:
		tw.tween_callback(p.stop)
	_tweens[p] = tw
