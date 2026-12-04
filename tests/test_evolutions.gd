extends TestCase
## Issue #26: receitas de evolução (arma no nível máximo + passiva) e as quatro armas evoluídas,
## cada uma com mecânica nova (descarga em área, incêndio, ricochete + divisão + teleguiado, vórtice).

var _root: Node2D


func before_each() -> void:
	_root = Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_root)


func after_each() -> void:
	if is_instance_valid(_root):
		_root.free()
	_root = null


func _frames(n: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in n:
		await tree.physics_frame


func _player() -> Player:
	var pool := ProjectilePool.new()
	pool.prewarm = 32
	_root.add_child(pool)
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	_root.add_child(p)
	return p


func _enemy(pos: Vector2, hp: float = 2000.0) -> Enemy:
	var e: Enemy = (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate()
	e.position = pos
	_root.add_child(e)
	e.set_physics_process(false)
	e.health.max_health = hp
	e.health.revive()
	return e


func _evo(id: String) -> EvolutionDef:
	return load("res://data/evolutions/%s.tres" % id) as EvolutionDef


## Cumpre a receita: arma no nível máximo e a passiva.
func _fulfil(p: Player, ev: EvolutionDef) -> void:
	while p.inventory.level_of(ev.weapon.id) < ev.weapon.max_level():
		p.inventory.add(ev.weapon)
	while p.stats.level_of(ev.passive.id) < ev.passive_level:
		p.passives.add(ev.passive)


func test_recipes_are_valid() -> void:
	var pool := load("res://data/progression/upgrade_pool.tres") as UpgradePool
	t.eq(pool.validate(), PackedStringArray(), "pool válido com receitas")
	t.check(pool.evolutions.size() >= 4, "≥ 4 evoluções (%d)" % pool.evolutions.size())
	var results := {}
	for ev in pool.evolutions:
		t.eq(ev.validate(), PackedStringArray(), "%s válida" % ev.id)
		results[ev.result.id] = true
		t.check(TranslationServer.translate(ev.result.name_key) != ev.result.name_key, "%s com nome traduzido" % ev.id)
	t.eq(results.size(), pool.evolutions.size(), "resultados distintos")


func test_recipe_needs_max_level_and_passive() -> void:
	var p := _player()
	await _frames(1)
	var ev := _evo("ion_storm")
	var d := UpgradeDrafter.new()
	p.inventory.add(ev.weapon)
	while p.inventory.level_of(ev.weapon.id) < ev.weapon.max_level() - 1:
		p.inventory.add(ev.weapon)
	p.passives.add(ev.passive)
	t.check(not ev.ready_for(p.inventory, p.stats), "arma abaixo do máximo: não")
	p.inventory.add(ev.weapon)
	t.check(ev.ready_for(p.inventory, p.stats), "arma no máximo + passiva: pronta")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var cards := d.draft(3, rng, p.inventory, p.stats, 6)
	t.eq(cards[0]["kind"], UpgradeDrafter.Kind.EVOLUTION, "carta de evolução garantida")
	t.eq(cards[0]["def"], ev, "a receita pronta")
	var info := d.describe(cards[0], p.inventory, p.stats)
	t.eq(info["tag"], "Evolução", "etiqueta")
	t.check(String(info["lines"][0]).contains("Nv 5"), "mostra a receita: %s" % info["lines"][0])
	var evolved := [false]
	var cb := func(_e: EvolutionDef) -> void: evolved[0] = true
	EventBus.weapon_evolved.connect(cb)
	d.apply(cards[0], p)
	EventBus.weapon_evolved.disconnect(cb)
	t.check(evolved[0], "evento de evolução")
	t.check(p.inventory.has(&"ion_storm") and not p.inventory.has(&"chain"), "a arma virou a Tempestade de Íons")
	t.check(not ev.ready_for(p.inventory, p.stats), "não evolui de novo")
	for c in d.draft(3, rng, p.inventory, p.stats, 6):
		t.check(c["kind"] != UpgradeDrafter.Kind.EVOLUTION, "sem carta de evolução depois")


func test_ion_storm_discharges_around_targets() -> void:
	var p := _player()
	await _frames(1)
	_fulfil(p, _evo("ion_storm"))
	p.inventory.evolve(&"chain", _evo("ion_storm").result)
	var ex := p.get_node(^"IonStormExecutor") as ChainExecutor
	t.check(ex != null, "executor do raio")
	ex.stats = ex.stats.duplicate()
	ex.stats.count = 1   # só um alvo do raio: o vizinho só pode levar a descarga
	ex.stats.knockback = 0.0
	var target := _enemy(p.global_position + Vector2(200, 0))
	var nb := _enemy(p.global_position + Vector2(280, 20))
	var hp := nb.health.health
	ex.fire()
	t.eq(ex.last_targets.size(), 1, "um alvo do raio")
	t.check(nb.health.health < hp, "vizinho levou a descarga (%.0f)" % (hp - nb.health.health))
	t.check(ex.storm_hits >= 1, "descarga contabilizada")


func test_solar_crown_ignites() -> void:
	var p := _player()
	await _frames(1)
	_fulfil(p, _evo("solar_crown"))
	p.inventory.evolve(&"orbit", _evo("solar_crown").result)
	var ex := p.get_node(^"SolarCrownExecutor") as OrbitExecutor
	t.check(ex != null and ex.stats.count == 5, "cinco sóis")
	var e := _enemy(p.global_position + Vector2(ex.stats.orbit_radius, 0))
	await _frames(40)
	t.check(p.passives.burning.has(e), "acerto do sol incendeia")
	var hp := e.health.health
	await _frames(40)
	t.check(e.health.health < hp, "queima e orbes seguem causando dano")


func test_neural_net_bounces_and_splits() -> void:
	var w := _evo("neural_net").result
	t.check(w.bounces > 0 and w.split_count > 0 and w.homing_turn_deg > 0.0, "ricochete, divisão e teleguiado")
	var p := _player()
	await _frames(1)
	_fulfil(p, _evo("neural_net"))
	p.inventory.evolve(&"pulse", w)
	t.eq(p.weapon.id, &"neural_net", "o disparo principal é a Rede Neural")
	var a := _enemy(p.global_position + Vector2(240, 0))
	var b := _enemy(p.global_position + Vector2(340, 40))
	var hp_b := b.health.health
	p.request_attack(Vector2.RIGHT)
	await _frames(50)
	t.check(a.health.health < a.health.max_health, "acertou o primeiro")
	t.check(b.health.health < hp_b, "ricochete/divisão chegou ao segundo")


func test_singularity_pulls_and_implodes() -> void:
	var p := _player()
	await _frames(1)
	_fulfil(p, _evo("singularity"))
	p.inventory.evolve(&"pulse", _evo("singularity").result)
	t.check(p.weapon == null, "sem disparo de projétil: o vórtice substitui o pulso")
	var ex := p.get_node(^"SingularityExecutor") as VortexExecutor
	t.check(ex != null, "executor do vórtice")
	ex.set_physics_process(false)
	ex.cooldown_left = 999.0   # só o vórtice lançado no teste
	var target := _enemy(p.global_position + Vector2(300, 0))
	target.set_physics_process(true)
	var side := _enemy(p.global_position + Vector2(300, 60))
	side.set_physics_process(true)
	var hp := side.health.health
	t.check(ex.launch(), "lançou")
	var v: Dictionary = ex.vortices[0]
	for i in 30:   # viagem
		ex._physics_process(1.0 / 60.0)
		await _frames(1)
	var center := (v["node"] as Node2D).global_position
	var d0 := Vector2(side.global_position - center)
	d0.y *= 2.0
	for i in 40:
		ex._physics_process(1.0 / 60.0)
		await _frames(1)
	var d1 := Vector2(side.global_position - center)
	d1.y *= 2.0
	t.check(d1.length() < d0.length(), "puxou para o centro (%.0f → %.0f)" % [d0.length(), d1.length()])
	t.check(side.health.health < hp, "dano periódico")
	for i in 80:
		ex._physics_process(1.0 / 60.0)
	t.check(ex.vortices.is_empty(), "vórtice acabou")
	t.check(ex.last_implode_hits >= 1, "implosão atingiu (%d)" % ex.last_implode_hits)


func test_one_pulse_evolution_per_run() -> void:
	var p := _player()
	await _frames(1)
	var nn := _evo("neural_net")
	var sg := _evo("singularity")
	_fulfil(p, nn)
	_fulfil(p, sg)
	var d := UpgradeDrafter.new()
	t.eq(d.ready_evolutions(p.inventory, p.stats).size(), 2, "as duas receitas do pulso prontas")
	d.apply({"kind": UpgradeDrafter.Kind.EVOLUTION, "def": nn, "rarity": 4}, p)
	t.eq(d.ready_evolutions(p.inventory, p.stats).size(), 0, "pulso evoluído: a outra receita some")
