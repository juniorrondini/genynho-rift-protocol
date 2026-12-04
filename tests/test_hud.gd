extends TestCase
## Issue #38: HUD de combate (vida, escudo, XP, ataque e dash com recarga, tempo, abates,
## recursos), minimapa com marcadores e névoa, objetivo atual e legibilidade em 720p.

var _w: RunWorld


func after_each() -> void:
	if is_instance_valid(_w):
		_w.free()
	_w = null
	(Engine.get_main_loop() as SceneTree).paused = false
	GameState.clear_run()


func _world(director: bool = false) -> RunWorld:
	var tree := Engine.get_main_loop() as SceneTree
	_w = (load("res://scenes/world/run_world.tscn") as PackedScene).instantiate()
	_w.fixed_seed = 7
	_w.use_director = director
	_w.lights_enabled = false
	tree.root.add_child(_w)
	for i in 4:
		await tree.physics_frame
	await tree.process_frame
	return _w


func _hud() -> Hud:
	return _w.get_node(^"Hud") as Hud


func test_minimap_markers_and_fog() -> void:
	var w: RunWorld = await _world(true)
	var mm := _hud().minimap
	t.check(mm.visible, "minimapa ligado na run")
	var counts := mm.marker_counts()
	t.eq(int(counts["events"]), w.events.events.size(), "um marcador por evento")
	t.eq(int(counts["chests"]), w.events.chests.size(), "um marcador por baú")
	t.check(int(counts["events"]) >= 2, "eventos no mapa (%d)" % int(counts["events"]))
	t.eq(int(counts["boss"]), 1, "arena do chefe marcada")
	t.check(w.arena != null and mm.boss_center == w.arena.center, "marcador na arena")
	var first := mm.explored()
	t.check(first > 0.0 and first < 0.5, "névoa: só o entorno do spawn visto (%.2f)" % first)
	# jogador e arena caem dentro do quadro do minimapa
	for pos: Vector2 in [w.player.global_position, w.arena.center]:
		var q := mm.to_map(pos)
		t.check(Rect2(Vector2.ZERO, Minimap.SIZE).has_point(q), "dentro do minimapa: %s" % q)
	# andar revela mais
	w.player.global_position = w.arena.center
	mm._reveal()
	t.check(mm.explored() > first, "revela ao andar (%.2f > %.2f)" % [mm.explored(), first])


func test_dash_cooldown_shows_on_slot() -> void:
	var w: RunWorld = await _world()
	var hud := _hud()
	t.check(hud.cooldowns.has(&"attack") and hud.cooldowns.has(&"dash"), "slots de ataque e dash")
	t.check(not hud.cooldowns.has(&"overload"), "sem slot de habilidade morta")
	var cd := hud.cooldowns[&"dash"] as TextureProgressBar
	hud._update_widgets()
	t.eq(cd.value, 0.0, "dash pronto")
	w.player.request_dash()
	var tree := Engine.get_main_loop() as SceneTree
	await tree.physics_frame
	await tree.physics_frame
	hud._update_widgets()
	t.check(cd.value > 50.0, "recarga cheia logo após o dash (%.0f)" % cd.value)
	t.check((cd.get_node(^"Seconds") as Label).text != "", "segundos restantes")
	t.near(w.player.dash_cooldown_ratio() * w.player.dash_cooldown, w.player.dash_cooldown_left(), 0.001, "razão coerente")


func test_shield_bar_follows_max_shield() -> void:
	var w: RunWorld = await _world()
	var hud := _hud()
	var h := w.player.health
	h.max_shield = 0.0
	t.check(not hud._shield_bar.visible, "sem escudo, sem barra")
	h.max_shield = 40.0
	h.restore_shield(25.0)
	t.check(hud._shield_bar.visible, "barra de escudo aparece")
	t.near(hud._shield_bar.value, 25.0, 0.01, "valor do escudo")
	t.near(hud._shield_bar.max_value, 40.0, 0.01, "máximo do escudo")


func test_objective_follows_arena_phase() -> void:
	var w: RunWorld = await _world(true)
	var hud := _hud()
	t.check(hud.objective_text().begins_with("O Rift abre em"), hud.objective_text())
	w.arena.phase = BossArena.Phase.OPEN
	t.eq(hud.objective_text(), "Entre na arena do Guardião", "arena aberta")
	w.arena.phase = BossArena.Phase.FIGHT
	t.eq(hud.objective_text(), "Derrote o Guardião do Núcleo", "luta")
	w.arena.phase = BossArena.Phase.DONE
	t.eq(hud.objective_text(), "Núcleo estabilizado", "vitória")
	hud._update_widgets()
	t.eq(hud._objective.text, "Núcleo estabilizado", "rótulo atualizado")


func test_readable_and_inside_screen() -> void:
	await _world(true)
	var hud := _hud()
	var tree := Engine.get_main_loop() as SceneTree
	var keep := tree.root.size
	for res: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		tree.root.size = res
		hud._update_widgets()
		await tree.process_frame
		await tree.process_frame
		var screen := hud.get_viewport().get_visible_rect()
		t.eq(screen.size, Vector2(1920, 1080), "%s mostra a base 1920×1080" % res)
		var small: Array[String] = []
		var outside: Array[String] = []
		var stack: Array[Node] = [hud]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			stack.append_array(n.get_children())
			var c := n as Control
			if c == null or not c.is_visible_in_tree():
				continue
			var l := c as Label
			if l != null and l.text != "":
				var fs := l.get_theme_font_size(&"font_size")
				if fs < Hud.MIN_FONT:
					small.append("%s(%d)" % [l.text, fs])
			var r := c.get_global_rect()
			if r.size.x > 2.0 and r.size.y > 2.0 and r.size.x < screen.size.x - 20.0:
				if not screen.encloses(r.grow(-1.0)):
					outside.append("%s %s" % [c.name, r])
		t.eq(small, [] as Array[String], "textos >= %d (%.0f px na janela %s)" % [Hud.MIN_FONT, Hud.MIN_FONT * res.y / 1080.0, res])
		t.eq(outside, [] as Array[String], "tudo dentro da tela em %s" % res)
	tree.root.size = keep
