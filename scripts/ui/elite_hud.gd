class_name EliteHud
extends CanvasLayer
## Placas dos elites (Issue #27): nome com os afixos ("Besouro Blindado Veloz"), ícones dos afixos
## e barra de vida, acima de cada elite vivo. Em CanvasLayer (acima do LightField), posicionadas
## pela transformação da câmera a cada quadro; somem com a morte do elite.

const UI := "res://assets/ui/"
const BAR_SIZE := Vector2(150, 12)

## enemy -> Control (placa)
var plates: Dictionary = {}
var _font: Font


static func attach(parent: Node) -> EliteHud:
	var h := EliteHud.new()
	h.name = "EliteHud"
	parent.add_child(h)
	return h


func _ready() -> void:
	layer = 9
	_font = UiFonts.manrope(800)
	EventBus.elite_spawned.connect(track)


func track(e: Node2D) -> void:
	var enemy := e as Enemy
	if enemy == null or plates.has(enemy):
		return
	var def := enemy.definition
	var accent := def.affixes[0].color if not def.affixes.is_empty() else Color("#FF2BD6")
	var plate := Control.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plate)
	var title := Hud._label(_font, EliteAffixes.title_of(def), 15, accent.lightened(0.25))
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(-140, -40)
	title.size = Vector2(280, 20)
	plate.add_child(title)
	var icons := HBoxContainer.new()
	icons.name = "Icons"
	icons.add_theme_constant_override(&"separation", 2)
	plate.add_child(icons)
	for a in def.affixes:
		var ic := TextureRect.new()
		ic.texture = a.icon
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.custom_minimum_size = Vector2(24, 24)
		ic.tooltip_text = a.description
		icons.add_child(ic)
	icons.position = Vector2(-BAR_SIZE.x * 0.5 - 28.0 * def.affixes.size(), -16)
	var frame := Hud._nine(load(UI + "bar_boss_frame.png"), 6)
	frame.position = Vector2(-BAR_SIZE.x * 0.5, -12)
	frame.size = BAR_SIZE
	plate.add_child(frame)
	var fill := TextureProgressBar.new()
	fill.name = "Bar"
	fill.step = 0.0   # vida fracionária (multiplicadores de elite): sem arredondar a barra
	fill.texture_progress = load(UI + "bar_boss_fill.png")
	fill.nine_patch_stretch = true
	fill.stretch_margin_left = 4
	fill.stretch_margin_right = 4
	fill.position = Vector2(-BAR_SIZE.x * 0.5 + 3, -9)
	fill.size = BAR_SIZE - Vector2(6, 6)
	fill.max_value = enemy.health.max_health
	fill.value = enemy.health.health
	fill.tint_progress = accent.lerp(Color.WHITE, 0.15)
	plate.add_child(fill)
	plates[enemy] = plate
	enemy.health.changed.connect(func(cur: float, mx: float) -> void:
		fill.max_value = mx
		fill.value = cur)
	enemy.killed.connect(func(_e: Enemy) -> void: untrack(enemy))
	enemy.tree_exiting.connect(untrack.bind(enemy))


func untrack(enemy: Enemy) -> void:
	if plates.has(enemy):
		(plates[enemy] as Control).queue_free()
		plates.erase(enemy)


func _process(_delta: float) -> void:
	var xf := get_viewport().get_canvas_transform()
	for enemy: Enemy in plates:
		if not is_instance_valid(enemy):
			continue
		var head := enemy.global_position + Vector2(0, -enemy.definition.hurt_height * 2.0 - 46.0 * enemy.definition.visual_scale)
		(plates[enemy] as Control).position = (xf * head).round()
