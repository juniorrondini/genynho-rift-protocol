class_name PauseMenu
extends CanvasLayer
## Pausa (Issue #14): mostra a seed da run (reproduzível) e permite copiá-la, abrir as
## configurações (#40) ou continuar. Ação "pause" (Esc / Start) alterna. Funciona com a árvore
## pausada (PROCESS_MODE_ALWAYS).

const UI := "res://assets/ui/"

var map_seed: int = 0:
	set(v):
		map_seed = v
		if _seed_label != null:
			_seed_label.text = seed_text()

var _root: Control
var _seed_label: Label
var _copy_button: Button
var _resume_button: Button
var _settings_button: Button
var _panel: Control
var settings_panel: SettingsPanel


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	var font: Font = UiFonts.manrope(700)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.04, 0.08, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var panel := Hud._nine(load(UI + "panel.png"), 24)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.size = Vector2(440, 370)
	panel.position = -panel.size * 0.5
	_root.add_child(panel)
	_panel = panel
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 40
	box.offset_right = -40
	box.offset_top = 34
	box.offset_bottom = -34
	box.add_theme_constant_override(&"separation", 14)
	panel.add_child(box)
	var title := Hud._label(font, "PAUSA", 34, Color("#F4F6FA"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_seed_label = Hud._label(font, seed_text(), 22, Color("#46E6FF"))
	_seed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_seed_label)
	_resume_button = make_button(font, "Continuar")
	_resume_button.pressed.connect(close)
	box.add_child(_resume_button)
	_copy_button = make_button(font, "Copiar seed")
	_copy_button.pressed.connect(copy_seed)
	box.add_child(_copy_button)
	_settings_button = make_button(font, "Configurações")
	_settings_button.pressed.connect(open_settings)
	box.add_child(_settings_button)
	settings_panel = SettingsPanel.new()
	settings_panel.name = "Settings"
	settings_panel.visible = false
	settings_panel.set_anchors_preset(Control.PRESET_CENTER)
	settings_panel.offset_left = -470
	settings_panel.offset_right = 470
	settings_panel.offset_top = -395
	settings_panel.offset_bottom = 395
	_root.add_child(settings_panel)
	settings_panel.closed.connect(func() -> void:
		_panel.visible = true
		_settings_button.grab_focus.call_deferred())
	visible = false


func seed_text() -> String:
	return "Seed  %d" % map_seed


func open_settings() -> void:
	_panel.visible = false
	settings_panel.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if settings_panel != null and settings_panel.visible:
		return   # o painel trata Esc/B (volta para a pausa)
	if event.is_action_pressed(&"pause"):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func open() -> void:
	visible = true
	get_tree().paused = true
	_copy_button.text = "Copiar seed"
	_resume_button.grab_focus()


func close() -> void:
	settings_panel.visible = false
	_panel.visible = true
	visible = false
	get_tree().paused = false


func copy_seed() -> void:
	DisplayServer.clipboard_set(str(map_seed))
	_copy_button.text = "Copiada!"


func _exit_tree() -> void:
	if visible:
		get_tree().paused = false


static func make_button(font: Font, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 52)
	b.add_theme_font_override(&"font", font)
	b.add_theme_font_size_override(&"font_size", 22)
	b.add_theme_color_override(&"font_color", Color("#F4F6FA"))
	b.add_theme_color_override(&"font_hover_color", Color("#FFB066"))
	b.add_theme_color_override(&"font_focus_color", Color("#FFB066"))
	var tex: Texture2D = load(UI + "slot.png")
	b.add_theme_color_override(&"font_disabled_color", Color("#6B7488"))
	for state in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		var sb := StyleBoxTexture.new()
		sb.texture = tex
		sb.texture_margin_left = 14
		sb.texture_margin_right = 14
		sb.texture_margin_top = 14
		sb.texture_margin_bottom = 14
		if state == &"hover" or state == &"focus":
			sb.modulate_color = Color(1.15, 1.1, 1.0)
		elif state == &"disabled":
			sb.modulate_color = Color(0.5, 0.5, 0.6, 0.7)
		b.add_theme_stylebox_override(state, sb)
	return b
