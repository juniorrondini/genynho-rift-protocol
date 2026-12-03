extends TestCase
## Issue #33: save versionado v2 — esquema, migração v1→v2, recuperação de arquivo inválido pelo
## backup (com o principal regravado), versão futura recusada, histórico e estatísticas.

const TEST_DIR := "user://test_save"

var _keep: Array = []


func before_each() -> void:
	_clean()
	_keep = [SaveService.path, SaveService.profile]
	SaveService.path = TEST_DIR + "/profile.json"
	SaveService.profile = SaveService.new_profile()


func after_each() -> void:
	SaveService.path = _keep[0]
	SaveService.profile = _keep[1]
	_clean()


func _clean() -> void:
	var abs_dir := ProjectSettings.globalize_path(TEST_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		for f in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir.path_join(f))


func _write(p: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(p.get_base_dir()))
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_new_profile_is_valid_and_has_every_section() -> void:
	var p := SaveService.new_profile()
	t.eq(SaveService.validate(p).size(), 0, "perfil novo válido")
	for k in ["characters", "talents", "fragments", "weapons", "biomes", "achievements", "history", "stats", "ledger"]:
		t.check(p.has(k), "seção %s" % k)


func test_migration_v1_to_v2() -> void:
	var v1 := {"version": 1, "profile": {
		"fragments": 30, "talents": {"core_a": 2}, "unlocked_characters": ["genynho", "proto"],
		"processed_runs": ["r1"], "stats": {"runs": 3, "best_time": 412.5, "kills": 900},
	}}
	var out := SaveService.migrate(JSON.parse_string(JSON.stringify(v1)))   # como vem do disco
	t.eq(SaveService.validate(out).size(), 0, "migrado é válido: %s" % ", ".join(SaveService.validate(out)))
	t.check(not out.has("unlocked_characters"), "chave antiga removida")
	t.eq(out["characters"]["unlocked"], ["genynho", "proto"], "personagens preservados")
	t.eq(out["characters"]["selected"], "genynho", "selecionado = primeiro")
	t.eq(typeof(out["fragments"]), TYPE_INT, "saldo inteiro")
	t.eq(int(out["fragments"]), 30, "saldo preservado")
	t.eq((out["ledger"] as Array).size(), 1, "ledger aberto com o saldo")
	t.eq(Wallet.audit(out).size(), 0, "auditoria fecha após migrar")
	t.eq(int(out["stats"]["kills"]), 900, "estatísticas preservadas")
	t.eq(int(out["stats"]["wins"]), 0, "estatística nova preenchida")
	t.eq(int(out["talents"]["core_a"]), 2, "talentos preservados")


func test_migration_v0_chain_reaches_v2() -> void:
	var out := SaveService.migrate({"version": 0, "profile": {"currency": 5, "talents": ["x"]}})
	t.eq(SaveService.validate(out).size(), 0, "v0 → v2 válido")
	t.eq(int(out["fragments"]), 5, "moeda antiga")
	t.eq(out["characters"]["selected"], "genynho", "personagem padrão")


func test_v1_file_on_disk_loads_as_v2() -> void:
	_write(SaveService.path, JSON.stringify({"version": 1, "profile": {
		"fragments": 12, "talents": {}, "unlocked_characters": ["genynho"], "processed_runs": [],
		"stats": {"runs": 1, "best_time": 60.0, "kills": 10}}}))
	var p := SaveService.load_profile()
	t.eq(int(p["fragments"]), 12, "carregado")
	t.check(p.has("characters") and p.has("ledger"), "estrutura v2")
	t.eq(SaveService.save_profile(), OK, "regrava")
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SaveService.path))
	t.eq(int(doc["version"]), SaveService.VERSION, "gravado como v2")


func test_corrupt_main_recovers_from_backup_and_rewrites_main() -> void:
	var p := SaveService.new_profile()
	Wallet.earn(p, 7, "teste", "a")
	t.eq(SaveService.save_profile(p), OK, "1ª gravação")
	p = p.duplicate(true)
	Wallet.earn(p, 2, "teste", "b")
	t.eq(SaveService.save_profile(p), OK, "2ª gravação (a 1ª vira .bak)")
	_write(SaveService.path, "{\"version\": 2, \"profile\": {corrompido")
	var events: Array = []
	var cb := func(_p: String, from_bak: bool) -> void: events.append(from_bak)
	SaveService.recovered.connect(cb)
	var loaded := SaveService.load_profile()
	SaveService.recovered.disconnect(cb)
	t.eq(int(loaded["fragments"]), 7, "recupera do backup")
	t.eq(events, [true], "sinal de recuperação pelo backup")
	t.check(FileAccess.file_exists(SaveService.path + ".corrupt"), "arquivo ruim guardado para diagnóstico")
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(SaveService.path))
	t.check(typeof(doc) == TYPE_DICTIONARY and int(doc["profile"]["fragments"]) == 7, "principal regravado a partir do backup")
	t.eq(int(SaveService.load_profile()["fragments"]), 7, "próximo carregamento lê o principal")


func test_schema_violation_uses_backup() -> void:
	var p := SaveService.new_profile()
	p["fragments"] = 4
	SaveService.save_profile(p)
	SaveService.save_profile(p.duplicate(true))
	var bad := SaveService.new_profile()
	bad["fragments"] = "muitos"
	_write(SaveService.path, JSON.stringify({"version": 2, "profile": bad}))
	t.eq(int(SaveService.load_profile()["fragments"]), 4, "esquema inválido → backup")
	var neg := SaveService.new_profile()
	neg["fragments"] = -50
	t.check(SaveService.validate(neg).size() > 0, "saldo negativo é inválido")
	var sel := SaveService.new_profile()
	sel["characters"]["selected"] = "desconhecido"
	t.check(SaveService.validate(sel).size() > 0, "selecionado fora dos desbloqueados é inválido")


func test_both_invalid_gives_new_profile() -> void:
	_write(SaveService.path, "lixo")
	_write(SaveService.path + ".bak", "[]")
	var p := SaveService.load_profile()
	t.eq(int(p["fragments"]), 0, "perfil novo")
	t.eq(SaveService.validate(p).size(), 0, "perfil novo válido")


func test_future_version_is_not_loaded() -> void:
	var p := SaveService.new_profile()
	p["fragments"] = 99
	_write(SaveService.path, JSON.stringify({"version": SaveService.VERSION + 1, "profile": p}))
	t.eq(int(SaveService.load_profile()["fragments"]), 0, "versão futura não é lida (não corrompe dados novos)")


func test_roundtrip_all_sections() -> void:
	var p := SaveService.new_profile()
	p["talents"] = {"core_a": 3}
	p["weapons"]["unlocked"].append("nova")
	p["biomes"]["cleared"].append("forest")
	p["achievements"]["first_boss"] = 1700000000
	p["unlocks"]["stability_core"] = 1
	Wallet.earn(p, 25, "teste", "x")
	SaveService.save_profile(p)
	var back := SaveService.load_profile()
	t.eq(int(back["talents"]["core_a"]), 3, "talentos")
	t.check((back["weapons"]["unlocked"] as Array).has("nova"), "armas")
	t.eq(back["biomes"]["cleared"], ["forest"], "biomas")
	t.eq(int(back["achievements"]["first_boss"]), 1700000000, "conquistas")
	t.eq(int(back["unlocks"]["stability_core"]), 1, "desbloqueios")
	t.eq(Wallet.audit(back).size(), 0, "ledger íntegro após ida e volta")


func test_record_run_stats_and_capped_history() -> void:
	for i in SaveService.HISTORY_MAX + 5:
		SaveService.record_run("r%d" % i, {"victory": i % 2 == 0, "time": 100.0 + i, "kills": 10, "elites": 1,
				"level": 5, "run_seed": i, "fragments": 3})
	var p := SaveService.profile
	t.eq((p["history"] as Array).size(), SaveService.HISTORY_MAX, "histórico limitado")
	t.eq(p["history"][-1]["id"], "r%d" % (SaveService.HISTORY_MAX + 4), "mais recente no fim")
	t.eq(int(p["stats"]["runs"]), SaveService.HISTORY_MAX + 5, "runs")
	t.eq(int(p["stats"]["wins"]), 13, "vitórias")
	t.eq(int(p["stats"]["kills"]), 250, "abates")
	t.check(absf(float(p["stats"]["best_time"]) - 124.0) < 0.01, "melhor tempo")
