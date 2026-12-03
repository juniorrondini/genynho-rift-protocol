extends TestCase
## Issue #23: StatBlock — ordem de cálculo (base + flat) × (1 + Σinc) × Π(1 + more), limites,
## origens rastreáveis, remoção por origem, recálculo por sinal e aplicação no jogador.


func test_calculation_order() -> void:
	var b := StatBlock.new()
	b.set_base("max_health", 100.0)
	b.add_new("max_health", StatModifier.Kind.FLAT, 20.0, "a")
	b.add_new("max_health", StatModifier.Kind.INCREASED, 0.10, "b")
	b.add_new("max_health", StatModifier.Kind.INCREASED, 0.20, "c")
	b.add_new("max_health", StatModifier.Kind.MORE, 0.10, "d")
	b.add_new("max_health", StatModifier.Kind.MORE, 0.20, "e")
	# (100 + 20) × (1 + 0,30) × 1,10 × 1,20 = 205,92
	t.near(b.value("max_health"), 205.92, 0.001, "flat → increased somado → more multiplicado")
	# a ordem de inserção não muda o resultado
	var r := StatBlock.new()
	r.set_base("max_health", 100.0)
	r.add_new("max_health", StatModifier.Kind.MORE, 0.20, "e")
	r.add_new("max_health", StatModifier.Kind.INCREASED, 0.20, "c")
	r.add_new("max_health", StatModifier.Kind.FLAT, 20.0, "a")
	r.add_new("max_health", StatModifier.Kind.MORE, 0.10, "d")
	r.add_new("max_health", StatModifier.Kind.INCREASED, 0.10, "b")
	t.near(r.value("max_health"), 205.92, 0.001, "independente da ordem de inserção")


func test_increased_is_additive_more_is_multiplicative() -> void:
	var b := StatBlock.new()
	b.add_new("damage", StatModifier.Kind.INCREASED, 0.5, "x")
	b.add_new("damage", StatModifier.Kind.INCREASED, 0.5, "y")
	t.near(b.value("damage"), 2.0, 0.0001, "+50% +50% increased = ×2")
	var m := StatBlock.new()
	m.add_new("damage", StatModifier.Kind.MORE, 0.5, "x")
	m.add_new("damage", StatModifier.Kind.MORE, 0.5, "y")
	t.near(m.value("damage"), 2.25, 0.0001, "50% more × 50% more = ×2,25")


func test_caps_and_floors() -> void:
	var b := StatBlock.new()
	for i in 20:
		b.add_new("cooldown_reduction", StatModifier.Kind.FLAT, 0.1, "u%d" % i)
	t.near(b.value("cooldown_reduction"), 0.6, 0.0001, "recarga limitada a 60%")
	b.add_new("crit_chance", StatModifier.Kind.FLAT, 2.0, "x")
	t.near(b.value("crit_chance"), 0.75, 0.0001, "crítico limitado a 75%")
	b.add_new("move_speed", StatModifier.Kind.INCREASED, -5.0, "lento")
	t.near(b.value("move_speed"), 60.0, 0.0001, "velocidade não cai abaixo do mínimo")
	b.add_new("resist_physical", StatModifier.Kind.FLAT, 3.0, "x")
	t.near(b.value("resist_physical"), 0.75, 0.0001, "resistência limitada")


func test_sources_are_traceable_and_removable() -> void:
	var b := StatBlock.new()
	b.add_new("damage", StatModifier.Kind.INCREASED, 0.1, "talent:off_power")
	b.add_new("damage", StatModifier.Kind.INCREASED, 0.2, "upgrade:might")
	b.add_new("area", StatModifier.Kind.INCREASED, 0.3, "talent:en_field")
	var src := b.breakdown("damage").map(func(d: Dictionary) -> String: return d["source"])
	t.eq(src, ["talent:off_power", "upgrade:might"], "breakdown lista as origens")
	t.eq(b.remove_source("upgrade:might"), 1, "remove só a origem pedida")
	t.near(b.value("damage"), 1.1, 0.0001, "recalculado sem a melhoria")
	t.eq(b.remove_prefix("talent:"), 2, "remove por prefixo (redistribuição de talentos)")
	t.near(b.value("damage"), 1.0, 0.0001, "volta ao base")
	t.near(b.value("area"), 1.0, 0.0001, "área volta ao base")


func test_changed_signal_and_cache() -> void:
	var b := StatBlock.new()
	var seen: Array = []
	b.changed.connect(func(s: String) -> void: seen.append(s))
	t.near(b.value("damage"), 1.0, 0.0001, "valor inicial")
	b.add_new("damage", StatModifier.Kind.FLAT, 0.5, "x")
	t.near(b.value("damage"), 1.5, 0.0001, "cache invalidado ao mudar")
	b.set_base("damage", 2.0)
	t.near(b.value("damage"), 2.5, 0.0001, "base novo")
	t.eq(seen, ["damage", "damage"], "sinal por mudança")


func test_preview_does_not_touch_block() -> void:
	var s := PlayerStats.new()
	var might: UpgradeDef = load("res://data/upgrades/might.tres")
	var before := s.get_stat("damage_mult")
	var after := s.preview(might, UpgradeDef.Rarity.COMMON, "damage_mult")
	t.check(after > before, "prévia mostra o ganho")
	t.near(s.get_stat("damage_mult"), before, 0.0001, "bloco intacto")


func test_player_applies_block() -> void:
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(p)
	var base_speed := p.move_speed
	var base_hp := p.health.max_health
	p.stats.block.add_new("move_speed", StatModifier.Kind.INCREASED, 0.5, "talent:t")
	p.stats.block.add_new("max_health", StatModifier.Kind.FLAT, 40.0, "talent:t")
	p.stats.block.add_new("shield", StatModifier.Kind.FLAT, 30.0, "talent:t")
	p.stats.block.add_new("resist_corruption", StatModifier.Kind.FLAT, 0.2, "talent:t")
	p.stats.block.add_new("area", StatModifier.Kind.INCREASED, 0.5, "talent:t")
	await (Engine.get_main_loop() as SceneTree).process_frame   # recálculo pelo sinal (adiado)
	await (Engine.get_main_loop() as SceneTree).process_frame
	t.near(p.move_speed, base_speed * 1.5, 0.01, "velocidade recalculada pelo sinal")
	t.near(p.health.max_health, base_hp + 40.0, 0.01, "vida máxima")
	t.near(p.health.max_shield, 30.0, 0.01, "escudo máximo")
	t.near(float(p.hurtbox.resistances[Damage.Type.CORRUPTION]), 0.2, 0.0001, "resistência no hurtbox")
	p.inventory.add(load("res://data/weapons/orbit.tres"))
	var orbit: WeaponDef = load("res://data/weapons/orbit.tres")
	t.near(p.inventory.stats_of(&"orbit").orbit_radius, orbit.at_level(1).orbit_radius * 1.5, 0.01, "área aumenta a órbita")
	# escudo absorve antes da vida
	p.health.shield = 30.0
	var hp := p.health.health
	p.health.take_damage(20.0)
	t.near(p.health.shield, 10.0, 0.01, "escudo absorveu")
	t.near(p.health.health, hp, 0.01, "vida intacta")
	p.health.take_damage(25.0)
	t.near(p.health.shield, 0.0, 0.01, "escudo zerado")
	t.near(p.health.health, hp - 15.0, 0.01, "excesso vai para a vida")
	p.free()


func test_xp_and_fragment_multipliers() -> void:
	GameState.start_run(5)
	GameState.run.xp_mult = 1.5
	GameState.add_xp(3)   # 4,5 → 4 agora, 0,5 guardado
	GameState.add_xp(3)   # 4,5 + 0,5 = 5
	t.eq(GameState.run.total_xp, 9, "XP multiplicado sem perder a fração")
	for i in 100:
		GameState.register_kill(1)
	var plain := GameState.fragments_earned()
	GameState.run.fragment_mult = 1.5
	t.eq(GameState.fragments_earned(), floori(plain * 1.5), "fragmentos multiplicados")
	GameState.clear_run()
