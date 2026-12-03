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
	return errs


## Dano por segundo nominal (sem crítico nem atravessar), útil para balanceamento.
func dps() -> float:
	return damage / cooldown
