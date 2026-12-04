extends Node
## Autoload `GameState`: estado da sessão — personagem escolhido e a run em andamento.
## Sem lógica de apresentação; sistemas reagem pelos sinais do EventBus.

const DEFAULT_CHARACTER := "res://data/characters/genynho.tres"
const XP_CURVE := "res://data/progression/xp_curve.tres"
## Desestabilização (GDD §3.1): o Rift abre a arena do chefe neste tempo de run. A vitória vem da
## derrota do chefe (#29).
const BOSS_TIME: float = 660.0
## Fragmentos de Núcleo (GDD §10): por abate, por elite e por minuto sobrevivido.
const FRAGMENTS_PER_KILLS: int = 10        ## 1 fragmento a cada N abates
const FRAGMENTS_PER_ELITE: int = 5
const FRAGMENTS_PER_MINUTE: int = 2
## Fração creditada na derrota (100 % na vitória).
const DEFEAT_KEEP: float = 0.6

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
	var elites: int = 0
	var fragments: int = 0          ## creditados no fim (após a regra de vitória/derrota)
	var fragments_earned: int = 0   ## ganhos na run, antes da regra
	var finished: bool = false
	var victory: bool = false
	var credited: bool = false      ## a recompensa entrou no perfil nesta run (não em repetição)
	var boss_defeated: bool = false
	var boss_bonus: int = 0         ## fragmentos extras do chefe (recompensa exclusiva, GDD §9)
	var chest_fragments: int = 0    ## fragmentos de baús épicos (#27/#30)
	var chests: int = 0             ## baús abertos
	var events: int = 0             ## eventos concluídos (#30)
	var blessings: Array[StringName] = []   ## bênçãos do Terminal antigo (#30)
	var unlocks: Array[StringName] = []   ## desbloqueios ganhos (ex.: stability_core)
	## [{id, icon, level}] — armas no fim da run (fotografia do inventário do jogador)
	var weapons: Array = []
	## id da melhoria -> vezes escolhida (fotografia de Player.stats no fim da run)
	var upgrades: Dictionary = {}
	## Tempo de jogo (s) de cada subida de nível (#45: curva de nível na telemetria/simulação).
	var level_times: Array[float] = []
	## Bioma da run (#49) e o bioma liberado por esta vitória (exibido na tela de fim).
	var biome: StringName = &"forest"
	var biome_unlocked: StringName = &""
	## Multiplicador de XP da zona onde o jogador está (anomalia das ruínas, #49).
	var zone_xp_mult: float = 1.0

	## Resumo para a tela de fim (Issue #39): os valores exibidos vêm daqui.
	## Multiplicadores dos atributos do jogador (#23): ganho de XP e de fragmentos.
	var xp_mult: float = 1.0
	var fragment_mult: float = 1.0
	var _xp_carry: float = 0.0

	func summary() -> Dictionary:
		return {
			"victory": victory, "time": time, "kills": kills, "elites": elites, "level": level,
			"total_xp": total_xp, "weapons": weapons.duplicate(true), "upgrades": upgrades.duplicate(),
			"fragments_earned": fragments_earned, "fragments": fragments, "run_seed": run_seed,
			"boss_defeated": boss_defeated, "boss_bonus": boss_bonus, "unlocks": unlocks.duplicate(),
			"chests": chests, "chest_fragments": chest_fragments, "events": events,
			"blessings": blessings.duplicate(), "biome": String(biome), "biome_unlocked": String(biome_unlocked),
		}


func _ready() -> void:
	character = load(DEFAULT_CHARACTER) as CharacterDef
	xp_curve = load(XP_CURVE) as XpCurve
	EventBus.player_died.connect(func() -> void: end_run(false))


func _process(delta: float) -> void:
	# pausável: o tempo da run para com a árvore pausada (level up, pausa)
	if is_running() and run_clock:
		tick(delta)


## Liga o relógio da run (as cenas de run ligam; testes avançam o tempo à mão com `tick`).
var run_clock: bool = false


## Copia armas e melhorias do jogador para o RunState (fotografia do fim da run).
func _snapshot_player() -> void:
	var p := get_tree().get_first_node_in_group(&"player") as Player if is_inside_tree() else null
	if p == null:
		return
	run.weapons.clear()
	if p.inventory != null:
		for s in p.inventory.slots:
			var w: WeaponDef = s["base"]
			run.weapons.append({"id": w.id, "icon": w.icon, "level": int(s["level"])})
	run.upgrades = p.stats.levels.duplicate()


## Inicia uma run. `run_seed` 0 gera uma seed aleatória (registrada para reprodução).
func start_run(run_seed: int = 0, biome: StringName = &"forest") -> RunState:
	run = RunState.new()
	run.biome = biome
	run_clock = false
	run.run_seed = run_seed if run_seed != 0 else (randi() | 1)
	# único mesmo repetindo a seed no mesmo segundo ("Repetir seed"): recompensa uma vez por run
	run.id = "%d-%d-%08x" % [Time.get_unix_time_from_system(), run.run_seed, randi()]
	EventBus.run_started.emit(run.run_seed)
	EventBus.xp_changed.emit(0, xp_to_next(), 1)
	return run


func is_running() -> bool:
	return run != null and not run.finished


func tick(delta: float) -> void:
	if is_running():
		run.time += delta


## Conta o abate. O XP do inimigo vira fragmentos no chão e só entra ao ser coletado (add_xp).
func register_kill(_xp_value: int = 0, elite: bool = false) -> void:
	if not is_running():
		return
	run.kills += 1
	if elite:
		run.elites += 1


## Fragmentos ganhos até agora (antes da regra de vitória/derrota).
func fragments_earned() -> int:
	if run == null:
		return 0
	var base := run.kills / FRAGMENTS_PER_KILLS + run.elites * FRAGMENTS_PER_ELITE \
			+ int(run.time / 60.0) * FRAGMENTS_PER_MINUTE + run.boss_bonus + run.chest_fragments
	return floori(base * run.fragment_mult)


## Chefe derrotado: fragmentos extras sorteados na faixa do chefe e o desbloqueio exclusivo.
func register_boss_defeat(def: BossDef, rng: RandomNumberGenerator) -> void:
	if not is_running() or run.boss_defeated:
		return
	run.boss_defeated = true
	run.boss_bonus = rng.randi_range(def.reward_fragments_min, def.reward_fragments_max)
	if def.reward_unlock != &"":
		run.unlocks.append(def.reward_unlock)


## Fragmentos creditados ao encerrar com `victory`.
func fragments_for(victory: bool) -> int:
	var e := fragments_earned()
	return e if victory else floori(e * DEFEAT_KEEP)


func xp_to_next() -> int:
	return xp_curve.xp_to_next(run.level if run != null else 1)


## Soma XP coletado; sobe quantos níveis couberem. Retorna os níveis ganhos.
func add_xp(amount: int) -> int:
	if not is_running() or amount <= 0:
		return 0
	# ganho de XP (#23): fração guardada para não perder XP no arredondamento
	var scaled := amount * run.xp_mult * run.zone_xp_mult + run._xp_carry
	amount = floori(scaled)
	run._xp_carry = scaled - amount
	run.xp += amount
	run.total_xp += amount
	var gained := 0
	var need := xp_to_next()
	while need > 0 and run.xp >= need:
		run.xp -= need
		run.level += 1
		run.level_times.append(snappedf(run.time, 0.1))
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
	_snapshot_player()
	run.fragments_earned = fragments_earned()
	run.fragments = fragments_for(victory)
	run.credited = SaveService.credit_run(run.id, run.fragments)
	if victory and run.boss_defeated:   # bioma vencido: libera o próximo (#49), mesmo em repetição
		run.biome_unlocked = BiomeDef.register_clear(SaveService.profile, run.biome)
		SaveService.save_profile()
	if run.credited:
		var unlocks: Dictionary = SaveService.profile.get("unlocks", {})
		for u in run.unlocks:
			unlocks[String(u)] = int(unlocks.get(String(u), 0)) + 1
		SaveService.profile["unlocks"] = unlocks
		SaveService.record_run(run.id, run.summary())
		SaveService.save_profile()
	Telemetry.record(run)   # opcional, local (#45)
	EventBus.run_ended.emit(victory, run.time, run.kills)


## Descarta a run encerrada (estado temporário isolado: nada dela passa para a próxima).
func clear_run() -> void:
	run = null
	run_clock = false
