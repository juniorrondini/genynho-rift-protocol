extends TestCase
## Issue #41: jogo inteiro só com o controle — mira pelo analógico direito, avisos com os botões do
## controle e todas as telas com foco (menu -> HUB -> run -> pausa -> level up -> fim -> HUB).

var _tree: SceneTree
var _root: Node2D


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_root = Node2D.new()
	_tree.root.add_child(_root)


func after_each() -> void:
	for a in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y]:
		_axis(a, 0.0)
	InputSetup.set_device(false)
	if is_instance_valid(_root):
		_root.free()
	_tree.paused = false


# ----------------------------------------------------------------- controle simulado
func _button(b: JoyButton, pressed: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = b
	ev.pressed = pressed
	ev.pressure = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _tap(b: JoyButton) -> void:
	_button(b, true)
	_button(b, false)
	await _tree.process_frame
	await _tree.process_frame


func _axis(a: JoyAxis, v: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = a
	ev.axis_value = v
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _focus() -> Control:
	return _tree.root.gui_get_focus_owner()


func _wait(secs: float) -> void:
	await _tree.create_timer(secs, true, false, true).timeout


func _focus_in(n: Node) -> bool:
	var f := _focus()
	return f != null and f.is_visible_in_tree() and n.is_ancestor_of(f)


# ----------------------------------------------------------------- testes
func test_device_switch_and_prompts() -> void:
	var hud := Hud.new()
	_root.add_child(hud)
	await _tree.process_frame
	t.eq((hud.key_labels[&"ability"] as Label).text, "Q", "teclado: Q")
	t.eq((hud.key_labels[&"attack"] as Label).text, "LMB", "teclado: botão esquerdo")
	await _tap(JOY_BUTTON_X)
	t.check(InputSetup.using_joypad, "botão do controle troca o dispositivo")
	t.eq((hud.key_labels[&"ability"] as Label).text, "X", "controle: X")
	t.eq((hud.key_labels[&"dash"] as Label).text, "A", "controle: A")
	t.eq((hud.key_labels[&"attack"] as Label).text, "RT", "controle: gatilho direito")
	t.eq(InputSetup.prompt_label("interact"), "Y", "aviso de interação: Y")
	_axis(JOY_AXIS_LEFT_X, 0.2)
	t.check(InputSetup.using_joypad, "inclinação pequena não troca nada")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	t.check(not InputSetup.using_joypad, "tecla volta para teclado/mouse")
	key = key.duplicate() as InputEventKey
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	t.eq((hud.key_labels[&"ability"] as Label).text, "Q", "rótulo volta")
	t.eq(InputSetup.JOY_NAMES[JOY_BUTTON_START], "START", "tela de controles usa os mesmos nomes")


func test_right_stick_aims_and_fires() -> void:
	var pool := ProjectilePool.new()
	_root.add_child(pool)
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	_root.add_child(p)
	await _tree.physics_frame
	var shots := [0]
	var on_fire := func(_at: Vector2, _w: WeaponDef) -> void: shots[0] += 1
	EventBus.weapon_fired.connect(on_fire)
	for k in 6:
		await _tree.physics_frame
	t.eq(shots[0], 0, "sem gatilho e sem analógico: não atira")
	_axis(JOY_AXIS_RIGHT_X, -0.2)
	t.eq(InputSetup.aim_stick(), Vector2.ZERO, "zona morta")
	_axis(JOY_AXIS_RIGHT_X, -0.9)
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	t.check(p.aim_direction().distance_to(Vector2.LEFT) < 0.01, "mira para a esquerda: %s" % p.aim_direction())
	for k in 6:
		await _tree.physics_frame
	t.check(shots[0] >= 1, "analógico inclinado atira (twin-stick): %d" % shots[0])
	t.eq(String(p.facing).substr(String(p.facing).length() - 1), "w", "vira para a mira (%s)" % p.facing)
	_axis(JOY_AXIS_RIGHT_X, 0.0)
	_axis(JOY_AXIS_RIGHT_Y, 0.7)
	t.check(p.aim_direction().distance_to(Vector2.DOWN) < 0.01, "mira para baixo")
	_axis(JOY_AXIS_RIGHT_Y, 0.0)
	var before: int = shots[0]
	for k in int(p.weapon.cooldown * 60.0) + 6:
		await _tree.physics_frame
	t.eq(shots[0], before, "soltou o analógico: para de atirar")
	EventBus.weapon_fired.disconnect(on_fire)


func test_full_cycle_with_controller_only() -> void:
	var main: Node = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_root.add_child(main)
	await _tree.process_frame
	await _tree.process_frame
	var router: SceneRouter = main.get_node("Router")
	t.check(_focus_in(router.current), "menu abre com foco num botão (%s)" % _focus())
	# A até chegar ao HUB (Novo jogo/Continuar -> seleção -> Começar)
	for k in 8:
		if router.current is HubWorld:
			break
		await _tap(JOY_BUTTON_A)
		await _wait(0.1)
	t.check(router.current is HubWorld, "A leva do menu ao HUB")
	if not router.current is HubWorld:
		return
	await _wait(router.fade_time + 0.1)
	var hub := router.current as HubWorld
	# analógico esquerdo até o portal (contornando o Núcleo pela esquerda), Y para entrar
	var portal := hub.station(&"portal")
	var waypoint := HubWorld.flat_to_screen(Vector2(-2.4, 0.0))
	for k in 900:
		if hub.near == portal:
			break
		var goal := portal.global_position
		if waypoint != Vector2.INF:
			goal = waypoint
			if hub.player.global_position.distance_to(waypoint) < 24.0:
				waypoint = Vector2.INF
		var d := goal - hub.player.global_position
		var flat := Vector2(d.x, d.y * 2.0).normalized()
		_axis(JOY_AXIS_LEFT_X, flat.x)
		_axis(JOY_AXIS_LEFT_Y, flat.y)
		await _tree.physics_frame
	_axis(JOY_AXIS_LEFT_X, 0.0)
	_axis(JOY_AXIS_LEFT_Y, 0.0)
	t.eq(hub.near, portal, "andou até o portal com o analógico")
	t.eq(hub.hud._prompt_key.text, "Y", "aviso mostra o Y")
	await _tap(JOY_BUTTON_Y)
	for k in 240:
		if router.current_path == SceneRouter.SCREENS[&"run"]:
			break
		await _tree.process_frame
	t.eq(router.current_path, SceneRouter.SCREENS[&"run"], "Y no portal começa a run")
	await _wait(router.fade_time + 0.2)
	var run := router.current
	# pausa: Start abre com foco, B não fecha sem querer, Start volta
	await _tap(JOY_BUTTON_START)
	var pause := run.find_children("*", "PauseMenu", true, false)[0] as PauseMenu
	t.check(pause.visible and _tree.paused, "Start pausa")
	t.check(_focus_in(pause), "pausa com foco (%s)" % _focus())
	await _tap(JOY_BUTTON_DPAD_DOWN)
	t.check(_focus_in(pause), "D-pad move o foco dentro da pausa")
	await _tap(JOY_BUTTON_START)
	t.check(not pause.visible and not _tree.paused, "Start despausa")
	# level up: cartas com foco, A escolhe
	var lvl := run.find_children("*", "LevelUpScreen", true, false)[0] as LevelUpScreen
	lvl.pending += 1   # como o sinal de level up do jogador
	lvl.open()
	await _tree.process_frame
	await _tree.process_frame
	t.check(lvl.visible and _focus_in(lvl), "level up com foco numa carta (%s)" % _focus())
	await _wait(LevelUpScreen.INPUT_GRACE_MS / 1000.0 + 0.05)   # proteção contra toque acidental
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_A)
	t.check(not lvl.visible, "A escolhe a carta")
	await _wait(0.3)
	# fim da run: botão com foco, A volta ao HUB
	GameState.end_run(false)
	var end := run.get_node(^"RunEndScreen") as RunEndScreen
	await _wait(RunEndScreen.DEFEAT_DELAY + 0.4)
	t.check(_focus_in(end), "fim de run com foco (%s)" % _focus())
	await _tap(JOY_BUTTON_A)
	for k in 240:
		if router.current is HubWorld:
			break
		await _tree.process_frame
	t.check(router.current is HubWorld, "A volta ao HUB")
	await _wait(router.fade_time + 0.1)
	main.free()


func test_hub_panels_with_controller() -> void:
	var hub: HubWorld = (load(SceneRouter.SCREENS[&"hub"]) as PackedScene).instantiate()
	_root.add_child(hub)
	await _tree.process_frame
	hub.near = hub.station(&"records")
	hub.set_physics_process(false)
	await _tap(JOY_BUTTON_Y)
	t.check(hub.info_panel.visible and _focus_in(hub.info_panel), "Registro abre com foco")
	await _tap(JOY_BUTTON_B)
	t.check(not hub.info_panel.visible, "B fecha o Registro")
	hub.near = hub.station(&"talents")
	await _tap(JOY_BUTTON_Y)
	t.check(hub.talent_screen.visible, "Y abre os talentos")
	var sel := hub.talent_screen.selected
	await _tap(JOY_BUTTON_DPAD_UP)
	t.check(hub.talent_screen.selected != sel or sel == &"", "D-pad anda na árvore (%s -> %s)" % [sel, hub.talent_screen.selected])
	await _tap(JOY_BUTTON_B)
	t.check(not hub.talent_screen.visible, "B fecha os talentos")
