extends TestCase
## Issue #27: afixos de elite (sorteio determinístico, multiplicadores, Blindado, Vampírico,
## Explosivo, Rift-tocado), placa do elite, baú selado garantido e recompensas por raridade.

const TABLE_PATH := "res://data/spawning/forest_waves.tres"

var _root: Node2D


func before_each() -> void:
	_root = Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_root)


func after_each() -> void:
	if is_instance_valid(_root):
		_root.free()
	_root = null
	var tree := Engine.get_main_loop() as SceneTree
	tree.paused = false
	GameState.clear_run()


func _frames(n: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in n:
		await tree.physics_frame


func _table() -> WaveTable:
	return load(TABLE_PATH) as WaveTable


func _affix(id: String) -> AffixDef:
	return load("res://data/affixes/%s.tres" % id) as AffixDef


func _player(pos: Vector2) -> Player:
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	p.position = pos
	_root.add_child(p)
	return p


func _elite(pos: Vector2, affixes: Array[AffixDef]) -> Enemy:
	var e: Enemy = (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate()
	e.definition = _table().make_elite(load("res://data/enemies/beetle.tres"), affixes)
	e.position = pos
	_root.add_child(e)
	return e


func test_affix_data_and_rolls_are_deterministic() -> void:
	var w := _table()
	t.eq(w.elite_affix_pool.size(), 5, "cinco afixos no pool da floresta")
	for a in w.elite_affix_pool:
		t.eq(a.validate(), PackedStringArray(), "%s válido" % a.id)
		t.check(a.icon != null, "%s tem ícone" % a.id)
	t.eq(w.affix_count(w.elite_start), 1, "um afixo no começo")
	t.eq(w.affix_count(w.elite_double_affix_time), 2, "dois afixos a partir de %d s" % int(w.elite_double_affix_time))
	var r1 := RandomNumberGenerator.new()
	r1.seed = 77
	var r2 := RandomNumberGenerator.new()
	r2.seed = 77
	for k in 20:
		var a := w.roll_affixes(2, r1)
		var b := w.roll_affixes(2, r2)
		t.eq(a, b, "mesma seed, mesmos afixos")
		t.check(a[0] != a[1], "afixos distintos no mesmo elite")


func test_make_elite_applies_affix_multipliers() -> void:
	var w := _table()
	var base: EnemyDef = load("res://data/enemies/beetle.tres")
	var swift := _affix("swift")
	var armored := _affix("armored")
	var e := w.make_elite(base, [swift, armored] as Array[AffixDef])
	t.near(e.max_health, base.max_health * w.elite_health_mult * swift.health_mult * armored.health_mult, 0.01, "vida × afixos")
	t.near(e.move_speed, base.move_speed * w.elite_speed_mult * swift.speed_mult * armored.speed_mult, 0.01, "velocidade × afixos")
	t.near(e.attack_cooldown, base.attack_cooldown * swift.cooldown_mult * armored.cooldown_mult, 0.001, "recarga × afixos")
	t.eq(e.affixes.size(), 2, "afixos copiados para a definição")
	t.check(base.affixes.is_empty(), "definição base intacta")
	t.eq(EliteAffixes.title_of(e).split(" ").size() >= 3, true, "título com nome + adjetivos: %s" % EliteAffixes.title_of(e))


func test_armored_resists_and_reduces_knockback() -> void:
	var e := _elite(Vector2.ZERO, [_affix("armored")] as Array[AffixDef])
	await _frames(1)
	t.check(e.elite_affixes != null, "componente de afixos anexado")
	t.near(float(e.hurtbox.resistances.get(Damage.Type.PHYSICAL, 0.0)), _affix("armored").resist, 0.001, "resistência física")
	t.near(e.knock_scale, _affix("armored").knockback_mult, 0.001, "recuo reduzido")


func test_vampiric_heals_on_hit_and_regenerates() -> void:
	var p := _player(Vector2(600, 0))
	var e := _elite(Vector2.ZERO, [_affix("vampiric")] as Array[AffixDef])
	await _frames(1)
	e.health.take_damage(e.health.max_health * 0.5)
	var before := e.health.health
	e.contact.hit.emit(p.hurtbox)
	t.near(e.health.health - before, e.health.max_health * _affix("vampiric").lifesteal, 0.5, "cura ao acertar o jogador")
	var mid := e.health.health
	await _frames(30)
	t.check(e.health.health > mid, "regenera com o tempo")


func test_explosive_blast_hits_only_inside_radius() -> void:
	var p := _player(Vector2(0, 0))
	var near := DelayedBlast.new()
	near.radius = 170.0
	near.damage = 24.0
	near.position = Vector2(100, 20)
	_root.add_child(near)
	var far := DelayedBlast.new()
	far.radius = 170.0
	far.damage = 24.0
	far.position = Vector2(600, 0)
	_root.add_child(far)
	await _frames(1)
	var hp := p.health.health
	far.detonate()
	t.check(not far.hit_player, "fora do raio não acerta")
	near.detonate()
	t.check(near.hit_player, "dentro do raio acerta")
	t.check(p.health.health < hp, "o jogador perdeu vida")


func test_explosive_elite_leaves_blast_on_death() -> void:
	_player(Vector2(900, 0))
	var e := _elite(Vector2.ZERO, [_affix("explosive")] as Array[AffixDef])
	await _frames(1)
	e.health.take_damage(e.health.max_health * 10.0)
	await _frames(2)
	var blasts := _root.get_children().filter(func(n: Node) -> bool: return n is DelayedBlast)
	t.eq(blasts.size(), 1, "explosão marcada onde o elite caiu")


func test_rift_touched_blinks_toward_player() -> void:
	var p := _player(Vector2(1200, 0))
	var e := _elite(Vector2.ZERO, [_affix("rift_touched")] as Array[AffixDef])
	await _frames(1)
	e.target = p
	var before := (p.global_position - e.global_position).length()
	t.check(e.elite_affixes.try_blink(), "salta quando longe")
	var after := (p.global_position - e.global_position).length()
	t.check(after < before - 100.0, "aproximou-se do jogador (%.0f -> %.0f)" % [before, after])
	e.global_position = p.global_position + Vector2(60, 0)
	t.check(not e.elite_affixes.try_blink(), "perto não salta")


func test_elite_hud_tracks_and_drops_on_death() -> void:
	var hud := EliteHud.attach(_root)
	var e := _elite(Vector2.ZERO, [_affix("swift"), _affix("vampiric")] as Array[AffixDef])
	await _frames(1)
	EventBus.elite_spawned.emit(e)
	t.check(hud.plates.has(e), "placa criada para o elite")
	var plate := hud.plates[e] as Control
	t.eq((plate.get_node(^"Icons") as Control).get_child_count(), 2, "um ícone por afixo")
	t.eq((plate.get_node(^"Title") as Label).text, EliteAffixes.title_of(e.definition), "nome com afixos")
	e.health.take_damage(50.0)
	t.near((plate.get_node(^"Bar") as TextureProgressBar).value, e.health.health, 0.01, "barra acompanha a vida")
	e.health.take_damage(e.health.max_health * 10.0)
	await _frames(1)
	t.check(not hud.plates.has(e), "placa removida na morte")


func test_elite_death_drops_sealed_chest() -> void:
	var loot := RunLoot.attach(_root, _root, 1234)
	_player(Vector2(2000, 0))
	var e := _elite(Vector2(40, 30), [_affix("armored")] as Array[AffixDef])
	await _frames(1)
	e.health.take_damage(e.health.max_health * 10.0)
	await _frames(2)
	var chests := _root.get_children().filter(func(n: Node) -> bool: return n is Chest)
	t.eq(chests.size(), 1, "um baú por elite")
	t.eq(loot.chests_dropped, 1, "contador do saque")
	if chests.size() == 1:
		var c := chests[0] as Chest
		t.eq(c.rarity, Chest.Rarity.SEALED, "baú selado")
		t.check(c.global_position.distance_to(Vector2(40, 38)) < 1.0, "cai onde o elite morreu")


func test_chest_rewards_by_rarity() -> void:
	GameState.start_run(99)
	var p := _player(Vector2(3000, 0))
	var screen := LevelUpScreen.attach(_root)
	await _frames(1)
	p.health.take_damage(p.health.max_health * 0.5)
	var common := Chest.make(Chest.Rarity.COMMON, 1)
	_root.add_child(common)
	var hp := p.health.health
	var g := common.open(p)
	t.check(int(g["xp"]) > 0 and float(g["heal"]) > 0.0 and not g["card"], "comum: XP + vida, sem carta")
	t.check(p.health.health > hp, "curou")
	var epic := Chest.make(Chest.Rarity.EPIC, 2)
	_root.add_child(epic)
	g = epic.open(p)
	t.eq(int(g["fragments"]), 6, "épico: fragmentos")
	t.check(g["card"], "épico: carta extra")
	t.eq(GameState.run.chest_fragments, 6, "fragmentos somados à run")
	t.eq(screen.bonus.size(), 1, "escolha extra na fila")
	t.eq(float(screen.bonus[0]["luck"]), 3.0, "sorte do épico")
	t.eq(epic.open(p), g, "abrir de novo não dá outra recompensa")
	t.eq(GameState.run.chests, 2, "baús contados na run")
	var seen := {}
	for s in 60:
		var sealed := Chest.make(Chest.Rarity.SEALED, s)
		seen[sealed.roll_content()] = true
		sealed.free()
	t.check(seen.has(Chest.Rarity.RARE) and seen.has(Chest.Rarity.EPIC) and seen.size() == 2, "selado: raro ou épico")
	screen.free()


func test_chest_opens_on_player_touch() -> void:
	var p := _player(Vector2(0, 0))
	var c := Chest.make(Chest.Rarity.RARE, 5)
	c.position = Vector2(400, 0)
	_root.add_child(c)
	await _frames(2)
	t.check(not c.opened, "longe, fechado")
	p.global_position = Vector2(380, 0)
	await _frames(2)
	t.check(c.opened, "encostou, abriu")
