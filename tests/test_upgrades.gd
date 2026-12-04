extends TestCase
## Issue #22: 5 raridades, elegibilidade, pesos do sorteio, aplicação no jogador e tela de cartas.

const N: int = 20000


func _pool() -> UpgradePool:
	return load("res://data/progression/upgrade_pool.tres") as UpgradePool


func _up(id: String) -> UpgradeDef:
	return load("res://data/upgrades/%s.tres" % id) as UpgradeDef


func _ids(opts: Array[Dictionary]) -> Array:
	return opts.map(func(o: Dictionary) -> StringName: return (o["def"] as Resource).get(&"id"))


func test_pool_is_valid_with_five_rarities_and_icons() -> void:
	var p := _pool()
	t.eq(p.validate().size(), 0, "pool válido: %s" % ", ".join(p.validate()))
	t.eq(UpgradeDef.RARITY_NAMES.size(), 5, "5 raridades")
	t.eq(UpgradeDef.RARITY_COLORS.size(), 5, "cor por raridade")
	t.check(p.upgrades.size() >= 6, "melhorias suficientes (%d)" % p.upgrades.size())
	for r in range(1, 5):
		t.check(UpgradeDef.RARITY_MULT[r] > UpgradeDef.RARITY_MULT[r - 1], "raridade %d vale mais" % r)
		t.check(UpgradeDef.RARITY_WEIGHT[r] < UpgradeDef.RARITY_WEIGHT[r - 1], "raridade %d mais rara" % r)
	t.eq(TranslationServer.translate(&"UPGRADE_MIGHT"), "Núcleo de Potência", "nome traduzido")


func test_eligibility_rules() -> void:
	var d := UpgradeDrafter.new()
	var inv := WeaponInventory.new()
	var stats := PlayerStats.new()
	inv.add(load("res://data/weapons/pulse.tres"))
	var ids := _ids(d.eligible(inv, stats, 1))
	t.check(not ids.has(&"repair"), "nanorreparo só a partir do nível 3")
	t.check(_ids(d.eligible(inv, stats, 3)).has(&"repair"), "nanorreparo no nível 3")
	t.check(ids.has(&"orbit") and ids.has(&"chain") and ids.has(&"pulse"), "armas novas e nível da atual")
	var might := _up("might")
	for i in might.max_level:
		stats.add(might, UpgradeDef.Rarity.COMMON)
	t.check(not _ids(d.eligible(inv, stats, 1)).has(&"might"), "melhoria no nível máximo sai do sorteio")
	d.banned[&"haste"] = true
	t.check(not _ids(d.eligible(inv, stats, 1)).has(&"haste"), "banida não aparece")
	for i in 4:
		inv.add(load("res://data/weapons/pulse.tres"))
	t.check(not _ids(d.eligible(inv, stats, 1)).has(&"pulse"), "arma no nível 5 sai do sorteio")
	for i in WeaponInventory.MAX_SLOTS - 1:
		var w := (load("res://data/weapons/orbit.tres") as WeaponDef).duplicate() as WeaponDef
		w.id = StringName("filler%d" % i)
		inv.add(w)
	var kinds := d.eligible(inv, stats, 1).map(func(o: Dictionary) -> int: return o["kind"])
	t.check(not kinds.has(UpgradeDrafter.Kind.NEW_WEAPON), "inventário cheio: sem arma nova")
	var req := _up("might").duplicate() as UpgradeDef
	req.id = &"orbit_only"
	req.requires_weapon = &"chain"
	d.pool = d.pool.duplicate() as UpgradePool
	d.pool.upgrades.append(req)
	t.check(not _ids(d.eligible(inv, stats, 1)).has(&"orbit_only"), "exige arma que o jogador não tem")
	inv.free()


func test_weighted_pick_matches_weights() -> void:
	var opts: Array[Dictionary] = [{"weight": 1.0}, {"weight": 2.0}, {"weight": 5.0}]
	var rng := RandomNumberGenerator.new()
	rng.seed = 22
	var hits := [0, 0, 0]
	for i in N:
		hits[UpgradeDrafter.pick_weighted(opts, rng)] += 1
	for i in 3:
		t.near(float(hits[i]) / N, float(opts[i]["weight"]) / 8.0, 0.015, "frequência da opção %d" % i)


func test_rarity_roll_weights_limits_and_luck() -> void:
	var d := UpgradeDrafter.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var free_def := _up("might")
	var hits := [0, 0, 0, 0, 0]
	for i in N:
		hits[d.roll_rarity(free_def, rng)] += 1
	var total := 0.0
	for w in UpgradeDef.RARITY_WEIGHT:
		total += w
	for r in 5:
		t.near(float(hits[r]) / N, UpgradeDef.RARITY_WEIGHT[r] / total, 0.015, "raridade %d" % r)
	var repair := _up("repair")   # mínimo incomum
	var low := 0
	for i in 2000:
		if d.roll_rarity(repair, rng) < repair.min_rarity:
			low += 1
	t.eq(low, 0, "nunca abaixo da raridade mínima")
	var mean := func(luck: float) -> float:
		d.luck = luck
		var acc := 0.0
		for i in 5000:
			acc += d.roll_rarity(free_def, rng)
		return acc / 5000.0
	var m0: float = mean.call(0.0)
	var m1: float = mean.call(1.0)
	t.check(m1 > m0 + 0.2, "sorte desloca para raridades altas (%.2f -> %.2f)" % [m0, m1])


func test_draft_gives_distinct_cards_and_fallback() -> void:
	var d := UpgradeDrafter.new()
	var inv := WeaponInventory.new()
	var stats := PlayerStats.new()
	var rng := RandomNumberGenerator.new()
	for s in 200:
		rng.seed = s
		var cards := d.draft(3, rng, inv, stats, 5)
		var ids := {}
		for c in cards:
			ids[(c["def"] as Resource).get(&"id")] = true
		t.check(cards.size() == 3 and ids.size() == 3, "3 cartas distintas (seed %d)" % s)
	for u in d.pool.upgrades:
		d.banned[u.id] = true
	for w in d.pool.weapons:
		d.banned[w.id] = true
	for ps in d.pool.passives:   # passivas (#25)
		d.banned[ps.id] = true
	var cards := d.draft(3, rng, inv, stats, 5)
	t.eq(cards.size(), 1, "nada elegível: uma carta de reserva")
	t.eq(cards[0]["kind"], UpgradeDrafter.Kind.HEAL, "reserva é cura")
	inv.free()


func test_apply_changes_player_and_weapons() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var root := Node2D.new()
	tree.root.add_child(root)
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	root.add_child(p)
	var d := UpgradeDrafter.new()
	var dmg0 := p.inventory.primary().damage
	var spd0 := p.move_speed
	var hp0 := p.health.max_health
	d.apply({"kind": UpgradeDrafter.Kind.UPGRADE, "def": _up("might"), "rarity": UpgradeDef.Rarity.EPIC}, p)
	t.near(p.inventory.primary().damage, dmg0 * (1.0 + 0.08 * UpgradeDef.RARITY_MULT[3]), 0.01, "dano das armas sobe pela raridade")
	d.apply({"kind": UpgradeDrafter.Kind.UPGRADE, "def": _up("thrusters"), "rarity": 0}, p)
	t.near(p.move_speed, spd0 * 1.06, 0.01, "velocidade")
	p.health.take_damage(30.0)
	d.apply({"kind": UpgradeDrafter.Kind.UPGRADE, "def": _up("plating"), "rarity": 0}, p)
	t.near(p.health.max_health, hp0 + 15.0, 0.01, "vida máxima")
	t.near(p.health.health, hp0 - 30.0 + 15.0, 0.01, "cura o valor ganho")
	var haste := _up("haste")
	for i in 5:
		d.apply({"kind": UpgradeDrafter.Kind.UPGRADE, "def": haste, "rarity": 4}, p)
	t.near(p.stats.get_stat("cooldown_reduction"), PlayerStats.CAPS["cooldown_reduction"], 0.0001, "recarga respeita o teto")
	d.apply({"kind": UpgradeDrafter.Kind.NEW_WEAPON, "def": load("res://data/weapons/orbit.tres")}, p)
	t.eq(p.inventory.level_of(&"orbit"), 1, "carta de arma nova adiciona")
	t.check(p.inventory.stats_of(&"orbit").damage > 9.0, "arma nova já recebe os modificadores")
	var desc := d.describe({"kind": UpgradeDrafter.Kind.UPGRADE, "def": _up("might"), "rarity": 0}, p.inventory, p.stats)
	t.check((desc["lines"] as Array)[0].contains("→"), "descrição com antes → depois: %s" % desc["lines"])
	root.free()


func test_screen_pauses_and_chooses_in_sequence() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var root := Node2D.new()
	tree.root.add_child(root)
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	root.add_child(p)
	GameState.start_run(4242)
	var screen := LevelUpScreen.new()
	root.add_child(screen)
	GameState.add_xp(GameState.xp_to_next() + GameState.xp_curve.xp_to_next(2))   # dois níveis de uma vez
	await tree.process_frame
	await tree.process_frame   # open() é diferido
	t.check(screen.visible and tree.paused, "abre e pausa")
	t.eq(screen.pending, 2, "dois níveis pendentes")
	t.eq(screen.cards.size(), 3, "3 cartas")
	screen._opened_ms = -100000
	var before: Dictionary = screen.cards[0]
	screen.reroll()
	t.eq(screen.rerolls, 0, "rerolagem consumida")
	screen._opened_ms = -100000
	screen.choose(0)
	t.check(screen.visible and screen.pending == 1, "segue para o próximo nível")
	screen._opened_ms = -100000
	screen.choose(1)
	t.check(not screen.visible and not tree.paused, "fecha e despausa")
	t.check(before != null, "cartas sorteadas")
	tree.paused = false
	GameState.run = null
	root.free()
