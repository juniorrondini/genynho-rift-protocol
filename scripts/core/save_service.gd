extends Node
## Autoload `SaveService`: persistência versionada do perfil (Issues #8, #33).
## Formato: `{"version": N, "profile": {...}}` em JSON, em `user://save/profile.json`.
## Escrita atômica: grava `<arquivo>.tmp`, move o atual para `.bak` e renomeia o `.tmp`.
## Leitura: arquivo principal; se ausente, corrompido ou fora do esquema, o `.bak` (e o principal é
## regravado a partir dele); senão um perfil novo. Migrações encadeadas `_migrate_v<N>` levam
## qualquer versão antiga até `VERSION`; `validate` confere o esquema depois da migração.
## As configurações (áudio, vídeo, controles) ficam no `Settings` (`user://settings.cfg`), separadas
## do progresso: apagar o perfil não apaga as preferências.

signal saved(path: String)
signal loaded(path: String, from_backup: bool)
## O arquivo principal estava inválido e o perfil veio do backup (ou foi recriado).
signal recovered(path: String, from_backup: bool)

const VERSION: int = 2
const DEFAULT_PATH: String = "user://save/profile.json"
## Histórico: últimas runs guardadas no perfil.
const HISTORY_MAX: int = 20

## Esquema da v2: chave -> tipo esperado (validado ao carregar).
const SCHEMA := {
	"fragments": TYPE_INT,
	"talents": TYPE_DICTIONARY,
	"characters": TYPE_DICTIONARY,
	"weapons": TYPE_DICTIONARY,
	"biomes": TYPE_DICTIONARY,
	"achievements": TYPE_DICTIONARY,
	"unlocks": TYPE_DICTIONARY,
	"history": TYPE_ARRAY,
	"stats": TYPE_DICTIONARY,
	"processed_runs": TYPE_ARRAY,
	"ledger": TYPE_ARRAY,
}

var path: String = DEFAULT_PATH
var profile: Dictionary = {}


func _ready() -> void:
	_debug_profile_args()
	profile = load_profile()
	for a in OS.get_cmdline_user_args():
		if a == "--profile-reset" and path != DEFAULT_PATH:
			profile = new_profile()
		elif a.begins_with("--grant-fragments=") and path != DEFAULT_PATH:
			var n := int(a.get_slice("=", 1))
			Wallet.earn(profile, n, "debug", "grant:%d:%d" % [n, Time.get_ticks_usec()])
	if path != DEFAULT_PATH:
		save_profile()


## Debug/evidência: `--profile=<nome>` usa um perfil à parte (user://save/profile_<nome>.json),
## sem tocar no perfil do jogador; só nele valem `--profile-reset` e `--grant-fragments=N`.
func _debug_profile_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--profile="):
			path = "user://save/profile_%s.json" % a.get_slice("=", 1).validate_filename()


static func new_profile() -> Dictionary:
	return {
		"fragments": 0,                # moeda permanente (saldo; o ledger explica cada mudança)
		"talents": {},                 # id -> nível
		"characters": {"unlocked": ["genynho"], "selected": "genynho"},
		"weapons": {"unlocked": ["pulse", "orbit", "chain"]},
		"biomes": {"unlocked": ["forest"], "cleared": []},
		"achievements": {},            # id -> data (unix) da conquista
		"unlocks": {},                 # id -> quantidade (ex.: stability_core, recompensa de chefe #29)
		"history": [],                 # últimas HISTORY_MAX runs (resumo)
		"stats": new_stats(),
		"processed_runs": [],          # run_id já creditados (recompensa aplicada uma vez)
		"ledger": [],                  # lançamentos da carteira (Wallet, #32)
	}


static func new_stats() -> Dictionary:
	return {"runs": 0, "wins": 0, "best_time": 0.0, "kills": 0, "elites": 0, "bosses": 0, "play_time": 0.0,
			"respecs": 0}


## Grava o perfil atual de forma atômica. Retorna OK ou o código de erro.
func save_profile(data: Dictionary = profile) -> Error:
	var dir := path.get_base_dir()
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	if err != OK and err != ERR_ALREADY_EXISTS:
		return err
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify({"version": VERSION, "profile": data}, "\t"))
	f.close()
	if FileAccess.file_exists(path):
		var bak := path + ".bak"
		if FileAccess.file_exists(bak):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(bak))
		err = DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(bak))
		if err != OK:
			return err
	err = DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	if err == OK:
		profile = data
		saved.emit(path)
	return err


## Lê o perfil (principal -> backup -> novo), já migrado e validado.
## Se o principal está inválido e o backup é bom, o principal é regravado a partir do backup.
func load_profile() -> Dictionary:
	var main := _read(path)
	if not main.is_empty():
		profile = main
		loaded.emit(path, false)
		return profile
	var main_existed := FileAccess.file_exists(path)
	var bak := _read(path + ".bak")
	if not bak.is_empty():
		profile = bak
		if main_existed:
			_quarantine(path)
			_write_main_only(bak)
			recovered.emit(path, true)
		loaded.emit(path, true)
		return profile
	if main_existed:
		_quarantine(path)
		recovered.emit(path, false)
	profile = new_profile()
	return profile


## Credita a recompensa de uma run uma única vez (idempotente por run_id). Lança no ledger.
func credit_run(run_id: String, fragments: int) -> bool:
	var done: Array = profile.get("processed_runs", [])
	if done.has(run_id):
		return false
	done.append(run_id)
	profile["processed_runs"] = done
	Wallet.earn(profile, maxi(0, fragments), "run", run_id)
	return true


## Estatísticas e histórico de uma run encerrada (chamado uma vez, junto com o crédito).
func record_run(run_id: String, summary: Dictionary) -> void:
	var stats: Dictionary = profile.get("stats", new_stats())
	stats["runs"] = int(stats.get("runs", 0)) + 1
	if bool(summary.get("victory", false)):
		stats["wins"] = int(stats.get("wins", 0)) + 1
	stats["kills"] = int(stats.get("kills", 0)) + int(summary.get("kills", 0))
	stats["elites"] = int(stats.get("elites", 0)) + int(summary.get("elites", 0))
	if bool(summary.get("boss_defeated", false)):
		stats["bosses"] = int(stats.get("bosses", 0)) + 1
	stats["best_time"] = maxf(float(stats.get("best_time", 0.0)), float(summary.get("time", 0.0)))
	stats["play_time"] = float(stats.get("play_time", 0.0)) + float(summary.get("time", 0.0))
	profile["stats"] = stats
	var history: Array = profile.get("history", [])
	history.append({
		"id": run_id, "date": int(Time.get_unix_time_from_system()),
		"victory": bool(summary.get("victory", false)), "time": snappedf(float(summary.get("time", 0.0)), 0.1),
		"kills": int(summary.get("kills", 0)), "level": int(summary.get("level", 1)),
		"seed": int(summary.get("run_seed", 0)), "fragments": int(summary.get("fragments", 0)),
	})
	while history.size() > HISTORY_MAX:
		history.pop_front()
	profile["history"] = history


func _read(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var txt := FileAccess.get_file_as_string(p)
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("profile") \
			or typeof(parsed["profile"]) != TYPE_DICTIONARY:
		push_warning("SaveService: arquivo inválido %s" % p)
		return {}
	if int(parsed.get("version", 0)) > VERSION:
		push_warning("SaveService: versão %s mais nova que a do jogo (%d) em %s" % [parsed.get("version"), VERSION, p])
		return {}
	var data := migrate(parsed)
	var errors := validate(data)
	if not errors.is_empty():
		push_warning("SaveService: esquema inválido em %s: %s" % [p, ", ".join(errors)])
		return {}
	return data


## Guarda o arquivo inválido como `<arquivo>.corrupt` (para diagnóstico) em vez de apagá-lo.
func _quarantine(p: String) -> void:
	var bad := ProjectSettings.globalize_path(p + ".corrupt")
	if FileAccess.file_exists(p + ".corrupt"):
		DirAccess.remove_absolute(bad)
	DirAccess.rename_absolute(ProjectSettings.globalize_path(p), bad)


## Regrava só o principal (sem girar o backup, que é a cópia boa).
func _write_main_only(data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"version": VERSION, "profile": data}, "\t"))
		f.close()


## Erros de esquema (vazio = válido). JSON guarda números como float: inteiros são aceitos se
## não têm parte fracionária.
static func validate(data: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in SCHEMA:
		if not data.has(key):
			errors.append("falta %s" % key)
			continue
		var want: int = SCHEMA[key]
		var v: Variant = data[key]
		var ok := typeof(v) == want
		if want == TYPE_INT and typeof(v) == TYPE_FLOAT:
			ok = is_equal_approx(float(v), roundf(float(v)))
		if not ok:
			errors.append("%s: tipo %s" % [key, type_string(typeof(v))])
	if errors.is_empty():
		if int(data["fragments"]) < 0:
			errors.append("fragments negativo")
		var chars: Dictionary = data["characters"]
		if typeof(chars.get("unlocked")) != TYPE_ARRAY or not (chars["unlocked"] as Array).has(chars.get("selected")):
			errors.append("characters.selected fora de unlocked")
		for k: String in ["runs", "wins", "kills"]:
			if float(data["stats"].get(k, 0)) < 0.0:
				errors.append("stats.%s negativo" % k)
	return errors


## Aplica migrações encadeadas e completa chaves ausentes com os valores padrão.
static func migrate(doc: Dictionary) -> Dictionary:
	var version := int(doc.get("version", 0))
	var data: Dictionary = doc["profile"]
	while version < VERSION:
		match version:
			0:
				data = _migrate_v0(data)
			1:
				data = _migrate_v1(data)
		version += 1
	var base := new_profile()
	for k in base:
		if not data.has(k):
			data[k] = base[k]
	if typeof(data["stats"]) == TYPE_DICTIONARY:
		var stats_base := new_stats()
		for k in stats_base:
			if not data["stats"].has(k):
				data["stats"][k] = stats_base[k]
	if typeof(data["fragments"]) == TYPE_FLOAT and is_equal_approx(data["fragments"], roundf(data["fragments"])):
		data["fragments"] = int(data["fragments"])
	return data


## v0 (protótipo): "currency" virou "fragments"; talentos eram lista de ids (nível 1).
static func _migrate_v0(data: Dictionary) -> Dictionary:
	if data.has("currency"):
		data["fragments"] = int(data["currency"])
		data.erase("currency")
	if typeof(data.get("talents")) == TYPE_ARRAY:
		var ranks := {}
		for t in data["talents"]:
			ranks[str(t)] = 1
		data["talents"] = ranks
	return data


## v1 -> v2 (#33): "unlocked_characters" virou "characters" {unlocked, selected}; o saldo existente
## abre o ledger da carteira (#32) para a soma dos lançamentos bater com o saldo.
static func _migrate_v1(data: Dictionary) -> Dictionary:
	var unlocked: Array = data.get("unlocked_characters", ["genynho"])
	if unlocked.is_empty():
		unlocked = ["genynho"]
	data["characters"] = {"unlocked": unlocked, "selected": unlocked[0]}
	data.erase("unlocked_characters")
	var balance := int(data.get("fragments", 0))
	data["fragments"] = balance
	data["ledger"] = [Wallet.entry("opening", balance, "migração v1", "", balance)] if balance > 0 else []
	return data
