extends TestCase
## Issue #17: comportamentos de projétil por dados (atravessar, ricochete, fragmentação,
## teleguiado), um acerto por alvo, projéteis inimigos e validação da definição.


func _frames(n: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in n:
		await tree.physics_frame


func _arena() -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var root := Node2D.new()
	tree.root.add_child(root)
	var pool := ProjectilePool.new()
	pool.prewarm = 64
	root.add_child(pool)
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	p.position = Vector2(-4000, 0)  # fora do caminho, salvo quando o teste o posiciona
	root.add_child(p)
	p.set_physics_process(false)
	return {"root": root, "pool": pool, "player": p}


func _enemy(root: Node, pos: Vector2, hp: float = 1000.0) -> Enemy:
	var e: Enemy = (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate()
	e.position = pos
	root.add_child(e)
	e.set_physics_process(false)
	e.health.max_health = hp
	e.health.revive()
	return e


func _weapon(changes: Dictionary = {}) -> WeaponDef:
	var w: WeaponDef = (load("res://data/weapons/pulse.tres") as WeaponDef).duplicate()
	w.crit_chance = 0.0
	w.knockback = 0.0
	for k: String in changes:
		w.set(k, changes[k])
	return w


func _lost(e: Enemy) -> float:
	return e.health.max_health - e.health.health


func _done(a: Dictionary) -> void:
	Engine.time_scale = 1.0
	a.root.free()


func test_without_pierce_only_first_target_is_hit() -> void:
	var a := _arena()
	var line := [_enemy(a.root, Vector2(150, 0)), _enemy(a.root, Vector2(260, 0)), _enemy(a.root, Vector2(370, 0))]
	a.pool.fire(Vector2.ZERO, Vector2.RIGHT, _weapon(), a.player, HitboxComponent.Team.PLAYER)
	await _frames(45)
	t.eq(_lost(line[0]), 12.0, "primeiro alvo recebe um acerto")
	t.eq(_lost(line[1]) + _lost(line[2]), 0.0, "os de trás não são atingidos")
	t.eq(a.pool.active_count, 0, "projétil terminou no acerto")
	_done(a)


func test_pierce_hits_each_target_once() -> void:
	var a := _arena()
	var line := [_enemy(a.root, Vector2(150, 0)), _enemy(a.root, Vector2(260, 0)), _enemy(a.root, Vector2(370, 0))]
	a.pool.fire(Vector2.ZERO, Vector2.RIGHT, _weapon({"pierce": 2}), a.player, HitboxComponent.Team.PLAYER)
	await _frames(45)
	for e: Enemy in line:
		t.eq(_lost(e), 12.0, "cada alvo atravessado recebe exatamente um acerto")
	_done(a)


func test_bounce_redirects_to_nearest_unhit_target() -> void:
	var a := _arena()
	var first := _enemy(a.root, Vector2(200, 0))
	var side := _enemy(a.root, Vector2(220, 170))   # fora da linha de tiro
	a.pool.fire(Vector2.ZERO, Vector2.RIGHT, _weapon({"bounces": 1, "bounce_range": 260.0}), a.player, HitboxComponent.Team.PLAYER)
	await _frames(60)
	t.eq(_lost(first), 12.0, "primeiro alvo atingido uma vez")
	t.eq(_lost(side), 12.0, "ricochete atinge o alvo fora da linha")
	var b := _arena()
	_enemy(b.root, Vector2(200, 0))
	var side2 := _enemy(b.root, Vector2(220, 170))
	b.pool.fire(Vector2.ZERO, Vector2.RIGHT, _weapon(), b.player, HitboxComponent.Team.PLAYER)
	await _frames(60)
	t.eq(_lost(side2), 0.0, "sem ricochete, o alvo fora da linha não é atingido")
	_done(a)
	_done(b)


func test_split_spawns_fragments_that_skip_the_parent_target() -> void:
	var a := _arena()
	var first := _enemy(a.root, Vector2(180, 0))
	var up := _enemy(a.root, Vector2(330, -75))
	var down := _enemy(a.root, Vector2(330, 75))
	var w := _weapon({"split_count": 3, "split_angle_deg": 60.0, "split_damage_scale": 0.5, "split_range": 300.0})
	var spawned := [0]
	a.pool.fire(Vector2.ZERO, Vector2.RIGHT, w, a.player, HitboxComponent.Team.PLAYER)
	for i in 40:
		await _frames(1)
		spawned[0] = maxi(spawned[0], a.pool.active_count)
	await _frames(40)
	t.eq(spawned[0], 3, "três fragmentos ativos após o acerto")
	t.eq(_lost(first), 12.0, "fragmentos não voltam a atingir o alvo original")
	t.eq(_lost(up), 6.0, "fragmento superior acerta com metade do dano")
	t.eq(_lost(down), 6.0, "fragmento inferior acerta com metade do dano")
	_done(a)


func test_homing_curves_toward_target() -> void:
	var a := _arena()
	var above := _enemy(a.root, Vector2(60, -260))
	a.pool.fire(Vector2.ZERO, Vector2.RIGHT, _weapon({"homing_turn_deg": 240.0, "homing_range": 400.0, "range_px": 900.0}),
		a.player, HitboxComponent.Team.PLAYER)
	await _frames(90)
	t.eq(_lost(above), 12.0, "teleguiado alcança o alvo fora da linha")
	var b := _arena()
	var above2 := _enemy(b.root, Vector2(60, -260))
	b.pool.fire(Vector2.ZERO, Vector2.RIGHT, _weapon({"range_px": 900.0}), b.player, HitboxComponent.Team.PLAYER)
	await _frames(90)
	t.eq(_lost(above2), 0.0, "sem teleguiado, segue reto")
	_done(a)
	_done(b)


func test_enemy_projectile_hits_player_not_enemies() -> void:
	var a := _arena()
	var p: Player = a.player
	p.position = Vector2(300, 0)
	var ally := _enemy(a.root, Vector2(150, 0))   # inimigo no caminho: não é alvo
	var shooter := _enemy(a.root, Vector2(0, 0))
	var orb: WeaponDef = load("res://data/weapons/infected_orb.tres")
	var hp0 := p.health.health
	a.pool.fire(Vector2.ZERO, Vector2.RIGHT, orb, shooter, HitboxComponent.Team.ENEMY)
	await _frames(70)
	t.eq(_lost(ally), 0.0, "projétil inimigo atravessa inimigos")
	t.check(p.health.health < hp0, "projétil inimigo fere o jogador (%.0f -> %.0f)" % [hp0, p.health.health])
	_done(a)


func test_ranged_enemy_fires_at_player_in_range() -> void:
	var a := _arena()
	var p: Player = a.player
	p.position = Vector2(300, 0)
	var e := _enemy(a.root, Vector2.ZERO)
	var def: EnemyDef = e.definition.duplicate()
	def.archetype = EnemyDef.Archetype.RANGED
	def.ranged_weapon = load("res://data/weapons/infected_orb.tres")
	def.move_speed = 0.0
	e.definition = def
	e.target = p
	e.set_physics_process(true)
	var fired := [0]
	for i in 90:   # espera inicial 0,6 s + preparação 0,35 s
		await _frames(1)
		fired[0] = maxi(fired[0], a.pool.active_count)
	t.eq(fired[0], 1, "inimigo à distância dispara no jogador")
	_done(a)


func test_weapon_validation_catches_unknown_visual() -> void:
	var w := _weapon({"projectile_visual": &"nao_existe"})
	t.check(w.validate().size() > 0, "visual inexistente é erro de validação")
	t.eq((load("res://data/weapons/infected_orb.tres") as WeaponDef).validate().size(), 0, "infected_orb válido")
