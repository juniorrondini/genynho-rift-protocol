class_name WaveTable
extends Resource
## Tabela de ondas de um bioma (Issue #20, dados em `data/spawning/`).
##
## Orçamento de ameaça por minuto: `rate(m) = budget_base + budget_growth · m^budget_exponent`
## (m = minutos de run). O SpawnDirector acumula a integral disso e gasta em grupos (`groups`).
## Elites surgem por tempo, fora do orçamento. `max_alive` limita as entidades vivas.

@export_group("Orçamento")
@export var budget_base: float = 14.0
@export var budget_growth: float = 9.0
@export var budget_exponent: float = 1.3
## Crédito inicial: o primeiro grupo surge logo no começo.
@export var start_credit: float = 8.0
## Crédito máximo guardado, em minutos de orçamento (e nunca abaixo do grupo mais caro elegível):
## quando o limite de entidades segura o spawn, o excedente se perde em vez de virar uma avalanche.
@export var bank_minutes: float = 0.5
## Intervalo (s) entre decisões do diretor.
@export var spawn_interval: float = 0.5
@export var max_alive: int = 140

@export_group("Grupos")
@export var groups: Array[SpawnGroup] = []

@export_group("Elites")
@export var elite_start: float = 240.0
@export var elite_interval: float = 75.0
@export var elite_pool: Array[EnemyDef] = []
@export var elite_health_mult: float = 6.0
@export var elite_damage_mult: float = 1.5
@export var elite_speed_mult: float = 1.1
@export var elite_xp_mult: int = 15
@export var elite_scale: float = 1.4
## Afixos sorteados para cada elite (#27): 1 até `elite_double_affix_time`, 2 depois.
@export var elite_affix_pool: Array[AffixDef] = []
@export var elite_double_affix_time: float = 480.0


## Ameaça por minuto no instante `t` (s).
func budget_rate(t: float) -> float:
	return budget_base + budget_growth * pow(maxf(t, 0.0) / 60.0, budget_exponent)


## Orçamento acumulado de 0 a `t` (s): integral fechada de `budget_rate`.
func budget_total(t: float) -> float:
	var m := maxf(t, 0.0) / 60.0
	return budget_base * m + budget_growth * pow(m, budget_exponent + 1.0) / (budget_exponent + 1.0)


func eligible(t: float) -> Array[SpawnGroup]:
	var out: Array[SpawnGroup] = []
	for g in groups:
		if g.is_eligible(t):
			out.append(g)
	return out


## Limite do crédito guardado no instante `t`.
func bank_limit(t: float) -> float:
	var top := 0.0
	for g in eligible(t):
		top = maxf(top, g.cost())
	return maxf(budget_rate(t) * bank_minutes, top)


## Quantos afixos um elite recebe no tempo `t` (s).
func affix_count(t: float) -> int:
	if elite_affix_pool.is_empty():
		return 0
	return mini(2 if t >= elite_double_affix_time else 1, elite_affix_pool.size())


## Sorteia `n` afixos distintos do pool.
func roll_affixes(n: int, rng: RandomNumberGenerator) -> Array[AffixDef]:
	var pool := elite_affix_pool.duplicate()
	var out: Array[AffixDef] = []
	for k in mini(n, pool.size()):
		out.append(pool.pop_at(rng.randi() % pool.size()))
	return out


## Variante elite de `base`: mais vida, dano, velocidade e XP; maior; A* próprio; aura.
## `affixes` (#27) multiplicam vida, velocidade e recarga nesta cópia.
func make_elite(base: EnemyDef, affixes: Array[AffixDef] = []) -> EnemyDef:
	var d := base.duplicate() as EnemyDef
	d.elite = true
	d.max_health = base.max_health * elite_health_mult
	d.contact_damage = base.contact_damage * elite_damage_mult
	d.move_speed = base.move_speed * elite_speed_mult
	d.xp_value = base.xp_value * elite_xp_mult
	d.visual_scale = base.visual_scale * elite_scale
	d.radius = base.radius * elite_scale
	d.hurt_radius = base.hurt_radius * elite_scale
	d.hurt_height = base.hurt_height * elite_scale
	d.sprite_offset = base.sprite_offset * elite_scale
	d.super_armor = true
	d.individual_path = true
	d.threat = base.threat * elite_health_mult
	d.affixes = affixes.duplicate()
	for a in affixes:
		d.max_health *= a.health_mult
		d.move_speed *= a.speed_mult
		d.attack_cooldown *= a.cooldown_mult
	return d


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if budget_base <= 0.0 or budget_growth < 0.0 or budget_exponent < 1.0:
		errs.append("curva de orçamento inválida (base > 0, growth ≥ 0, exponent ≥ 1)")
	if spawn_interval <= 0.0 or max_alive <= 0:
		errs.append("spawn_interval e max_alive devem ser > 0")
	if groups.is_empty():
		errs.append("sem grupos")
	elif eligible(0.0).is_empty():
		errs.append("nenhum grupo elegível no início da run")
	for g in groups:
		for e in g.validate():
			errs.append(e)
		if g.size() > max_alive:
			errs.append("%s: maior que max_alive" % g.id)
	if elite_pool.is_empty():
		errs.append("elite_pool vazio")
	for a in elite_affix_pool:
		errs.append_array(a.validate())
	if elite_interval <= 0.0:
		errs.append("elite_interval deve ser > 0")
	return errs
