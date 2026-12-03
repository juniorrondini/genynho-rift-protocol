extends TestCase
## Issue #18: navegação da horda (campo de fluxo, quinas, string-pulling, recálculo por célula),
## separação, contorno de obstáculos e máquina de estados por arquétipo.

const S := Enemy.State


func _frames(n: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in n:
		await tree.physics_frame


func _layer(root: Node) -> TileMapLayer:
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = Vector2i(128, 64)
	var l := TileMapLayer.new()
	l.tile_set = ts
	root.add_child(l)
	return l


func _root() -> Node2D:
	var root := Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	return root


## Grade 12×12 com uma parede na coluna 5 (linhas 0..9); passagem só pelas linhas 10 e 11.
func _walled(root: Node) -> NavGrid:
	var g := NavGrid.new(_layer(root), Vector2i(12, 12))
	for y in 10:
		g.set_walkable(Vector2i(5, y), false)
	return g


func _enemy(root: Node, pos: Vector2, changes: Dictionary = {}) -> Enemy:
	var e: Enemy = (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate()
	var def: EnemyDef = (load("res://data/enemies/slime.tres") as EnemyDef).duplicate()
	for k: String in changes:
		def.set(k, changes[k])
	e.definition = def
	e.position = pos
	root.add_child(e)
	e.health.max_health = 1000.0
	e.health.revive()
	return e


func _hit(e: Enemy, direction: Vector2, base: float = 10.0) -> Damage:
	var atk := Damage.Attack.new()
	atk.base = base
	atk.crit_chance = 0.0
	return e.hurtbox.receive(atk, direction, null, RandomNumberGenerator.new())


func _states(e: Enemy) -> Array:
	var seen := []
	e.state_changed.connect(func(_from: Enemy.State, to: Enemy.State) -> void: seen.append(to))
	return seen


# ------------------------------------------------------------------ navegação
func test_fast_cell_conversion_matches_tilemap() -> void:
	var root := _root()
	var l := _layer(root)
	l.position = Vector2(37, -11)   # camada deslocada, como na cena real
	var g := NavGrid.new(l, Vector2i(20, 20))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bad := 0
	for i in 3000:
		var p := Vector2(rng.randf_range(-1500, 1500), rng.randf_range(-200, 1400))
		# na fronteira exata as duas regras podem divergir: ignora pontos a < 0,5 px dela
		var u := g._to_cell * p
		if absf(fposmod(u.x, 1.0) - 0.5) < 0.01 or absf(fposmod(u.y, 1.0) - 0.5) < 0.01:
			continue
		if g.cell_of(p) != g.cell_of_layer(p):
			bad += 1
	t.eq(bad, 0, "célula pela transformação afim == TileMapLayer")
	t.eq(g.center_of(Vector2i(3, 5)), g.center_of_layer(Vector2i(3, 5)), "centro igual")
	root.free()


func test_flow_field_goes_around_wall() -> void:
	var root := _root()
	var g := _walled(root)
	var f := FlowField.new(g)
	f.compute(Vector2i(8, 0))
	t.check(f.distance(Vector2i(2, 0)) > 6 * FlowField.STRAIGHT, "distância contorna a parede (%d)" % f.distance(Vector2i(2, 0)))
	var c := Vector2i(2, 0)
	var steps := 0
	var ok := true
	while c != Vector2i(8, 0) and steps < 60:
		var n := f.next_cell(c)
		ok = ok and g.is_walkable(n) and f.can_step(c, n - c)
		c = n
		steps += 1
	t.eq(c, Vector2i(8, 0), "seguir o campo chega ao alvo")
	t.check(ok, "todo passo é livre e sem cortar quina")
	t.check(steps >= 12, "caminho desce até a passagem (%d passos)" % steps)
	root.free()


func test_diagonal_never_cuts_blocked_corner() -> void:
	var root := _root()
	var g := NavGrid.new(_layer(root), Vector2i(4, 4))
	g.set_walkable(Vector2i(1, 0), false)
	var f := FlowField.new(g)
	t.check(not f.can_step(Vector2i(0, 0), Vector2i(1, 1)), "diagonal junto a quina bloqueada é proibida")
	t.check(f.can_step(Vector2i(0, 1), Vector2i(1, 1)), "diagonal livre é permitida")
	f.compute(Vector2i(1, 1))
	t.eq(f.distance(Vector2i(0, 0)), 2 * FlowField.STRAIGHT, "custo dá a volta pela ortogonal")
	root.free()


func test_direction_is_string_pulled_in_open_field() -> void:
	var root := _root()
	var g := NavGrid.new(_layer(root), Vector2i(16, 16))
	var f := FlowField.new(g)
	var goal := Vector2i(12, 4)
	f.compute(goal)
	var pos := g.center_of(Vector2i(2, 4))
	var to := (g.center_of(goal) - pos).normalized()
	var dir := f.direction(pos, g.center_of(goal))
	t.check(dir.dot(to) > 0.95, "em campo aberto segue quase em linha reta (dot %.2f)" % dir.dot(to))
	root.free()


func test_horde_repaths_only_when_target_changes_cell() -> void:
	var root := _root()
	var g := NavGrid.new(_layer(root), Vector2i(10, 10))
	var target := Node2D.new()
	root.add_child(target)
	target.global_position = g.center_of(Vector2i(5, 5))
	var h := Horde.new()
	root.add_child(h)
	h.setup(g, target)
	var base := h.repaths
	target.global_position += Vector2(10, 4)   # mesma célula
	await _frames(12)
	t.eq(h.repaths, base, "movimento dentro da célula não recalcula")
	target.global_position = g.center_of(Vector2i(7, 5))
	await _frames(12)
	t.eq(h.repaths, base + 1, "trocar de célula recalcula uma vez")
	root.free()


func test_horde_separates_stacked_enemies() -> void:
	var root := _root()
	var g := NavGrid.new(_layer(root), Vector2i(20, 20))
	var target := Node2D.new()
	root.add_child(target)
	target.global_position = g.center_of(Vector2i(18, 18))
	var h := Horde.new()
	root.add_child(h)
	h.setup(g, target)
	var spot := g.center_of(Vector2i(5, 5))
	var crowd: Array[Enemy] = []
	for i in 6:
		crowd.append(_enemy(root, spot, {"move_speed": 0.0, "aggro_range": 0.0}))
	await _frames(40)
	var min_d := INF
	for i in crowd.size():
		for j in range(i + 1, crowd.size()):
			var d := crowd[i].global_position - crowd[j].global_position
			min_d = minf(min_d, Vector2(d.x, d.y * 2.0).length())
	t.check(min_d > 20.0, "inimigos empilhados se afastam (menor distância %.1f)" % min_d)
	root.free()


func test_death_mid_tick_keeps_horde_slots_stable() -> void:
	# regressão: com remoção imediata, os índices dos demais mudavam no meio do tick e a
	# separação lia fora do array (erros a cada tick, FPS despencava com muitas mortes)
	var root := _root()
	var g := NavGrid.new(_layer(root), Vector2i(20, 20))
	var target := Node2D.new()
	root.add_child(target)
	target.global_position = g.center_of(Vector2i(18, 18))
	var h := Horde.new()
	root.add_child(h)
	h.setup(g, target)
	var spot := g.center_of(Vector2i(5, 5))
	var a := _enemy(root, spot, {"aggro_range": 0.0})
	var b := _enemy(root, spot + Vector2(6, 0), {"aggro_range": 0.0})
	var c := _enemy(root, spot + Vector2(-6, 0), {"aggro_range": 0.0})
	await _frames(3)
	var before := h.separation(c)
	t.check(before != Vector2.ZERO, "c é empurrado pelos vizinhos")
	h.unregister(a)   # morte no meio do tick
	t.eq(h.separation(c), before, "c mantém o próprio empurrão até o próximo tick")
	t.eq(h.count(), 2, "contagem já desconta quem saiu")
	await _frames(2)
	t.check(not h._enemies.has(a), "removido no tick seguinte")
	t.eq(b.horde_slot + c.horde_slot, 1, "índices compactados (0 e 1)")
	root.free()


func test_enemy_contours_wall_to_reach_target() -> void:
	var root := _root()
	var g := _walled(root)
	var target := Node2D.new()
	root.add_child(target)
	target.global_position = g.center_of(Vector2i(8, 1))
	var h := Horde.new()
	root.add_child(h)
	h.setup(g, target)
	var e := _enemy(root, g.center_of(Vector2i(2, 1)), {"move_speed": 260.0, "attack_range": 0.0})
	e.target = target
	var inside_wall := false
	var reached := false
	for i in 600:
		await _frames(1)
		inside_wall = inside_wall or not g.is_walkable_at(e.global_position)
		var d := target.global_position - e.global_position
		if Vector2(d.x, d.y * 2.0).length() < 90.0:
			reached = true
			break
	t.check(reached, "inimigo contorna a parede e alcança o alvo")
	t.check(not inside_wall, "nunca entra numa célula bloqueada")
	root.free()


func test_astar_matches_flow_field_cost() -> void:
	var root := _root()
	var g := _walled(root)
	var path := g.find_path(Vector2i(2, 0), Vector2i(8, 0))
	t.check(path.size() > 0, "A* acha caminho")
	var cost := 0
	var ok := true
	var f := FlowField.new(g)
	for i in range(1, path.size()):
		var d := path[i] - path[i - 1]
		cost += FlowField.DIAGONAL if d.x != 0 and d.y != 0 else FlowField.STRAIGHT
		ok = ok and f.can_step(path[i - 1], d)
	f.compute(Vector2i(8, 0))
	t.check(ok, "A* respeita a mesma regra de quinas")
	t.eq(cost, f.distance(Vector2i(2, 0)), "custo do A* == distância do campo de fluxo")
	g.set_walkable(Vector2i(5, 10), false)
	g.set_walkable(Vector2i(5, 11), false)
	t.eq(g.find_path(Vector2i(2, 0), Vector2i(8, 0)).size(), 0, "parede fechada: sem caminho")
	root.free()


func test_elite_with_individual_path_contours_wall() -> void:
	var root := _root()
	var g := _walled(root)
	var target := Node2D.new()
	root.add_child(target)
	target.global_position = g.center_of(Vector2i(8, 1))
	var h := Horde.new()
	root.add_child(h)
	h.setup(g, target)
	var e := _enemy(root, g.center_of(Vector2i(2, 1)), {"move_speed": 260.0, "attack_range": 0.0, "individual_path": true})
	e.target = target
	var reached := false
	var inside_wall := false
	for i in 600:
		await _frames(1)
		inside_wall = inside_wall or not g.is_walkable_at(e.global_position)
		var d := target.global_position - e.global_position
		if Vector2(d.x, d.y * 2.0).length() < 90.0:
			reached = true
			break
	t.check(reached, "elite com A* contorna a parede e alcança o alvo")
	t.check(not inside_wall, "nunca entra numa célula bloqueada")
	root.free()


# ------------------------------------------------------------------ máquina de estados
func test_chaser_telegraphs_then_lunges() -> void:
	var root := _root()
	var target := Node2D.new()
	root.add_child(target)
	target.global_position = Vector2(120, 0)
	var e := _enemy(root, Vector2.ZERO)
	e.target = target
	var seen := _states(e)
	var telegraph_seen := false
	var max_contact := 0.0
	for i in 90:
		await _frames(1)
		if e.state == S.WINDUP:
			telegraph_seen = telegraph_seen or e._telegraph.visible
		max_contact = maxf(max_contact, e.contact.damage)
	t.eq(seen.slice(0, 4), [S.CHASE, S.WINDUP, S.ATTACK, S.RECOVER], "persegue, prepara, ataca, recupera")
	t.check(telegraph_seen, "telegraph visível na preparação")
	t.check(max_contact > e.definition.contact_damage, "contato mais forte durante o bote")
	t.eq(e.contact.damage, e.definition.contact_damage, "contato volta ao normal depois")
	root.free()


func test_hit_during_windup_stuns_and_cancels_telegraph() -> void:
	var root := _root()
	var target := Node2D.new()
	root.add_child(target)
	target.global_position = Vector2(120, 0)
	var e := _enemy(root, Vector2.ZERO)
	e.target = target
	for i in 60:
		await _frames(1)
		if e.state == S.WINDUP:
			break
	t.eq(e.state, S.WINDUP, "chegou à preparação")
	_hit(e, Vector2.LEFT)
	t.eq(e.state, S.STUNNED, "golpe atordoa")
	t.check(not e._telegraph.visible, "telegraph cancelado")
	await _frames(30)
	t.check(e.state != S.STUNNED, "atordoamento passa")
	root.free()


func test_tank_has_super_armor_and_frontal_shell() -> void:
	var root := _root()
	var target := Node2D.new()
	root.add_child(target)
	target.global_position = Vector2(140, 0)
	var e := _enemy(root, Vector2.ZERO, {"archetype": EnemyDef.Archetype.TANK, "super_armor": true, "frontal_resist": 0.5})
	e.target = target
	for i in 60:
		await _frames(1)
		if e.state == S.WINDUP:
			break
	t.eq(e.state, S.WINDUP, "tanque prepara a investida")
	t.check(e._telegraph.visible and e._telegraph.texture == Telegraph.TEX_LINE, "telegraph em linha")
	# golpe de frente (vindo do alvo, viajando para a esquerda) e por trás (viajando para a direita)
	var front := _hit(e, Vector2.LEFT, 20.0)
	t.eq(e.state, S.WINDUP, "super armor: não é interrompido")
	var back := _hit(e, Vector2.RIGHT, 20.0)
	t.eq(front.amount, 10.0, "carapaça frontal reduz pela metade")
	t.eq(back.amount, 20.0, "pelas costas dano cheio")
	root.free()


func test_ranged_keeps_distance() -> void:
	var root := _root()
	var target := Node2D.new()
	root.add_child(target)
	target.global_position = Vector2(80, 0)
	var e := _enemy(root, Vector2.ZERO, {"archetype": EnemyDef.Archetype.RANGED,
		"ranged_weapon": load("res://data/weapons/infected_orb.tres"), "attack_cooldown": 99.0})
	e._attack_cd = 99.0
	e.target = target
	await _frames(60)
	var d := target.global_position - e.global_position
	t.check(Vector2(d.x, d.y * 2.0).length() > 150.0, "recua quando o alvo chega perto (%.0f)" % Vector2(d.x, d.y * 2.0).length())
	root.free()


func test_archetype_validation() -> void:
	var def: EnemyDef = (load("res://data/enemies/slime.tres") as EnemyDef).duplicate()
	t.eq(def.validate().size(), 0, "slime válido")
	def.archetype = EnemyDef.Archetype.RANGED
	def.ranged_weapon = null
	t.check(def.validate().size() > 0, "à distância sem arma é erro")
	def.ranged_weapon = load("res://data/weapons/infected_orb.tres")
	def.keep_min = 500.0
	t.check(def.validate().size() > 0, "faixa de distância invertida é erro")
