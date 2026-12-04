class_name Minimap
extends Control
## Minimapa (Issue #38) por render de dados: o chão caminhável do MapData vira uma textura uma vez
## (na mesma projeção 2:1 do mundo, então "cima" no minimapa é "cima" na tela); por cima, a cada
## quadro, marcadores: Genynho, eventos (cor do evento, cinza quando gastos), baús, elites e a arena
## do chefe. Áreas ainda não visitadas ficam escuras (névoa por células grossas).

const SIZE := Vector2(300, 220)
const PAD: float = 10.0
const FOG_CELL: int = 3            ## células do mapa por célula de névoa
const REVEAL_RADIUS: int = 9       ## células reveladas em volta do Genynho
const C_FLOOR := Color("#3E5A6E")
const C_FLOOR_SEEN := Color("#6E9AB4")
const C_PLAYER := Color("#46E6FF")
const C_CHEST := Color("#FFD27A")
const C_ELITE := Color("#FF5CD6")
const C_BOSS := Color("#FF6B7A")

var map: MapData
var cell_to_world: Callable
var player: Node2D
var events: RunEvents
var boss_center: Vector2 = Vector2.INF

## Mundo -> minimapa: escala e deslocamento.
var _scale: float = 1.0
var _origin: Vector2 = Vector2.ZERO
var _tex: ImageTexture
var _img: Image
var _seen: Dictionary = {}   # célula de névoa -> true
var _cells_px: Dictionary = {}   # célula de névoa -> [pixels]
var _fog_left: float = 0.0
var _frame: NinePatchRect


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _ready() -> void:
	_frame = Hud._nine(load("res://assets/ui/panel.png"), 18)
	_frame.size = SIZE
	_frame.show_behind_parent = true
	add_child(_frame)


## Liga o minimapa a um mapa. `to_world`: célula -> posição no mundo.
func setup(m: MapData, to_world: Callable, p: Node2D, ev: RunEvents = null, boss_at: Vector2 = Vector2.INF) -> void:
	map = m
	cell_to_world = to_world
	player = p
	events = ev
	boss_center = boss_at
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for y in map.height:
		for x in map.width:
			if map.is_walkable(Vector2i(x, y)):
				var w: Vector2 = to_world.call(Vector2i(x, y))
				lo = lo.min(w)
				hi = hi.max(w)
	var span := (hi - lo).max(Vector2.ONE)
	_scale = minf((SIZE.x - PAD * 2.0) / span.x, (SIZE.y - PAD * 2.0) / span.y)
	_origin = (SIZE - span * _scale) * 0.5 - lo * _scale
	_render()


func to_map(world_pos: Vector2) -> Vector2:
	return world_pos * _scale + _origin


## Fração do mapa já vista (0..1) — telemetria e testes.
func explored() -> float:
	return float(_seen.size()) / maxf(1.0, _cells_px.size())


func _render() -> void:
	_img = Image.create(int(SIZE.x), int(SIZE.y), false, Image.FORMAT_RGBA8)
	_img.fill(Color(0, 0, 0, 0))
	var half := Vector2(64, 32) * _scale   # meio losango de uma célula (128×64)
	for y in map.height:
		for x in map.width:
			var c := Vector2i(x, y)
			if not map.is_walkable(c):
				continue
			var p := to_map(cell_to_world.call(c))
			var key := Vector2i(x / FOG_CELL, y / FOG_CELL)
			var px: PackedVector2Array = _cells_px.get(key, PackedVector2Array())
			# losango da célula (cobre os vãos entre os centros)
			for dy in range(-ceili(half.y), ceili(half.y) + 1):
				var wx := half.x * (1.0 - absf(dy) / maxf(half.y, 0.01))
				for dx in range(-ceili(wx), ceili(wx) + 1):
					var q := Vector2i(roundi(p.x) + dx, roundi(p.y) + dy)
					if q.x >= 0 and q.y >= 0 and q.x < _img.get_width() and q.y < _img.get_height():
						_img.set_pixelv(q, C_FLOOR)
						px.append(Vector2(q))
			if not px.is_empty():
				_cells_px[key] = px   # PackedArray é valor: grava a cópia de volta
	_tex = ImageTexture.create_from_image(_img)
	_reveal()


func _reveal() -> void:
	if player == null or not is_instance_valid(player) or map == null:
		return
	var changed := false
	# célula do jogador: a mais próxima no minimapa (sem depender do TileMapLayer)
	var pm := to_map(player.global_position)
	var best := Vector2i(-1, -1)
	var best_d := INF
	for key: Vector2i in _cells_px:
		var px: PackedVector2Array = _cells_px[key]
		var d := px[px.size() / 2].distance_squared_to(pm)
		if d < best_d:
			best_d = d
			best = key
	var r := ceili(float(REVEAL_RADIUS) / FOG_CELL)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var k := best + Vector2i(dx, dy)
			if _cells_px.has(k) and not _seen.has(k):
				_seen[k] = true
				for q in (_cells_px[k] as PackedVector2Array):
					_img.set_pixelv(Vector2i(q), C_FLOOR_SEEN)
				changed = true
	if changed:
		_tex.update(_img)


func _process(delta: float) -> void:
	if map == null:
		return
	_fog_left -= delta
	if _fog_left <= 0.0:
		_fog_left = 0.3
		_reveal()
	queue_redraw()


func _draw() -> void:
	if _tex == null:
		return
	draw_texture(_tex, Vector2.ZERO)
	if boss_center.is_finite():
		var b := to_map(boss_center)
		draw_arc(b, 9.0, 0.0, TAU, 20, C_BOSS, 2.5, true)
		draw_circle(b, 3.5, C_BOSS)
	if events != null and is_instance_valid(events):
		for c in events.chests:
			if is_instance_valid(c):
				var q := to_map(c.global_position)
				var col := C_CHEST if not c.opened else Color(C_CHEST, 0.3)
				draw_rect(Rect2(q - Vector2(3.5, 3.0), Vector2(7, 6)), col)
		for e in events.events:
			if is_instance_valid(e):
				var q := to_map(e.global_position)
				var col := e.def.color if not e.used else Color(0.55, 0.6, 0.7, 0.6)
				draw_colored_polygon(PackedVector2Array([q + Vector2(0, -6), q + Vector2(6, 0), q + Vector2(0, 6), q + Vector2(-6, 0)]), col)
	for n in get_tree().get_nodes_in_group(&"enemies"):
		var en := n as Enemy
		if en != null and en.definition != null and en.definition.elite and not en.dead:
			draw_circle(to_map(en.global_position), 3.0, C_ELITE)
	if player != null and is_instance_valid(player):
		var p := to_map(player.global_position)
		draw_circle(p, 6.0, Color(C_PLAYER, 0.3))
		draw_circle(p, 3.5, C_PLAYER)


## Marcadores visíveis agora (testes): {"events", "chests", "elites", "boss"}.
func marker_counts() -> Dictionary:
	var elites := 0
	for n in get_tree().get_nodes_in_group(&"enemies"):
		var en := n as Enemy
		if en != null and en.definition != null and en.definition.elite and not en.dead:
			elites += 1
	return {"events": events.events.size() if events != null else 0,
		"chests": events.chests.size() if events != null else 0, "elites": elites,
		"boss": 1 if boss_center.is_finite() else 0}
