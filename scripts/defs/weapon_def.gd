class_name WeaponDef
extends Resource
## Definição de arma/ataque (dados em `data/weapons/*.tres`).

@export var id: StringName = &""
@export var name_key: String = ""
@export var damage: float = 10.0
@export var cooldown: float = 0.6            ## segundos entre disparos
@export var projectile_speed: float = 720.0  ## px/s; 0 = corpo a corpo
@export var range_px: float = 520.0
@export var pierce: int = 0                  ## inimigos atravessados além do primeiro
@export var knockback: float = 120.0
@export var icon: Texture2D
## Texto curto da arma (cartas de melhoria e HUD).
@export var description: String = ""

## Padrão de ataque (Issue #24): projétil disparado, orbes em volta do jogador, raio que salta.
enum Pattern { PROJECTILE, ORBIT, CHAIN, VORTEX }
@export var pattern: Pattern = Pattern.PROJECTILE
## Projéteis por disparo (em leque de `spread_deg`), orbes em volta ou alvos do raio.
@export var count: int = 1
@export var spread_deg: float = 14.0
## Níveis 2..5 (cumulativos). Nível 1 = valores base.
@export var levels: Array[WeaponLevel] = []

@export_group("Órbita")
@export var orbit_radius: float = 110.0
@export var orbit_speed_deg: float = 170.0
## Intervalo mínimo entre acertos do mesmo orbe no mesmo inimigo.
@export var orbit_hit_interval: float = 0.45

@export_group("Raio encadeado")
## Distância (chão) de cada salto entre alvos; `range_px` é o alcance do primeiro.
@export var chain_range: float = 260.0

@export_group("Dano")
@export var damage_type: Damage.Type = Damage.Type.ENERGY
@export_range(0.0, 1.0) var crit_chance: float = 0.0
@export var crit_mult: float = 1.5

@export_group("Projétil")
## Visual do ProjectilePool (`pulse`, `spore`).
@export var projectile_visual: StringName = &"pulse"
@export var projectile_radius: float = 13.0
## Ricochetes: ao acertar, segue para o alvo mais próximo ainda não atingido dentro de `bounce_range`.
@export var bounces: int = 0
@export var bounce_range: float = 260.0
## Fragmentação: ao terminar num acerto, solta `split_count` fragmentos em leque de `split_angle_deg`.
@export var split_count: int = 0
@export var split_angle_deg: float = 70.0
@export var split_damage_scale: float = 0.5
@export var split_range: float = 220.0
## Teleguiado: giro máximo (graus/s) em direção ao alvo mais próximo dentro de `homing_range`.
@export var homing_turn_deg: float = 0.0
@export var homing_range: float = 320.0

@export_group("Evolução (#26)")
## Tempestade de Íons: descarga em área em cada alvo do raio (`storm_damage_scale` do dano).
@export var storm_radius: float = 0.0
@export var storm_damage_scale: float = 0.5
## Coroa Solar: acertos dos orbes incendeiam (dano por segundo por `ignite_time` s).
@export var ignite_dps: float = 0.0
@export var ignite_time: float = 0.0
## Singularidade (padrão VORTEX): raio de atração no chão, força, duração e dano periódico;
## `damage` é o da implosão no fim.
@export var vortex_radius: float = 0.0
@export var vortex_pull: float = 0.0
@export var vortex_duration: float = 0.0
@export var vortex_tick: float = 0.25
@export var vortex_tick_damage: float = 0.0


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("id vazio")
	if damage <= 0.0:
		errs.append("%s: damage deve ser > 0" % id)
	if cooldown <= 0.0:
		errs.append("%s: cooldown deve ser > 0" % id)
	if range_px <= 0.0:
		errs.append("%s: range_px deve ser > 0" % id)
	if count < 1:
		errs.append("%s: count deve ser >= 1" % id)
	for lv in levels:
		if lv == null or lv.description == "":
			errs.append("%s: nível sem descrição" % id)
	if pattern == Pattern.PROJECTILE and projectile_speed > 0.0 and not ProjectileVisuals.ALL.has(projectile_visual):
		errs.append("%s: visual de projétil desconhecido %s" % [id, projectile_visual])
	if pierce < 0 or bounces < 0 or split_count < 0:
		errs.append("%s: pierce/bounces/split_count devem ser >= 0" % id)
	if projectile_radius <= 0.0:
		errs.append("%s: projectile_radius deve ser > 0" % id)
	if pattern == Pattern.VORTEX and (vortex_radius <= 0.0 or vortex_duration <= 0.0 or vortex_tick <= 0.0):
		errs.append("%s: vórtice precisa de raio, duração e intervalo > 0" % id)
	if ignite_dps < 0.0 or storm_radius < 0.0:
		errs.append("%s: valores de evolução negativos" % id)
	return errs


## Dano por segundo nominal (sem crítico nem atravessar), útil para balanceamento.
func dps() -> float:
	return damage / cooldown


func max_level() -> int:
	return levels.size() + 1


## Cópia com os valores do nível `lv` (1..max_level). Recursos compartilhados (ícone) não são copiados.
func at_level(lv: int) -> WeaponDef:
	var d := duplicate() as WeaponDef
	for i in clampi(lv, 1, max_level()) - 1:
		var l := levels[i]
		d.damage += l.damage_add
		d.cooldown *= l.cooldown_mult
		d.count += l.count_add
		d.pierce += l.pierce_add
		d.range_px += l.range_add
		d.orbit_radius *= l.area_mult
		d.chain_range *= l.area_mult
	return d


## Descrição da melhoria que leva ao nível `lv` (2..max_level).
func level_description(lv: int) -> String:
	return levels[lv - 2].description if lv >= 2 and lv <= max_level() else description
