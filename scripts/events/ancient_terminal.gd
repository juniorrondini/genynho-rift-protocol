class_name AncientTerminal
extends RunEvent
## Terminal antigo (Issue #30): escolha de uma entre três bênçãos (sorteadas pela seed) que valem
## até o fim da run, como modificadores de atributo com origem "blessing:<id>".

## id -> {name, desc, icon, mods: [[atributo, tipo, valor]], heal}
const BLESSINGS := {
	&"overclock": {"name": "Sobrecarga Antiga", "desc": "+20% de dano", "icon": "icon_might",
		"mods": [["damage", StatModifier.Kind.INCREASED, 0.2]]},
	&"rift_step": {"name": "Passo do Rift", "desc": "+15% de velocidade e dash 20% mais rápido",
		"icon": "icon_thrusters", "mods": [["move_speed", StatModifier.Kind.INCREASED, 0.15],
			["dash_cooldown", StatModifier.Kind.INCREASED, -0.2]]},
	&"bastion": {"name": "Bastião", "desc": "+30 de vida máxima e cura total", "icon": "icon_plating",
		"mods": [["max_health", StatModifier.Kind.FLAT, 30.0]], "heal": 1.0},
	&"harvest": {"name": "Colheita de Dados", "desc": "+50% de raio de coleta e +15% de XP",
		"icon": "icon_magnet", "mods": [["pickup_radius", StatModifier.Kind.INCREASED, 0.5],
			["xp_gain", StatModifier.Kind.INCREASED, 0.15]]},
	&"focus": {"name": "Foco do Arquivista", "desc": "+8% de chance e +25% de dano crítico",
		"icon": "icon_precision", "mods": [["crit_chance", StatModifier.Kind.FLAT, 0.08],
			["crit_mult", StatModifier.Kind.INCREASED, 0.25]]},
	&"aegis": {"name": "Égide Purificadora", "desc": "+25 de escudo e +15% de resistência à corrupção",
		"icon": "icon_shield", "mods": [["shield", StatModifier.Kind.FLAT, 25.0],
			["resist_corruption", StatModifier.Kind.FLAT, 0.15]]},
}
const CHOICES: int = 3

## Bênçãos oferecidas (ids) e a escolhida.
var offer: Array[StringName] = []
var chosen: StringName = &""
var _screen: BlessingScreen


## Sorteia as três bênçãos (sem repetir).
func roll_offer() -> Array[StringName]:
	var pool: Array = BLESSINGS.keys()
	pool.sort()
	var out: Array[StringName] = []
	for k in CHOICES:
		out.append(pool.pop_at(rng.randi() % pool.size()))
	return out


func interact(player: Player) -> bool:
	if used or player == null or _screen != null:
		return false
	if offer.is_empty():
		offer = roll_offer()
	_screen = BlessingScreen.open_for(self, player)
	Sfx.play(&"level_up", global_position, -6.0)
	return true


## Aplica a bênção `id` ao jogador e encerra o terminal.
func choose(id: StringName, player: Player) -> void:
	if used or not BLESSINGS.has(id):
		return
	chosen = id
	apply_blessing(id, player)
	_screen = null
	burst(120.0, 30)
	finish()


static func apply_blessing(id: StringName, player: Player) -> void:
	var b: Dictionary = BLESSINGS[id]
	for m: Array in b["mods"]:
		player.stats.block.add_new(String(m[0]), m[1], float(m[2]), "blessing:%s" % id)
	player.apply_stats()   # já agora: a cura do Bastião usa a vida máxima nova
	if float(b.get("heal", 0.0)) > 0.0:
		player.health.heal(player.health.max_health * float(b["heal"]))
	if GameState.run != null:
		GameState.run.blessings.append(id)
