class_name SettingsPanel
extends Control
## Configurações (Issues #37 e #40) em quatro abas: Áudio (volumes por barramento), Vídeo (tela
## cheia, resolução, VSync, qualidade), Jogo (tremor de tela, números de dano, auto-mira) e
## Controles (remapeamento da tecla principal de cada ação, com troca automática em conflito).
## Tudo é gravado e aplicado na hora pelo autoload `Settings`. Navegável por mouse, teclado e
## controle: setas/D-pad movem o foco, LB/RB trocam de aba, Esc/B volta.

signal closed

enum Tab { AUDIO, VIDEO, GAME, CONTROLS }

const TAB_NAMES: PackedStringArray = ["Áudio", "Vídeo", "Jogo", "Controles"]
const SLIDERS := {
	Tab.AUDIO: [["audio/master", "Volume geral"], ["audio/music", "Música"], ["audio/sfx", "Efeitos"]],
	Tab.GAME: [["game/screen_shake", "Tremor de tela"]],
}
const TOGGLES := {
	Tab.VIDEO: [["video/fullscreen", "Tela cheia"], ["video/vsync", "VSync"]],
	Tab.GAME: [["game/damage_numbers", "Números de dano"], ["game/auto_aim", "Auto-mira"]],
}
const JOY_NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_START: "Start", JOY_BUTTON_BACK: "Select"}

var controls: Dictionary = {}   # chave -> Range/CheckButton/OptionButton/Button
var tab: Tab = Tab.AUDIO
var tab_buttons: Array[Button] = []
var pages: Array[Control] = []
## Ação esperando a nova tecla ("" = nenhuma).
var listening: String = ""
var _font: Font
var _font_body: Font
var _first: Dictionary = {}   # Tab -> primeiro controle da aba


func _ready() -> void:
	_font = UiFonts.manrope(800)
	_font_body = UiFonts.manrope(600)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := Hud._nine(load("res://assets/ui/panel.png"), 20)
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(frame)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 40
	col.offset_right = -40
	col.offset_top = 28
	col.offset_bottom = -28
	col.add_theme_constant_override(&"separation", 16)
	add_child(col)
	col.add_child(Hud._label(_font, "CONFIGURAÇÕES", 28, Color("#F4F6FA")))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override(&"separation", 10)
	col.add_child(tabs)
	for i in TAB_NAMES.size():
		var b := PauseMenu.make_button(_font, TAB_NAMES[i])
		b.custom_minimum_size = Vector2(170, 46)
		b.toggle_mode = true
		b.add_theme_color_override(&"font_pressed_color", Color("#FFB066"))
		b.pressed.connect(show_tab.bind(i))
		tabs.add_child(b)
		tab_buttons.append(b)
	for i in TAB_NAMES.size():
		var page := VBoxContainer.new()
		page.add_theme_constant_override(&"separation", 12)
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(page)
		pages.append(page)
	_build_audio(pages[Tab.AUDIO])
	_build_video(pages[Tab.VIDEO])
	_build_game(pages[Tab.GAME])
	_build_controls(pages[Tab.CONTROLS])
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override(&"separation", 14)
	col.add_child(foot)
	var back := PauseMenu.make_button(_font, "Voltar")
	back.custom_minimum_size = Vector2(220, 52)
	back.pressed.connect(close)
	foot.add_child(back)
	controls["back"] = back
	var reset := PauseMenu.make_button(_font, "Restaurar teclas")   # só na aba Controles
	reset.custom_minimum_size = Vector2(260, 52)
	reset.pressed.connect(func() -> void:
		Settings.reset_controls()
		_refresh_keys())
	foot.add_child(reset)
	controls["reset_controls"] = reset
	var hint := Hud._label(_font_body, "LB / RB: trocar de aba", 18, Color("#7C8AA3"))
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	foot.add_child(hint)
	Settings.changed.connect(_on_setting_changed)
	show_tab(Tab.AUDIO, false)
	visibility_changed.connect(func() -> void:
		if visible:
			show_tab(Tab.AUDIO))


func _exit_tree() -> void:
	if Settings.changed.is_connected(_on_setting_changed):
		Settings.changed.disconnect(_on_setting_changed)


# ----------------------------------------------------------------- abas
func show_tab(i: int, focus: bool = true) -> void:
	tab = i as Tab
	listening = ""
	for k in pages.size():
		pages[k].visible = k == i
		tab_buttons[k].set_pressed_no_signal(k == i)
		# aba atual acesa; as outras recuadas
		tab_buttons[k].modulate = Color.WHITE if k == i else Color(0.62, 0.68, 0.8)
	if controls.has("reset_controls"):
		(controls["reset_controls"] as Control).visible = tab == Tab.CONTROLS
	_refresh_keys()
	if focus and _first.has(tab) and is_visible_in_tree():
		(_first[tab] as Control).grab_focus.call_deferred()


func _build_audio(page: Control) -> void:
	for s: Array in SLIDERS[Tab.AUDIO]:
		_slider(page, Tab.AUDIO, s[0], s[1])


func _build_video(page: Control) -> void:
	_option(page, Tab.VIDEO, "video/quality", "Qualidade", Settings.QUALITY_NAMES,
		func(i: int) -> Variant: return i, int(Settings.get_value("video/quality")))
	_option(page, Tab.VIDEO, "video/resolution", "Resolução (janela)", Settings.RESOLUTIONS,
		func(i: int) -> Variant: return Settings.RESOLUTIONS[i], maxi(0, Settings.RESOLUTIONS.find(str(Settings.get_value("video/resolution")))))
	for s: Array in TOGGLES[Tab.VIDEO]:
		_toggle(page, Tab.VIDEO, s[0], s[1])
	var note := Hud._label(_font_body, "Qualidade: resolução da luz, partículas de ambiente e suavização.", 18, Color("#7C8AA3"))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(note)


func _build_game(page: Control) -> void:
	for s: Array in SLIDERS[Tab.GAME]:
		_slider(page, Tab.GAME, s[0], s[1])
	for s: Array in TOGGLES[Tab.GAME]:
		_toggle(page, Tab.GAME, s[0], s[1])


func _build_controls(page: Control) -> void:
	page.add_theme_constant_override(&"separation", 6)
	var head := HBoxContainer.new()
	head.add_theme_constant_override(&"separation", 16)
	var h1 := Hud._label(_font_body, "Ação", 18, Color("#7C8AA3"))
	h1.custom_minimum_size = Vector2(280, 0)
	head.add_child(h1)
	var h2 := Hud._label(_font_body, "Teclado", 18, Color("#7C8AA3"))
	h2.custom_minimum_size = Vector2(220, 0)
	head.add_child(h2)
	head.add_child(Hud._label(_font_body, "Controle", 18, Color("#7C8AA3")))
	page.add_child(head)
	for pair: Array in InputSetup.REBINDABLE:
		var action: String = pair[0]
		var row := _row(page, pair[1])
		row.get_child(0).custom_minimum_size = Vector2(280, 0)
		var b := PauseMenu.make_button(_font, "")
		b.custom_minimum_size = Vector2(220, 38)
		b.add_theme_font_size_override(&"font_size", 20)
		b.pressed.connect(listen.bind(action))
		row.add_child(b)
		var joy := Hud._label(_font_body, _joy_label(action), 19, Color("#AEB9CC"))
		row.add_child(joy)
		controls["controls/" + action] = b
		if not _first.has(Tab.CONTROLS):
			_first[Tab.CONTROLS] = b


# ----------------------------------------------------------------- remapeamento
## Espera a próxima tecla para `action` (Esc cancela).
func listen(action: String) -> void:
	listening = action
	_refresh_keys()


## Grava `keycode` para a ação em espera (troca com quem já a usava).
func capture(keycode: int) -> void:
	if listening == "":
		return
	Settings.bind_key(listening, keycode)
	var b := controls.get("controls/" + listening) as Button
	listening = ""
	_refresh_keys()
	if b != null:
		b.grab_focus.call_deferred()


func _refresh_keys() -> void:
	for pair: Array in InputSetup.REBINDABLE:
		var b := controls.get("controls/" + String(pair[0])) as Button
		if b != null:
			b.text = "Pressione uma tecla…" if listening == pair[0] else InputSetup.key_label(int(Settings.get_value("controls/" + String(pair[0]))))


func _joy_label(action: String) -> String:
	if InputSetup.JOY_BUTTONS.has(action):
		return JOY_NAMES.get(InputSetup.JOY_BUTTONS[action], "—")
	return "Analógico esq." if action.begins_with("move_") else "—"


func _on_setting_changed(key: String, _value: Variant) -> void:
	if key.begins_with("controls/"):
		_refresh_keys()


# ----------------------------------------------------------------- linhas
func _row(parent: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	var l := Hud._label(_font_body, text, 20, Color("#AEB9CC"))
	l.custom_minimum_size = Vector2(260, 0)
	row.add_child(l)
	parent.add_child(row)
	return row


func _slider(page: Control, t: Tab, key: String, text: String) -> void:
	var row := _row(page, text)
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 1.0
	sl.step = 0.05
	sl.custom_minimum_size = Vector2(320, 30)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value = float(Settings.get_value(key))
	var pct := Hud._label(_font, "%d%%" % roundi(sl.value * 100.0), 20, Color("#7FF3FF"))
	pct.custom_minimum_size = Vector2(72, 0)
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sl.value_changed.connect(func(v: float) -> void:
		pct.text = "%d%%" % roundi(v * 100.0)
		Settings.set_value(key, v))
	row.add_child(sl)
	row.add_child(pct)
	controls[key] = sl
	if not _first.has(t):
		_first[t] = sl


func _toggle(page: Control, t: Tab, key: String, text: String) -> void:
	var row := _row(page, text)
	var cb := CheckButton.new()
	cb.button_pressed = bool(Settings.get_value(key))
	cb.toggled.connect(func(on: bool) -> void: Settings.set_value(key, on))
	row.add_child(cb)
	controls[key] = cb
	if not _first.has(t):
		_first[t] = cb


func _option(page: Control, t: Tab, key: String, text: String, names: PackedStringArray, to_value: Callable, selected: int) -> void:
	var row := _row(page, text)
	var ob := OptionButton.new()
	ob.add_theme_font_override(&"font", _font)
	ob.add_theme_font_size_override(&"font_size", 20)
	ob.custom_minimum_size = Vector2(240, 42)
	for n in names:
		ob.add_item(n)
	ob.select(selected)
	ob.item_selected.connect(func(i: int) -> void: Settings.set_value(key, to_value.call(i)))
	row.add_child(ob)
	controls[key] = ob
	if not _first.has(t):
		_first[t] = ob


func close() -> void:
	listening = ""
	visible = false
	closed.emit()


func _input(event: InputEvent) -> void:
	# captura de tecla tem prioridade sobre a navegação (a própria tecla pode ser seta ou Enter)
	if not visible or listening == "":
		return
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo:
		get_viewport().set_input_as_handled()
		if k.physical_keycode == KEY_ESCAPE:
			listening = ""
			_refresh_keys()
		else:
			capture(k.physical_keycode)
	elif event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		get_viewport().set_input_as_handled()
		listening = ""   # teclas do controle não são remapeáveis aqui (#41)
		_refresh_keys()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var jb := event as InputEventJoypadButton
	if jb != null and jb.pressed and jb.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		get_viewport().set_input_as_handled()
		show_tab(wrapi(tab + (1 if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1), 0, TAB_NAMES.size()))
	elif event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
