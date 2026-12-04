class_name SettingsPanel
extends Control
## Configurações (Issue #37, base do #40): volumes, tela cheia, vsync, tremor de tela e números de
## dano, gravados na hora pelo autoload Settings. Navegável por mouse, teclado e controle
## (setas mudam os controles deslizantes; Esc / B volta).

signal closed

const SLIDERS := [["audio/master", "Volume geral"], ["audio/music", "Música"], ["audio/sfx", "Efeitos"],
	["game/screen_shake", "Tremor de tela"]]
const TOGGLES := [["video/fullscreen", "Tela cheia"], ["video/vsync", "VSync"], ["game/damage_numbers", "Números de dano"]]

var controls: Dictionary = {}   # chave -> Range/CheckButton
var _font: Font
var _font_body: Font
var _first: Control


func _ready() -> void:
	_font = UiFonts.manrope(800)
	_font_body = UiFonts.manrope(600)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := Hud._nine(load("res://assets/ui/panel.png"), 20)
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(frame)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 36
	col.offset_right = -36
	col.offset_top = 28
	col.offset_bottom = -28
	col.add_theme_constant_override(&"separation", 14)
	add_child(col)
	var title := Hud._label(_font, "CONFIGURAÇÕES", 28, Color("#F4F6FA"))
	col.add_child(title)
	for s: Array in SLIDERS:
		var row := _row(col, s[1])
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.custom_minimum_size = Vector2(260, 28)
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.value = float(Settings.get_value(s[0]))
		var pct := Hud._label(_font, "%d%%" % roundi(sl.value * 100.0), 18, Color("#7FF3FF"))
		pct.custom_minimum_size = Vector2(64, 0)
		pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sl.value_changed.connect(func(v: float) -> void:
			pct.text = "%d%%" % roundi(v * 100.0)
			Settings.set_value(s[0], v))
		row.add_child(sl)
		row.add_child(pct)
		controls[s[0]] = sl
		if _first == null:
			_first = sl
	for s: Array in TOGGLES:
		var row := _row(col, s[1])
		var cb := CheckButton.new()
		cb.button_pressed = bool(Settings.get_value(s[0]))
		cb.toggled.connect(func(on: bool) -> void: Settings.set_value(s[0], on))
		row.add_child(cb)
		controls[s[0]] = cb
	var back := PauseMenu.make_button(_font, "Voltar")
	back.custom_minimum_size = Vector2(220, 52)
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(close)
	col.add_child(back)
	controls["back"] = back
	visibility_changed.connect(func() -> void:
		if visible and _first != null:
			_first.grab_focus.call_deferred())


func _row(parent: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 16)
	var l := Hud._label(_font_body, text, 19, Color("#AEB9CC"))
	l.custom_minimum_size = Vector2(220, 0)
	row.add_child(l)
	parent.add_child(row)
	return row


func close() -> void:
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()
