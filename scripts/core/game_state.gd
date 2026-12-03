extends Node
## Autoload `GameState`: estado da sessão — personagem escolhido e a run em andamento.
## Sem lógica de apresentação; sistemas reagem pelos sinais do EventBus.

const DEFAULT_CHARACTER := "res://data/characters/genynho.tres"
const XP_CURVE := "res://data/progression/xp_curve.tres"

var character: CharacterDef
var xp_curve: XpCurve
var run: RunState = null


class RunState:
	extends RefCounted
	var id: String = ""
	var run_seed: int = 0
	var time: float = 0.0
	var kills: int = 0
	var level: int = 1
	var xp: int = 0          ## XP dentro do nível atual
	var total_xp: int = 0
	var fragments: int = 0
	var finished: bool = false
	var victory: bool = false


func _ready() -> void:
	character = load(DEFAULT_CHARACTER) as CharacterDef
	xp_curve = load(XP_CURVE) as XpCurve


## Inicia uma run. `run_seed` 0 gera uma seed aleatória (registrada para reprodução).
func start_run(run_seed: int = 0) -> RunState:
	run = RunState.new()
	run.run_seed = run_seed if run_seed != 0 else (randi() | 1)
	run.id = "%d-%d" % [Time.get_unix_time_from_system(), run.run_seed]
	EventBus.run_started.emit(run.run_seed)
	EventBus.xp_changed.emit(0, xp_to_next(), 1)
	return run


func is_running() -> bool:
	return run != null and not run.finished


func tick(delta: float) -> void:
	if is_running():
		run.time += delta


## Conta o abate. O XP do inimigo vira fragmentos no chão e só entra ao ser coletado (add_xp).
func register_kill(_xp_value: int = 0) -> void:
	if not is_running():
		return
	run.kills += 1


func xp_to_next() -> int:
	return xp_curve.xp_to_next(run.level if run != null else 1)


## Soma XP coletado; sobe quantos níveis couberem. Retorna os níveis ganhos.
func add_xp(amount: int) -> int:
	if not is_running() or amount <= 0:
		return 0
	run.xp += amount
	run.total_xp += amount
	var gained := 0
	var need := xp_to_next()
	while need > 0 and run.xp >= need:
		run.xp -= need
		run.level += 1
		gained += 1
		EventBus.level_up.emit(run.level)
		need = xp_to_next()
	EventBus.xp_changed.emit(run.xp, need, run.level)
	return gained


## Encerra a run e credita a recompensa permanente uma única vez (SaveService.credit_run).
func end_run(victory: bool) -> void:
	if not is_running():
		return
	run.finished = true
	run.victory = victory
	run.fragments = run.kills / 10 + (25 if victory else 0)
	if SaveService.credit_run(run.id, run.fragments):
		var stats: Dictionary = SaveService.profile["stats"]
		stats["runs"] = int(stats.get("runs", 0)) + 1
		stats["kills"] = int(stats.get("kills", 0)) + run.kills
		stats["best_time"] = maxf(float(stats.get("best_time", 0.0)), run.time)
		SaveService.save_profile()
	EventBus.run_ended.emit(victory, run.time, run.kills)
