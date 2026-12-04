extends TestCase
## Issues #36/#39/#35: HUB Núcleo Genesys (estações, proximidade, painéis), Terminal de Talentos
## (estados, compra, redistribuição, navegação, zoom) e o ciclo HUB -> run -> HUB.

const TEST_DIR := "user://test_hub"

var _keep: Array = []
var _hub: HubWorld


func before_each() -> void:
	_keep = [SaveService.path, SaveService.profile]
	SaveService.path = TEST_DIR + "/profile.json"
	SaveService.profile = SaveService.new_profile()


func after_each() -> void:
	if is_instance_valid(_hub):
		_hub.free()
	_hub = null
	var tree := Engine.get_main_loop() as SceneTree
	tree.paused = false
	GameState.clear_run()
	SaveService.path = _keep[0]
	SaveService.profile = _keep[1]
	var abs_dir := ProjectSettings.globalize_path(TEST_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		for f in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir.path_join(f))


func _spawn_hub() -> HubWorld:
	var tree := Engine.get_main_loop() as SceneTree
	_hub = (load(SceneRouter.SCREENS[&"hub"]) as PackedScene).instantiate() as HubWorld
	_hub.lights_enabled = false
	tree.root.add_child(_hub)
	await tree.process_frame
	await tree.physics_frame
	return _hub


func test_hub_builds_stations_and_bounds() -> void:
	var hub: HubWorld = await _spawn_hub()
	var ids: Array = []
	for s in hub.stations:
		ids.append(s.id)
	t.eq(ids, [&"portal", &"talents", &"records", &"arsenal"], "quatro estações na ordem do layout")
	t.check(hub.get_node_or_null(^"Floor") != null and (hub.get_node(^"Floor") as Node2D).z_index < 0, "chão abaixo do Y-sort")
	t.check(hub.world.y_sort_enabled, "estações e jogador no nó World com Y-sort")
	t.check(hub.portal_fx != null and hub.portal_fx.is_playing(), "vórtice do portal animado")
	var poly := HubWorld.walk_polygon()
	t.check(Geometry2D.is_point_in_polygon(hub.player.position, poly), "Genynho nasce dentro da plataforma")
	for s in hub.stations:
		t.check(Geometry2D.is_point_in_polygon(s.position, poly), "%s dentro da plataforma" % s.id)
	t.check(GameState.run == null, "HUB fica fora de run")


func test_proximity_picks_nearest_station() -> void:
	var hub: HubWorld = await _spawn_hub()
	var term := hub.station(&"talents")
	t.eq(hub.nearest_station(term.global_position + Vector2(30, 20)), term, "perto do terminal")
	t.eq(hub.nearest_station(HubWorld.flat_to_screen(Vector2(2.2, 2.2))), null, "longe de tudo: nenhuma")
	var rec := hub.station(&"records")
	t.check(rec.in_range(rec.global_position + Vector2(0, 30)), "dentro do raio")
	t.check(not rec.in_range(rec.global_position + Vector2(400, 0)), "fora do raio")
	# distância no chão desfaz o 2:1: 1 unidade vertical na tela vale 2 no chão
	t.near(rec.ground_distance(rec.global_position + Vector2(0, Iso.PX_PER_UNIT * 0.5)), 1.0, 0.001, "eixo vertical achatado")


func test_stations_open_their_panels() -> void:
	var hub: HubWorld = await _spawn_hub()
	var tree := Engine.get_main_loop() as SceneTree
	hub.station(&"talents").interact()
	t.check(hub.talent_screen.visible and tree.paused, "terminal abre a árvore e pausa o HUB")
	hub.talent_screen.close()
	t.check(not tree.paused, "fechar despausa")
	hub.station(&"records").interact()
	t.check(hub.info_panel.visible, "registro abre o painel")
	hub.info_panel.close()
	hub.station(&"arsenal").interact()
	t.check(hub.info_panel.visible, "arsenal abre o painel")
	hub.info_panel.close()


func test_records_and_arsenal_show_profile() -> void:
	var hub: HubWorld = await _spawn_hub()
	var p := SaveService.profile
	SaveService.record_run("a", {"victory": true, "time": 612.0, "kills": 300, "level": 14, "run_seed": 11, "fragments": 70, "boss_defeated": true})
	SaveService.record_run("b", {"victory": false, "time": 200.0, "kills": 90, "level": 6, "run_seed": 12, "fragments": 20})
	Wallet.earn(p, 90, "run", "a")
	hub.info_panel.open_records()
	t.eq(hub.info_panel.shown["Runs"], "2", "runs do perfil")
	t.eq(hub.info_panel.shown["Vitórias"], "1  (50%)", "vitórias e taxa")
	t.eq(hub.info_panel.shown["Chefes"], "1", "chefes")
	t.eq(hub.info_panel.shown["Abates"], "390", "abates somados")
	t.eq(hub.info_panel.shown["Melhor tempo"], "10:12", "melhor tempo")
	t.eq(hub.info_panel.shown["Fragmentos"], "90", "saldo")
	t.eq(hub.info_panel.shown["history_rows"], 2, "duas linhas de histórico")
	hub.info_panel.open_arsenal()
	t.eq(hub.info_panel.shown["weapons"], 3, "três armas desbloqueadas")
	t.check(hub.info_panel.shown.has("pulse"), "Pulso Genesys listado")
	hub.info_panel.close()


func test_talent_states_buy_and_respec() -> void:
	var hub: HubWorld = await _spawn_hub()
	var p := SaveService.profile
	var ts := hub.talent_screen
	t.eq(TalentScreen.state_of(p, &"off_power"), TalentScreen.State.UNAFFORDABLE, "sem fragmentos")
	t.eq(TalentScreen.state_of(p, &"off_precision"), TalentScreen.State.LOCKED, "requisito faltando")
	Wallet.earn(p, 40, "run", "r1")
	t.eq(TalentScreen.state_of(p, &"off_power"), TalentScreen.State.AVAILABLE, "disponível com saldo")
	ts.open()
	ts.selected = &"off_power"
	t.check(ts.buy_selected(), "compra o 1º nível")
	t.eq(TalentTree.rank_of(p, &"off_power"), 1, "nível 1")
	t.eq(Wallet.balance(p), 30, "custo debitado")
	t.check(FileAccess.file_exists(SaveService.path), "perfil salvo na compra")
	t.eq(TalentScreen.state_of(p, &"off_precision"), TalentScreen.State.AVAILABLE, "filho liberado")
	ts.selected = &"def_second_core"
	t.check(not ts.buy_selected(), "bloqueado não compra")
	ts.press_respec()
	t.eq(TalentTree.rank_of(p, &"off_power"), 1, "1º clique só pede confirmação")
	ts.press_respec()
	t.eq(TalentTree.rank_of(p, &"off_power"), 0, "confirmado: árvore zerada")
	t.eq(Wallet.balance(p), 40, "tudo devolvido")
	ts.close()


func test_talent_navigation_and_zoom() -> void:
	var positions := {&"c": Vector2.ZERO, &"right": Vector2(150, 10), &"far_right": Vector2(400, 0),
			&"up": Vector2(5, -140), &"diag": Vector2(100, -100)}
	t.eq(TalentScreen.neighbor(Vector2.ZERO, Vector2.RIGHT, positions, &"c"), &"right", "vizinho mais próximo à direita")
	t.eq(TalentScreen.neighbor(Vector2.ZERO, Vector2.UP, positions, &"c"), &"up", "acima")
	t.eq(TalentScreen.neighbor(Vector2.ZERO, Vector2.LEFT, positions, &"c"), &"", "nada à esquerda")
	var hub: HubWorld = await _spawn_hub()
	var ts := hub.talent_screen
	ts.open()
	ts.selected = &"off_power"
	ts.move_selection(Vector2.UP)
	t.eq(ts.selected, &"off_precision", "seta para cima sobe no ramo Ofensiva")
	for k in 30:
		ts.zoom_at(Vector2(500, 400), 1.2)
	t.near(ts.zoom, TalentScreen.ZOOM_MAX, 0.001, "zoom limitado no máximo")
	for k in 30:
		ts.zoom_at(Vector2(500, 400), 0.8)
	t.near(ts.zoom, TalentScreen.ZOOM_MIN, 0.001, "zoom limitado no mínimo")
	t.check(ts.pan.length() <= TalentScreen.PAN_LIMIT * ts.zoom + 0.01, "pan limitado")
	var d := TalentTree.get_def(&"def_plating")
	var screen_pt: Vector2 = ts._canvas.position + d.position * ts.zoom
	t.eq(ts.node_at(screen_pt), &"def_plating", "clique encontra o nó sob o cursor")
	ts.close()


func test_cycle_hub_run_hub() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Node = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	var router: SceneRouter = main.get_node("Router")
	t.eq(router.current_path, SceneRouter.SCREENS[&"menu"], "o jogo abre no menu (#37)")
	(router.current as MainMenu).start_with(load("res://data/characters/genynho.tres"))   # Começar -> HUB
	await router.screen_changed
	t.eq(router.current_path, SceneRouter.SCREENS[&"hub"], "menu leva ao HUB")
	await tree.create_timer(router.fade_time + 0.1).timeout
	var hub := router.current as HubWorld
	hub.enter_rift()
	await router.screen_changed
	t.eq(router.current_path, SceneRouter.SCREENS[&"run"], "portal leva à run")
	await tree.create_timer(router.fade_time + 0.1).timeout   # fim da transição (o roteador recusa trocas no meio)
	t.check(GameState.run != null, "run começou")
	GameState.end_run(false)
	t.eq(int(SaveService.profile["stats"]["runs"]), 1, "run registrada no perfil")
	var end := router.current.get_node(^"RunEndScreen") as RunEndScreen
	end.return_to_hub()
	await router.screen_changed
	t.eq(router.current_path, SceneRouter.SCREENS[&"hub"], "fim de run volta ao HUB")
	await tree.process_frame
	t.check(GameState.run == null and not tree.paused, "HUB sem run e despausado")
	main.free()


func test_light_layer_survives_screen_swap() -> void:
	# troca de tela: o LightField novo entra antes de o antigo sair (bug do brilho estourado ao voltar)
	var tree := Engine.get_main_loop() as SceneTree
	var vp := tree.root
	var a := LightField.new()
	var b := LightField.new()
	vp.add_child(a)
	vp.add_child(b)
	a.free()
	t.check(vp.canvas_cull_mask & GlowLight.LIGHT_LAYER == 0, "com um LightField vivo a luz fica fora da tela")
	b.free()
	t.check(vp.canvas_cull_mask & GlowLight.LIGHT_LAYER != 0, "sem LightField a camada volta")
