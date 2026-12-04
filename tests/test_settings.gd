extends TestCase
## Issue #40: configurações de vídeo (qualidade, resolução), áudio, jogo (auto-mira) e
## remapeamento de teclas, aplicadas em tempo real e gravadas.

const TEST_DIR := "user://test_settings"

var _keep_path: String
var _nodes: Array[Node] = []


func before_each() -> void:
	_keep_path = Settings.path
	Settings.path = TEST_DIR + "/settings.cfg"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	Settings.reset_to_defaults()
	InputSetup.set_device(false)   # #41: um teste anterior pode ter deixado o modo controle


func after_each() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.free()
	_nodes.clear()
	Settings.reset_to_defaults()   # devolve teclas e qualidade padrão ao InputMap/viewport
	Settings.path = _keep_path
	Settings.load_settings()
	Settings.apply_all()
	(Engine.get_main_loop() as SceneTree).paused = false
	var abs_dir := ProjectSettings.globalize_path(TEST_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		for f in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir.path_join(f))


func _add(n: Node) -> Node:
	(Engine.get_main_loop() as SceneTree).root.add_child(n)
	_nodes.append(n)
	return n


func _keys(action: String) -> Array[int]:
	var out: Array[int] = []
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			out.append((ev as InputEventKey).physical_keycode)
	return out


func _key_event(code: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.physical_keycode = code as Key
	ev.keycode = code as Key
	ev.pressed = true
	return ev


func test_quality_applies_live() -> void:
	var lf := _add(LightField.new()) as LightField
	var cp := CPUParticles2D.new()
	cp.set_meta(&"base_amount", 70)
	cp.amount = 70
	cp.add_to_group(Settings.PARTICLES_GROUP)
	_add(cp)
	await (Engine.get_main_loop() as SceneTree).process_frame
	t.near(lf.resolution_scale, 0.5, 0.001, "média (padrão): luz em 50%, como antes")
	var full := lf.buffer_size()
	Settings.set_value("video/quality", 0)
	t.near(lf.resolution_scale, 0.25, 0.001, "baixa: luz em 25%, na hora")
	t.check(lf.buffer_size().x < full.x, "buffer menor (%s < %s)" % [lf.buffer_size(), full])
	t.eq(cp.amount, 28, "partículas de ambiente reduzidas")
	t.eq(lf.get_viewport().msaa_2d, Viewport.MSAA_DISABLED, "sem MSAA na baixa")
	Settings.set_value("video/quality", 2)
	t.eq(lf.get_viewport().msaa_2d, Viewport.MSAA_2X, "MSAA 2x na alta")
	t.eq(cp.amount, 98, "alta: mais partículas de ambiente (#43)")


func test_values_persist() -> void:
	Settings.set_value("video/quality", 1)
	Settings.set_value("video/resolution", "1280x720")
	Settings.set_value("game/auto_aim", true)
	Settings.set_value("audio/music", 0.25)
	Settings.bind_key("dash", KEY_SHIFT)
	Settings._values = {}
	Settings.load_settings()
	t.eq(int(Settings.get_value("video/quality")), 1, "qualidade gravada")
	t.eq(str(Settings.get_value("video/resolution")), "1280x720", "resolução gravada")
	t.eq(bool(Settings.get_value("game/auto_aim")), true, "auto-mira gravada")
	t.near(float(Settings.get_value("audio/music")), 0.25, 0.001, "volume da música gravado")
	t.eq(int(Settings.get_value("controls/dash")), KEY_SHIFT, "tecla gravada")
	var idx := AudioServer.get_bus_index("Music")
	Settings.apply_all()
	t.near(db_to_linear(AudioServer.get_bus_volume_db(idx)), 0.25, 0.01, "barramento Music aplicado")


func test_rebind_swaps_and_cleans_conflicts() -> void:
	Settings.bind_key("dash", KEY_F)
	t.check(_keys("dash").has(KEY_F) and not _keys("dash").has(KEY_SPACE), "dash no F: %s" % [_keys("dash")])
	t.check(not _keys("interact").has(KEY_F), "F saiu do interagir (era secundária)")
	Settings.bind_key("dash", KEY_E)
	t.eq(int(Settings.get_value("controls/interact")), KEY_F, "conflito: interagir fica com a tecla antiga do dash")
	t.check(_keys("interact").has(KEY_F) and not _keys("interact").has(KEY_E), "InputMap do interagir trocado")
	t.check(_keys("move_up").has(KEY_UP), "setas continuam como secundárias")
	Settings.reset_controls()
	t.check(_keys("dash").has(KEY_SPACE) and not _keys("dash").has(KEY_E), "restaurar teclas")
	t.eq(InputSetup.action_label("dash"), "ESPAÇO", "rótulo em pt_BR")


func test_panel_tabs_and_key_capture() -> void:
	var holder := _add(Control.new()) as Control
	holder.size = Vector2(1920, 1080)
	var panel := SettingsPanel.new()
	panel.size = Vector2(940, 680)
	holder.add_child(panel)
	panel.visible = true
	await (Engine.get_main_loop() as SceneTree).process_frame
	t.eq(panel.tab, SettingsPanel.Tab.AUDIO, "abre no Áudio")
	panel.show_tab(SettingsPanel.Tab.VIDEO)
	t.check(panel.pages[SettingsPanel.Tab.VIDEO].visible and not panel.pages[SettingsPanel.Tab.AUDIO].visible, "troca de aba")
	(panel.controls["video/quality"] as OptionButton).select(0)
	(panel.controls["video/quality"] as OptionButton).item_selected.emit(0)
	t.eq(int(Settings.get_value("video/quality")), 0, "qualidade pela tela")
	var lb := InputEventJoypadButton.new()
	lb.button_index = JOY_BUTTON_RIGHT_SHOULDER
	lb.pressed = true
	panel.get_viewport().push_input(lb)
	t.eq(panel.tab, SettingsPanel.Tab.GAME, "RB: próxima aba")
	panel.show_tab(SettingsPanel.Tab.CONTROLS)
	var b := panel.controls["controls/ability"] as Button
	b.pressed.emit()
	t.eq(panel.listening, "ability", "esperando tecla")
	t.eq(b.text, "Pressione uma tecla…", "aviso no botão")
	panel.get_viewport().push_input(_key_event(KEY_ESCAPE))
	t.eq(panel.listening, "", "Esc cancela")
	t.eq(int(Settings.get_value("controls/ability")), KEY_Q, "sem mudança")
	b.pressed.emit()
	panel.get_viewport().push_input(_key_event(KEY_R))
	t.eq(int(Settings.get_value("controls/ability")), KEY_R, "tecla capturada")
	t.eq(b.text, "R", "botão mostra a tecla nova")
	t.check(_keys("ability").has(KEY_R), "InputMap atualizado")
	for pair: Array in InputSetup.REBINDABLE:
		t.check(panel.controls.has("controls/" + String(pair[0])), "linha de %s" % pair[0])


func test_pause_opens_settings_and_hud_follows_keys() -> void:
	var pm := _add(PauseMenu.new()) as PauseMenu
	await (Engine.get_main_loop() as SceneTree).process_frame
	pm.open()
	pm.open_settings()
	t.check(pm.settings_panel.visible, "configurações pela pausa")
	t.check((Engine.get_main_loop() as SceneTree).paused, "jogo segue pausado")
	pm.settings_panel.close()
	t.check(pm.visible and not pm.settings_panel.visible, "volta para a pausa")
	pm.close()
	var hud := _add(Hud.new()) as Hud
	await (Engine.get_main_loop() as SceneTree).process_frame
	t.eq((hud.key_labels[&"ability"] as Label).text, "Q", "HUD: tecla da Sobrecarga")
	Settings.bind_key("ability", KEY_R)
	t.eq((hud.key_labels[&"ability"] as Label).text, "R", "HUD acompanha o remapeamento")
