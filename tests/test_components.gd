extends TestCase
## Issue #8: HealthComponent, HitboxComponent, HurtboxComponent e integração com o Player.


func _frames(n: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in n:
		await tree.physics_frame


func _health(maximum: float) -> HealthComponent:
	var h := HealthComponent.new()
	h.max_health = maximum
	(Engine.get_main_loop() as SceneTree).root.add_child(h)
	return h


func test_damage_heal_and_clamp() -> void:
	var h := _health(50.0)
	t.eq(h.health, 50.0, "começa cheio")
	t.eq(h.take_damage(20.0), 20.0, "dano aplicado")
	t.eq(h.heal(100.0), 20.0, "cura limitada ao máximo")
	t.eq(h.heal(5.0), 0.0, "sem cura acima do máximo")
	t.eq(h.take_damage(-3.0), 0.0, "dano negativo ignorado")
	h.free()


func test_dies_once_and_ignores_after() -> void:
	var h := _health(10.0)
	var deaths := [0]
	h.died.connect(func(_s: Node) -> void: deaths[0] += 1)
	t.eq(h.take_damage(25.0), 10.0, "dano limitado à vida restante")
	h.take_damage(5.0)
	t.check(h.is_dead(), "morto")
	t.eq(deaths[0], 1, "sinal died uma única vez")
	t.eq(h.heal(5.0), 0.0, "morto não cura")
	h.revive(0.5)
	t.check(not h.is_dead() and is_equal_approx(h.health, 5.0), "revive com 50%")
	h.free()


func test_invulnerable_blocks_damage() -> void:
	var h := _health(10.0)
	h.invulnerable = true
	t.eq(h.take_damage(5.0), 0.0, "invulnerável não sofre dano")
	h.free()


func _box(script_area: Area2D, pos: Vector2, radius: float) -> void:
	var cs := CollisionShape2D.new()
	var shape := CircleShape2D.new()
	shape.radius = radius
	cs.shape = shape
	script_area.add_child(cs)
	script_area.position = pos


func test_enemy_hitbox_damages_player_hurtbox_with_interval() -> void:
	var root := Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	var h := HealthComponent.new()
	h.max_health = 100.0
	root.add_child(h)
	var hurt := HurtboxComponent.new()
	hurt.team = HitboxComponent.Team.PLAYER
	hurt.health = h
	_box(hurt, Vector2.ZERO, 20.0)
	root.add_child(hurt)
	var hit := HitboxComponent.new()
	hit.team = HitboxComponent.Team.ENEMY
	hit.damage = 7.0
	hit.repeat_interval = 0.25
	_box(hit, Vector2(5, 0), 20.0)
	root.add_child(hit)
	await _frames(4)
	t.eq(h.health, 93.0, "um acerto ao entrar")
	await _frames(20)  # ~0,33 s a 60 Hz: mais um acerto pelo intervalo
	t.eq(h.health, 86.0, "dano contínuo respeita o intervalo")
	root.free()


func test_same_team_does_not_hurt() -> void:
	var root := Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	var h := HealthComponent.new()
	root.add_child(h)
	var hurt := HurtboxComponent.new()
	hurt.team = HitboxComponent.Team.PLAYER
	hurt.health = h
	_box(hurt, Vector2.ZERO, 20.0)
	root.add_child(hurt)
	var hit := HitboxComponent.new()
	hit.team = HitboxComponent.Team.PLAYER
	_box(hit, Vector2.ZERO, 20.0)
	root.add_child(hit)
	await _frames(4)
	t.eq(h.health, h.max_health, "fogo amigo não causa dano")
	root.free()


func test_player_dash_makes_health_invulnerable() -> void:
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(p)
	t.eq(p.health.max_health, GameState.character.max_health, "vida vem do CharacterDef")
	p.request_dash()
	await _frames(1)
	t.check(p.health.invulnerable, "dash espelha invulnerabilidade no HealthComponent")
	t.eq(p.health.take_damage(10.0), 0.0, "sem dano durante o dash")
	await _frames(16)
	t.check(not p.health.invulnerable, "invulnerabilidade termina")
	p.free()
