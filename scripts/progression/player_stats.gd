class_name PlayerStats
extends RefCounted
## Atributos do jogador na run (Issues #22, #23): um `StatBlock` com as melhorias da run
## (origem "upgrade:<id>") e os talentos permanentes (origem "talent:<id>", aplicados no início da
## run). O Player ouve `block.changed` e recalcula; as armas recebem `weapon_mods`.
## As melhorias (`UpgradeDef.modifiers`) usam chaves de bônus que viram modificadores do bloco:
## `KEYS` diz o atributo e o tipo de cada chave.

## chave de bônus -> [atributo, tipo de modificador]
const KEYS: Dictionary = {
	"damage_mult": ["damage", StatModifier.Kind.INCREASED],
	"cooldown_reduction": ["cooldown_reduction", StatModifier.Kind.FLAT],
	"move_speed_mult": ["move_speed", StatModifier.Kind.INCREASED],
	"max_health_add": ["max_health", StatModifier.Kind.FLAT],
	"pickup_radius_mult": ["pickup_radius", StatModifier.Kind.INCREASED],
	"crit_chance_add": ["crit_chance", StatModifier.Kind.FLAT],
	"regen_add": ["regen", StatModifier.Kind.FLAT],
}
## Compatibilidade (#22): chave -> [rótulo, formato].
const STATS: Dictionary = {
	"damage_mult": ["Dano", "pct"],
	"cooldown_reduction": ["Recarga", "pct"],
	"move_speed_mult": ["Velocidade", "pct"],
	"max_health_add": ["Vida máxima", "flat"],
	"pickup_radius_mult": ["Raio de coleta", "pct"],
	"crit_chance_add": ["Chance de crítico", "pct"],
	"regen_add": ["Regeneração", "rate"],
}
## Tetos das chaves (vêm dos limites do atributo no StatBlock).
const CAPS: Dictionary = {"cooldown_reduction": 0.6, "crit_chance_add": 0.75}

var block := StatBlock.new()
## id da melhoria -> vezes escolhida
var levels: Dictionary = {}


## Bônus atual de uma chave (ex.: damage_mult 0.16 = +16%), já com tetos e com talentos.
func get_stat(key: String) -> float:
	return block.bonus(KEYS[key][0])


## Valor final de um atributo do bloco (ex.: "move_speed" em px/s).
func value(stat: String) -> float:
	return block.value(stat)


func level_of(id: StringName) -> int:
	return int(levels.get(id, 0))


## Bônus de `key` depois de escolher `def` na raridade `rarity` (com teto).
func preview(def: UpgradeDef, rarity: int, key: String) -> float:
	var b := block.duplicate_block()
	_add_upgrade(b, def, rarity)
	return b.bonus(KEYS[key][0])


func add(def: UpgradeDef, rarity: int) -> void:
	_add_upgrade(block, def, rarity)
	levels[def.id] = level_of(def.id) + 1


static func _add_upgrade(b: StatBlock, def: UpgradeDef, rarity: int) -> void:
	for key: String in def.modifiers:
		var k: Array = KEYS[key]
		b.add_new(k[0], k[1], def.value_for(key, rarity), "upgrade:%s" % def.id)


## Modificadores que valem para todas as armas.
func weapon_mods() -> Dictionary:
	return {
		"damage_mult": block.value("damage") - 1.0,
		"cooldown_reduction": block.value("cooldown_reduction"),
		"crit_chance_add": block.value("crit_chance"),
		"crit_mult": block.value("crit_mult"),
		"area": block.value("area"),
	}


## Resistências do jogador por tipo de dano (para o Hurtbox).
func resistances() -> Dictionary:
	return {
		Damage.Type.PHYSICAL: block.value("resist_physical"),
		Damage.Type.ENERGY: block.value("resist_energy"),
		Damage.Type.CORRUPTION: block.value("resist_corruption"),
	}


static func label(key: String) -> String:
	return STATS[key][0] if STATS.has(key) else key


## Texto do valor acumulado, ex.: "+12%", "+15", "+0,4/s".
static func format(key: String, v: float) -> String:
	var kind: String = STATS[key][1] if STATS.has(key) else "flat"
	match kind:
		"pct":
			return "+%d%%" % roundi(v * 100.0)
		"rate":
			return ("+%.1f/s" % v).replace(".", ",")
	return "+%d" % roundi(v)
