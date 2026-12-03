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
	if projectile_speed > 0.0 and not ProjectileVisuals.ALL.has(projectile_visual):
		errs.append("%s: visual de projétil desconhecido %s" % [id, projectile_visual])
	if pierce < 0 or bounces < 0 or split_count < 0:
		errs.append("%s: pierce/bounces/split_count devem ser >= 0" % id)
	if projectile_radius <= 0.0:
		errs.append("%s: projectile_radius deve ser > 0" % id)
	return errs


## Dano por segundo nominal (sem crítico nem atravessar), útil para balanceamento.
func dps() -> float:
	return damage / cooldown
