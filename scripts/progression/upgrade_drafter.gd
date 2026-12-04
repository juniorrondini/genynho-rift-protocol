class_name UpgradeDrafter
extends RefCounted
## Sorteio das cartas de level up (Issue #22).
##   1. Elegibilidade: melhoria abaixo do `max_level`, nível do jogador ≥ `min_player_level`, arma
##      exigida no inventário, fora da lista de banidas; arma nova só com slot livre; nível de arma
##      só abaixo do máximo.
##   2. Pesos: `UpgradeDef.weight`; arma nova / subir arma pelos pesos do `UpgradePool`, com
##      prioridade de evolução (arma a um nível do máximo).
##   3. Sorteio ponderado sem reposição (cartas distintas); raridade sorteada por carta de melhoria,
##      entre as raridades que ela permite, com `luck` deslocando o peso para as altas.
##   Nada elegível ⇒ carta de reserva (cura), para a tela nunca ficar vazia.

enum Kind { UPGRADE, NEW_WEAPON, WEAPON_LEVEL, HEAL, PASSIVE, EVOLUTION }

var pool: UpgradePool
## ids banidos nesta run (meta: banir).
var banned: Dictionary = {}
## Sorte: 0 = pesos base; 1 = cada raridade acima da comum pesa (1 + r) vezes mais.
var luck: float = 0.0


func _init(p: UpgradePool = null) -> void:
	pool = p if p != null else load("res://data/progression/upgrade_pool.tres")


## Opções elegíveis com peso: [{kind, def, weight}].
func eligible(inv: WeaponInventory, stats: PlayerStats, player_level: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for u in pool.upgrades:
		if banned.has(u.id) or stats.level_of(u.id) >= u.max_level or player_level < u.min_player_level:
			continue
		if u.requires_weapon != &"" and (inv == null or not inv.has(u.requires_weapon)):
			continue
		out.append({"kind": Kind.UPGRADE, "def": u, "weight": u.weight})
	for ps in pool.passives:   # passivas (#25): até o último nível
		if banned.has(ps.id) or stats.level_of(ps.id) >= ps.max_level() or player_level < ps.min_player_level:
			continue
		out.append({"kind": Kind.PASSIVE, "def": ps, "weight": ps.weight})
	if inv != null:
		for w in pool.weapons:
			if banned.has(w.id) or not inv.can_take(w):
				continue
			if inv.has(w.id):
				var wt := pool.weapon_up_weight
				if inv.level_of(w.id) == w.max_level() - 1:
					wt *= pool.evolution_bonus
				out.append({"kind": Kind.WEAPON_LEVEL, "def": w, "weight": wt})
			else:
				out.append({"kind": Kind.NEW_WEAPON, "def": w, "weight": pool.new_weapon_weight})
	return out


## Receitas de evolução prontas (#26), na ordem do pool.
func ready_evolutions(inv: WeaponInventory, stats: PlayerStats) -> Array[EvolutionDef]:
	var out: Array[EvolutionDef] = []
	for ev in pool.evolutions:
		if ev.ready_for(inv, stats):
			out.append(ev)
	return out


## Até `n` cartas distintas. Cada carta: {kind, def, rarity, weight}. Uma receita de evolução
## pronta entra sempre como primeira carta (#26).
func draft(n: int, rng: RandomNumberGenerator, inv: WeaponInventory, stats: PlayerStats, player_level: int) -> Array[Dictionary]:
	var options := eligible(inv, stats, player_level)
	var cards: Array[Dictionary] = []
	var evos := ready_evolutions(inv, stats)
	if not evos.is_empty():
		var ev: EvolutionDef = evos[rng.randi() % evos.size()]
		cards.append({"kind": Kind.EVOLUTION, "def": ev, "rarity": UpgradeDef.Rarity.LEGENDARY, "weight": 1.0})
		for i in range(options.size() - 1, -1, -1):   # a arma que vai evoluir não sobe de nível ao mesmo tempo
			if options[i]["def"] == ev.weapon:
				options.remove_at(i)
	while cards.size() < n and not options.is_empty():
		var i := pick_weighted(options, rng)
		var c: Dictionary = options[i].duplicate()
		options.remove_at(i)
		c["rarity"] = roll_rarity(c["def"], rng) if c["kind"] == Kind.UPGRADE else UpgradeDef.Rarity.COMMON
		cards.append(c)
	if cards.is_empty():
		cards.append({"kind": Kind.HEAL, "def": null, "rarity": UpgradeDef.Rarity.COMMON, "weight": 1.0})
	return cards


static func pick_weighted(options: Array[Dictionary], rng: RandomNumberGenerator) -> int:
	var total := 0.0
	for o in options:
		total += float(o["weight"])
	var roll := rng.randf() * total
	for i in options.size():
		roll -= float(options[i]["weight"])
		if roll < 0.0:
			return i
	return options.size() - 1


## Pesos efetivos de raridade para `def` (zero nas raridades que ela não permite).
func rarity_weights(def: UpgradeDef) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	for r in UpgradeDef.RARITY_WEIGHT.size():
		var base := UpgradeDef.RARITY_WEIGHT[r] * (1.0 + luck * r)
		w.append(base if def.allows_rarity(r) else 0.0)
	return w


func roll_rarity(def: UpgradeDef, rng: RandomNumberGenerator) -> int:
	var w := rarity_weights(def)
	var total := 0.0
	for x in w:
		total += x
	var roll := rng.randf() * total
	for r in w.size():
		roll -= w[r]
		if roll < 0.0 and w[r] > 0.0:
			return r
	return def.min_rarity


## Aplica a carta escolhida ao jogador.
func apply(card: Dictionary, player: Player) -> void:
	match card["kind"]:
		Kind.UPGRADE:
			player.stats.add(card["def"], card["rarity"])
			player.apply_stats()
		Kind.NEW_WEAPON, Kind.WEAPON_LEVEL:
			player.inventory.add(card["def"])
		Kind.PASSIVE:
			player.passives.add(card["def"])
		Kind.EVOLUTION:
			var ev: EvolutionDef = card["def"]
			if player.inventory.evolve(ev.weapon.id, ev.result):
				player.weapon = player.inventory.primary()
				EventBus.weapon_evolved.emit(ev)
		Kind.HEAL:
			player.health.heal(player.health.max_health * pool.fallback_heal)


## Título, linhas "antes → depois", ícone e cor da carta.
func describe(card: Dictionary, inv: WeaponInventory, stats: PlayerStats) -> Dictionary:
	var rarity: int = card["rarity"]
	match card["kind"]:
		Kind.UPGRADE:
			var u: UpgradeDef = card["def"]
			var lines: Array[String] = []
			for stat: String in u.modifiers:
				lines.append("%s
%s  →  %s" % [PlayerStats.label(stat), PlayerStats.format(stat, stats.get_stat(stat)),
						PlayerStats.format(stat, stats.preview(u, rarity, stat))])
			return {"title": tr(u.name_key), "desc": tr(u.description_key), "tag": UpgradeDef.RARITY_NAMES[rarity],
					"color": UpgradeDef.RARITY_COLORS[rarity], "icon": u.icon, "lines": lines,
					"footer": "Nv %d → %d" % [stats.level_of(u.id), stats.level_of(u.id) + 1]}
		Kind.EVOLUTION:
			var ev: EvolutionDef = card["def"]
			return {"title": tr(ev.result.name_key), "desc": ev.result.description, "tag": "Evolução",
					"color": UpgradeDef.RARITY_COLORS[UpgradeDef.Rarity.LEGENDARY], "icon": ev.result.icon,
					"lines": ["%s Nv %d + %s" % [tr(ev.weapon.name_key), ev.weapon.max_level(), tr(ev.passive.name_key)]] as Array[String],
					"footer": "Evolui a arma"}
		Kind.PASSIVE:
			var ps: PassiveDef = card["def"]
			var lv := stats.level_of(ps.id)
			var plines: Array[String] = []
			if lv > 0:
				plines.append("Agora: " + ps.describe(lv))
			plines.append(("Nv %d: " % (lv + 1)) + ps.describe(lv + 1))
			return {"title": tr(ps.name_key), "desc": "", "tag": "Passiva", "color": Color("#C77DFF"),
					"icon": ps.icon, "lines": plines, "footer": "Nv %d → %d / %d" % [lv, lv + 1, ps.max_level()]}
		Kind.NEW_WEAPON:
			var w: WeaponDef = card["def"]
			return {"title": tr(w.name_key), "desc": w.description, "tag": "Nova arma", "color": Color("#FFB066"),
					"icon": w.icon, "footer": "Nv 1",
					"lines": [("Dano %d  ·  Recarga %.2f s" % [roundi(w.damage), w.cooldown]).replace(".", ",")] as Array[String]}
		Kind.WEAPON_LEVEL:
			var w: WeaponDef = card["def"]
			var lv := inv.level_of(w.id)
			return {"title": tr(w.name_key), "desc": w.description, "tag": "Arma", "color": Color("#FFB066"),
					"icon": w.icon, "lines": [w.level_description(lv + 1)] as Array[String],
					"footer": "Nv %d → %d" % [lv, lv + 1]}
	return {"title": "Nanorreparo de emergência", "desc": "Nada mais a melhorar agora.", "tag": "Reserva", "color": UpgradeDef.RARITY_COLORS[0],
			"icon": load("res://assets/ui/icon_repair.png"), "footer": "",
			"lines": ["Recupera %d%% da vida" % roundi(pool.fallback_heal * 100.0)] as Array[String]}
