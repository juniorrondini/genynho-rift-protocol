extends TestCase
## Issues #28/#29: fases por vida (transições em ordem, invulnerável na transição), sequenciador
## (pesos, recarga, alcance, sem repetir, combo), dano recebido por fase, padrões do Guardião ferem
## o jogador, fluxo da arena (Rift → trava → chefe → recompensa exclusiva e vitória).

const DEF_PATH := "res://data/bosses/guardian.tres"
const TEST_DIR := "user://test_boss"

var _keep: Array = []


func _def() -> BossDef:
	return load(DEF_PATH) as BossDef


func _frames(n: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in n:
		await tree.physics_frame


func _arena_root() -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var root := Node2D.new()
	tree.root.add_child(root)
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	root.add_child(p)
	p.set_physics_process(false)   # parado: o teste controla
	return {"root": root, "player": p}


func _boss(root: Node, pos: Vector2) -> GuardianBoss:
	var b := GuardianBoss.new()
	b.definition = _def()
	b.position = pos
	root.add_child(b)
	return b


func _isolate_save() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	_keep = [SaveService.path, SaveService.profile]
	SaveService.path = TEST_DIR + "/profile.json"
	SaveService.profile = SaveService.new_profile()


func _restore_save() -> void:
	SaveService.path = _keep[0]
	SaveService.profile = _keep[1]
	var abs_dir := ProjectSettings.globalize_path(TEST_DIR)
	for f in DirAccess.get_files_at(abs_dir):
		DirAccess.remove_absolute(abs_dir.path_join(f))
	GameState.clear_run()


func test_guardian_data_follows_gdd() -> void:
	var d := _def()
	t.eq(d.validate().size(), 0, "definição válida: %s" % ", ".join(d.validate()))
	t.eq(d.phases.size(), 3, "3 fases")
	t.eq([d.phases[0].threshold, d.phases[1].threshold, d.phases[2].threshold], [1.0, 0.65, 0.30], "limiares do GDD")
	var kinds := []
	for ph in d.phases:
		kinds.append(ph.patterns.map(func(p: BossPattern) -> StringName: return p.behaviour()))
	for k in [&"stomp", &"laser", &"summon"]:
		t.check(kinds[0].has(k), "fase 1 tem %s" % k)
	for k in [&"crystal_rain", &"charge", &"laser"]:
		t.check(kinds[1].has(k), "fase 2 tem %s" % k)
	var double := d.phases[1].patterns.filter(func(p: BossPattern) -> bool: return p.behaviour() == &"laser")
	t.check(not double.is_empty() and (double[0] as BossPattern).count == 2, "laser duplo na fase 2")
	t.near(d.phases[2].damage_taken_mult, 1.5, 0.001, "núcleo exposto: +50% de dano")
	var combos := d.phases[2].patterns.filter(func(p: BossPattern) -> bool: return p.chain_to != &"")
	t.check(not combos.is_empty(), "combos na fase 3")
	t.check(d.reward_fragments_min == 40 and d.reward_fragments_max == 80, "recompensa 40–80 fragmentos")
	t.eq(d.phase_index_for(1.0), 0, "100% → fase 1")
	t.eq(d.phase_index_for(0.66), 0, "66% → fase 1")
	t.eq(d.phase_index_for(0.65), 1, "65% → fase 2")
	t.eq(d.phase_index_for(0.31), 1, "31% → fase 2")
	t.eq(d.phase_index_for(0.30), 2, "30% → fase 3")
	t.eq(d.phase_index_for(0.0), 2, "0% → fase 3")


func test_phase_transitions_in_order_and_invulnerable() -> void:
	var a := _arena_root()
	var b := _boss(a.root, Vector2(400, 0))
	var seen: Array[int] = []
	b.phase_changed.connect(func(i: int) -> void: seen.append(i))
	b.health.invulnerable = false
	b._enter(BossController.State.IDLE)
	var max_hp := b.health.max_health
	b.health.take_damage(max_hp * 0.36)   # 64%
	t.eq(seen, [1] as Array[int], "entra na fase 2")
	t.eq(b.state, BossController.State.TRANSITION, "transição")
	t.check(b.health.invulnerable, "invulnerável na transição")
	var hp := b.health.health
	b.health.take_damage(500.0)
	t.eq(b.health.health, hp, "sem dano durante a transição")
	await _frames(int(b.definition.transition_time * 60.0) + 5)
	t.check(not b.health.invulnerable and b.state != BossController.State.TRANSITION, "volta a lutar")
	b.health.take_damage(b.health.health - max_hp * 0.29)   # 29%
	t.eq(seen, [1, 2] as Array[int], "fase 3 depois da 2")
	var b2 := _boss(a.root, Vector2(-400, 0))
	var seen2: Array[int] = []
	b2.phase_changed.connect(func(i: int) -> void: seen2.append(i))
	b2.health.invulnerable = false
	b2._enter(BossController.State.IDLE)
	b2.health.take_damage(max_hp * 0.85)   # 100% → 15% num golpe
	t.eq(seen2, [1, 2] as Array[int], "golpe que pula a fase 2 ainda passa por ela, em ordem")
	t.eq(b2.phase, 2, "termina na fase 3")
	a.root.free()


func test_core_exposed_takes_more_damage() -> void:
	var a := _arena_root()
	var b := _boss(a.root, Vector2(400, 0))
	b.health.invulnerable = false
	var rng := RandomNumberGenerator.new()
	var atk := Damage.Attack.new()
	atk.base = 100.0
	atk.crit_chance = 0.0
	var h0 := b.health.health
	b.hurtbox.receive(atk, Vector2.RIGHT, a.player, rng)
	var d1 := h0 - b.health.health
	b.phase = 2
	var h1 := b.health.health
	b.hurtbox.receive(atk, Vector2.RIGHT, a.player, rng)
	var d3 := h1 - b.health.health
	t.near(d3 / d1, 1.5, 0.01, "fase 3 recebe 1,5× (%.0f vs %.0f)" % [d3, d1])
	a.root.free()


func test_sequencer_weights_cooldown_range_and_combo() -> void:
	var a := _arena_root()
	var b := _boss(a.root, Vector2(400, 0))
	b.rng.seed = 7
	var counts := {}
	var n := 6000
	for i in n:
		b.cooldowns.clear()
		b._last_id = &""
		var p := b.pick_pattern(200.0)
		counts[p.id] = int(counts.get(p.id, 0)) + 1
	var total := 0.0
	for p in b.current_phase().patterns:
		total += p.weight
	for p in b.current_phase().patterns:
		t.near(float(counts.get(p.id, 0)) / n, p.weight / total, 0.025, "peso de %s" % p.id)
	b.cooldowns.clear()
	b._last_id = &""
	var far_ids := []
	for i in 300:
		b.cooldowns.clear()
		b._last_id = &""
		far_ids.append(b.pick_pattern(600.0).id)
	t.check(not far_ids.has(&"stomp"), "pisão fora do alcance não é escolhido")
	b.cooldowns.clear()
	b._last_id = &""
	var repeats := 0
	var last := &""
	for i in 400:
		b.cooldowns.clear()
		var p := b.pick_pattern(200.0)
		b._last_id = p.id
		if p.id == last:
			repeats += 1
		last = p.id
	t.eq(repeats, 0, "não repete o mesmo padrão em seguida")
	b.cooldowns = {&"laser": 3.0, &"summon": 3.0}
	b._last_id = &""
	t.eq(b.pick_pattern(200.0).id, &"stomp", "padrões em recarga ficam de fora")
	b.cooldowns = {&"laser": 3.0, &"summon": 3.0, &"stomp": 3.0}
	t.check(b.pick_pattern(200.0) == null, "tudo em recarga: persegue")
	b.phase = 2
	b.cooldowns.clear()
	b._queued = &"charge"
	t.eq(b.pick_pattern(200.0).id, &"charge", "combo enfileirado vem primeiro (mesmo perto)")
	a.root.free()


func test_guardian_patterns_hit_and_clean_up() -> void:
	var a := _arena_root()
	var p: Player = a.player
	var b := _boss(a.root, Vector2(150, 0))
	b.health.invulnerable = false
	b._enter(BossController.State.IDLE)
	await _frames(2)
	var stomp := b.current_phase().patterns.filter(func(x: BossPattern) -> bool: return x.id == &"stomp")[0] as BossPattern
	var hp0 := p.health.health
	b._start(stomp)
	t.check(b._telegraphs.size() == 1 and b._telegraphs[0].visible, "pisão mostra o aviso")
	await _frames(int((stomp.windup + stomp.active) * 60.0) + 4)
	t.check(p.health.health < hp0, "pisão acerta quem fica dentro (%.0f -> %.0f)" % [hp0, p.health.health])
	t.eq(b._telegraphs.size(), 0, "avisos limpos ao fim")
	# quem sai do aviso não leva dano
	p.global_position = b.global_position + Vector2(stomp.radius + 120.0, 0)
	p.health.revive()
	p._iframes_left = 0.0
	p.invulnerable = false
	await _frames(int(stomp.recover * 60.0) + 70)
	b._start(stomp)
	await _frames(int((stomp.windup + stomp.active) * 60.0) + 4)
	t.eq(p.health.health, p.health.max_health, "fora do círculo: sem dano")
	# laser: aviso em cone e feixe que varre
	p.global_position = b.global_position + Vector2(300, 0)
	var laser := b.current_phase().patterns.filter(func(x: BossPattern) -> bool: return x.id == &"laser")[0] as BossPattern
	b._start(laser)
	t.eq(b._telegraphs[0].texture, Telegraph.TEX_CONE, "laser avisa em cone")
	await _frames(int(laser.windup * 60.0) + 3)
	t.eq(b._beams.size(), laser.count, "feixe ativo")
	await _frames(int(laser.active * 60.0) + 3)
	t.check(p.health.health < p.health.max_health, "feixe atravessa o jogador na varredura")
	t.eq(b._beams.size(), 0, "feixe some ao fim")
	# invocação
	var summon := b.current_phase().patterns.filter(func(x: BossPattern) -> bool: return x.id == &"summon")[0] as BossPattern
	b._start(summon)
	await _frames(int(summon.windup * 60.0) + 3)
	t.eq(b.get_tree().get_nodes_in_group(&"boss_summons").size(), summon.count, "3 drones invocados")
	a.root.free()


func test_arena_flow_and_exclusive_reward() -> void:
	_isolate_save()
	var a := _arena_root()
	var p: Player = a.player
	GameState.start_run(29)
	var arena := BossArena.new()
	a.root.add_child(arena)
	arena.setup(Vector2(2000, 0), 500.0, a.root, p, null)
	var slime: Enemy = (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate()
	slime.position = Vector2(-300, 0)
	a.root.add_child(slime)
	slime.set_physics_process(false)
	GameState.run.time = GameState.BOSS_TIME - 1.0
	await _frames(2)
	t.eq(arena.phase, BossArena.Phase.DORMANT, "antes das 11:00 o Rift está fechado")
	GameState.run.time = GameState.BOSS_TIME
	await _frames(2)
	t.eq(arena.phase, BossArena.Phase.OPEN, "às 11:00 o Rift abre")
	p.global_position = Vector2(2000, 60)
	await _frames(2)
	t.eq(arena.phase, BossArena.Phase.FIGHT, "entrar trava a arena")
	t.check(arena.boss != null and is_instance_valid(arena.boss), "chefe surge")
	t.check(arena.get_node_or_null(^"ArenaBarrier") != null, "barreira física")
	await _frames(45)
	t.check(not is_instance_valid(slime), "horda comum some")
	var b := arena.boss
	b.health.invulnerable = false
	b.health.take_damage(b.health.max_health * 10.0)
	t.check(GameState.run.boss_defeated, "chefe derrotado registrado")
	t.check(GameState.run.boss_bonus >= 40 and GameState.run.boss_bonus <= 80, "bônus 40–80 (%d)" % GameState.run.boss_bonus)
	await (Engine.get_main_loop() as SceneTree).create_timer(BossArena.VICTORY_DELAY + 0.3).timeout
	t.check(GameState.run.finished and GameState.run.victory, "vitória pela derrota do chefe")
	t.eq(int(SaveService.profile["unlocks"].get("stability_core", 0)), 1, "Núcleo de Estabilidade desbloqueado")
	t.check(GameState.run.fragments >= GameState.run.boss_bonus, "fragmentos incluem o bônus")
	(Engine.get_main_loop() as SceneTree).paused = false
	a.root.free()
	_restore_save()
