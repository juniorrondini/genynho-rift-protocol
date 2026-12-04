extends TestCase
## Issue #30: eventos (Santuário de cristal, Fenda instável, Terminal antigo, Baú selado),
## distribuição balanceada pela seed, baús nas salas e o épico da sala secreta.

const TABLE := "res://data/events/forest_events.tres"
const SEEDS: int = 30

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


func _table() -> EventTable:
	return load(TABLE) as EventTable


func _player(pos: Vector2) -> Player:
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	p.position = pos
	_root.add_child(p)
	return p


func _event(id: StringName, pos: Vector2 = Vector2.ZERO, seed_value: int = 7) -> RunEvent:
	var e := RunEvent.make(_table().find(id), seed_value)
	e.position = pos
	_root.add_child(e)
	return e


func test_table_is_valid_with_four_events() -> void:
	var tab := _table()
	t.eq(tab.validate(), PackedStringArray(), "tabela válida")
	t.check(tab.events.size() >= 4, "≥ 4 eventos (%d)" % tab.events.size())
	var kinds := {}
	for e in tab.events:
		kinds[e.kind] = true
	t.eq(kinds.size(), 4, "santuário, fenda, terminal e baú selado")
	t.check(not tab.find(&"sealed_chest").placed, "baú selado vem dos elites, não do mapa")
	for e in tab.placed_events():
		t.check(Chest.lib().has(e.prop_active) and Chest.lib().has(e.prop_used), "%s tem sprites ativo e gasto" % e.id)


func test_plan_is_balanced_across_seeds() -> void:
	var tab := _table()
	var gen := MapGenerator.new()
	var totals := {}
	for s in range(1, SEEDS + 1):
		var map := gen.generate(s)
		var plan := EventPlanner.new(map, tab, s).plan()
		var per := {}
		var zones := {}
		var cells: Array[Vector2i] = []
		var secret_epic := 0
		for item in plan:
			t.check(not zones.has(item["zone"]), "seed %d: um item por zona" % s)
			zones[item["zone"]] = true
			var c: Vector2i = item["cell"]
			t.check(map.is_walkable(c), "seed %d: %s em chão caminhável" % [s, item["id"]])
			for o in cells:
				t.check(EventPlanner._cells_apart(o, c) >= 2, "seed %d: itens não se sobrepõem" % s)
			cells.append(c)
			if item["type"] == "event":
				per[item["id"]] = int(per.get(item["id"], 0)) + 1
				t.check(EventPlanner._cells_apart(c, map.spawn) >= tab.min_spawn_distance, "seed %d: evento longe do spawn" % s)
			elif int(item["rarity"]) == Chest.Rarity.EPIC:
				secret_epic += 1
		for d in tab.placed_events():
			var n := int(per.get(d.id, 0))
			t.check(n >= d.min_count and n <= d.max_count, "seed %d: %s ×%d dentro de %d..%d" % [s, d.id, n, d.min_count, d.max_count])
			totals[d.id] = int(totals.get(d.id, 0)) + n
		t.eq(secret_epic, map.zones_of("secret").size(), "seed %d: baú épico em cada sala secreta" % s)
	# nenhum evento domina: a média de cada um fica a menos de 2× a do outro
	var lo := INF
	var hi := 0.0
	for k in totals:
		lo = minf(lo, totals[k])
		hi = maxf(hi, totals[k])
	t.check(hi <= lo * 2.0, "distribuição equilibrada entre eventos %s" % str(totals))


func test_plan_is_deterministic_and_seed_dependent() -> void:
	var gen := MapGenerator.new()
	var m := gen.generate(11)
	var a := EventPlanner.new(m, _table(), 11).plan()
	var b := EventPlanner.new(gen.generate(11), _table(), 11).plan()
	t.eq(a, b, "mesma seed, mesmo plano")
	var c := EventPlanner.new(m, _table(), 12).plan()
	t.check(a != c, "outra seed, outro plano")


func test_same_event_copies_are_spread() -> void:
	var gen := MapGenerator.new()
	for s in range(1, 11):
		var map := gen.generate(s)
		var plan := EventPlanner.new(map, _table(), s).plan()
		var by := {}
		for item in plan:
			if item["type"] == "event":
				if not by.has(item["id"]):
					by[item["id"]] = []
				by[item["id"]].append(item["cell"])
		for id in by:
			var list: Array = by[id]
			if list.size() == 2:
				t.check(EventPlanner._cells_apart(list[0], list[1]) >= 10, "seed %d: cópias de %s afastadas" % [s, id])


func test_shrine_trades_health_for_card() -> void:
	GameState.start_run(3)
	var p := _player(Vector2(0, 0))
	var screen := LevelUpScreen.attach(_root)
	var shrine := _event(&"crystal_shrine", Vector2(120, 0)) as CrystalShrine
	await _frames(1)
	var hp := p.health.health
	t.check(shrine.in_reach(p.global_position), "ao alcance")
	t.check(shrine.interact(p), "troca feita")
	t.near(hp - p.health.health, p.health.max_health * shrine.def.cost, 0.01, "pagou a fração da vida máxima")
	t.check(shrine.granted_card and screen.bonus.size() == 1, "escolha extra na fila")
	t.eq(float(screen.bonus[0]["luck"]), shrine.def.luck, "com sorte do santuário")
	t.check(shrine.used and not shrine.interact(p), "só uma vez")
	var other := _event(&"crystal_shrine", Vector2(-120, 0), 9) as CrystalShrine
	await _frames(1)
	p.health.health = p.health.max_health * 0.3
	t.check(other.refusal(p) != "" and not other.interact(p), "recusa se ficaria abaixo de 15%")
	t.check(not p.health.is_dead(), "nunca mata")
	screen.free()


func test_terminal_offers_three_blessings_and_applies_one() -> void:
	GameState.start_run(5)
	var p := _player(Vector2(0, 0))
	var term := _event(&"ancient_terminal", Vector2(100, 0), 21) as AncientTerminal
	var twin := RunEvent.make(_table().find(&"ancient_terminal"), 21) as AncientTerminal
	await _frames(1)
	var offer := term.roll_offer()
	t.eq(offer, twin.roll_offer(), "mesma seed, mesma oferta")
	t.eq(offer.size(), 3, "três bênçãos")
	t.check(offer[0] != offer[1] and offer[1] != offer[2] and offer[0] != offer[2], "sem repetir")
	twin.free()
	term.offer = [&"overclock", &"bastion", &"focus"] as Array[StringName]
	var dmg := p.stats.value("damage")
	t.check(term.interact(p), "abre a escolha")
	var tree := Engine.get_main_loop() as SceneTree
	t.check(tree.paused, "a run pausa durante a escolha")
	var screen := tree.get_first_node_in_group(&"blessing_screen") as BlessingScreen
	t.check(screen != null and (screen.find_child("Cards", true, false) as Control).get_child_count() == 3, "três cartas")
	screen.choose_now(0)
	t.check(not tree.paused, "volta a rodar")
	t.eq(term.chosen, &"overclock", "bênção escolhida")
	t.near(p.stats.value("damage"), dmg * 1.2, 0.001, "+20% de dano")
	t.check(term.used, "terminal gasto")
	t.eq(GameState.run.blessings, [&"overclock"] as Array[StringName], "registrada na run")
	var hp_max := p.health.max_health
	AncientTerminal.apply_blessing(&"bastion", p)
	t.near(p.health.max_health, hp_max + 30.0, 0.01, "Bastião: +30 de vida máxima")
	t.near(p.health.health, p.health.max_health, 0.01, "e cura total")


func test_rift_challenge_win_drops_chest() -> void:
	_player(Vector2(0, 200))
	var rift := _event(&"unstable_rift") as UnstableRift
	await _frames(1)
	t.check(rift.in_reach(Vector2(0, 60)), "ao alcance")
	var boss_portal := [0]
	var on_rift := func(_at: Vector2) -> void: boss_portal[0] += 1
	EventBus.rift_opened.connect(on_rift)
	t.check(rift.interact(null), "abre")
	EventBus.rift_opened.disconnect(on_rift)
	t.eq(boss_portal[0], 0, "não anuncia o portal do chefe")
	t.eq(rift.state, UnstableRift.State.ACTIVE, "desafio ativo")
	t.check(rift.spawn_wave() > 0, "solta inimigos")
	for e in rift.spawned:
		var p := e.global_position - rift.global_position
		var g := Vector2(p.x, p.y * 2.0).length()
		t.check(g >= UnstableRift.SPAWN_MIN - 1.0 and g <= UnstableRift.SPAWN_MAX + 1.0, "nascem no anel em volta da fenda")
	for k in rift.def.goal:
		rift._on_spawn_killed(null)
	t.eq(rift.state, UnstableRift.State.WON, "meta cumprida")
	await _frames(2)
	t.check(rift.reward != null and is_instance_valid(rift.reward), "baú de recompensa")
	t.eq(rift.reward.rarity, Chest.Rarity.EPIC, "épico por ter sido rápido")
	t.check(rift.used and not rift.can_interact(), "fenda fechada")


func test_rift_challenge_fails_on_timeout_or_leaving() -> void:
	var p := _player(Vector2(0, 200))
	var slow := _event(&"unstable_rift", Vector2.ZERO, 3) as UnstableRift
	await _frames(1)
	slow.start()
	slow.time_left = 0.01
	await _frames(2)
	t.eq(slow.state, UnstableRift.State.LOST, "tempo esgotado: falha")
	t.check(slow.reward == null, "sem recompensa")
	var far := _event(&"unstable_rift", Vector2(5000, 0), 4) as UnstableRift
	await _frames(1)
	far.start()
	far.outside = UnstableRift.LEASH_GRACE
	await _frames(2)
	t.eq(far.state, UnstableRift.State.LOST, "longe do anel por tempo demais: falha")
	t.check(p.global_position.distance_to(far.global_position) > UnstableRift.LEASH, "jogador fora do anel")


func test_run_events_populates_map_and_picks_nearest() -> void:
	GameState.start_run(8)
	var map := MapGenerator.new().generate(8)
	var to_world := func(c: Vector2i) -> Vector2: return Vector2(c) * 64.0
	var re := RunEvents.attach(_root, _root, map, 8, to_world)
	await _frames(1)
	var n_events := 0
	var n_chests := 0
	for item in re.plan:
		if item["type"] == "event":
			n_events += 1
		else:
			n_chests += 1
	t.eq(re.events.size(), n_events, "eventos do plano no mundo")
	t.eq(re.chests.size(), n_chests, "baús do plano no mundo")
	t.check(n_events >= 3, "ao menos um de cada evento")
	var target := re.events[0]
	var p := _player(target.global_position + Vector2(0, 40))
	await _frames(1)
	re._process(0.0)
	t.eq(re.nearest(p.global_position), target, "evento mais próximo ao alcance")
	t.check(re._prompt.visible, "aviso de interação visível")
	p.global_position = target.global_position + Vector2(4000, 0)
	re._process(0.0)
	t.check(not re._prompt.visible, "longe, sem aviso")
