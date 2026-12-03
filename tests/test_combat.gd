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


func test_pool_reuses_projectiles() -> void:
	var a := _arena()
	var w: WeaponDef = load("res://data/weapons/pulse.tres")
	var shots: Array[Projectile] = []
	for i in 4:
		shots.append(a.pool.fire(Vector2.ZERO, Vector2.RIGHT, w, a.player, HitboxComponent.Team.PLAYER))
	t.eq(a.pool.free_count(), 0, "pool esvaziado")
	await _frames(60)  # alcance 560 px a 760 px/s
	t.eq(a.pool.active_count, 0, "todos terminaram pelo alcance")
	t.eq(a.pool.free_count(), 4, "devolvidos ao pool")
	var again: Projectile = a.pool.fire(Vector2.ZERO, Vector2.RIGHT, w, a.player, HitboxComponent.Team.PLAYER)
	t.check(shots.has(again), "reutiliza instância existente")
	a.root.free()


## Regressão: projétil reutilizado não pode "acertar" de novo o último alvo no instante do
## disparo (o transform físico ficava no ponto do impacto anterior enquanto oculto).
func test_reused_projectile_does_not_ghost_hit_previous_target() -> void:
	var a := _arena()
	a.pool.prewarm = 0
	var w: WeaponDef = load("res://data/weapons/pulse.tres")
	var e := _enemy(a.root, Vector2(200, 0))
	e.health.max_health = 1000.0
	e.health.revive()
	var first: Projectile = a.pool.fire(Vector2.ZERO, Vector2.RIGHT, w, a.player, HitboxComponent.Team.PLAYER)
	await _frames(30)
	var hp_after_first := e.health.health
	t.check(hp_after_first < 1000.0, "primeiro disparo acerta")
	# esvazia o pool para que o próximo disparo reutilize justamente o projétil que acertou
	var reused: Array[Projectile] = []
	while a.pool.free_count() > 0:
		var p: Projectile = a.pool.fire(Vector2(-3000, -3000), Vector2.LEFT, w, a.player, HitboxComponent.Team.PLAYER)
		reused.append(p)
	t.check(reused.has(first), "o projétil que acertou foi reutilizado")
	var landed := [0]
	var cb := func(_p: Projectile, hit: bool) -> void:
		if hit:
			landed[0] += 1
	for p in reused:
		p.finished.connect(cb)
	await _frames(10)
	t.eq(e.health.health, hp_after_first, "alvo anterior não sofre dano de disparo distante")
	t.eq(landed[0], 0, "nenhum disparo distante termina como acerto")
	Engine.time_scale = 1.0
	a.root.free()
