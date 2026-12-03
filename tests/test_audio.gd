extends TestCase
## Issue #16: feedback sonoro. Sons existem e tocam no barramento SFX; limite de repetição e de
## cópias simultâneas; eventos de combate disparam os sons certos.

const IDS: Array[StringName] = [&"pulse_fire", &"pulse_hit", &"enemy_death", &"player_hurt", &"dash"]


func _frames(n: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in n:
		await tree.physics_frame


func test_sounds_load_on_sfx_bus() -> void:
	t.check(AudioServer.get_bus_index(Sfx.BUS) >= 0, "barramento SFX existe")
	for id in IDS:
		t.check(Sfx.has_sound(id), "som %s registrado" % id)
		var s: AudioStream = Sfx.SOUNDS[id]
		t.check(s.get_length() > 0.05 and s.get_length() < 1.0, "%s com duração curta (%.2fs)" % [id, s.get_length()])
	Sfx.reset()
	var v := Sfx.play(&"pulse_hit", Vector2.ZERO)
	t.check(v != null, "play retorna a voz usada")
	if v != null:
		t.eq(v.bus, Sfx.BUS, "voz no barramento SFX")
		t.check(v.playing, "voz tocando")
	Sfx.reset()


func test_rate_limit_and_concurrency_cap() -> void:
	Sfx.reset()
	t.check(Sfx.play(&"pulse_hit", Vector2.ZERO) != null, "primeira execução toca")
	t.check(Sfx.play(&"pulse_hit", Vector2.ZERO) == null, "repetição imediata é limitada")
	var started := 1
	for i in 20:
		Sfx._last_played.clear()  # ignora o intervalo para testar só o teto de cópias
		if Sfx.play(&"pulse_hit", Vector2.ZERO) != null:
			started += 1
	t.eq(started, Sfx.MAX_CONCURRENT, "no máximo %d cópias simultâneas" % Sfx.MAX_CONCURRENT)
	t.eq(Sfx.playing_count(&"pulse_hit"), Sfx.MAX_CONCURRENT, "contagem de vozes ativas")
	Sfx.reset()


func test_combat_events_play_sounds() -> void:
	Sfx.reset()
	var tree := Engine.get_main_loop() as SceneTree
	var root := Node2D.new()
	tree.root.add_child(root)
	var pool := ProjectilePool.new()
	pool.prewarm = 2
	root.add_child(pool)
	root.add_child(CombatFeedback.new())
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	root.add_child(p)
	p.request_attack(Vector2.RIGHT)
	await _frames(3)
	t.eq(Sfx.playing_count(&"pulse_fire"), 1, "disparo toca pulse_fire")
	p.request_dash()
	await _frames(3)
	t.eq(Sfx.playing_count(&"dash"), 1, "dash toca o som de dash")
	EventBus.player_damaged.emit(8.0, 92.0, 100.0)
	t.eq(Sfx.playing_count(&"player_hurt"), 1, "dano no jogador toca player_hurt")
	Engine.time_scale = 1.0
	root.free()
	Sfx.reset()
