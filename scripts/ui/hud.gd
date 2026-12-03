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
var _elapsed: float = 0.0
var kills: int = 0


func _ready() -> void:
	layer = 10
	var font := load("res://assets/ui/fonts/Manrope-Variable.woff2") as Font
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
	var hp_text := _label(font, "100 / 100", 16, Color("#FFE3E8"))
	hp_text.position = Vector2(186, 61)
	root.add_child(hp_text)

	# --- barra de XP (topo central)
	_xp = _bar("bar_xp", Vector2(0, 0), Vector2(520, 12))
	_xp.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_xp.position = Vector2(-260, 18)
	_xp.value = 38
	root.add_child(_xp)

	# --- tempo e abates (canto superior direito)
	_time_label = _label(font, "00:00", 30, Color("#F4F6FA"))
	_time_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_time_label.position = Vector2(-150, 22)
	root.add_child(_time_label)
	_kills_label = _label(font, "0 abates", 18, Color("#A8F7FF"))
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


func _process(delta: float) -> void:
	_elapsed += delta
	_time_label.text = "%02d:%02d" % [int(_elapsed) / 60, int(_elapsed) % 60]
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
