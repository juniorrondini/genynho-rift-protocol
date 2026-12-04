extends TestCase
## Issue #45: simulador de runs (perfis de talentos, heurística do bot), telemetria local opcional
## e metas de balanceamento do último relatório (`data/balance/summary.json`).

const TEST_DIR := "user://test_telemetry"


func after_each() -> void:
	Settings.set_value("game/telemetry", false, false)
	Telemetry.dir_override = ""
	var abs_dir := ProjectSettings.globalize_path(TEST_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		for f in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir.path_join(f))
	GameState.clear_run()


func test_telemetry_is_opt_in_and_local() -> void:
	Telemetry.dir_override = TEST_DIR
	t.eq(bool(Settings.DEFAULTS["game/telemetry"]), false, "desligada por padrão")
	var run := GameState.RunState.new()
	run.time = 600.0
	run.level = 9
	run.level_times = [30.0, 75.5]
	t.check(not Telemetry.record(run), "desligada: não grava")
	t.check(not FileAccess.file_exists(Telemetry.path()), "nenhum arquivo")
	Settings.set_value("game/telemetry", true, false)
	t.check(Telemetry.record(run), "ligada: grava")
	run.level = 11
	Telemetry.record(run)
	var lines := Telemetry.read_all()
	t.eq(lines.size(), 2, "uma linha por run (acrescenta)")
	t.eq(int(lines[1]["level"]), 11, "resumo da run")
	t.eq((lines[0]["level_times"] as Array).size(), 2, "curva de nível junto")
	t.check(Telemetry.path().begins_with("user://"), "só no disco local do jogador")


func test_level_times_recorded_by_game_state() -> void:
	GameState.start_run(5)
	GameState.run.time = 42.0
	GameState.add_xp(GameState.xp_to_next())
	t.eq(GameState.run.level_times.size(), 1, "subida registrada")
	t.near(GameState.run.level_times[0], 42.0, 0.01, "no tempo de jogo")


func test_sim_profiles_invest_within_budget() -> void:
	var sim: Script = load("res://tools/sim/run_sim.gd")
	for prof: String in ["veterano", "mestre"]:
		var p := SaveService.new_profile()
		var budget := int((sim.get_script_constant_map()["PROFILES"] as Dictionary)[prof])
		sim.call(&"invest", p, budget)
		var spent := TalentTree.spent(p)
		t.check(spent > 0 and spent <= budget, "%s: %d de %d investidos" % [prof, spent, budget])
		t.check(Wallet.balance(p) < 25, "%s: sobra menos que um talento (%d)" % [prof, Wallet.balance(p)])
	var empty := SaveService.new_profile()
	sim.call(&"invest", empty, 0)
	t.eq(TalentTree.spent(empty), 0, "novato: nenhum talento")


func test_bot_prefers_evolution_then_new_weapon() -> void:
	var bot: Node = (load("res://tools/sim/run_bot.gd") as GDScript).new()
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(p)   # o inventário nasce no _ready
	bot.set(&"player", p)
	var cards := [
		{"kind": UpgradeDrafter.Kind.UPGRADE, "rarity": 3},
		{"kind": UpgradeDrafter.Kind.NEW_WEAPON},
		{"kind": UpgradeDrafter.Kind.EVOLUTION},
	]
	t.eq(int(bot.call(&"pick", cards)), 2, "evolução primeiro")
	cards.pop_back()
	t.eq(int(bot.call(&"pick", cards)), 1, "arma nova com menos de 3 armas")
	p.free()
	bot.free()


func test_latest_balance_report_meets_targets() -> void:
	var path := "res://data/balance/summary.json"
	t.check(FileAccess.file_exists(path), "relatório gerado por tools/sim/balance.py")
	if not FileAccess.file_exists(path):
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var targets: Dictionary = data["targets"]
	var profiles: Dictionary = data["profiles"]
	for prof: String in ["novato", "veterano", "mestre"]:
		t.check(profiles.has(prof), "perfil %s simulado" % prof)
		if not profiles.has(prof):
			continue
		var s: Dictionary = profiles[prof]
		var band: Array = targets["win_rate"][prof]
		t.check(int(s["runs"]) >= 8, "%s: amostra de %d runs" % [prof, int(s["runs"])])
		t.check(float(s["win_rate"]) >= float(band[0]) and float(s["win_rate"]) <= float(band[1]),
				"%s: vitória %.0f %% na meta %s" % [prof, float(s["win_rate"]) * 100.0, band])
		if s["duration_win_min_median"] != null:
			var d := float(s["duration_win_min_median"])
			var dur: Array = targets["duration_min"]
			t.check(d >= float(dur[0]) and d <= float(dur[1]), "%s: run vencida em %.1f min (meta %s)" % [prof, d, dur])
