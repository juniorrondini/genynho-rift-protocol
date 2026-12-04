extends TestCase
## Issue #42: barramentos Music/SFX/UI/Ambience, SFX sintetizados para cada momento do jogo,
## pool de vozes, música por tela/bioma com laço e transição, licenças registradas.

## Requisito da Issue -> som que o atende.
const REQUIRED := {
	"ataque": &"pulse_fire", "impacto": &"pulse_hit", "XP": &"xp_pickup", "level up": &"level_up",
	"desbloqueio": &"unlock", "morte": &"player_death", "vitória": &"victory", "portal": &"portal",
	"chefe": &"boss_roar",
}

var _tree: SceneTree
var _root: Node2D


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_root = Node2D.new()
	_tree.root.add_child(_root)
	Sfx.reset()


func after_each() -> void:
	if is_instance_valid(_root):
		_root.free()
	Music.stop(0.0)
	Music.stop_ambience(0.0)
	Sfx.reset()


func test_buses_and_routing() -> void:
	for bus in ["Master", "Music", "SFX", "UI", "Ambience"]:
		t.check(AudioServer.get_bus_index(bus) >= 0, "barramento %s" % bus)
	t.eq(String(AudioServer.get_bus_send(AudioServer.get_bus_index("UI"))), "SFX", "UI segue o volume de Efeitos")
	t.eq(String(AudioServer.get_bus_send(AudioServer.get_bus_index("Ambience"))), "Master", "Ambiente direto no Master")
	Settings.set_value("audio/ambience", 0.3, false)
	t.near(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Ambience"))), 0.3, 0.01, "volume do ambiente")
	Settings.set_value("audio/ambience", Settings.DEFAULTS["audio/ambience"], false)


func test_every_required_moment_has_a_sound() -> void:
	for need: String in REQUIRED:
		var id: StringName = REQUIRED[need]
		t.check(Sfx.has_sound(id), "%s: %s" % [need, id])
		var s := Sfx.SOUNDS[id] as AudioStream
		t.check(s != null and s.get_length() > 0.04, "%s tem duração (%.2f s)" % [id, s.get_length() if s else 0.0])
	for id: StringName in Sfx.SOUNDS:   # todo som do jogo vem do sintetizador
		t.check(FileAccess.file_exists("res://assets/audio/sfx/%s.wav" % id), "%s gerado por tools/audio/sfx.py" % id)


func test_events_trigger_sounds() -> void:
	var fb := CombatFeedback.new()
	_root.add_child(fb)
	EventBus.player_died.emit()
	t.eq(Sfx.playing_count(&"player_death"), 1, "queda do Genynho")
	EventBus.run_ended.emit(true, 100.0, 50)
	t.eq(Sfx.playing_count(&"victory"), 1, "vinheta de vitória")
	t.eq(Music.current, &"", "fim da run tira a música")
	var boss := Node2D.new()
	_root.add_child(boss)
	EventBus.boss_spawned.emit(boss)
	t.eq(Sfx.playing_count(&"boss_roar"), 1, "rugido do chefe")
	EventBus.rift_opened.emit(Vector2(100, 0))
	t.eq(Sfx.playing_count(&"portal"), 1, "Rift aberto")
	EventBus.weapon_evolved.emit(load("res://data/evolutions/ion_storm.tres") as EvolutionDef)
	t.eq(Sfx.playing_count(&"unlock"), 1, "evolução: desbloqueio")


func test_ui_sounds_and_pool() -> void:
	var b := Button.new()
	b.text = "ok"
	_root.add_child(b)
	b.pressed.emit()
	t.eq(Sfx.playing_count(&"ui_confirm"), 1, "botão toca confirmar")
	b.grab_focus()
	t.eq(Sfx.playing_count(&"ui_move"), 0, "foco logo após confirmar fica quieto")
	Sfx.reset()
	var c := Button.new()
	_root.add_child(c)
	c.grab_focus()
	t.eq(Sfx.playing_count(&"ui_move"), 1, "troca de foco toca mover")
	var ev := InputEventAction.new()
	ev.action = &"ui_cancel"
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	t.eq(Sfx.playing_count(&"ui_back"), 1, "cancelar toca voltar")
	for k in Sfx.FLAT_VOICES + 3:   # pool fixo: nunca cria vozes novas
		Sfx._last_played.clear()
		Sfx.play_flat(&"victory", Sfx.BUS)
	t.eq(Sfx._flat.size(), Sfx.FLAT_VOICES, "vozes sem posição fixas")
	t.eq(Sfx._voices.size(), Sfx.VOICES, "vozes 2D fixas")
	c.release_focus()


func test_music_per_screen_and_biome() -> void:
	for id: StringName in Music.TRACKS:
		var s := Music.stream_for(id) as AudioStreamWAV
		t.check(s != null and s.loop_mode != AudioStreamWAV.LOOP_DISABLED, "%s em laço" % id)
		t.check(s.get_length() >= 20.0, "%s com %.0f s (não repete cedo)" % [id, s.get_length()])
	var raw := load(Music.TRACKS[&"forest"]) as AudioStreamWAV
	t.eq(raw.loop_mode, AudioStreamWAV.LOOP_FORWARD, "laço vem do próprio WAV (bloco smpl)")
	Music.enter_hub()
	t.eq(Music.current, &"hub", "menu/HUB: Núcleo")
	t.eq(Music.ambience, &"", "HUB sem ambiente de bioma")
	var first := Music.active_player()
	EventBus.run_started.emit(7)
	t.eq(Music.current, &"forest", "run: faixa do bioma")
	t.eq(Music.ambience, &"forest", "run: ambiente do bioma")
	t.check(Music.active_player() != first, "transição cruzada usa o outro player")
	t.check(Music.active_player().playing and Music.active_player().bus == &"Music", "toca no barramento Music")
	t.eq(Music.ambience_player().bus, &"Ambience", "ambiente no barramento Ambience")
	EventBus.boss_spawned.emit(Node2D.new())
	t.eq(Music.current, &"boss", "chefe: faixa do chefe")
	await _tree.create_timer(Music.FADE + 0.2).timeout
	t.near(Music.active_player().volume_db, Music.TRACK_DB, 0.5, "entrou no volume da faixa")
	var other := Music._music[1 - Music._active]
	t.check(not other.playing, "faixa anterior parou depois do fade")


func test_licenses_registered() -> void:
	var doc := FileAccess.get_file_as_string("res://docs/ASSET_LICENSES.md")
	t.check(doc != "", "ASSET_LICENSES.md existe")
	for dir in ["res://assets/audio/sfx/", "res://assets/audio/music/"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".wav"):
				t.check(doc.contains(f.get_basename()), "licença de %s%s" % [dir.trim_prefix("res://"), f])
	t.check(doc.contains("tools/audio/music.py") and doc.contains("tools/audio/sfx.py"), "geradores citados")
