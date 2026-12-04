class_name BlessingScreen
extends CanvasLayer
## Escolha de bênção do Terminal antigo (Issue #30): três cartas âmbar, pausa a run.
## Teclas 1–3, clique ou controle (foco). Esc não fecha: a escolha é obrigatória, como no level up.

const UI := "res://assets/ui/"
const CARD_SIZE := Vector2(260, 330)
const COLOR := Color("#FFB066")
const INPUT_GRACE_MS: int = 250

var terminal: AncientTerminal
var player: Player
var _opened_ms: int = 0
var _font: Font
var _font_body: Font


static func open_for(t: AncientTerminal, p: Player) -> BlessingScreen:
	var s := BlessingScreen.new()
	s.name = "BlessingScreen"
	s.terminal = t
	s.player = p
	t.get_parent().add_child(s)   # some com o mundo da run
	return s


func _ready() -> void:
	layer = 22
	add_to_group(&"blessing_screen")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = UiFonts.manrope(800)
	_font_body = UiFonts.manrope(600)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.07, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override(&"separation", 22)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(col)
	var title := Hud._label(_font, terminal.def.display_name.to_upper(), 38, Color("#F4F6FA"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	var sub := Hud._label(_font_body, "Escolha uma bênção — vale até o fim da run", 19, COLOR)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	var row := HBoxContainer.new()
	row.name = "Cards"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override(&"separation", 28)
	col.add_child(row)
	for i in terminal.offer.size():
		row.add_child(_card(i, terminal.offer[i]))
	(row.get_child(0) as Control).grab_focus.call_deferred()
	get_tree().paused = true
	_opened_ms = Time.get_ticks_msec()


func choose(i: int) -> void:
	if i < 0 or i >= terminal.offer.size():
		return
	if Time.get_ticks_msec() - _opened_ms < INPUT_GRACE_MS:
		return
	choose_now(i)


## Sem a carência de entrada (testes e captura automática).
func choose_now(i: int) -> void:
	terminal.choose(terminal.offer[i], player)
	get_tree().paused = false
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()
		return
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo:
		var idx := [KEY_1, KEY_2, KEY_3].find(k.keycode)
		if idx >= 0:
			choose(idx)
			get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if get_tree() != null and get_tree().paused:
		get_tree().paused = false


func _card(i: int, id: StringName) -> Button:
	var b: Dictionary = AncientTerminal.BLESSINGS[id]
	var btn := Button.new()
	btn.custom_minimum_size = CARD_SIZE
	btn.pivot_offset = CARD_SIZE * 0.5
	for st in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	btn.pressed.connect(choose.bind(i))
	var frame := Hud._nine(load(UI + "card.png"), 26)
	frame.size = CARD_SIZE
	frame.self_modulate = COLOR
	btn.add_child(frame)
	var glow := TextureRect.new()
	glow.texture = load("res://assets/effects/spark_cyan.png")
	glow.modulate = Color(COLOR, 0.5)
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.size = Vector2(160, 160)
	glow.position = Vector2((CARD_SIZE.x - 160) * 0.5, 24)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(glow)
	var icon := TextureRect.new()
	icon.texture = load(UI + String(b["icon"]) + ".png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size = Vector2(96, 96)
	icon.position = Vector2((CARD_SIZE.x - 96) * 0.5, 56)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(icon)
	_text(btn, "BÊNÇÃO", _font, 15, COLOR, 22)
	_text(btn, String(b["name"]), _font, 22, Color("#F4F6FA"), 168)
	_text(btn, String(b["desc"]), _font, 17, Color("#7FF3FF"), 208, true)
	_text(btn, "até o fim da run", _font_body, 14, Color("#AEB9CC"), int(CARD_SIZE.y) - 42)
	var key := Hud._label(_font, str(i + 1), 16, Color(COLOR, 0.85))
	key.position = Vector2(20, 18)
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(key)
	var grow := func(on: bool) -> void:
		btn.create_tween().tween_property(btn, ^"scale", Vector2.ONE * (1.05 if on else 1.0), 0.1)
		frame.self_modulate = COLOR.lightened(0.3) if on else COLOR
	btn.mouse_entered.connect(grow.bind(true))
	btn.mouse_exited.connect(grow.bind(false))
	btn.focus_entered.connect(grow.bind(true))
	btn.focus_exited.connect(grow.bind(false))
	return btn


func _text(parent: Control, text: String, font: Font, size: int, color: Color, y: int, wrap: bool = false) -> void:
	var l := Hud._label(font, text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = Vector2(18, y)
	l.custom_minimum_size = Vector2(CARD_SIZE.x - 36, 0)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
