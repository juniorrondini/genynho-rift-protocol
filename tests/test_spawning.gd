extends TestCase
## Issue #20: orçamento de ameaça por tempo, grupos por composição, elites por tempo, limite de
## entidades, surgimento fora da tela em células livres, invulnerabilidade curta do jogador.

const TABLE_PATH := "res://data/spawning/forest_waves.tres"


func _table() -> WaveTable:
	return load(TABLE_PATH) as WaveTable


## Diretor fora da árvore, com spawner falso que registra os pedidos. `alive` fixo (Callable).
func _director(table: WaveTable, run_seed: int, alive: Array) -> Dictionary:
	var d := SpawnDirector.new()
	_made.append(d)
	d.setup(table, run_seed)
	var log := []
	d.alive_counter = func() -> int: return int(alive[0])
	d.spawner = func(defs: Array[EnemyDef], elite: bool, _spread: float) -> int:
		log.append({"t": d.time, "n": defs.size(), "elite": elite, "ids": defs.map(func(e: EnemyDef) -> StringName: return e.id)})
		return defs.size()
	return {"d": d, "log": log}


var _made: Array[SpawnDirector] = []


func _free_directors() -> void:
	for d in _made:
		if is_instance_valid(d):
			d.free()
	_made.clear()


func _run(d: SpawnDirector, seconds: float, dt: float = 0.1) -> void:
	var steps := roundi(seconds / dt)
	for i in steps:
		d.step(dt)


func test_table_data_is_valid() -> void:
	var w := _table()
	t.eq(w.validate().size(), 0, "tabela válida: %s" % ", ".join(w.validate()))
	t.check(w.groups.size() >= 5, "vários grupos por composição (%d)" % w.groups.size())
	var mixed := 0
	for g in w.groups:
		if g.members.size() > 1:
			mixed += 1
	t.check(mixed >= 3, "grupos mistos (%d)" % mixed)
	for id in ["slime", "beetle", "drone"]:
		var e: EnemyDef = load("res://data/enemies/%s.tres" % id)
		t.eq(e.validate().size(), 0, "%s válido" % id)


func test_budget_curve_grows_and_integral_matches() -> void:
	var w := _table()
	t.check(w.budget_rate(600.0) > w.budget_rate(300.0) and w.budget_rate(300.0) > w.budget_rate(0.0), "ameaça/min cresce")
	t.check(w.budget_rate(600.0) > w.budget_rate(0.0) * 8.0, "pressão no minuto 10 bem maior que no início")
	var acc := 0.0
	var dt := 0.05
	for i in roundi(480.0 / dt):
		acc += w.budget_rate(i * dt + dt * 0.5) / 60.0 * dt
	t.near(w.budget_total(480.0), acc, acc * 0.001, "integral fechada = soma numérica")


func test_director_spends_budget_over_time() -> void:
	var w := _table()
	var r := _director(w, 7, [0])
	var d: SpawnDirector = r.d
	var spent_by_min := []
	for m in 10:
		var before := d.spent
		_run(d, 60.0)
		spent_by_min.append(d.spent - before)
	var top := 0.0
	for g in w.groups:
		top = maxf(top, g.cost())
	t.near(d.earned, w.budget_total(600.0), 0.01, "acumulou a curva inteira")
	t.check(d.spent <= d.earned + w.start_credit + 0.001, "nunca gasta mais que o orçamento")
	t.check(d.spent >= d.earned + w.start_credit - top - 1.0, "gasta quase tudo (sobra < grupo mais caro)")
	t.check(spent_by_min[9] > spent_by_min[0] * 5.0, "gasto do minuto 10 ≫ minuto 1 (%.0f vs %.0f)" % [spent_by_min[9], spent_by_min[0]])
	var ok := true
	for m in range(1, 10):
		ok = ok and spent_by_min[m] >= spent_by_min[m - 1] * 0.75
	t.check(ok, "pressão sobe minuto a minuto: %s" % str(spent_by_min.map(func(x: float) -> int: return roundi(x))))
	_free_directors()


func test_groups_respect_time_windows() -> void:
	var w := _table()
	var r := _director(w, 11, [0])
	_run(r.d, 600.0)
	var by_id := {}
	for g in w.groups:
		by_id[String(g.id)] = g
	var seen := {}
	var ok := true
	for e in r.log:
		if e.elite:
			continue
		for g: SpawnGroup in w.groups:
			if g.size() == e.n and g.expand().map(func(x: EnemyDef) -> StringName: return x.id) == e.ids:
				seen[String(g.id)] = true
				ok = ok and g.is_eligible(e.t)
	t.check(ok, "nenhum grupo fora da janela de tempo")
	t.check(seen.size() >= 5, "grupos variados em 10 min (%s)" % ", ".join(seen.keys()))
	t.check(seen.has("rift_column"), "o grupo mais caro também aparece")
	var first: float = r.log[0].t
	t.check(first <= 1.0, "primeiro grupo logo no início (%.1f s)" % first)
	_free_directors()


func test_elites_by_time_only() -> void:
	var w := _table()
	var r := _director(w, 3, [0])
	_run(r.d, w.elite_start - 1.0)
	t.eq(r.d.elites_spawned, 0, "nenhuma elite antes de %d s" % int(w.elite_start))
	_run(r.d, 601.0 - (w.elite_start - 1.0))
	var expected := int((600.0 - w.elite_start) / w.elite_interval) + 1
	t.eq(r.d.elites_spawned, expected, "uma elite a cada %d s" % int(w.elite_interval))
	var e := w.make_elite(load("res://data/enemies/beetle.tres"))
	var base: EnemyDef = load("res://data/enemies/beetle.tres")
	t.check(e.elite and e.individual_path and e.super_armor, "elite: aura, A*, super armor")
	t.near(e.max_health, base.max_health * w.elite_health_mult, 0.01, "vida multiplicada")
	t.check(e.visual_scale >= 1.3 and e.visual_scale <= 1.6, "escala de elite (ART_DIRECTION: 1,3–1,6)")
	t.check(e.xp_value >= XpGemField.GOLD_VALUE, "elite de besouro solta fragmento dourado (%d)" % e.xp_value)
	t.check(base.elite == false and base.visual_scale == 1.0, "definição base intacta")
	_free_directors()


func test_entity_cap_holds_and_excess_budget_is_dropped() -> void:
	var w := _table()
	var alive := [w.max_alive - 2]
	var r := _director(w, 5, alive)
	var d: SpawnDirector = r.d
	_run(d, 200.0)
	var groups := 0
	for e in r.log:
		if not e.elite:
			groups += 1
			t.check(e.n <= 2, "grupo cabe no limite")
	t.check(d.credit <= w.bank_limit(d.time) + 0.001, "crédito guardado tem teto (%.0f)" % d.credit)
	alive[0] = 0
	var before: int = r.log.size()
	_run(d, 1.0)
	var burst := 0
	for i in range(before, r.log.size()):
		burst += int(r.log[i].n)
	t.check(burst <= 40, "liberado o limite, sem avalanche (%d de uma vez)" % burst)
	_free_directors()


func test_same_seed_same_waves() -> void:
	var a := _director(_table(), 99, [0])
	var b := _director(_table(), 99, [0])
	_run(a.d, 300.0)
	_run(b.d, 300.0)
	t.eq(a.log.size(), b.log.size(), "mesmo número de grupos")
	t.eq(str(a.log), str(b.log), "mesma sequência")
	_free_directors()


func _layer(root: Node) -> TileMapLayer:
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = Vector2i(128, 64)
	var l := TileMapLayer.new()
	l.tile_set = ts
	root.add_child(l)
	return l


func test_spawn_points_are_offscreen_and_walkable() -> void:
	var root := Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	var g := NavGrid.new(_layer(root), Vector2i(34, 34))
	for y in 34:   # faixa bloqueada atravessando o mapa
		g.set_walkable(Vector2i(20, y), false)
	var cells := SpawnDirector.walkable_cells(g)
	var center := g.center_of(Vector2i(17, 17))
	var view := Rect2(center - Vector2(640, 360), Vector2(1280, 720))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var ok := true
	var far := true
	for i in 200:
		var p := SpawnDirector.pick_point(g, cells, rng, view, center)
		ok = ok and p.is_finite() and g.is_walkable_at(p) and not view.grow(SpawnDirector.VIEW_MARGIN).has_point(p)
		var d := p - center
		far = far and Vector2(d.x, d.y * 2.0).length() <= SpawnDirector.MAX_SPAWN_DISTANCE + 1.0
	t.check(ok, "200 pontos fora da tela e em células livres")
	t.check(far, "perto o bastante para chegar logo")
	var huge := Rect2(center - Vector2(1e5, 1e5), Vector2(2e5, 2e5))
	t.check(not SpawnDirector.pick_point(g, cells, rng, huge, center).is_finite(), "sem lugar fora da tela: não surge")
	root.free()


func test_director_spawns_real_enemies_in_world() -> void:
	var root := Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	var g := NavGrid.new(_layer(root), Vector2i(34, 34))
	var player := Node2D.new()
	player.position = g.center_of(Vector2i(17, 17))
	root.add_child(player)
	var d := SpawnDirector.new()
	d.setup(_table(), 21)
	d.nav = g
	d.world = root
	d.player = player
	var spawned := []
	d.alive_counter = func() -> int: return spawned.size()
	root.add_child(d)
	d.set_physics_process(false)
	var cb := func(e: Node2D) -> void: spawned.append(e)
	EventBus.elite_spawned.connect(cb)
	d.fast_forward(_table().elite_start)
	d.credit = 100.0   # cobre qualquer grupo pendente
	d.step(0.1)
	EventBus.elite_spawned.disconnect(cb)
	var enemies := root.get_children().filter(func(n: Node) -> bool: return n is Enemy)
	t.check(enemies.size() >= 2, "elite + grupo instanciados (%d)" % enemies.size())
	t.eq(spawned.size(), 1, "sinal de elite emitido")
	var elite: Enemy = spawned[0]
	t.check(elite.has_node("EliteAura"), "elite tem aura")
	t.check(elite.sprite.scale.x > 1.3, "elite maior")
	var ok := true
	for e: Enemy in enemies:
		ok = ok and g.is_walkable_at(e.position)
	t.check(ok, "todos em células livres")
	root.free()


func test_player_iframes_after_damage() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var root := Node2D.new()
	tree.root.add_child(root)
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	root.add_child(p)
	var hp := p.health.health
	p.health.take_damage(10.0)
	p.health.take_damage(10.0)
	t.eq(p.health.health, hp - 10.0, "segundo golpe no mesmo instante é ignorado")
	t.check(p.invulnerable, "invulnerável logo após o dano")
	for i in roundi(p.hurt_iframes * 60.0) + 4:
		await tree.physics_frame
	t.check(not p.invulnerable, "invulnerabilidade acaba")
	t.eq(p.sprite.modulate.a, 1.0, "para de piscar")
	p.health.take_damage(10.0)
	t.eq(p.health.health, hp - 20.0, "volta a levar dano")
	root.free()
