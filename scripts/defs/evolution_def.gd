class_name EvolutionDef
extends Resource
## Receita de evolução (Issue #26; dados em `data/evolutions/*.tres`): arma `weapon` no nível máximo
## + passiva `passive` (nível ≥ `passive_level`) ⇒ a arma vira `result`, com mecânica nova.
## Oferecida como carta garantida no level up assim que a receita fica pronta.

@export var id: StringName = &""
@export var weapon: WeaponDef
@export var passive: PassiveDef
@export var passive_level: int = 1
@export var result: WeaponDef


## A receita está pronta para este inventário e estes níveis de passiva?
func ready_for(inv: WeaponInventory, stats: PlayerStats) -> bool:
	if inv == null or stats == null or weapon == null or passive == null or result == null:
		return false
	return inv.has(weapon.id) and inv.level_of(weapon.id) >= weapon.max_level() \
		and stats.level_of(passive.id) >= passive_level and not inv.has(result.id)


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("evolução sem id")
	if weapon == null or passive == null or result == null:
		errs.append("%s: arma, passiva e resultado são obrigatórios" % id)
		return errs
	errs.append_array(result.validate())
	if result.max_level() != 1:
		errs.append("%s: arma evoluída não tem níveis" % id)
	if result.id == weapon.id:
		errs.append("%s: resultado com o mesmo id da arma" % id)
	if passive_level < 1 or passive_level > passive.max_level():
		errs.append("%s: passive_level fora de 1..%d" % [id, passive.max_level()])
	if result.icon == null:
		errs.append("%s: arma evoluída sem ícone" % id)
	if result.dps() < weapon.at_level(weapon.max_level()).dps():
		errs.append("%s: evolução mais fraca que a arma no nível máximo" % id)
	return errs
