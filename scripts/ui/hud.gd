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


func _set_hp(current: float, maximum: float) -> void:
	_hp.max_value = maximum
	_hp.value = current
	_hp_text.text = "%d / %d" % [ceili(current), int(maximum)]


func _process(delta: float) -> void:
	_elapsed += delta
	var t := _elapsed
	if GameState.run != null and GameState.run_clock:   # mesmos valores do resumo da run (#39)
		t = GameState.run.time
		kills = GameState.run.kills
	_time_label.text = "%02d:%02d" % [int(t) / 60, int(t) % 60]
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
