class_name UpgradeDef
extends Resource
## Melhoria oferecida no level up (dados em `data/upgrades/*.tres`).
## `modifiers`: estatística -> valor por nível, ex.: {"damage_mult": 0.15, "move_speed_add": 12.0}.

enum Rarity { COMMON, RARE, EPIC, LEGENDARY }

@export var id: StringName = &""
@export var name_key: String = ""
@export var description_key: String = ""
@export var rarity: Rarity = Rarity.COMMON
@export var max_level: int = 5
@export var weight: float = 1.0              ## peso relativo no sorteio
@export var modifiers: Dictionary = {}
@export var icon: Texture2D


## Valor acumulado de um modificador no nível `level` (1..max_level).
func modifier_at(stat: String, level: int) -> float:
	return float(modifiers.get(stat, 0.0)) * clampi(level, 0, max_level)


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("id vazio")
	if max_level < 1:
		errs.append("%s: max_level deve ser >= 1" % id)
	if weight <= 0.0:
		errs.append("%s: weight deve ser > 0" % id)
	if modifiers.is_empty():
		errs.append("%s: sem modificadores" % id)
	return errs
