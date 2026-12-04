class_name Telemetry
extends RefCounted
## Telemetria local e opcional (Issue #45). Desligada por padrão ("game/telemetry"). Ligada, cada
## run encerrada vira uma linha JSON em `user://telemetry/runs.jsonl`, só neste computador: nada é
## enviado para lugar nenhum. Serve para comparar runs reais com o relatório de balanceamento
## (`tools/sim/balance.py`, mesmos campos principais).

const DIR: String = "user://telemetry"
const FILE: String = "runs.jsonl"

## Testes apontam para outra pasta.
static var dir_override: String = ""


static func enabled() -> bool:
	return bool(Settings.get_value("game/telemetry"))


static func path() -> String:
	return (dir_override if dir_override != "" else DIR).path_join(FILE)


## Acrescenta o resumo da run (se ligada). Retorna true se gravou.
static func record(run: GameState.RunState) -> bool:
	if not enabled() or run == null:
		return false
	var line := run.summary()
	line["level_times"] = run.level_times.duplicate()
	line["recorded_at"] = Time.get_datetime_string_from_system(true)
	line["version"] = ProjectSettings.get_setting("application/config/version", "")
	var p := path()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(p.get_base_dir()))
	var f := FileAccess.open(p, FileAccess.READ_WRITE if FileAccess.file_exists(p) else FileAccess.WRITE)
	if f == null:
		return false
	f.seek_end()
	f.store_line(JSON.stringify(line))
	return true


## Linhas gravadas (ex.: para conferir nos testes ou num script de análise).
static func read_all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(path()):
		return out
	for l in FileAccess.get_file_as_string(path()).split("\n", false):
		var d: Variant = JSON.parse_string(l)
		if d is Dictionary:
			out.append(d)
	return out
