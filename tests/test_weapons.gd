extends TestCase
## Issue #24: três armas com comportamentos distintos, 5 níveis cada, inventário com limite,
## orbes causam dano contínuo e o raio salta entre inimigos.

const IDS: Array[String] = ["pulse", "orbit", "chain"]


func _def(id: String) -> WeaponDef:
	return load("res://data/weapons/%s.tres" % id) as WeaponDef


func _frames(n: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in n:
		await tree.physics_frame


func _arena() -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var root := Node2D.new()
	tree.root.add_child(root)
	var pool := ProjectilePool.new()
	pool.prewarm = 4
	root.add_child(pool)
	var fb := CombatFeedback.new()
	root.add_child(fb)
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	root.add_child(p)
	return {"root": root, "player": p}


func _enemy(root: Node, pos: Vector2) -> Enemy:
	var e: Enemy = (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate()
	e.position = pos
	root.add_child(e)
	e.set_physics_process(false)
	e.health.max_health = 10000.0
	e.health.revive()
	return e


func test_definitions_are_valid_and_distinct() -> void:
	var patterns := {}
	for id in IDS:
		var d := _def(id)
		t.eq(d.validate().size(), 0, "%s válida: %s" % [id, ", ".join(d.validate())])
		t.eq(d.max_level(), 5, "%s tem 5 níveis" % id)
		for lv in range(2, 6):
			t.check(not d.level_description(lv).is_empty(), "%s nível %d descrito" % [id, lv])
		patterns[d.pattern] = true
	t.eq(patterns.size(), 3, "três padrões de comportamento diferentes")


func test_levels_accumulate_without_touching_base() -> void:
	for id in IDS:
		var d := _def(id)
		var dmg0 := d.damage
		var l1 := d.at_level(1)
		var l5 := d.at_level(5)
		t.eq(l1.damage, dmg0, "%s nível 1 = base" % id)
		t.check(l5.damage > l1.damage or l5.count > l1.count or l5.cooldown < l1.cooldown, "%s nível 5 mais forte" % id)
		t.eq(d.damage, dmg0, "%s base intacta" % id)
		var prev := d.at_level(1)
		for lv in range(2, 6):
			var cur := d.at_level(lv)
			t.check(cur.damage >= prev.damage and cur.count >= prev.count and cur.cooldown <= prev.cooldown + 0.0001, "%s nível %d não piora" % [id, lv])
			prev = cur


func test_inventory_add_level_and_cap() -> void:
	var inv := WeaponInventory.new()
	var pulse := _def("pulse")
	t.eq(inv.add(pulse), 1, "nova arma entra no nível 1")
	t.eq(inv.add(pulse), 2, "repetir sobe o nível")
	for i in 5:
		inv.add(pulse)
	t.eq(inv.level_of(&"pulse"), 5, "nível trava em 5")
	t.check(not inv.can_take(pulse), "arma no máximo não é oferecida")
	t.check(inv.primary() != null and inv.primary().damage > pulse.damage, "primária usa valores nivelados")
	for i in WeaponInventory.MAX_SLOTS - 1:
		var extra := _def("orbit").duplicate() as WeaponDef
		extra.id = StringName("extra%d" % i)
		t.eq(inv.add(extra), 1, "slot %d livre" % (i + 2))
	t.check(inv.is_full(), "inventário cheio em %d" % WeaponInventory.MAX_SLOTS)
	t.eq(inv.add(_def("chain")), 0, "arma nova recusada com inventário cheio")
	inv.free()


func test_orbit_deals_repeated_damage() -> void:
	var a := _arena()
	var p: Player = a.player
	p.inventory.add(_def("orbit"))
	var stats := p.inventory.stats_of(&"orbit")
	var e := _enemy(a.root, Vector2(stats.orbit_radius, 0))
	var hp0 := e.health.health
	await _frames(240)   # 4 s: várias voltas
	t.check(e.health.health < hp0, "orbes feriram (%.0f -> %.0f)" % [hp0, e.health.health])
	t.check(hp0 - e.health.health >= stats.damage * 2.0 - 0.01, "dano repetido (%.0f)" % (hp0 - e.health.health))
	Engine.time_scale = 1.0
	a.root.free()


func test_chain_hops_between_enemies() -> void:
	var a := _arena()
	var p: Player = a.player
	p.inventory.add(_def("chain"))
	var stats := p.inventory.stats_of(&"chain")
	var ex := p.get_node(^"ChainExecutor") as ChainExecutor
	var e1 := _enemy(a.root, Vector2(200, 0))
	var e2 := _enemy(a.root, Vector2(400, 0))
	var e3 := _enemy(a.root, Vector2(600, 0))
	var far := _enemy(a.root, Vector2(600 + stats.chain_range + 200, 0))
	await _frames(2)
	var n := ex.fire()
	t.eq(n, 3, "raio acerta 3 alvos (count=%d)" % stats.count)
	t.check(e1.is_ancestor_of(ex.last_targets[0]), "primeiro salto no mais próximo")
	for e: Enemy in [e1, e2, e3]:
		t.check(e.health.health < e.health.max_health, "%s atingido" % e.name)
	t.eq(far.health.health, far.health.max_health, "fora do alcance do salto intacto")
	Engine.time_scale = 1.0
	a.root.free()
