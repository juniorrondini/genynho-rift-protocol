extends TestCase
## Issue #8: SaveService (atômico, backup, migração, idempotência), Settings, GameState,
## definições em data/ e a cena Main com SceneRouter.

const TEST_DIR := "user://test_services"


func _clean() -> void:
	var abs_dir := ProjectSettings.globalize_path(TEST_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		for f in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir.path_join(f))


func _with_path(path: String) -> Array:
	var old_save := SaveService.path
	var old_profile := SaveService.profile
	SaveService.path = path
	return [old_save, old_profile]


func _restore(saved: Array) -> void:
	SaveService.path = saved[0]
	SaveService.profile = saved[1]


func test_save_roundtrip_and_backup() -> void:
	_clean()
	var keep := _with_path(TEST_DIR + "/profile.json")
	var p := SaveService.new_profile()
	p["fragments"] = 7
	t.eq(SaveService.save_profile(p), OK, "primeira gravação")
	p = p.duplicate(true)
	p["fragments"] = 9
	t.eq(SaveService.save_profile(p), OK, "segunda gravação")
	t.check(FileAccess.file_exists(SaveService.path + ".bak"), "backup criado")
	t.check(not FileAccess.file_exists(SaveService.path + ".tmp"), "sem .tmp residual")
	t.eq(int(SaveService.load_profile()["fragments"]), 9, "lê o mais recente")
	# arquivo principal corrompido -> usa o backup
	var f := FileAccess.open(SaveService.path, FileAccess.WRITE)
	f.store_string("{corrompido")
	f.close()
	t.eq(int(SaveService.load_profile()["fragments"]), 7, "recupera do backup")
	_restore(keep)
	_clean()


func test_migration_v0() -> void:
	var doc := {"version": 0, "profile": {"currency": 42, "talents": ["core_a", "core_b"]}}
	var out := SaveService.migrate(doc)
	t.eq(int(out["fragments"]), 42, "currency -> fragments")
	t.check(not out.has("currency"), "chave antiga removida")
	t.eq(int(out["talents"]["core_b"]), 1, "talentos lista -> níveis")
	t.check(out.has("processed_runs") and out.has("stats"), "chaves novas preenchidas")


func test_run_reward_credited_once() -> void:
	var keep := _with_path(TEST_DIR + "/profile.json")
	SaveService.profile = SaveService.new_profile()
	t.check(SaveService.credit_run("run-1", 5), "primeiro crédito")
	t.check(not SaveService.credit_run("run-1", 5), "segundo crédito recusado")
	t.eq(int(SaveService.profile["fragments"]), 5, "fragmentos somados uma vez")
	_restore(keep)


func test_settings_roundtrip() -> void:
	_clean()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	var old := Settings.path
	Settings.path = TEST_DIR + "/settings.cfg"
	Settings.reset_to_defaults()
	Settings.set_value("audio/music", 0.25)
	Settings.set_value("game/screen_shake", 0.0)
	Settings.load_settings()
	t.eq(float(Settings.get_value("audio/music")), 0.25, "volume persistido")
	t.eq(float(Settings.get_value("game/screen_shake")), 0.0, "screen shake persistido")
	var bus := AudioServer.get_bus_index("Music")
	t.check(bus >= 0, "barramento Music existe")
	t.check(absf(AudioServer.get_bus_volume_db(bus) - linear_to_db(0.25)) < 0.01, "volume aplicado ao barramento")
	Settings.path = old
	Settings.load_settings()
	Settings.apply_all()
	_clean()


func test_definitions_are_valid() -> void:
	for path in ["res://data/characters/genynho.tres", "res://data/enemies/slime.tres", "res://data/weapons/pulse.tres"]:
		var res: Resource = load(path)
		t.check(res != null, "carrega " + path)
		if res != null and res.has_method("validate"):
			var errs: PackedStringArray = res.validate()
			t.check(errs.is_empty(), "%s: %s" % [path, ", ".join(errs)])
	var up := UpgradeDef.new()
	up.id = &"dmg"
	up.modifiers = {"damage_mult": 0.1}
	t.check(is_equal_approx(up.modifier_at("damage_mult", 3), 0.3), "modificador acumula por nível")
	var tal := TalentDef.new()
	tal.id = &"b"
	tal.requires = [&"a"]
	t.check(not tal.can_unlock({}, 5), "pré-requisito bloqueia")
	t.check(tal.can_unlock({&"a": 1}, 5), "pré-requisito cumprido libera")


func test_game_state_run_lifecycle() -> void:
	var keep := _with_path(TEST_DIR + "/profile.json")
	SaveService.profile = SaveService.new_profile()
	var r := GameState.start_run(1234)
	t.eq(r.run_seed, 1234, "seed registrada")
	for i in 25:
		GameState.register_kill(1)
	GameState.tick(30.0)
	GameState.end_run(false)
	t.check(not GameState.is_running(), "run encerrada")
	t.eq(int(SaveService.profile["fragments"]), 1, "25 abates -> 2 ganhos, 60% na derrota -> 1 (#31)")
	t.eq(int(SaveService.profile["stats"]["runs"]), 1, "estatística de runs")
	GameState.end_run(true)
	t.eq(int(SaveService.profile["stats"]["runs"]), 1, "encerrar de novo não credita")
	_restore(keep)
	_clean()


func test_main_scene_routes_to_screen() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Node = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame
	var router: SceneRouter = main.get_node("Router")
	t.eq(router.current_path, SceneRouter.SCREENS[&"hub"], "abre o HUB Núcleo Genesys (#36)")
	t.check(router.current != null and router.current.get_parent() == main.get_node("Screens"), "tela no container")
	var ok: bool = await router.go_to("occlusion")
	t.check(ok, "troca para a cena de oclusão")
	t.eq(router.current_path, SceneRouter.SCREENS[&"occlusion"], "tela atual após troca")
	t.check(not await router.go_to("res://nao/existe.tscn"), "cena inexistente recusada")
	main.free()
