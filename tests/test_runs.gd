extends TestCase
## Issues #31/#39: ciclo da run (estado isolado, fim por vitória/derrota, recompensa uma vez por
## run_id) e tela de fim com os mesmos valores do RunState.

const TEST_DIR := "user://test_runs"

var _keep: Array = []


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


func _play(kills: int, elites: int, seconds: float) -> void:
	for i in kills:
		GameState.register_kill(1, i < elites)
	GameState.tick(seconds)


func test_fragment_rule_victory_and_defeat() -> void:
	_isolate_save()
	GameState.start_run(11)
	_play(43, 2, 185.0)   # 4 + 2·5 + 3·2 = 20 ganhos
	t.eq(GameState.fragments_earned(), 20, "fragmentos ganhos")
	GameState.end_run(false)
	t.eq(GameState.run.fragments, 12, "derrota credita 60%")
	t.eq(int(SaveService.profile["fragments"]), 12, "perfil recebeu")
	GameState.start_run(12)
	_play(43, 2, 185.0)
	GameState.end_run(true)
	t.eq(GameState.run.fragments, 20, "vitória credita 100%")
	t.eq(int(SaveService.profile["fragments"]), 32, "soma das duas runs")
	t.eq(int(SaveService.profile["stats"]["kills"]), 86, "abates acumulados")
	_restore_save()


func test_restart_does_not_duplicate_reward() -> void:
	_isolate_save()
	var r := GameState.start_run(21)
	_play(30, 0, 60.0)
	GameState.end_run(false)
	var first := int(SaveService.profile["fragments"])
	var id := r.id
	GameState.end_run(false)
	GameState.end_run(true)
	t.eq(int(SaveService.profile["fragments"]), first, "encerrar de novo não credita")
	t.check(not SaveService.credit_run(id, 999), "mesmo run_id recusado")
	SaveService.save_profile()
	SaveService.profile = SaveService.load_profile()   # reiniciar o jogo: recarrega o perfil
	t.check(not SaveService.credit_run(id, 999), "recusado também após recarregar o perfil")
	t.eq(int(SaveService.profile["fragments"]), first, "total intacto após reiniciar")
	t.eq(int(SaveService.profile["stats"]["runs"]), 1, "uma run contada")
	var r2 := GameState.start_run(21)   # repetir a mesma seed é outra run
	t.check(r2.id != id, "nova run, novo run_id")
	_play(30, 0, 60.0)
	GameState.end_run(false)
	t.eq(int(SaveService.profile["fragments"]), first * 2, "nova run credita uma vez")
	_restore_save()


func test_run_state_is_isolated_and_cleared() -> void:
	_isolate_save()
	var a := GameState.start_run(31)
	_play(10, 1, 30.0)
	a.upgrades[&"might"] = 2
	GameState.end_run(false)
	var b := GameState.start_run(32)
	t.check(a != b, "objeto novo")
	t.eq([b.kills, b.elites, b.level, b.xp, b.time, b.upgrades.size(), b.weapons.size(), b.finished], [0, 0, 1, 0, 0.0, 0, 0, false], "nada herdado")
	GameState.clear_run()
	t.check(GameState.run == null and not GameState.is_running(), "limpa ao sair")
	_restore_save()


func test_clock_and_survival_victory() -> void:
	_isolate_save()
	GameState.start_run(41)
	GameState._process(5.0)
	t.eq(GameState.run.time, 0.0, "sem relógio ligado o tempo não anda (testes, vitrines)")
	GameState.run_clock = true
	GameState._process(5.0)
	t.near(GameState.run.time, 5.0, 0.001, "relógio da run")
	GameState.run.time = GameState.SURVIVAL_VICTORY_TIME - 0.5
	GameState._process(1.0)
	t.check(GameState.run.finished and GameState.run.victory, "sobreviver até o tempo-alvo é vitória")
	_restore_save()


func test_end_screen_values_match_run_state() -> void:
	_isolate_save()
	var tree := Engine.get_main_loop() as SceneTree
	var root := Node2D.new()
	tree.root.add_child(root)
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	root.add_child(p)
	p.inventory.add(load("res://data/weapons/orbit.tres"))
	p.inventory.add(load("res://data/weapons/orbit.tres"))
	p.stats.add(load("res://data/upgrades/might.tres"), 0)
	var screen := RunEndScreen.new()
	root.add_child(screen)
	GameState.start_run(51)
	_play(57, 1, 200.0)
	GameState.add_xp(3)
	GameState.end_run(true)
	await tree.process_frame
	t.check(screen.visible and tree.paused, "vitória abre o resumo e pausa")
	var s := GameState.run.summary()
	for k in ["victory", "time", "kills", "elites", "level", "total_xp", "fragments_earned", "fragments", "run_seed"]:
		t.eq(screen.shown[k], s[k], "%s igual ao RunState" % k)
	t.eq(screen.shown["profile_fragments"], int(SaveService.profile["fragments"]), "total do perfil")
	var levels := {}
	for w: Dictionary in screen.shown["weapons"]:
		levels[w["id"]] = w["level"]
	t.eq(levels, {&"pulse": 1, &"orbit": 2}, "armas e níveis do inventário")
	t.eq(screen.shown["upgrades"], {&"might": 1}, "melhorias escolhidas")
	screen.prepare_restart(true)
	t.eq(RunWorld.next_seed, 51, "repetir seed")
	t.check(GameState.run == null and not tree.paused, "run descartada e jogo despausado")
	screen.shown["run_seed"] = 51
	screen.prepare_restart(false)
	t.eq(RunWorld.next_seed, -1, "nova run sorteia seed")
	RunWorld.next_seed = 0
	root.free()
	_restore_save()


func test_defeat_shows_after_death() -> void:
	_isolate_save()
	var tree := Engine.get_main_loop() as SceneTree
	var root := Node2D.new()
	tree.root.add_child(root)
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	root.add_child(p)
	var screen := RunEndScreen.new()
	root.add_child(screen)
	GameState.start_run(61)
	p.health.take_damage(p.health.max_health * 2.0)
	t.check(GameState.run.finished and not GameState.run.victory, "morte do jogador encerra com derrota")
	t.check(not screen.visible, "espera a animação de morte")
	await tree.create_timer(RunEndScreen.DEFEAT_DELAY + 0.2).timeout
	t.check(screen.visible, "resumo da derrota aparece")
	t.eq(screen.shown["victory"], false, "derrota")
	tree.paused = false
	root.free()
	_restore_save()
