class_name RunEvents
extends CanvasLayer
## Eventos da run (Issue #30): põe no mapa o plano do EventPlanner (eventos e baús), escolhe o
## evento ao alcance do Genynho, mostra o aviso (tecla de interação) e o placar da Fenda instável.
## CanvasLayer acima do LightField; os eventos em si ficam no nó World (Y-sort).

const UI := "res://assets/ui/"
const DEFAULT_TABLE := "res://data/events/forest_events.tres"

var table: EventTable
var world: Node2D
var events: Array[RunEvent] = []
var chests: Array[Chest] = []
var plan: Array[Dictionary] = []
var near: RunEvent = null

var _prompt: Control
var _prompt_title: Label
var _prompt_key: Label
var _prompt_text: Label
var _toast: Label
var _banner: Control
var _banner_title: Label
var _banner_text: Label
var _font: Font
var _font_body: Font


## Planeja e instancia. `cell_to_world` converte célula -> posição no mundo.
static func attach(parent: Node, world_node: Node2D, map: MapData, run_seed: int, cell_to_world: Callable,
		t: EventTable = null) -> RunEvents:
	var r := RunEvents.new()
	r.name = "RunEvents"
	r.world = world_node
	r.table = t if t != null else load(DEFAULT_TABLE) as EventTable
	parent.add_child(r)
	r.populate(map, run_seed, cell_to_world)
	return r


func populate(map: MapData, run_seed: int, cell_to_world: Callable) -> void:
	plan = EventPlanner.new(map, table, run_seed).plan()
	var n := 0
	for item in plan:
		n += 1
		var at: Vector2 = cell_to_world.call(item["cell"])
		if item["type"] == "event":
			spawn_event(table.find(item["id"]), at, hash([run_seed, "event", n]))
		else:
			var c := Chest.make(item["rarity"] as Chest.Rarity, hash([run_seed, "chest_room", n]))
			c.position = at
			world.add_child(c)
			chests.append(c)


func spawn_event(d: EventDef, at: Vector2, seed_value: int) -> RunEvent:
	var e := RunEvent.make(d, seed_value)
	e.position = at
	world.add_child(e)
	events.append(e)
	e.finished.connect(_on_finished)
	return e


func _ready() -> void:
	layer = 10
	_font = UiFonts.manrope(800)
	_font_body = UiFonts.manrope(600)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# aviso de interação (segue o evento)
	_prompt = Control.new()
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.visible = false
	root.add_child(_prompt)
	var bg := Hud._nine(load(UI + "panel.png"), 16)
	bg.position = Vector2(-160, -30)
	bg.size = Vector2(320, 62)
	_prompt.add_child(bg)
	var key := TextureRect.new()
	key.texture = load(UI + "prompt_key.png")
	key.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	key.position = Vector2(-148, -22)
	key.size = Vector2(46, 46)
	_prompt.add_child(key)
	var key_l := Hud._label(_font, InputSetup.prompt_label("interact"), 20, Color("#1A2233"))
	_prompt_key = key_l
	key_l.add_theme_constant_override("outline_size", 0)
	key_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_l.position = Vector2(-148, -19)
	key_l.size = Vector2(46, 30)
	_prompt.add_child(key_l)
	_prompt_title = Hud._label(_font_body, "", 13, Color("#46E6FF"))
	_prompt_title.position = Vector2(-92, -24)
	_prompt.add_child(_prompt_title)
	_prompt_text = Hud._label(_font, "", 18, Color("#F4F6FA"))
	_prompt_text.position = Vector2(-92, -6)
	_prompt.add_child(_prompt_text)
	# recado curto (recusa / resultado)
	_toast = Hud._label(_font, "", 20, Color("#FFB066"))
	_toast.set_anchors_preset(Control.PRESET_CENTER)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.position = Vector2(-300, 110)
	_toast.size = Vector2(600, 28)
	_toast.modulate.a = 0.0
	root.add_child(_toast)
	# placar do desafio da fenda (topo, abaixo da barra do chefe)
	_banner = Control.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	root.add_child(_banner)
	var bbg := Hud._nine(load(UI + "panel.png"), 16)
	bbg.position = Vector2(-170, 44)
	bbg.size = Vector2(340, 64)
	_banner.add_child(bbg)
	_banner_title = Hud._label(_font_body, "", 13, Color("#E15BFF"))
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.position = Vector2(-170, 52)
	_banner_title.size = Vector2(340, 18)
	_banner.add_child(_banner_title)
	_banner_text = Hud._label(_font, "", 22, Color("#F4F6FA"))
	_banner_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_text.position = Vector2(-170, 70)
	_banner_text.size = Vector2(340, 30)
	_banner.add_child(_banner_text)


func _player() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


## Evento ao alcance mais próximo do jogador (ou null).
func nearest(p: Vector2) -> RunEvent:
	var best: RunEvent = null
	var best_d := INF
	for e in events:
		if not is_instance_valid(e) or not e.in_reach(p):
			continue
		var d := e.ground_distance(p)
		if d < best_d:
			best_d = d
			best = e
	return best


func _process(_delta: float) -> void:
	var p := _player()
	near = nearest(p.global_position) if p != null else null
	_prompt.visible = near != null
	_prompt_key.text = InputSetup.prompt_label("interact")
	if near != null:
		var lines := near.prompt()
		_prompt_title.text = lines[0]
		_prompt_text.text = lines[1]
		var xf := get_viewport().get_canvas_transform()
		var head := near.global_position + Vector2(0, -190)
		_prompt.position = (xf * head).round().max(Vector2(170, 120))
	var active: UnstableRift = null
	for e in events:
		if is_instance_valid(e) and e is UnstableRift and (e as UnstableRift).state == UnstableRift.State.ACTIVE:
			active = e
	_banner.visible = active != null
	if active != null:
		_banner_title.text = "%s  —  derrote as criaturas da fenda" % active.def.display_name.to_upper()
		_banner_text.text = active.status()
		_banner_text.modulate = Color("#FF6B7A") if active.outside > 0.0 else Color.WHITE


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact") and near != null:
		use(near)
		get_viewport().set_input_as_handled()


## Interage com `e` (o jogador pede; também usado pela captura automática e testes).
func use(e: RunEvent) -> bool:
	var p := _player()
	if e == null or p == null:
		return false
	var why := e.refusal(p)
	if why != "":
		toast(why, Color("#FF6B7A"))
		return false
	return e.interact(p)


func toast(text: String, color: Color = Color("#FFB066")) -> void:
	_toast.text = text
	_toast.modulate = Color(color, 1.0)
	var tw := _toast.create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(_toast, ^"modulate:a", 0.0, 0.5)


func _on_finished(e: RunEvent) -> void:
	if GameState.run != null:
		GameState.run.events += 1
	if e is UnstableRift:
		var r := e as UnstableRift
		toast("Fenda estabilizada! Recompensa liberada" if r.state == UnstableRift.State.WON else "A fenda colapsou",
			Color("#7FF3FF") if r.state == UnstableRift.State.WON else Color("#FF6B7A"))
	elif e is AncientTerminal:
		toast("Bênção recebida: %s" % AncientTerminal.BLESSINGS[(e as AncientTerminal).chosen]["name"], Color("#FFB066"))
