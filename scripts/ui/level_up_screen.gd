class_name LevelUpScreen
extends CanvasLayer
## Tela de level up (Issue #22): pausa o jogo e oferece 3 cartas (UpgradeDrafter) com ícone,
## raridade, descrição e valores antes → depois. Clique, ou teclas 1/2/3; "Rerolar" sorteia de novo
## enquanto houver rerolagens. Vários níveis de uma vez abrem uma escolha por nível, em sequência.
## Escolhas extras (baús, #27/#30) entram na fila com `grant_bonus` e vêm antes dos níveis.

const UI := "res://assets/ui/"
const CARD_SIZE := Vector2(268, 372)
## Cliques logo após abrir são ignorados (o jogador pode estar segurando o botão de disparo).
const INPUT_GRACE_MS: int = 350
const GROUP: StringName = &"level_up_screen"

var drafter: UpgradeDrafter
var player: Player
## Rerolagens disponíveis na run (a meta-progressão poderá aumentar).
var rerolls: int = 1
var _luck_override: bool = false
var cards: Array[Dictionary] = []
var pending: int = 0
## Escolhas extras na fila: [{title, luck}] (cada uma também conta em `pending`).
var bonus: Array[Dictionary] = []

var _rng := RandomNumberGenerator.new()
var _draws: int = 0
var _opened_ms: int = 0
var _root: Control
var _row: HBoxContainer
var _title: Label
var _reroll: Button
var _font: Font
var _font_body: Font


func _ready() -> void:
	layer = 22
	process_mode = Node.PROCESS_MODE_ALWAYS
	if drafter == null:
		drafter = UpgradeDrafter.new()
	_font = UiFonts.manrope(800)
	_font_body = UiFonts.manrope(600)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.07, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override(&"separation", 26)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(col)
	_title = Hud._label(_font, "NÍVEL 2", 40, Color("#F4F6FA"))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_title)
	var sub := Hud._label(_font_body, "Escolha uma melhoria", 20, Color("#46E6FF"))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override(&"separation", 28)
	col.add_child(_row)
	_reroll = PauseMenu.make_button(_font, "Rerolar")
	_reroll.custom_minimum_size = Vector2(240, 52)
	_reroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_reroll.pressed.connect(reroll)
	col.add_child(_reroll)
	visible = false
	add_to_group(GROUP)
	EventBus.level_up.connect(_on_level_up)


## Cria a tela na cena da run, a menos que `--no-levelup` (capturas de combate sem pausa).
## `--show-levelup` sobe um nível logo após entrar (evidência visual); `--levelup-luck=N` muda a sorte.
static func attach(parent: Node) -> LevelUpScreen:
	var args := OS.get_cmdline_user_args()
	if args.has("--no-levelup"):
		return null
	var s := LevelUpScreen.new()
	s.name = "LevelUpScreen"
	parent.add_child(s)
	s.rerolls += int(TalentTree.mechanic(SaveService.profile, "rerolls"))   # talento Recompilar (#34)
	for a in args:
		if a.begins_with("--levelup-luck="):   # vitrine de raridades altas
			s.drafter.luck = float(a.get_slice("=", 1))
			s._luck_override = true
	if args.has("--show-levelup"):
		parent.get_tree().create_timer(0.8).timeout.connect(func() -> void:
			if GameState.is_running():
				GameState.add_xp(GameState.xp_to_next()))
	return s


func _on_level_up(_level: int) -> void:
	pending += 1
	if not visible:
		open.call_deferred()


## Escolha extra (baú): mesma tela, com título próprio e sorte somada (cartas mais raras).
func grant_bonus(title: String, luck_bonus: float) -> void:
	bonus.append({"title": title, "luck": luck_bonus})
	pending += 1
	if not visible:
		open.call_deferred()


## Abre a escolha do próximo nível pendente.
func open() -> void:
	if visible or pending <= 0:
		return
	player = get_tree().get_first_node_in_group(&"player") as Player
	if player == null:
		pending = 0
		return
	_draw_cards()
	visible = true
	get_tree().paused = true
	_opened_ms = Time.get_ticks_msec()


func _draw_cards() -> void:
	var lv := GameState.run.level if GameState.run != null else 1
	_rng.seed = hash([GameState.run.run_seed if GameState.run != null else 0, lv - pending + 1, _draws])
	_draws += 1
	if not _luck_override:   # sorte do jogador (#23: talento Fortuna) + bônus do baú
		drafter.luck = player.stats.value("luck") + (float(bonus[0]["luck"]) if not bonus.is_empty() else 0.0)
	cards = drafter.draft(3, _rng, player.inventory, player.stats, lv)
	var levels_pending := pending - bonus.size()
	_title.text = String(bonus[0]["title"]) if not bonus.is_empty() else "NÍVEL %d" % (lv - levels_pending + 1)
	for c in _row.get_children():
		c.queue_free()
	for i in cards.size():
		_row.add_child(_make_card(i, drafter.describe(cards[i], player.inventory, player.stats)))
	_reroll.text = "Rerolar  (%d)" % rerolls
	_reroll.disabled = rerolls <= 0
	_reroll.visible = rerolls > 0
	(_row.get_child(0) as Control).grab_focus.call_deferred()


func reroll() -> void:
	if rerolls <= 0 or not visible:
		return
	rerolls -= 1
	_draw_cards()


## Escolhe a carta `i` (aplica e segue para o próximo nível pendente ou fecha).
func choose(i: int) -> void:
	if not visible or i < 0 or i >= cards.size():
		return
	if Time.get_ticks_msec() - _opened_ms < INPUT_GRACE_MS:
		return
	drafter.apply(cards[i], player)
	EventBus.upgrade_chosen.emit(cards[i])
	pending -= 1
	if not bonus.is_empty():
		bonus.pop_front()
	if pending > 0:
		_draw_cards()
		_opened_ms = Time.get_ticks_msec()
	else:
		close()


func close() -> void:
	visible = false
	cards.clear()
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"pause"):
		get_viewport().set_input_as_handled()   # Esc não fecha a escolha nem abre a pausa por baixo
		return
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo:
		var idx := [KEY_1, KEY_2, KEY_3].find(k.keycode)
		if idx >= 0:
			choose(idx)
			get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	if visible:
		get_tree().paused = false


func _make_card(i: int, d: Dictionary) -> Button:
	var color: Color = d["color"]
	var b := Button.new()
	b.custom_minimum_size = CARD_SIZE
	b.pivot_offset = CARD_SIZE * 0.5
	for state in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	b.pressed.connect(choose.bind(i))
	var frame := Hud._nine(load(UI + "card.png"), 26)
	frame.size = CARD_SIZE
	frame.self_modulate = color
	b.add_child(frame)
	var glow := TextureRect.new()   # brilho da raridade atrás do ícone
	glow.texture = load("res://assets/effects/spark_cyan.png")
	glow.modulate = Color(color, 0.55)
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.size = Vector2(170, 170)
	glow.position = Vector2((CARD_SIZE.x - 170) * 0.5, 26)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(glow)
	var icon := TextureRect.new()
	icon.texture = d["icon"]
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size = Vector2(104, 104)
	icon.position = Vector2((CARD_SIZE.x - 104) * 0.5, 60)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(icon)
	_add_text(b, d["tag"].to_upper(), _font, 15, color, 24)
	_add_text(b, d["title"], _font, 23, Color("#F4F6FA"), 176)
	_add_text(b, d.get("desc", ""), _font_body, 15, Color("#AEB9CC"), 210, true)
	var y := 262
	for line: String in d["lines"]:
		_add_text(b, line, _font, 17, Color("#7FF3FF"), y, true)
		y += 24 * (line.count("
") + 1) + 6
	_add_text(b, d["footer"], _font, 16, Color("#FFB066"), int(CARD_SIZE.y) - 44)
	var key := Hud._label(_font, str(i + 1), 16, Color(color, 0.85))
	key.position = Vector2(20, 18)
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(key)
	var grow := func(on: bool) -> void:
		var tw := b.create_tween()
		tw.tween_property(b, ^"scale", Vector2.ONE * (1.05 if on else 1.0), 0.1)
		frame.self_modulate = color.lightened(0.35) if on else color
	b.mouse_entered.connect(grow.bind(true))
	b.mouse_exited.connect(grow.bind(false))
	b.focus_entered.connect(grow.bind(true))
	b.focus_exited.connect(grow.bind(false))
	return b


func _add_text(parent: Control, text: String, font: Font, size: int, color: Color, y: int, wrap: bool = false) -> void:
	if text.is_empty():
		return
	var l := Hud._label(font, text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = Vector2(18, y)
	l.custom_minimum_size = Vector2(CARD_SIZE.x - 36, 0)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
