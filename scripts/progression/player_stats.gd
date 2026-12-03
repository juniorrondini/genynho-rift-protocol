class_name PlayerStats
extends RefCounted
## Modificadores da run do jogador (Issue #22): soma das melhorias escolhidas, com limites.
## O Player aplica em si (velocidade, vida, coleta, regeneração) e no WeaponInventory (dano,
## recarga, crítico de todas as armas).

## estatística -> [rótulo, formato]; formato: "pct" (+12%), "flat" (+15), "rate" (+0,4/s).
const STATS: Dictionary = {
	"damage_mult": ["Dano", "pct"],
	"cooldown_reduction": ["Recarga", "pct"],
	"move_speed_mult": ["Velocidade", "pct"],
	"max_health_add": ["Vida máxima", "flat"],
	"pickup_radius_mult": ["Raio de coleta", "pct"],
	"crit_chance_add": ["Chance de crítico", "pct"],
	"regen_add": ["Regeneração", "rate"],
}
## Tetos (o valor efetivo nunca passa disso; a carta mostra o valor limitado).
const CAPS: Dictionary = {"cooldown_reduction": 0.6, "crit_chance_add": 0.75}

## estatística -> soma
var mods: Dictionary = {}
## id da melhoria -> vezes escolhida
var levels: Dictionary = {}


func get_stat(stat: String) -> float:
	var v := float(mods.get(stat, 0.0))
	return minf(v, CAPS[stat]) if CAPS.has(stat) else v


func level_of(id: StringName) -> int:
	return int(levels.get(id, 0))


## Valor de `stat` depois de escolher `def` na raridade `rarity` (com teto).
func preview(def: UpgradeDef, rarity: int, stat: String) -> float:
	var v := float(mods.get(stat, 0.0)) + def.value_for(stat, rarity)
	return minf(v, CAPS[stat]) if CAPS.has(stat) else v


func add(def: UpgradeDef, rarity: int) -> void:
	for stat: String in def.modifiers:
		mods[stat] = float(mods.get(stat, 0.0)) + def.value_for(stat, rarity)
	levels[def.id] = level_of(def.id) + 1


## Modificadores que valem para todas as armas.
func weapon_mods() -> Dictionary:
	return {
		"damage_mult": get_stat("damage_mult"),
		"cooldown_reduction": get_stat("cooldown_reduction"),
		"crit_chance_add": get_stat("crit_chance_add"),
	}


static func label(stat: String) -> String:
	return STATS[stat][0] if STATS.has(stat) else stat


## Texto do valor acumulado, ex.: "+12%", "+15", "+0,4/s".
static func format(stat: String, value: float) -> String:
	var kind: String = STATS[stat][1] if STATS.has(stat) else "flat"
	match kind:
		"pct":
			return "+%d%%" % roundi(value * 100.0)
		"rate":
			return ("+%.1f/s" % value).replace(".", ",")
	return "+%d" % roundi(value)
