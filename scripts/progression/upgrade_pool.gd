class_name UpgradePool
extends Resource
## O que pode aparecer nas cartas de level up (Issue #22; `data/progression/upgrade_pool.tres`).

@export var upgrades: Array[UpgradeDef] = []
@export var weapons: Array[WeaponDef] = []
## Peso de uma arma nova (com espaço no inventário).
@export var new_weapon_weight: float = 1.0
## Peso de subir o nível de uma arma que o jogador já tem.
@export var weapon_up_weight: float = 1.4
## Prioridade de evolução: multiplica o peso da arma a um nível do máximo.
@export var evolution_bonus: float = 1.5
## Cura (fração da vida máxima) da carta de reserva, quando nada mais é elegível.
@export var fallback_heal: float = 0.3


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if upgrades.is_empty():
		errs.append("pool sem melhorias")
	var ids := {}
	for u in upgrades:
		errs.append_array(u.validate())
		if ids.has(u.id):
			errs.append("id repetido: %s" % u.id)
		ids[u.id] = true
		if u.icon == null:
			errs.append("%s: sem ícone" % u.id)
	for w in weapons:
		errs.append_array(w.validate())
	return errs
