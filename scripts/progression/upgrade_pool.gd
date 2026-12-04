class_name UpgradePool
extends Resource
## O que pode aparecer nas cartas de level up (Issue #22; `data/progression/upgrade_pool.tres`).

@export var upgrades: Array[UpgradeDef] = []
@export var weapons: Array[WeaponDef] = []
## Passivas da run (Issue #25).
@export var passives: Array[PassiveDef] = []
## Receitas de evolução (Issue #26).
@export var evolutions: Array[EvolutionDef] = []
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
	for ev in evolutions:
		errs.append_array(ev.validate())
		if ev.weapon != null and not weapons.has(ev.weapon):
			errs.append("%s: arma da receita fora do pool" % ev.id)
		if ev.passive != null and not passives.has(ev.passive):
			errs.append("%s: passiva da receita fora do pool" % ev.id)
	for ps in passives:
		errs.append_array(ps.validate())
		if ids.has(ps.id):
			errs.append("id repetido: %s" % ps.id)
		ids[ps.id] = true
	return errs
