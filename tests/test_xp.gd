extends TestCase
## Issue #21: curva de XP, níveis, fragmentos no chão (salto, atração, coleta, fusão, limite).


func _frames(n: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in n:
		await tree.physics_frame


func _field() -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var root := Node2D.new()
	tree.root.add_child(root)
	var target := Node2D.new()
	target.set_meta(&"is_target", true)
	root.add_child(target)
	var f := XpGemField.new()
	root.add_child(f)
	f.target = target
	return {"root": root, "field": f, "target": target}


## Alvo com raio de coleta (como o Player), sem depender da cena do jogador.
class Picker:
	extends Node2D
	var pickup_radius: float = 90.0


func _picker_field() -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var root := Node2D.new()
	tree.root.add_child(root)
	var p := Picker.new()
	root.add_child(p)
	var f := XpGemField.new()
	root.add_child(f)
	f.target = p
	return {"root": root, "field": f, "target": p}


func test_curve_values_and_growth() -> void:
	var c: XpCurve = load("res://data/progression/xp_curve.tres")
	t.eq(c.validate().size(), 0, "curva válida")
	t.eq(c.xp_to_next(1), 5, "nível 1 -> 2 custa a base")
	t.eq(c.xp_to_next(2), 8, "nível 2 -> 3 = 5 + 3·1^1,35")
	t.eq(c.xp_to_next(5), roundi(5.0 + 3.0 * pow(4.0, 1.35)), "fórmula no nível 5")
	var prev := 0
	var ok := true
	for lv in range(1, 60):
		var n := c.xp_to_next(lv)
		ok = ok and n > prev
		prev = n
	t.check(ok, "custo estritamente crescente até o nível 60")
	t.eq(c.total_for(3), 13, "XP total para o nível 3")
	var capped := c.duplicate() as XpCurve
	capped.max_level = 10
	t.eq(capped.xp_to_next(10), 0, "nível máximo não pede mais XP")


func test_add_xp_levels_up_and_keeps_remainder() -> void:
	GameState.start_run(77)
	var ups := []
	var cb := func(lv: int) -> void: ups.append(lv)
	EventBus.level_up.connect(cb)
	var gained := GameState.add_xp(5 + 8 + 3)   # passa dos níveis 1 e 2, sobram 3
	EventBus.level_up.disconnect(cb)
	t.eq(gained, 2, "dois níveis de uma vez")
	t.eq(ups, [2, 3], "level_up emitido por nível")
	t.eq(GameState.run.level, 3, "nível 3")
	t.eq(GameState.run.xp, 3, "sobra fica no nível")
	t.eq(GameState.run.total_xp, 16, "total acumulado")
	GameState.register_kill(5)
	t.eq(GameState.run.total_xp, 16, "abate não dá XP direto: só a coleta")
	GameState.run.finished = true


func test_kill_drops_gem_that_pops_and_lands() -> void:
	var a := _field()
	var f: XpGemField = a.field
	(a.target as Node2D).position = Vector2(5000, 0)
	var dummy := Node2D.new()
	a.root.add_child(dummy)
	dummy.position = Vector2(100, 50)
	EventBus.enemy_killed.emit(dummy, 3)
	t.eq(f.active_count, 1, "abate solta um fragmento")
	t.eq(f.total_value(), 3, "com o XP do inimigo")
	await _frames(30)
	t.eq(f._state[0], XpGemField.IDLE, "pousou")
	var d: float = f._pos[0].distance_to(dummy.position)
	t.check(d > 10.0 and d < 60.0, "saltou para perto do corpo (%.0f px)" % d)
	a.root.free()


func test_gems_in_radius_fly_to_player_and_are_collected() -> void:
	GameState.start_run(78)
	var a := _picker_field()
	var f: XpGemField = a.field
	f.spawn(Vector2(60, 0), 2, false)     # dentro do raio (90)
	f.spawn(Vector2(300, 0), 7, false)    # fora
	await _frames(2)
	t.eq(f._state[0] if f._value[0] == 2 else f._state[1], XpGemField.ATTRACTED, "dentro do raio é atraído")
	await _frames(40)
	t.eq(f.collected_xp, 2, "coletado")
	t.eq(GameState.run.total_xp, 2, "XP entrou na run")
	t.eq(f.active_count, 1, "o de fora continua no chão")
	(a.target as Node2D).position = Vector2(290, 0)
	await _frames(40)
	t.eq(f.collected_xp, 9, "aproximar-se coleta o outro")
	GameState.run.finished = true
	a.root.free()


func test_attraction_accelerates_and_never_orbits() -> void:
	var a := _picker_field()
	var f: XpGemField = a.field
	(a.target as Picker).pickup_radius = 400.0
	f.spawn(Vector2(380, 40), 1, false)
	var speeds := []
	var steps := 0
	while f.active_count > 0 and steps < 120:
		await _frames(1)
		steps += 1
		if f.active_count > 0:
			speeds.append(f._vel[0].length())
	t.eq(f.active_count, 0, "chega ao jogador (%d ticks)" % steps)
	t.check(steps < 60, "rápido, sem órbita (%d ticks)" % steps)
	t.check(speeds.size() > 4 and speeds[-1] > speeds[2] * 2.0, "acelera ao se aproximar")
	a.root.free()


func test_merge_keeps_total_value() -> void:
	var a := _field()
	var f: XpGemField = a.field
	(a.target as Node2D).position = Vector2(9000, 0)
	for i in 50:
		f.spawn(Vector2(200 + (i % 5) * 6, 100 + (i / 5) * 3), 1, false)
	var total := f.total_value()
	var gone := f.merge()
	t.check(gone > 30, "fragmentos colados se fundem (%d)" % gone)
	t.eq(f.total_value(), total, "fusão não perde XP")
	t.check(f.active_count < 20, "sobram poucos (%d)" % f.active_count)
	a.root.free()


func test_cap_adds_to_neighbor_without_losing_xp() -> void:
	var a := _field()
	var f: XpGemField = a.field
	(a.target as Node2D).position = Vector2(90000, 0)
	for i in XpGemField.MAX_GEMS:
		f.spawn(Vector2((i % 40) * 50, (i / 40) * 50), 1, false)
	f.spawn(Vector2(10, 10), 9, false)
	t.eq(f.active_count, XpGemField.MAX_GEMS, "limite respeitado")
	t.eq(f.total_value(), XpGemField.MAX_GEMS + 9, "valor somado ao vizinho")
	a.root.free()


func test_tier_by_value() -> void:
	t.eq(XpGemField.tier_of(1), 0, "1 = pequeno")
	t.eq(XpGemField.tier_of(5), 1, "5 = médio")
	t.eq(XpGemField.tier_of(25), 2, "25 = grande")
	t.eq(XpGemField.tier_of(XpGemField.GOLD_VALUE), 3, "dourado")
