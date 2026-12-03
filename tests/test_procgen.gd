extends TestCase
## Issue #14: mapa procedural por seed — determinismo, variedade, conectividade, zonas (spawn,
## POIs, segredo, chefe), caminhos alternativos, spawn seguro, formato de dados e aplicação no mundo.

const SEEDS: Array[int] = [7, 42, 1337, 2024, 90001, 555555]


func _gen(s: int) -> MapData:
	return MapGenerator.new().generate(s)


func _reach(m: MapData, from: Vector2i) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(m.width * m.height)
	var q: Array[Vector2i] = [from]
	seen[m.idx(from)] = 1
	while not q.is_empty():
		var p: Vector2i = q.pop_back()
		for o in MapGenerator.N4:
			var c := p + o
			if m.is_walkable(c) and seen[m.idx(c)] == 0:
				seen[m.idx(c)] = 1
				q.append(c)
	return seen


func test_same_seed_same_map() -> void:
	for s in [7, 90001]:
		var a := _gen(s)
		var b := _gen(s)
		t.eq(a.fingerprint(), b.fingerprint(), "seed %d reproduzível" % s)
	var g := MapGenerator.new()
	var first := g.generate(42).fingerprint()
	g.generate(43)
	t.eq(g.generate(42).fingerprint(), first, "o mesmo gerador não carrega estado entre mapas")


func test_seeds_give_distinct_maps() -> void:
	var prints := {}
	var maps: Array[MapData] = []
	for s in SEEDS:
		var m := _gen(s)
		prints[m.fingerprint()] = true
		maps.append(m)
	t.eq(prints.size(), SEEDS.size(), "6 seeds, 6 mapas diferentes")
	# Sobreposição do chão (Jaccard) comparada à de dois mapas aleatórios com a mesma ocupação:
	# os mapas são densos (~70% da área de salas), então o acaso já sobrepõe ~0,55.
	var gp: MapGenParams = load("res://data/maps/forest_gen.tres")
	var inner := float((gp.grid_size - 2 * gp.pad) * (gp.grid_size - 2 * gp.pad))   # onde pode haver chão
	var worst_excess := -1.0
	for i in maps.size():
		for j in range(i + 1, maps.size()):
			var a := maps[i].walkable
			var b := maps[j].walkable
			var inter := 0
			var uni := 0
			for k in a.size():
				inter += a[k] & b[k]
				uni += a[k] | b[k]
			var pa := minf(1.0, a.count(1) / inner)
			var pb := minf(1.0, b.count(1) / inner)
			var chance := pa * pb / (pa + pb - pa * pb)
			worst_excess = maxf(worst_excess, float(inter) / uni - chance)
			var same_layout := maps[i].zones.map(func(z: Dictionary) -> Array: return z["rect"]) 				== maps[j].zones.map(func(z: Dictionary) -> Array: return z["rect"])
			t.check(not same_layout, "seeds %d e %d com zonas (BSP) diferentes" % [SEEDS[i], SEEDS[j]])
	t.check(worst_excess < 0.15, "chão não mais parecido que o acaso permite (pior excesso %.2f)" % worst_excess)
	var boss := {}
	for m in maps:
		boss[m.boss] = true
	t.check(boss.size() >= 5, "arena do chefe muda de lugar (%d posições em 6 seeds)" % boss.size())


func test_every_floor_connected_and_zones_reachable() -> void:
	for s in SEEDS:
		var m := _gen(s)
		t.eq(m.validate().size(), 0, "seed %d válida: %s" % [s, ", ".join(m.validate())])
		var seen := _reach(m, m.spawn)
		var lost := 0
		for k in m.walkable.size():
			if m.walkable[k] == 1 and seen[k] == 0:
				lost += 1
		t.eq(lost, 0, "seed %d: todo chão ligado ao spawn (vizinhança 4)" % s)
		for z in m.zones:
			var c := Vector2i(z["center"][0], z["center"][1])
			t.check(m.is_walkable(c) and seen[m.idx(c)] == 1, "seed %d: zona %s alcançável" % [s, z["kind"]])
		t.check(m.floor_count() > 1000, "seed %d: área jogável ampla (%d células)" % [s, m.floor_count()])


func test_zone_kinds_loops_and_secret() -> void:
	for s in SEEDS:
		var m := _gen(s)
		t.eq(m.zones_of("spawn").size(), 1, "seed %d: um spawn" % s)
		t.eq(m.zones_of("boss").size(), 1, "seed %d: uma arena do chefe" % s)
		t.check(m.zones_of("poi").size() >= 2, "seed %d: POIs com template (%d)" % [s, m.zones_of("poi").size()])
		t.check(m.zones_of("room").size() >= 1, "seed %d: áreas abertas" % s)
		var loops := 0
		var secret_edges := 0
		for e in m.edges:
			loops += 1 if e["kind"] == "loop" else 0
			secret_edges += 1 if e["kind"] == "secret" else 0
		t.check(loops >= 2, "seed %d: caminhos alternativos (%d laços)" % [s, loops])
		t.check(m.edges.size() >= m.zones.size(), "seed %d: o grafo tem ciclo" % s)
		var secrets := m.zones_of("secret")
		t.eq(secrets.size(), 1, "seed %d: uma sala secreta" % s)
		if secrets.size() == 1:
			var id: int = secrets[0]["id"]
			var deg := 0
			for e in m.edges:
				if e["a"] == id or e["b"] == id:
					deg += 1
					t.eq(e["kind"], "secret", "seed %d: a sala secreta só tem o corredor estreito" % s)
			t.eq(deg, 1, "seed %d: sala secreta é beco (grau 1)" % s)
			t.eq(secret_edges, 1, "seed %d: um corredor secreto" % s)


func test_safe_spawn_and_far_boss() -> void:
	var p: MapGenParams = load("res://data/maps/forest_gen.tres")
	for s in SEEDS:
		var m := _gen(s)
		var ok := true
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				ok = ok and m.is_walkable(m.spawn + Vector2i(dx, dy))
		t.check(ok, "seed %d: chão livre 5×5 em volta do spawn" % s)
		var near := 0
		for o in m.objects:
			if o["solid"] and Vector2(o["cell"][0], o["cell"][1]).distance_to(Vector2(m.spawn)) < p.spawn_safe_radius - 1:
				near += 1
		t.eq(near, 0, "seed %d: nada sólido perto do spawn" % s)
		t.check(Vector2(m.boss).distance_to(Vector2(m.spawn)) > 14.0, "seed %d: chefe longe do spawn (%.0f células)" % [s, Vector2(m.boss).distance_to(Vector2(m.spawn))])


func test_data_format_roundtrip_and_validation() -> void:
	var m := _gen(1337)
	var errs := PackedStringArray()
	var back := MapData.from_json(m.to_json(), errs)
	t.check(back != null, "JSON volta a ser MapData (%s)" % ", ".join(errs))
	if back != null:
		t.eq(back.fingerprint(), m.fingerprint(), "ida e volta sem perda")
	var d: Dictionary = JSON.parse_string(m.to_json())
	t.eq(int(d["version"]), MapData.VERSION, "formato versionado")
	t.check(d["layers"].has("ground") and d["layers"].has("objects") and d["meta"].has("walkable"), "camadas separadas: ground, objects, walkable")
	var bad := d.duplicate(true)
	bad["version"] = 99
	t.check(MapData.from_dict(bad, PackedStringArray()) == null, "versão desconhecida rejeitada")
	bad = d.duplicate(true)
	(bad["layers"]["ground"] as Array).pop_back()
	t.check(MapData.from_dict(bad, PackedStringArray()) == null, "dimensões inconsistentes rejeitadas")
	bad = d.duplicate(true)
	bad["layers"]["ground"][0] = 9
	t.check(MapData.from_dict(bad, PackedStringArray()) == null, "terreno fora do intervalo rejeitado")
	t.check(MapData.from_json("{nao json", PackedStringArray()) == null, "JSON inválido rejeitado")


func test_templates_and_object_names_exist() -> void:
	var g := MapGenerator.new()
	for id in ["spawn_clearing", "ruin_hall", "crystal_grove", "corrupt_pool", "boss_arena", "secret_cache"]:
		t.check(g.templates.has(id), "template %s carregado e válido" % id)
	var lib := PropLibrary.new()
	var unknown := {}
	for t_id: String in g.templates:
		for spec: Array in (g.templates[t_id]["objects"] as Dictionary).values():
			if not lib.has(spec[0]):
				unknown[spec[0]] = true
	for s in SEEDS:
		for o in _gen(s).objects:
			if not lib.has(o["name"]):
				unknown[o["name"]] = true
	t.eq(unknown.keys(), [], "todos os objetos existem no atlas")


func test_generation_is_fast_enough() -> void:
	var g := MapGenerator.new()
	var t0 := Time.get_ticks_usec()
	for s in SEEDS:
		g.generate(s)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / SEEDS.size()
	t.check(ms < 400.0, "geração média %.0f ms" % ms)


func test_run_world_applies_map() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var w: RunWorld = (load("res://scenes/world/run_world.tscn") as PackedScene).instantiate()
	w.fixed_seed = 7
	w.use_director = false
	w.lights_enabled = false
	tree.root.add_child(w)
	for i in 3:
		await tree.physics_frame
	var m := w.map
	t.eq(w.map_seed, 7, "seed aplicada")
	t.eq(m.fingerprint(), _gen(7).fingerprint(), "o mundo usa o mesmo mapa da seed")
	t.eq(w.ground.local_to_map(w.player.position), m.spawn, "jogador nasce no spawn")
	t.check(w.ground.get_used_cells().size() >= (m.width + 2 * RunWorld.EXTRA) * (m.width + 2 * RunWorld.EXTRA), "chão cobre o mapa e a faixa extra")
	var stone_cell := Vector2i(-1, -1)
	for k in m.ground.size():
		if m.ground[k] == MapData.Terrain.STONE and m.walkable[k] == 1:
			stone_cell = Vector2i(k % m.width, k / m.width)
			break
	t.check(stone_cell.x >= 0 and w.stone.get_cell_source_id(stone_cell) != -1, "pedra das ruínas aplicada na camada Stone")
	t.check(w.nav != null, "NavGrid montada")
	if w.nav != null:
		var mism := 0
		for k in m.walkable.size():
			var c := Vector2i(k % m.width, k / m.width)
			if m.walkable[k] == 0 and w.nav.is_walkable(c):
				mism += 1
		t.eq(mism, 0, "paredes do mapa bloqueadas na navegação")
		t.check(w.nav.is_walkable(m.spawn), "spawn navegável")
	var walls := w.get_node_or_null(^"Walls")
	t.check(walls != null and walls.get_child_count() > 50, "colisão das bordas da floresta")
	t.eq(w.pause_menu.seed_text(), "Seed  7", "seed na pausa")
	w.pause_menu.open()
	t.check(tree.paused and w.pause_menu.visible, "pausa abre e congela a árvore")
	w.pause_menu.close()
	t.check(not tree.paused, "pausa fecha")
	w.free()


func test_player_blocked_by_forest_wall() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var w: RunWorld = (load("res://scenes/world/run_world.tscn") as PackedScene).instantiate()
	w.fixed_seed = 42
	w.use_director = false
	w.lights_enabled = false
	tree.root.add_child(w)
	await tree.physics_frame
	await tree.physics_frame
	var m := w.map
	# parede de borda com chão ao lado: o jogador anda do chão para dentro dela
	var target := Vector2i(-1, -1)
	var from := Vector2i(-1, -1)
	for k in m.walkable.size():
		var c := Vector2i(k % m.width, k / m.width)
		if m.walkable[k] == 1 and not m.is_walkable(c + Vector2i(1, 0)) and not m.is_walkable(c + Vector2i(2, 0)) \
				and m.is_walkable(c - Vector2i(1, 0)):
			from = c - Vector2i(1, 0)
			target = c + Vector2i(2, 0)
			break
	t.check(target.x >= 0, "achou uma borda")
	var p := w.player
	p.position = w.cell_position(from)
	var goal := w.cell_position(target)
	for i in 90:
		p.velocity = (goal - p.position).normalized() * 260.0
		p.move_and_slide()
		await tree.physics_frame
	var cell := w.ground.local_to_map(p.position)
	t.check(m.is_walkable(cell), "jogador continua no chão (%s), não entra na floresta" % str(cell))
	w.free()
