class_name HubHud
extends CanvasLayer
## HUD do HUB (#36): saldo de Fragmentos, nome do lugar, dicas de controle e o aviso de
## interação ancorado na estação mais próxima ("[E] Abrir · Terminal de Talentos").

const UI := "res://assets/ui/"
## Altura mínima (px de tela) do aviso de interação: abaixo do título "NÚCLEO GENESYS".
const PROMPT_MIN_Y: float = 128.0

var prompt: Control
var _prompt_key: Label
var _prompt_text: Label
var _prompt_title: Label
var _fragments: Label
var _font: Font
var _font_body: Font
var _shown_for: HubStation = null


func _ready() -> void:
	layer = 10
	_font = UiFonts.manrope(800)
	_font_body = UiFonts.manrope(600)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# saldo de Fragmentos (canto superior esquerdo)
	var frame := Hud._nine(load(UI + "panel.png"), 20)
	frame.position = Vector2(24, 22)
	frame.size = Vector2(250, 66)
	root.add_child(frame)
	var icon := TextureRect.new()
	icon.texture = load(UI + "icon_fragment.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.position = Vector2(36, 28)
	icon.size = Vector2(54, 54)
	root.add_child(icon)
	var cap := Hud._label(_font_body, "Fragmentos de Núcleo", 13, Color("#AEB9CC"))
	cap.position = Vector2(96, 30)
	root.add_child(cap)
	_fragments = Hud._label(_font, "0", 26, Color("#FFB066"))
	_fragments.position = Vector2(96, 46)
	root.add_child(_fragments)

	# nome do lugar
	var title := Hud._label(_font, "NÚCLEO GENESYS", 26, Color("#F4F6FA"))
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(-200, 24)
	title.size = Vector2(400, 34)
	root.add_child(title)
	var sub := Hud._label(_font_body, "Refúgio entre os Rifts", 15, Color("#46E6FF"))
	sub.set_anchors_preset(Control.PRESET_CENTER_TOP)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position = Vector2(-200, 58)
	sub.size = Vector2(400, 20)
	root.add_child(sub)

	# dicas de controle
	var hint := Hud._label(_font_body, "WASD mover   ·   Espaço dash   ·   E interagir   ·   Esc menu", 15, Color("#8E9BB3"))
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(-300, -42)
	hint.size = Vector2(600, 20)
	root.add_child(hint)

	# aviso de interação (segue a estação)
	prompt = Control.new()
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.visible = false
	root.add_child(prompt)
	var bg := Hud._nine(load(UI + "panel.png"), 16)
	bg.position = Vector2(-150, -30)
	bg.size = Vector2(300, 62)
	prompt.add_child(bg)
	var key := TextureRect.new()
	key.texture = load(UI + "prompt_key.png")
	key.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	key.position = Vector2(-138, -22)
	key.size = Vector2(46, 46)
	prompt.add_child(key)
	_prompt_key = Hud._label(_font, "E", 20, Color("#1A2233"))
	_prompt_key.add_theme_constant_override("outline_size", 0)
	_prompt_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_key.position = Vector2(-138, -19)
	_prompt_key.size = Vector2(46, 30)
	prompt.add_child(_prompt_key)
	_prompt_title = Hud._label(_font_body, "", 13, Color("#46E6FF"))
	_prompt_title.position = Vector2(-82, -24)
	prompt.add_child(_prompt_title)
	_prompt_text = Hud._label(_font, "", 20, Color("#F4F6FA"))
	_prompt_text.position = Vector2(-82, -6)
	prompt.add_child(_prompt_text)
	refresh()
	SaveService.saved.connect(func(_p: String) -> void: refresh())


func refresh() -> void:
	_fragments.text = str(Wallet.balance(SaveService.profile))


## Mostra o aviso sobre `s` (null esconde). `xf`: transformação mundo -> tela.
func show_prompt(s: HubStation, xf: Transform2D) -> void:
	if s == null:
		prompt.visible = false
		_shown_for = null
		return
	if s != _shown_for:
		_shown_for = s
		_prompt_title.text = s.title.to_upper()
		_prompt_text.text = s.verb
		_prompt_key.text = "Y" if not Input.get_connected_joypads().is_empty() else InputSetup.action_label("interact")
		prompt.modulate.a = 0.0
		prompt.create_tween().tween_property(prompt, ^"modulate:a", 1.0, 0.15)
	prompt.visible = true
	var pos := xf * (s.global_position + Vector2(0, -s.prompt_height))
	pos.y = maxf(pos.y, PROMPT_MIN_Y)   # nunca por cima do título do lugar
	prompt.position = pos.round()
