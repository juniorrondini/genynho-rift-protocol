extends TestCase
## Issue #49: Ruínas Digitais — dados do bioma, variantes de inimigos e chefe, progressão
## (floresta vencida libera as ruínas no portal), run no bioma escolhido e a mecânica da anomalia.

var _w: RunWorld


func after_each() -> void:
	if _w != null and is_instance_valid(_w):
		_w.free()
	_w = null
	RunWorld.next_biome = &""
	GameState.clear_run()


func test_biome_defs_are_complete() -> void:
	for id: StringName in BiomeDef.ORDER:
		var b := BiomeDef.get_def(id)
		t.check(b != null, "%s existe" % id)
		if b != null:
			t.eq(b.validate(), PackedStringArray(), "%s válido" % id)
	var ruins := BiomeDef.get_def(&"ruins")
	t.check(ruins.tileset != BiomeDef.get_def(&"forest").tileset, "tileset próprio")
	t.eq(ruins.tileset.get_source_count(), 4, "mesmo layout de fontes da floresta")
	t.check(ruins.props_json.contains("ruins"), "atlas de objetos próprio")
	t.eq(ruins.boss.id, &"guardian_ruins", "chefe próprio")
	t.check(ruins.anomaly_damage > 0.0 and ruins.anomaly_xp_mult > 1.0, "anomalia: risco e recompensa")
	t.eq(BiomeDef.get_def(&"forest").anomaly_damage, 0.0, "floresta sem a mecânica")


func test_ruins_props_cover_generator_names() -> void:
	var lib := PropLibrary.new(BiomeDef.get_def(&"ruins").props_json, BiomeDef.get_def(&"ruins").props_png)
	var forest := PropLibrary.new()
	for n in forest.names():
		t.check(lib.has(n), "objeto %s nas ruínas" % n)
		if lib.has(n):
			t.near(lib.footprint_px(n), forest.footprint_px(n), 0.01, "%s: mesmo footprint (colisão igual)" % n)


func test_ruins_enemies_are_stronger_variants() -> void:
	for id in ["slime", "beetle", "drone"]:
		var base := load("res://data/enemies/%s.tres" % id) as EnemyDef
		var v := load("res://data/enemies/ruins/%s.tres" % id) as EnemyDef
		t.eq(v.validate(), PackedStringArray(), "%s das ruínas válido" % id)
		t.eq(v.sprite_frames, base.sprite_frames, "%s: mesma arte" % id)
		t.check(absf(v.hue_shift_deg) > 30.0, "%s: outra paleta" % id)
		t.near(v.max_health, base.max_health * 1.35, 0.11, "%s: vida ×1,35" % id)
		t.check(v.contact_damage > base.contact_damage, "%s: dano maior" % id)
	var waves := load("res://data/spawning/ruins_waves.tres") as WaveTable
	for g in waves.groups:
		for m in g.members:
			t.check(String(m.id).ends_with("_ruins"), "onda %s usa variante (%s)" % [g.id, m.id])
	var boss := load("res://data/bosses/guardian_ruins.tres") as BossDef
	var guardian := load("res://data/bosses/guardian.tres") as BossDef
	t.check(boss.max_health > guardian.max_health * 1.25, "Guardião das ruínas mais resistente")
	t.eq(boss.summon.id, &"drone_ruins", "invoca drones das ruínas")
	t.eq(boss.phases.size(), guardian.phases.size(), "mesmas fases")


func test_forest_clear_unlocks_ruins() -> void:
	var p := SaveService.new_profile()
	t.eq(BiomeDef.unlocked(p).size(), 1, "perfil novo: só a floresta")
	t.eq(BiomeDef.register_clear(p, &"forest"), &"ruins", "vencer a floresta libera as ruínas")
	t.eq(BiomeDef.register_clear(p, &"forest"), &"", "liberação acontece uma vez")
	var ids := BiomeDef.unlocked(p).map(func(b: BiomeDef) -> StringName: return b.id)
	t.eq(ids, [&"forest", &"ruins"], "portal oferece os dois, na ordem")
	t.eq((p["biomes"]["cleared"] as Array), ["forest"], "floresta marcada como vencida")
	t.eq(SaveService.validate(p), PackedStringArray(), "perfil continua válido")


func test_run_uses_chosen_biome() -> void:
	RunWorld.next_biome = &"ruins"
	var tree := Engine.get_main_loop() as SceneTree
	_w = (load("res://scenes/world/run_world.tscn") as PackedScene).instantiate()
	_w.fixed_seed = 7
	_w.use_director = false
	_w.lights_enabled = false
	tree.root.add_child(_w)
	for i in 3:
		await tree.physics_frame
	t.eq(_w.biome.id, &"ruins", "bioma do portal")
	t.eq(GameState.run.biome, &"ruins", "registrado na run")
	t.eq(_w.ground.tile_set, BiomeDef.get_def(&"ruins").tileset, "chão das ruínas")
	t.eq(_w.wave_table, BiomeDef.get_def(&"ruins").wave_table, "ondas das ruínas")
	t.eq(RunWorld.next_biome, &"", "escolha consumida")
	var field := _w.get_node_or_null(^"AnomalyField") as AnomalyField
	t.check(field != null, "mecânica da anomalia ativa")
	if field == null:
		return
	# acha uma célula de anomalia e põe o Genynho nela
	var cell := Vector2i(-1, -1)
	for r in _w.map.height:
		for c in _w.map.width:
			if _w.map.terrain_at(Vector2i(c, r)) == MapData.Terrain.CORRUPT and _w.map.is_walkable(Vector2i(c, r)):
				cell = Vector2i(c, r)
				break
		if cell.x >= 0:
			break
	t.check(cell.x >= 0, "o mapa das ruínas tem anomalia")
	var hp := _w.player.health.health
	_w.player.global_position = _w.cell_position(cell)
	for i in 40:   # ~0,67 s
		await tree.physics_frame
	t.check(field.inside, "jogador sobre a anomalia")
	t.near(GameState.run.zone_xp_mult, 1.5, 0.001, "XP ×1,5 na anomalia")
	t.check(_w.player.health.health < hp, "a anomalia corrói (%.0f -> %.0f)" % [hp, _w.player.health.health])
	var before := GameState.run.total_xp
	GameState.add_xp(10)
	t.eq(GameState.run.total_xp - before, 15, "10 de XP viram 15")


func test_forest_run_unchanged() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	_w = (load("res://scenes/world/run_world.tscn") as PackedScene).instantiate()
	_w.fixed_seed = 7
	_w.use_director = false
	_w.lights_enabled = false
	tree.root.add_child(_w)
	await tree.physics_frame
	t.eq(_w.biome.id, &"forest", "sem escolha: floresta")
	t.check(_w.get_node_or_null(^"AnomalyField") == null, "sem mecânica de anomalia")
	t.eq(_w.ground.tile_set, BiomeDef.get_def(&"forest").tileset, "chão da floresta")
