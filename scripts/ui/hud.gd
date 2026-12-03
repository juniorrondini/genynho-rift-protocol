class_name Hud
extends CanvasLayer
## HUD de combate (versão da cena de referência; expandido na Issue #38).
## Retrato + vida/escudo + nível/XP + slots de habilidade + tempo e abates.

const UI := "res://assets/ui/"

var _hp: TextureProgressBar
var _xp: TextureProgressBar
var _time_label: Label
var _kills_label: Label
var _level_label: Label
var _hp_text: Label
var _weapons_box: HBoxContainer
var _font: Font
var _elapsed: float = 0.0
var kills: int = 0


func _ready() -> void:
	layer = 10
	var font: Font = UiFonts.manrope(700)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- bloco do personagem (canto superior esquerdo)
	var panel := _nine(load(UI + "panel.png"), 24)
	panel.position = Vector2(24, 24)
	panel.size = Vector2(132, 132)
	root.add_child(panel)
	var portrait := TextureRect.new()
	portrait.texture = load("res://assets/characters/genynho/genynho_portrait.png")
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.position = Vector2(34, 30)
	portrait.size = Vector2(112, 112)
	root.add_child(portrait)
	_level_label = _label(font, "Nv 1", 20, Color("#FFB066"))
	_level_label.position = Vector2(40, 128)
	root.add_child(_level_label)

	var name_label := _label(font, "GENYNHO", 22, Color("#F4F6FA"))
	name_label.position = Vector2(172, 26)
	root.add_child(name_label)
	_hp = _bar("bar_hp", Vector2(172, 60), Vector2(320, 26))
	_hp.value = 100
	root.add_child(_hp)
	_hp_text = _label(font, "100 / 100", 16, Color("#FFE3E8"))
	_hp_text.position = Vector2(186, 61)
	root.add_child(_hp_text)

	# --- barra de XP (topo central)
	_xp = _bar("bar_xp", Vector2(0, 0), Vector2(520, 12))
	_xp.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_xp.position = Vector2(-260, 18)
	_xp.value = 0
	root.add_child(_xp)

	# --- tempo e abates (canto superior direito)
	_time_label = _label(font, "00:00", 30, Color("#F4F6FA"))
	_time_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_time_label.position = Vector2(-150, 22)
	root.add_child(_time_label)
	_kills_label = _label(font, "0 abates", 20, Color("#A8F7FF"))
	_kills_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_kills_label.position = Vector2(-150, 60)
	root.add_child(_kills_label)

	# --- habilidades (inferior central)
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar.position = Vector2(-130, -110)
	bar.add_theme_constant_override("separation", 22)
	root.add_child(bar)
	for spec in [["pulse", "LMB"], ["overload", "E"], ["dash", "ESPAÇO"]]:
		bar.add_child(_slot(font, spec[0], spec[1]))

	# --- armas e níveis (inferior esquerdo, Issue #24)
	_weapons_box = HBoxContainer.new()
	_weapons_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_weapons_box.position = Vector2(28, -104)
	_weapons_box.add_theme_constant_override("separation", 12)
	root.add_child(_weapons_box)
	_font = font
	EventBus.weapons_changed.connect(_on_weapons_changed)

	# --- chefe (Issues #28/#29): barra no topo, aviso do Rift e seta até a arena
	_boss_box = Control.new()
	_boss_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_box.visible = false
	root.add_child(_boss_box)
	_boss_name = _label(font, "", 20, Color("#FFD27A"))
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name.position = Vector2(-320, 40)
	_boss_name.custom_minimum_size = Vector2(640, 0)
	_boss_box.add_child(_boss_name)
	_boss_bar = _bar("bar_boss", Vector2(-320, 72), Vector2(640, 22))
	_boss_box.add_child(_boss_bar)
	_banner = _label(font, "", 40, Color("#FF8AF0"))
	_banner.set_anchors_preset(Control.PRESET_CENTER)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.position = Vector2(-500, -190)
	_banner.custom_minimum_size = Vector2(1000, 0)
	_banner.modulate.a = 0.0
	root.add_child(_banner)
	_banner_sub = _label(font, "", 20, Color("#F4F6FA"))
	_banner_sub.set_anchors_preset(Control.PRESET_CENTER)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.position = Vector2(-500, -136)
	_banner_sub.custom_minimum_size = Vector2(1000, 0)
	_banner_sub.modulate.a = 0.0
	root.add_child(_banner_sub)
	_arrow = TextureRect.new()
	_arrow.texture = load(UI + "objective_arrow.png")
	_arrow.pivot_offset = Vector2(24, 24)
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.visible = false
	root.add_child(_arrow)
	EventBus.rift_opened.connect(_on_rift_opened)
	EventBus.boss_spawned.connect(_on_boss_spawned)
	EventBus.boss_health_changed.connect(_on_boss_health)
	EventBus.boss_phase_changed.connect(_on_boss_phase)
	EventBus.boss_defeated.connect(_on_boss_defeated)

	EventBus.player_spawned.connect(_on_player_spawned)
	EventBus.player_damaged.connect(_on_player_damaged)
	EventBus.enemy_killed.connect(func(_e: Node2D, _xp_value: int) -> void: kills += 1)
	EventBus.xp_changed.connect(_on_xp_changed)
	EventBus.level_up.connect(_on_level_up)
	if GameState.is_running():
		_on_xp_changed(GameState.run.xp, GameState.xp_to_next(), GameState.run.level)
	var p := get_tree().get_first_node_in_group(&"player") as Player
	if p != null:
		_on_player_spawned(p)


func _on_weapons_changed(slots: Array) -> void:
	for c in _weapons_box.get_children():
		c.queue_free()
	for s: Dictionary in slots:
		var cell := Control.new()
		cell.custom_minimum_size = Vector2(64, 76)
		var frame := _nine(load(UI + "slot.png"), 14)
		frame.size = Vector2(64, 64)
		cell.add_child(frame)
		var icon := TextureRect.new()
		icon.texture = s["icon"]
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.position = Vector2(8, 8)
		icon.size = Vector2(48, 48)
		cell.add_child(icon)
		var lv := _label(_font, "Nv %d" % int(s["level"]), 15, Color("#FFB066"))
		lv.position = Vector2(14, 56)
		cell.add_child(lv)
		_weapons_box.add_child(cell)


var _boss_box: Control
var _boss_bar: TextureProgressBar
var _boss_name: Label
var _banner: Label
var _banner_sub: Label
var _arrow: TextureRect
## Alvo da seta de objetivo (portal do Rift); INF = sem objetivo.
var objective: Vector2 = Vector2.INF


func _on_rift_opened(at: Vector2) -> void:
	objective = at
	show_banner("O RIFT SE ABRIU", "Entre na arena do Guardião")


func _on_boss_spawned(boss: Node2D) -> void:
	objective = Vector2.INF
	var b := boss as BossController
	_boss_name.text = tr(b.definition.name_key).to_upper() if b != null else ""
	for c in _boss_bar.get_children():
		c.queue_free()
	if b != null:   # marcadores nos limiares das fases
		for i in range(1, b.definition.phases.size()):
			var pip := TextureRect.new()
			pip.texture = load(UI + "phase_pip.png")
			pip.position = Vector2(640.0 * b.definition.phases[i].threshold - 8.0, -5.0)
			pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_boss_bar.add_child(pip)
	_boss_bar.value = 100
	_boss_box.visible = true
	_boss_box.modulate.a = 0.0
	create_tween().tween_property(_boss_box, ^"modulate:a", 1.0, 0.8)
	show_banner(_boss_name.text, "Protocolo de defesa ativo")


func _on_boss_health(current: float, maximum: float) -> void:
	_boss_bar.value = 100.0 * current / maxf(maximum, 1.0)


func _on_boss_phase(index: int, phase_name: String) -> void:
	show_banner("FASE %d — %s" % [index + 1, phase_name.to_upper()], "Núcleo exposto: +50% de dano" if phase_name == "Colapso" else "")


func _on_boss_defeated(_boss: Node2D) -> void:
	show_banner("GUARDIÃO DERROTADO", "O Núcleo se estabiliza")
	var tw := create_tween()
	tw.tween_interval(1.5)
	tw.tween_property(_boss_box, ^"modulate:a", 0.0, 0.8)


## Texto grande no centro que aparece e some (avisos de objetivo e de fase).
func show_banner(title: String, sub: String = "") -> void:
	_banner.text = title
	_banner_sub.text = sub
	for l: Label in [_banner, _banner_sub]:
		var tw := l.create_tween()
		tw.tween_property(l, ^"modulate:a", 1.0, 0.25)
		tw.tween_interval(2.6)
		tw.tween_property(l, ^"modulate:a", 0.0, 0.6)


func _update_arrow() -> void:
	if not objective.is_finite():
		_arrow.visible = false
		return
	var vp := get_viewport()
	var screen := vp.get_canvas_transform() * objective
	var rect := vp.get_visible_rect()
	var margin := 70.0
	var inner := rect.grow(-margin)
	_arrow.visible = not rect.has_point(screen)
	if not _arrow.visible:
		return
	var c := rect.get_center()
	var dir := (screen - c).normalized()
	var t := INF   # interseção do raio centro→alvo com a borda interna
	if absf(dir.x) > 0.001:
		t = minf(t, (inner.size.x * 0.5) / absf(dir.x))
	if absf(dir.y) > 0.001:
		t = minf(t, (inner.size.y * 0.5) / absf(dir.y))
	_arrow.position = c + dir * t - Vector2(24, 24)
	_arrow.rotation = dir.angle()


func weapon_slot_count() -> int:
	return _weapons_box.get_child_count()


func _on_player_spawned(p: Node2D) -> void:
	var pl := p as Player
	if pl != null and pl.inventory != null:
		var info: Array = []
		for s in pl.inventory.slots:
			info.append({"id": (s["base"] as WeaponDef).id, "icon": (s["base"] as WeaponDef).icon, "level": s["level"]})
		_on_weapons_changed(info)
	if pl != null and pl.health != null:
		_set_hp(pl.health.health, pl.health.max_health)
		if not pl.health.healed.is_connected(_on_healed.bind(pl)):
			pl.health.healed.connect(_on_healed.bind(pl))
		if not pl.health.shield_changed.is_connected(_on_shield_changed.bind(pl)):
			pl.health.shield_changed.connect(_on_shield_changed.bind(pl))
		_shield = pl.health.shield
		_set_hp(pl.health.health, pl.health.max_health)


func _on_xp_changed(xp: int, needed: int, level: int) -> void:
	_xp.max_value = maxi(needed, 1)
	_xp.value = xp
	_level_label.text = "Nv %d" % level


func _on_level_up(_level: int) -> void:
	# pulso no nível e clarão na barra
	_level_label.pivot_offset = _level_label.size * 0.5
	var tw := create_tween().set_parallel()
	tw.tween_property(_level_label, ^"scale", Vector2.ONE * 1.5, 0.12).set_trans(Tween.TRANS_BACK)
	tw.tween_property(_xp, ^"modulate", Color(2.2, 2.2, 2.2), 0.08)
	tw.chain().tween_property(_level_label, ^"scale", Vector2.ONE, 0.25)
	tw.tween_property(_xp, ^"modulate", Color.WHITE, 0.35)


func _on_player_damaged(_amount: float, current: float, maximum: float) -> void:
	_set_hp(current, maximum)


func _on_healed(_amount: float, pl: Player) -> void:
	_set_hp(pl.health.health, pl.health.max_health)


## Escudo atual do jogador (#23): aparece ao lado da vida quando há escudo.
var _shield: float = 0.0


func _on_shield_changed(current: float, _maximum: float, pl: Player) -> void:
	_shield = current
	_set_hp(pl.health.health, pl.health.max_health)


func _set_hp(current: float, maximum: float) -> void:
	_hp.max_value = maximum
	_hp.value = current
	_hp_text.text = "%d / %d" % [ceili(minf(current, maximum)), ceili(maximum)]
	if _shield >= 1.0:
		_hp_text.text += "  ·  escudo %d" % floori(_shield)


func _process(delta: float) -> void:
	_elapsed += delta
	var t := _elapsed
	if GameState.run != null and GameState.run_clock:   # mesmos valores do resumo da run (#39)
		t = GameState.run.time
		kills = GameState.run.kills
	_time_label.text = "%02d:%02d" % [int(t) / 60, int(t) % 60]
	_update_arrow()
	_kills_label.text = "%d abates" % kills


func _bar(prefix: String, pos: Vector2, sz: Vector2) -> TextureProgressBar:
	var b := TextureProgressBar.new()
	b.texture_under = load(UI + prefix + "_frame.png")
	b.texture_progress = load(UI + prefix + "_fill.png")
	b.position = pos
	b.size = sz
	b.max_value = 100
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


func _slot(font: Font, icon: String, key: String) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(72, 92)
	var frame := TextureRect.new()
	frame.texture = load(UI + "slot.png")
	c.add_child(frame)
	var ic := TextureRect.new()
	ic.texture = load(UI + "icon_%s.png" % icon)
	ic.position = Vector2(4, 4)
	c.add_child(ic)
	var k := _label(font, key, 13, Color("#FFB066"))
	k.position = Vector2(0, 72)
	k.size = Vector2(72, 18)
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.add_child(k)
	return c


static func _nine(tex: Texture2D, margin: int) -> NinePatchRect:
	var n := NinePatchRect.new()
	n.texture = tex
	n.patch_margin_left = margin
	n.patch_margin_top = margin
	n.patch_margin_right = margin
	n.patch_margin_bottom = margin
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return n


static func _label(font: Font, text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color("#0B0F18"))
	l.add_theme_constant_override("outline_size", 6)
	return l
