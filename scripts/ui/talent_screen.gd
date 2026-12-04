class_name TalentScreen
extends CanvasLayer
## Terminal de Talentos (Issues #35/#36): árvore radial interativa da TalentTree (#34).
## - Canvas com pan (arrastar com qualquer botão, analógico direito) e zoom (roda, +/−, LB/RB)
##   em torno do cursor; limites de zoom e de pan (Skill camera-pan-zoom-controls).
## - Nós com ícone, moldura tingida pela cor do ramo e estado visual:
##   bloqueado (requisito faltando) · sem fragmentos · disponível (pulsa) · adquirido · máximo.
## - Conexões entre requisitos; as já adquiridas brilham com pulsos de energia correndo.
## - Tooltip fixo (nome, ramo, nível, efeito, custo, motivo do bloqueio).
## - Mouse: passar seleciona, clicar compra. Teclado/controle: setas/analógico movem a seleção
##   para o vizinho naquela direção, Enter/A compra, Esc/B fecha.
## Compra e redistribuição passam pela TalentTree/Wallet e são salvas na hora.

const UI := "res://assets/ui/"
const NODE_SIZE: float = 96.0
const ICON_SIZE: float = 54.0
const DEFAULT_ZOOM: float = 0.72
## Centro da árvore na tela, relativo ao centro da vista (abre espaço para o tooltip à direita).
const CENTER_OFFSET := Vector2(-170, 36)
const ZOOM_MIN: float = 0.5
const ZOOM_MAX: float = 1.8
const PAN_LIMIT: float = 720.0
const RING: float = 150.0
const STICK_PAN_SPEED: float = 900.0
const CONFIRM_TIME: float = 3.0

## Estados visuais de um nó.
enum State { LOCKED, UNAFFORDABLE, AVAILABLE, OWNED, MAXED }

var selected: StringName = &""
var zoom: float = 0.8
var pan: Vector2 = Vector2.ZERO
var nodes: Dictionary = {}       # id -> Control
var time: float = 0.0

var _root: Control
var _view: Control
var _canvas: Control
var _tooltip: Control
var _tip_name: Label
var _tip_branch: Label
var _tip_rank: Label
var _tip_desc: Label
var _tip_cost: Label
var _tip_state: Label
var _balance: Label
var _spent: Label
var _respec: Button
var _close: Button
var _font: Font
var _font_body: Font
var _drag_from: Vector2 = Vector2.ZERO
var _dragging: bool = false
var _drag_moved: bool = false
var _confirm_left: float = 0.0
var _built: bool = false


static func profile() -> Dictionary:
	return SaveService.profile


## Estado de um talento no perfil.
static func state_of(p: Dictionary, id: StringName) -> State:
	var d := TalentTree.get_def(id)
	var rank := TalentTree.rank_of(p, id)
	if rank >= d.max_rank:
		return State.MAXED
	for req in d.requires:
		if TalentTree.rank_of(p, req) < 1:
			return State.LOCKED
	if not Wallet.can_afford(p, d.cost_of(rank + 1)):
		return State.OWNED if rank > 0 else State.UNAFFORDABLE
	return State.AVAILABLE


## Vizinho na direção `dir` (tela) a partir de `from`: o mais próximo dentro de um cone de ~60°.
static func neighbor(from: Vector2, dir: Vector2, positions: Dictionary, exclude: StringName = &"") -> StringName:
	var best: StringName = &""
	var best_score := INF
	var nd := dir.normalized()
	for id: StringName in positions:
		if id == exclude:
			continue
		var v: Vector2 = positions[id] - from
		var dist := v.length()
		if dist < 1.0:
			continue
		var dot := v.normalized().dot(nd)
		if dot < 0.5:
			continue
		var score := dist * (2.0 - dot)
		if score < best_score:
			best_score = score
			best = id
	return best


func _ready() -> void:
	layer = 28
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = UiFonts.manrope(800)
	_font_body = UiFonts.manrope(600)
	visible = false


func open() -> void:
	if not _built:
		_build()
	get_tree().paused = true
	visible = true
	zoom = DEFAULT_ZOOM
	pan = Vector2.ZERO
	if selected == &"" or not nodes.has(selected):
		selected = &"off_power" if nodes.has(&"off_power") else nodes.keys()[0]
	_confirm_left = 0.0
	refresh()
	_root.modulate.a = 0.0
	_root.create_tween().tween_property(_root, ^"modulate:a", 1.0, 0.2)


func close() -> void:
	visible = false
	_dragging = false
	get_tree().paused = false


# ----------------------------------------------------------------- construção
func _build() -> void:
	_built = true
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.025, 0.06, 1.0)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var bg := TextureRect.new()   # o vazio do Rift ao fundo, escurecido
	bg.texture = load("res://assets/effects/hub_backdrop.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.modulate = Color(0.55, 0.6, 0.7)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)

	_view = Control.new()
	_view.name = "TreeView"
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.clip_contents = true
	_view.gui_input.connect(_on_view_input)
	_root.add_child(_view)
	_canvas = Control.new()
	_canvas.name = "Canvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_canvas)
	_view.add_child(_canvas)
	_build_core()
	var defs := TalentTree.defs()
	for id: StringName in defs:
		_build_node(defs[id])
	_build_branch_labels()

	# cabeçalho
	var head := Hud._nine(load(UI + "panel.png"), 22)
	head.position = Vector2(24, 20)
	head.size = Vector2(560, 104)
	_root.add_child(head)
	_label("TERMINAL DE TALENTOS", _font, 30, Color("#F4F6FA"), Vector2(48, 32))
	var ic := TextureRect.new()
	ic.texture = load(UI + "icon_fragment.png")
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.position = Vector2(44, 72)
	ic.size = Vector2(40, 40)
	_root.add_child(ic)
	_balance = _label("", _font, 24, Color("#FFB066"), Vector2(88, 76))
	_spent = _label("", _font_body, 15, Color("#AEB9CC"), Vector2(250, 84))

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override(&"separation", 16)
	buttons.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	buttons.position = Vector2(-560, 36)
	_root.add_child(buttons)
	_respec = PauseMenu.make_button(_font, "Redistribuir")
	_respec.custom_minimum_size = Vector2(300, 52)
	_respec.focus_mode = Control.FOCUS_NONE
	_respec.pressed.connect(press_respec)
	buttons.add_child(_respec)
	_close = PauseMenu.make_button(_font, "Fechar")
	_close.custom_minimum_size = Vector2(200, 52)
	_close.focus_mode = Control.FOCUS_NONE
	_close.pressed.connect(close)
	buttons.add_child(_close)

	_build_tooltip()
	var hint := _label("Arraste para mover  ·  Roda/LB/RB zoom  ·  Clique/Enter/A compra  ·  Esc/B fecha",
			_font_body, 15, Color("#8E9BB3"), Vector2(0, 0))
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(-420, -40)
	hint.size = Vector2(840, 20)


func _build_core() -> void:
	var c := Control.new()
	c.name = "Core"
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.position = Vector2(-60, -60)
	c.size = Vector2(120, 120)
	_canvas.add_child(c)
	var frame := TextureRect.new()
	frame.texture = load(UI + "talent_node.png")
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.size = c.size
	frame.modulate = Color("#46E6FF")
	c.add_child(frame)
	var ic := TextureRect.new()
	ic.texture = load(UI + "icon_revive.png")
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.position = Vector2(28, 26)
	ic.size = Vector2(64, 64)
	c.add_child(ic)
	var l := Hud._label(_font, "NÚCLEO", 15, Color("#7FF3FF"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = Vector2(0, 116)
	l.size = Vector2(120, 20)
	c.add_child(l)


func _build_node(d: TalentDef) -> void:
	var n := Control.new()
	n.name = String(d.id)
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.size = Vector2(NODE_SIZE, NODE_SIZE)
	n.pivot_offset = n.size * 0.5
	n.position = d.position - n.size * 0.5
	_canvas.add_child(n)
	var frame := TextureRect.new()
	frame.name = "Frame"
	frame.texture = load(UI + "talent_node.png")
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.size = n.size
	n.add_child(frame)
	var ic := TextureRect.new()
	ic.name = "Icon"
	ic.texture = d.icon
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.position = (n.size - Vector2(ICON_SIZE, ICON_SIZE)) * 0.5
	ic.size = Vector2(ICON_SIZE, ICON_SIZE)
	n.add_child(ic)
	var rank := Hud._label(_font, "", 17, Color("#F4F6FA"))
	rank.name = "Rank"
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank.position = Vector2(0, NODE_SIZE - 10)
	rank.size = Vector2(NODE_SIZE, 20)
	n.add_child(rank)
	nodes[d.id] = n


func _build_branch_labels() -> void:
	for i in TalentDef.BRANCH_NAMES.size():
		var a := deg_to_rad(-90.0 + i * 360.0 / 7.0)
		var p := Vector2(cos(a), sin(a)) * RING * 4.45
		var l := Hud._label(_font, TalentDef.BRANCH_NAMES[i].to_upper(), 24, TalentDef.BRANCH_COLORS[i])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.size = Vector2(260, 30)
		l.position = p - l.size * 0.5
		_canvas.add_child(l)


func _build_tooltip() -> void:
	_tooltip = Control.new()
	_tooltip.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_tooltip.position = Vector2(-444, 150)
	_tooltip.size = Vector2(420, 330)
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_tooltip)
	var bg := Hud._nine(load(UI + "panel.png"), 22)
	bg.size = _tooltip.size
	_tooltip.add_child(bg)
	_tip_branch = _tip_label(_font, 14, Vector2(28, 24))
	_tip_name = _tip_label(_font, 28, Vector2(28, 42))
	_tip_rank = _tip_label(_font_body, 16, Vector2(28, 84))
	_tip_desc = _tip_label(_font_body, 18, Vector2(28, 118))
	_tip_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_desc.size = Vector2(364, 90)
	_tip_cost = _tip_label(_font, 20, Vector2(28, 222))
	_tip_state = _tip_label(_font_body, 16, Vector2(28, 258))
	_tip_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_state.size = Vector2(364, 50)


func _tip_label(font: Font, size: int, pos: Vector2) -> Label:
	var l := Hud._label(font, "", size, Color("#F4F6FA"))
	l.position = pos
	_tooltip.add_child(l)
	return l


func _label(t: String, font: Font, size: int, color: Color, pos: Vector2) -> Label:
	var l := Hud._label(font, t, size, color)
	l.position = pos
	_root.add_child(l)
	return l


# ----------------------------------------------------------------- estado
func refresh() -> void:
	var p := profile()
	_balance.text = "%d" % Wallet.balance(p)
	_spent.text = "investidos na árvore: %d" % TalentTree.spent(p)
	for id: StringName in nodes:
		var d := TalentTree.get_def(id)
		var n: Control = nodes[id]
		var st := state_of(p, id)
		var col := TalentDef.BRANCH_COLORS[d.branch]
		var frame := n.get_node(^"Frame") as TextureRect
		var icon := n.get_node(^"Icon") as TextureRect
		var rank := TalentTree.rank_of(p, id)
		match st:
			State.LOCKED:
				frame.modulate = Color(0.42, 0.45, 0.52, 0.8)
				icon.modulate = Color(0.45, 0.45, 0.5, 0.55)
			State.UNAFFORDABLE:
				frame.modulate = col.darkened(0.45)
				icon.modulate = Color(0.75, 0.75, 0.8, 0.85)
			State.AVAILABLE:
				frame.modulate = col
				icon.modulate = Color.WHITE
			State.OWNED:
				frame.modulate = col.lightened(0.15)
				icon.modulate = Color.WHITE
			State.MAXED:
				frame.modulate = Color("#FFD27A")
				icon.modulate = Color.WHITE
		var rl := n.get_node(^"Rank") as Label
		rl.text = "%d/%d" % [rank, d.max_rank]
		rl.add_theme_color_override(&"font_color", Color("#FFD27A") if st == State.MAXED else (Color("#F4F6FA") if rank > 0 else Color("#8E9BB3")))
	_update_tooltip()
	_apply_transform()
	_canvas.queue_redraw()


func _update_tooltip() -> void:
	if selected == &"":
		_tooltip.visible = false
		return
	_tooltip.visible = true
	var p := profile()
	var d := TalentTree.get_def(selected)
	var rank := TalentTree.rank_of(p, selected)
	var col := TalentDef.BRANCH_COLORS[d.branch]
	_tip_branch.text = TalentDef.BRANCH_NAMES[d.branch].to_upper() + "  ·  anel %d" % d.tier
	_tip_branch.add_theme_color_override(&"font_color", col)
	_tip_name.text = tr(d.name_key)
	_tip_rank.text = "Nível %d de %d" % [rank, d.max_rank]
	_tip_desc.text = tr(d.description_key)
	var st := state_of(p, selected)
	if st == State.MAXED:
		_tip_cost.text = "Nível máximo"
		_tip_cost.add_theme_color_override(&"font_color", Color("#FFD27A"))
	else:
		_tip_cost.text = "Próximo nível: %d fragmentos" % d.cost_of(rank + 1)
		_tip_cost.add_theme_color_override(&"font_color", Color("#FFB066"))
	var reason := TalentTree.block_reason(p, selected)
	if reason == "":
		_tip_state.text = "Clique, Enter ou A para comprar."
		_tip_state.add_theme_color_override(&"font_color", Color("#7CFFB2"))
	elif reason.begins_with("requer "):
		var req := TalentTree.get_def(StringName(reason.trim_prefix("requer ")))
		_tip_state.text = "Requer: %s" % (tr(req.name_key) if req != null else reason)
		_tip_state.add_theme_color_override(&"font_color", Color("#FF5C6E"))
	elif st != State.MAXED:
		_tip_state.text = "Fragmentos insuficientes."
		_tip_state.add_theme_color_override(&"font_color", Color("#FF5C6E"))
	else:
		_tip_state.text = ""


## Compra o próximo nível do talento selecionado. Retorna true se comprou.
func buy_selected() -> bool:
	if selected == &"":
		return false
	if not TalentTree.buy(profile(), selected):
		_shake(nodes[selected])
		return false
	SaveService.save_profile()
	var n: Control = nodes[selected]
	var tw := n.create_tween()
	tw.tween_property(n, ^"scale", Vector2.ONE * 1.25, 0.08)
	tw.tween_property(n, ^"scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var cam := get_viewport().get_camera_2d()
	Sfx.play(&"level_up", cam.global_position if cam != null else Vector2.ZERO)
	refresh()
	return true


## Redistribuir pede confirmação: o primeiro clique arma, o segundo (em até 3 s) devolve tudo.
func press_respec() -> void:
	var p := profile()
	if TalentTree.spent(p) <= 0:
		return
	if _confirm_left <= 0.0:
		_confirm_left = CONFIRM_TIME
		_respec.text = "Confirmar (+%d)" % TalentTree.spent(p)
		return
	_confirm_left = 0.0
	TalentTree.respec(p)
	SaveService.save_profile()
	_respec.text = "Redistribuir"
	refresh()


func _shake(n: Control) -> void:
	var x := n.position.x
	var tw := n.create_tween()
	for k in 3:
		tw.tween_property(n, ^"position:x", x + 6.0, 0.03)
		tw.tween_property(n, ^"position:x", x - 6.0, 0.03)
	tw.tween_property(n, ^"position:x", x, 0.03)


# ----------------------------------------------------------------- pan e zoom
func _apply_transform() -> void:
	_canvas.position = _view.size * 0.5 + CENTER_OFFSET + pan
	_canvas.scale = Vector2.ONE * zoom


## Zoom em torno de um ponto da tela (a posição sob o cursor fica parada).
func zoom_at(screen_pt: Vector2, factor: float) -> void:
	var before := (screen_pt - _canvas.position) / zoom
	zoom = clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)
	_canvas.scale = Vector2.ONE * zoom
	var center := _view.size * 0.5 + CENTER_OFFSET
	pan = screen_pt - before * zoom - center
	_clamp_pan()
	_apply_transform()


func _clamp_pan() -> void:
	pan = pan.limit_length(PAN_LIMIT * zoom)


## Talento sob um ponto da tela ("" se nenhum).
func node_at(screen_pt: Vector2) -> StringName:
	var local := (screen_pt - _canvas.position) / zoom
	for id: StringName in nodes:
		var d := TalentTree.get_def(id)
		if local.distance_to(d.position) <= NODE_SIZE * 0.5:
			return id
	return &""


func _on_view_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_at(mb.position, 1.12)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_at(mb.position, 1.0 / 1.12)
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if mb.pressed:
				_dragging = true
				_drag_moved = false
				_drag_from = mb.position
			else:
				if mb.button_index == MOUSE_BUTTON_LEFT and not _drag_moved:
					var id := node_at(mb.position)
					if id != &"":
						selected = id
						buy_selected()
				_dragging = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			if mm.position.distance_to(_drag_from) > 6.0 or _drag_moved:
				_drag_moved = true
				pan += mm.relative
				_clamp_pan()
				_apply_transform()
		else:
			var id := node_at(mm.position)
			if id != &"" and id != selected:
				selected = id
				_update_tooltip()
				_canvas.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var handled := true
	if event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"pause"):
		close()
	elif event.is_action_pressed(&"ui_accept"):
		buy_selected()
	# no controle o D-pad navega (zoom fica nos ombros), mesmo sendo o zoom da câmera na run (#41)
	elif (event.is_action_pressed(&"zoom_in") and not event is InputEventJoypadButton) 			or _is_joy(event, JOY_BUTTON_RIGHT_SHOULDER):
		zoom_at(_view.size * 0.5, 1.15)
	elif (event.is_action_pressed(&"zoom_out") and not event is InputEventJoypadButton) 			or _is_joy(event, JOY_BUTTON_LEFT_SHOULDER):
		zoom_at(_view.size * 0.5, 1.0 / 1.15)
	elif _is_joy(event, JOY_BUTTON_BACK):
		press_respec()
	else:
		var dir := Vector2.ZERO
		for pair in [[&"ui_left", Vector2.LEFT], [&"ui_right", Vector2.RIGHT], [&"ui_up", Vector2.UP], [&"ui_down", Vector2.DOWN]]:
			if event.is_action_pressed(pair[0]):
				dir = pair[1]
		if dir != Vector2.ZERO:
			move_selection(dir)
		else:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()


static func _is_joy(event: InputEvent, button: JoyButton) -> bool:
	return event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed \
			and (event as InputEventJoypadButton).button_index == button


## Move a seleção para o vizinho em `dir` e mantém o nó dentro da tela.
func move_selection(dir: Vector2) -> void:
	var positions := {}
	for id: StringName in nodes:
		positions[id] = TalentTree.get_def(id).position
	var from: Vector2 = positions.get(selected, Vector2.ZERO)
	var next := neighbor(from, dir, positions, selected)
	if next == &"":
		return
	selected = next
	var screen: Vector2 = _canvas.position + (positions[next] as Vector2) * zoom
	var margin := Vector2(260, 200)
	var view := Rect2(margin, _view.size - margin * 2.0)
	if not view.has_point(screen):
		pan -= (screen - view.get_center()) * 0.6
		_clamp_pan()
		_apply_transform()
	_update_tooltip()
	_canvas.queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	time += delta
	if _confirm_left > 0.0:
		_confirm_left -= delta
		if _confirm_left <= 0.0:
			_respec.text = "Redistribuir"
	var stick := InputSetup.right_stick()
	if stick != Vector2.ZERO:
		pan -= stick * STICK_PAN_SPEED * delta
		_clamp_pan()
		_apply_transform()
	# disponíveis pulsam
	var p := profile()
	for id: StringName in nodes:
		var n: Control = nodes[id]
		if state_of(p, id) == State.AVAILABLE:
			var k := 0.5 + 0.5 * sin(time * 4.0 + n.position.x * 0.01)
			(n.get_node(^"Frame") as TextureRect).self_modulate = Color(1, 1, 1).lerp(Color(1.5, 1.5, 1.5), k)
		else:
			(n.get_node(^"Frame") as TextureRect).self_modulate = Color.WHITE
	_canvas.queue_redraw()


# ----------------------------------------------------------------- desenho (anéis e conexões)
func _draw_canvas() -> void:
	var p := profile()
	for t in range(1, 5):   # anéis-guia
		_canvas.draw_arc(Vector2.ZERO, RING * t, 0.0, TAU, 96, Color(0.27, 0.9, 1.0, 0.07), 2.0, true)
	for i in 7:             # raios dos ramos
		var a := deg_to_rad(-90.0 + i * 360.0 / 7.0)
		_canvas.draw_line(Vector2(cos(a), sin(a)) * 70.0, Vector2(cos(a), sin(a)) * RING * 4.4,
				Color(TalentDef.BRANCH_COLORS[i], 0.08), 2.0, true)
	for id: StringName in nodes:
		var d := TalentTree.get_def(id)
		var col := TalentDef.BRANCH_COLORS[d.branch]
		var owned := TalentTree.rank_of(p, id) > 0
		var sources: Array[Vector2] = []
		if d.requires.is_empty():
			sources.append(Vector2.ZERO)
		for r in d.requires:
			var rd := TalentTree.get_def(r)
			if rd != null:
				sources.append(rd.position)
		for src in sources:
			var dir := (d.position - src).normalized()
			var a := src + dir * (60.0 if src == Vector2.ZERO else NODE_SIZE * 0.5)
			var b := d.position - dir * NODE_SIZE * 0.5
			if owned:
				_canvas.draw_line(a, b, Color(col, 0.35), 9.0, true)
				_canvas.draw_line(a, b, col, 3.5, true)
				for k in 3:   # pulsos de energia correndo do Núcleo para fora
					var f := fposmod(time * 0.45 + k / 3.0, 1.0)
					_canvas.draw_circle(a.lerp(b, f), 4.5, Color(1, 1, 1, 0.85 * sin(f * PI)))
			else:
				var unlocked := state_of(p, id) != State.LOCKED
				_canvas.draw_dashed_line(a, b, Color(col, 0.55) if unlocked else Color(0.5, 0.55, 0.65, 0.3), 2.5, 10.0)
	if selected != &"" and nodes.has(selected):   # anel de seleção animado
		var sp := TalentTree.get_def(selected).position
		var r := NODE_SIZE * 0.62 + sin(time * 5.0) * 3.0
		_canvas.draw_arc(sp, r, time * 1.5, time * 1.5 + TAU * 0.8, 48, Color("#FFB066"), 3.0, true)
		_canvas.draw_arc(sp, r + 6.0, -time, -time + TAU * 0.3, 24, Color("#FFB066", 0.6), 2.0, true)
