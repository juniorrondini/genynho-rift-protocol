extends Node
## Autoload `SaveService`: persistência versionada do perfil.
## Formato: `{"version": N, "profile": {...}}` em JSON.
## Escrita atômica: grava `<arquivo>.tmp`, move o atual para `.bak` e renomeia o `.tmp`.
## Leitura: arquivo principal; se ausente/corrompido, o `.bak`; senão um perfil novo.
## Migrações encadeadas `_migrate_v<N>` levam qualquer versão antiga até `VERSION`.

signal saved(path: String)
signal loaded(path: String, from_backup: bool)

const VERSION: int = 1
const DEFAULT_PATH: String = "user://save/profile.json"

var path: String = DEFAULT_PATH
var profile: Dictionary = {}


func _ready() -> void:
	profile = load_profile()


static func new_profile() -> Dictionary:
	return {
		"fragments": 0,               # moeda permanente
		"talents": {},                # id -> nível
		"unlocked_characters": ["genynho"],
		"processed_runs": [],         # run_id já creditados (recompensa aplicada uma vez)
		"stats": {"runs": 0, "best_time": 0.0, "kills": 0},
		"unlocks": {},                 # id -> quantidade (ex.: stability_core, recompensa de chefe #29)
	}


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


## Lê o perfil (principal -> backup -> novo), já migrado para a versão atual.
func load_profile() -> Dictionary:
	var main := _read(path)
	if not main.is_empty():
		profile = main
		loaded.emit(path, false)
		return profile
	var bak := _read(path + ".bak")
	if not bak.is_empty():
		profile = bak
		loaded.emit(path, true)
		return profile
	profile = new_profile()
	return profile


## Credita a recompensa de uma run uma única vez (idempotente por run_id).
func credit_run(run_id: String, fragments: int) -> bool:
	var done: Array = profile.get("processed_runs", [])
	if done.has(run_id):
		return false
	done.append(run_id)
	profile["processed_runs"] = done
	profile["fragments"] = int(profile.get("fragments", 0)) + maxi(0, fragments)
	return true


func _read(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var txt := FileAccess.get_file_as_string(p)
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("profile"):
		push_warning("SaveService: arquivo inválido %s" % p)
		return {}
	return migrate(parsed)


## Aplica migrações encadeadas e completa chaves ausentes com os valores padrão.
static func migrate(doc: Dictionary) -> Dictionary:
	var version := int(doc.get("version", 0))
	var data: Dictionary = doc["profile"]
	while version < VERSION:
		match version:
			0:
				data = _migrate_v0(data)
		version += 1
	var base := new_profile()
	for k in base:
		if not data.has(k):
			data[k] = base[k]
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
