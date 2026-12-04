extends TestCase
## Issue #37: menu principal (Continuar, Novo jogo, Configurações, Sair), seleção de personagem com
## personagens futuros bloqueados, configurações gravadas e navegação por teclado/controle.

const TEST_DIR := "user://test_menu"

var _keep: Array = []
var _menu: MainMenu


func before_each() -> void:
	_keep = [SaveService.path, SaveService.profile, Settings.path, GameState.character]
	SaveService.path = TEST_DIR + "/profile.json"
	SaveService.profile = SaveService.new_profile()
	Settings.path = TEST_DIR + "/settings.cfg"


func after_each() -> void:
	if is_instance_valid(_menu):
		_menu.free()
	_menu = null
	Settings.path = _keep[2]
	Settings.load_settings()
	Settings.apply_all()
	SaveService.path = _keep[0]
	SaveService.profile = _keep[1]
	GameState.character = _keep[3]
	var abs_dir := ProjectSettings.globalize_path(TEST_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		for f in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir.path_join(f))


func _spawn() -> MainMenu:
	var tree := Engine.get_main_loop() as SceneTree
	_menu = (load(SceneRouter.SCREENS[&"menu"]) as PackedScene).instantiate() as MainMenu
	tree.root.add_child(_menu)
	await tree.process_frame
	await tree.process_frame
	return _menu


func _focus() -> Control:
	return _menu.get_viewport().gui_get_focus_owner()


func _press(action: StringName) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	_menu.get_viewport().push_input(ev)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	_menu.get_viewport().push_input(up)
	await (Engine.get_main_loop() as SceneTree).process_frame


func test_fresh_profile_hides_continue() -> void:
	var m: MainMenu = await _spawn()
	t.check(not m.has_progress(), "perfil novo sem progresso")
	t.check(not (m.buttons[&"continue"] as Button).visible, "Continuar escondido")
	t.eq(_focus(), m.buttons[&"new"], "foco começa em Novo jogo")
	for id in [&"new", &"settings", &"quit"]:
		t.check((m.buttons[id] as Button).visible, "%s visível" % id)
	m.continue_game()
	t.eq(m.last_route, "", "Continuar sem save não faz nada")


func test_continue_goes_to_hub_with_saved_character() -> void:
	SaveService.profile["stats"]["runs"] = 2
	var m: MainMenu = await _spawn()
	t.check((m.buttons[&"continue"] as Button).visible, "Continuar com progresso")
	t.eq(_focus(), m.buttons[&"continue"], "foco começa em Continuar")
	m.continue_game()
	t.eq(m.last_route, "hub", "vai para o HUB")
	t.eq(GameState.character.id, &"genynho", "personagem do perfil")


func test_new_game_confirms_before_wiping_progress() -> void:
	SaveService.profile["fragments"] = 40
	var m: MainMenu = await _spawn()
	m.new_game()
	t.eq(int(SaveService.profile["fragments"]), 40, "primeiro clique só pede confirmação")
	t.check((m.buttons[&"new"] as Button).text.begins_with("Confirmar"), "botão pede confirmação")
	m.new_game()
	t.eq(int(SaveService.profile["fragments"]), 0, "segundo clique apaga")
	t.eq(m.screen, MainMenu.Screen.SELECT, "abre a seleção")
	t.check(FileAccess.file_exists(SaveService.path), "perfil novo gravado")


func test_select_locks_future_characters() -> void:
	var m: MainMenu = await _spawn()
	m.show_select()
	await (Engine.get_main_loop() as SceneTree).process_frame
	t.eq(m.cards.size(), 3, "três personagens")
	var by := {}
	for d in m.roster:
		by[d.id] = d
	t.check(by[&"genynho"].is_playable(SaveService.profile), "Genynho jogável")
	t.check(not by[&"sentinel"].is_unlocked(SaveService.profile), "Sentinela bloqueada")
	m.show_character(by[&"sentinel"])
	t.check(m._start.disabled, "Começar desativado no bloqueado")
	t.check(m._detail_lock.text.contains("0 / 3"), "mostra o progresso do desbloqueio: %s" % m._detail_lock.text)
	t.check(not m.start_with(by[&"sentinel"]), "não começa com bloqueado")
	SaveService.profile["stats"]["bosses"] = 3
	t.check(by[&"sentinel"].is_unlocked(SaveService.profile), "desbloqueia pela estatística")
	t.check(not by[&"sentinel"].is_playable(SaveService.profile), "mas sem animações ainda não é jogável")
	m.show_character(by[&"genynho"])
	t.check(not m._start.disabled, "Começar ativo no Genynho")
	t.check(m.start_with(by[&"genynho"]), "começa")
	t.eq(SaveService.profile["characters"]["selected"], "genynho", "seleção gravada no perfil")
	t.eq(m.last_route, "hub", "vai para o HUB")


func test_keyboard_and_gamepad_navigation() -> void:
	SaveService.profile["stats"]["runs"] = 1
	var m: MainMenu = await _spawn()
	t.eq(_focus(), m.buttons[&"continue"], "foco inicial")
	await _press(&"ui_down")
	t.eq(_focus(), m.buttons[&"new"], "seta/D-pad para baixo")
	await _press(&"ui_down")
	t.eq(_focus(), m.buttons[&"settings"], "Configurações")
	await _press(&"ui_accept")
	t.eq(m.screen, MainMenu.Screen.SETTINGS, "Enter/A abre as configurações")
	await (Engine.get_main_loop() as SceneTree).process_frame
	t.eq(_focus(), m.settings_panel.controls["audio/master"], "foco no primeiro controle")
	await _press(&"ui_cancel")
	t.eq(m.screen, MainMenu.Screen.MAIN, "Esc/B volta ao menu")
	m.show_select()
	await (Engine.get_main_loop() as SceneTree).process_frame
	t.eq(_focus(), m.cards[0], "foco no personagem selecionado")
	await _press(&"ui_right")
	t.eq(_focus(), m.cards[1], "direita: próximo cartão")
	t.eq(m.shown, m.roster[1], "detalhe acompanha o foco")
	await _press(&"ui_cancel")
	t.eq(m.screen, MainMenu.Screen.MAIN, "Esc/B sai da seleção")
	for action in [&"ui_accept", &"ui_cancel", &"ui_up", &"ui_down", &"ui_left", &"ui_right"]:
		var joy := false
		for ev in InputMap.action_get_events(action):
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
				joy = true
		t.check(joy, "%s também no controle" % action)


func test_settings_apply_and_persist() -> void:
	var m: MainMenu = await _spawn()
	m.show_settings()
	var master := m.settings_panel.controls["audio/master"] as HSlider
	master.value = 0.35
	t.near(float(Settings.get_value("audio/master")), 0.35, 0.001, "volume aplicado")
	t.check(FileAccess.file_exists(Settings.path), "configurações gravadas")
	var shake := m.settings_panel.controls["game/damage_numbers"] as CheckButton
	var before := bool(Settings.get_value("game/damage_numbers"))
	shake.button_pressed = not before
	t.eq(bool(Settings.get_value("game/damage_numbers")), not before, "alternância aplicada")
