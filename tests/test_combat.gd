extends TestCase
## Issue #16/#17: disparo do jogador acerta inimigo, knockback, morte com evento,
## dano por contato no jogador, invulnerabilidade no dash e reuso do pool.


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
	p.set_physics_process(true)
	return {"root": root, "pool": pool, "fb": fb, "player": p}


func _enemy(root: Node, pos: Vector2) -> Enemy:
	var e: Enemy = (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate()
	e.position = pos
	root.add_child(e)
	e.set_physics_process(false)  # parado: o teste controla a posição
	return e


func test_shot_hits_enemy_with_knockback_and_number() -> void:
	var a := _arena()
	var e := _enemy(a.root, Vector2(220, 0))
	var hp0 := e.health.health
	a.player.request_attack(Vector2.RIGHT)
	await _frames(30)
	t.check(e.health.health < hp0, "inimigo perdeu vida (%.0f -> %.0f)" % [hp0, e.health.health])
	t.check(e._knock.x > 0.0, "knockback empurra para longe do disparo")
	t.check(a.fb.label_count() >= 1, "número de dano exibido")
	t.check(a.pool.active_count == 0, "projétil devolvido ao pool após acertar")
	Engine.time_scale = 1.0
	a.root.free()


func test_enemy_dies_and_emits_kill() -> void:
	var a := _arena()
	var e := _enemy(a.root, Vector2(200, 0))
	e.health.max_health = 10.0
	e.health.revive()
	var kills := [0]
	var cb := func(_n: Node2D, _xp: int) -> void: kills[0] += 1
	EventBus.enemy_killed.connect(cb)
	a.player.request_attack(Vector2.RIGHT)
	await _frames(30)
	EventBus.enemy_killed.disconnect(cb)
	t.check(e.dead, "inimigo morto")
	t.eq(kills[0], 1, "enemy_killed emitido uma vez")
	Engine.time_scale = 1.0
	a.root.free()


func test_contact_damages_player_but_not_while_invulnerable() -> void:
	var a := _arena()
	var p: Player = a.player
	p.invulnerable = true   # mesmo estado do dash (o dash em si é testado em test_player/test_components)
	var e := _enemy(a.root, p.position)
	await _frames(10)
	t.eq(p.health.health, p.health.max_health, "sem dano enquanto invulnerável")
	p.invulnerable = false
	await _frames(45)  # intervalo do contato (0,6 s)
	t.check(p.health.health < p.health.max_health, "contato causa dano depois (%.0f)" % p.health.health)
	Engine.time_scale = 1.0
	e.free()
	a.root.free()


func test_pool_capacity_is_stable() -> void:
	var a := _arena()
	var w: WeaponDef = load("res://data/weapons/pulse.tres")
	var cap: int = a.pool.capacity()
	for i in 4:
		a.pool.fire(Vector2.ZERO, Vector2.RIGHT, w, a.player, HitboxComponent.Team.PLAYER)
	t.eq(a.pool.active_count, 4, "quatro ativos")
	await _frames(60)  # alcance 560 px a 760 px/s
	t.eq(a.pool.active_count, 0, "todos terminaram pelo alcance")
	t.eq(a.pool.capacity(), cap, "capacidade não muda (sem alocação por disparo)")
	a.root.free()


## Regressão (#16): um slot reutilizado não pode "acertar" o último alvo no instante do disparo.
func test_reused_slot_does_not_ghost_hit_previous_target() -> void:
	var a := _arena()
	var w: WeaponDef = load("res://data/weapons/pulse.tres")
	var e := _enemy(a.root, Vector2(200, 0))
	e.health.max_health = 1000.0
	e.health.revive()
	a.pool.fire(Vector2.ZERO, Vector2.RIGHT, w, a.player, HitboxComponent.Team.PLAYER)
	await _frames(30)
	var hp_after_first := e.health.health
	t.check(hp_after_first < 1000.0, "primeiro disparo acerta")
	var landed := [0]
	var cb := func(_pos: Vector2, hit: bool) -> void:
		if hit:
			landed[0] += 1
	a.pool.projectile_finished.connect(cb)
	for i in 4:
		a.pool.fire(Vector2(-3000, -3000), Vector2.LEFT, w, a.player, HitboxComponent.Team.PLAYER)
	await _frames(10)
	t.eq(e.health.health, hp_after_first, "alvo anterior não sofre dano de disparo distante")
	t.eq(landed[0], 0, "nenhum disparo distante termina como acerto")
	Engine.time_scale = 1.0
	a.root.free()


func test_hit_stop_cannot_chain_into_permanent_slow_motion() -> void:
	# regressão (Issue #18): cercado pela horda, golpes seguidos renovavam o hit stop sem fim
	var tree := Engine.get_main_loop() as SceneTree
	var root := Node2D.new()
	tree.root.add_child(root)
	var fb := CombatFeedback.new()
	root.add_child(fb)
	var stopped := 0
	var frames := 0
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 1500:
		fb.hit_stop(0.06)   # um golpe a cada frame
		await tree.process_frame
		frames += 1
		if fb.is_hit_stopped():
			stopped += 1
	var ratio := float(stopped) / float(frames)
	t.check(ratio < 0.4, "golpes contínuos congelam só parte do tempo (%.0f%%)" % (ratio * 100.0))
	t.check(stopped > 0, "hit stop ainda acontece")
	Engine.time_scale = 1.0
	root.free()
