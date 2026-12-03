class_name MapGenerator
extends RefCounted
## Gerador de mapas por seed (Issue #14). Lógica pura (sem nós): seed + parâmetros -> MapData.
##
## 1. BSP divide a área de salas em folhas (zonas).
## 2. Grafo de zonas: adjacências das folhas, árvore geradora mínima + laços (caminhos
##    alternativos); a zona mais central é o spawn, a mais distante (em saltos) a arena do chefe,
##    uma folha de grau 1 vira sala secreta (corredor estreito único).
## 3. Templates curados (`data/maps/templates/*.json`) para spawn, POIs, segredo e chefe; as demais
##    zonas são clareiras orgânicas (elipse + ruído).
## 4. Corredores por passeio aleatório com viés para o alvo.
## 5. Autômato celular suaviza as bordas (templates e corredores ficam fixos).
## 6. Só o que se liga ao spawn continua chão; terreno e decoração por ruído.
## Skills: `tilemap-data-format` (saída), `isometric-pathfinding` (conectividade com a mesma
## vizinhança da navegação), `autotiling-transitions` (terreno por célula -> cantos Wang).

const TEMPLATE_DIR := "res://data/maps/templates/"
const TREES: Array[String] = ["tree_ancient_a", "tree_ancient_b", "tree_ancient_c"]
const TREES_CORRUPT: Array[String] = ["tree_corrupted_a", "tree_corrupted_b"]
const SMALL: Array[String] = ["bush_a", "bush_b", "mushrooms_a", "mushrooms_b", "rock_a", "rock_b"]
const GLOW: Array[String] = ["crystals_a", "crystals_b"]
const N4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const N8: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const TERRAIN_OF := {"moss": MapData.Terrain.MOSS, "dirt": MapData.Terrain.DIRT,
	"stone": MapData.Terrain.STONE, "corrupt": MapData.Terrain.CORRUPT}
const LOCK_PATH: int = 1
const LOCK_TEMPLATE: int = 2

var params: MapGenParams
var rng := RandomNumberGenerator.new()
var templates: Dictionary = {}

var _w: int = 0
var _m: MapData
var _lock := PackedByteArray()
var _owner := PackedInt32Array()
var _noise := FastNoiseLite.new()
var _noise2 := FastNoiseLite.new()
var _leaves: Array[Rect2i] = []
var _edges: Array[Dictionary] = []
var _kind: Array[String] = []
var _template_of: Array[String] = []
var _center: Array[Vector2i] = []
var _spawn_id: int = -1
var _boss_id: int = -1
var _occupied: Dictionary = {}   # célula grossa -> posições (em células, float) dos objetos
var _object_cells: Dictionary = {}   # célula -> true (um objeto por célula)


func _init(p: MapGenParams = null) -> void:
	params = p if p != null else load("res://data/maps/forest_gen.tres") as MapGenParams
	for f in DirAccess.get_files_at(TEMPLATE_DIR):
		if f.ends_with(".json"):
			var t := load_template(TEMPLATE_DIR + f)
			if not t.is_empty():
				templates[t["id"]] = t


## Lê e valida um template (`rows` retangulares, caracteres conhecidos).
static func load_template(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not d is Dictionary or int(d.get("version", 0)) != 1:
		push_error("template inválido: %s" % path)
		return {}
	var rows: Array = d["rows"]
	var legend: Dictionary = d["legend"]
	var objs: Dictionary = d["objects"]
	for row: String in rows:
		if row.length() != int(d["w"]):
			push_error("template %s: linha com largura diferente" % path)
			return {}
		for ch in row:
			if not legend.has(ch) and not objs.has(ch):
				push_error("template %s: caractere desconhecido '%s'" % [path, ch])
				return {}
	if rows.size() != int(d["h"]):
		push_error("template %s: altura diferente" % path)
		return {}
	return d


func generate(map_seed: int) -> MapData:
	rng.seed = hash(map_seed)
	_noise.seed = map_seed
	_noise.frequency = 0.09
	_noise2.seed = map_seed ^ 0x5f3759df
	_noise2.frequency = 0.06
	_w = params.grid_size
	_m = MapData.new(_w, _w)
	_m.map_seed = map_seed
	_m.ground.fill(MapData.Terrain.MOSS)
	_m.walkable.fill(0)
	_lock = PackedByteArray()
	_lock.resize(_w * _w)
	_owner = PackedInt32Array()
	_owner.resize(_w * _w)
	_owner.fill(-1)
	_leaves.clear()
	_edges.clear()
	_occupied.clear()
	_object_cells.clear()
	var inner := _w - 2 * params.pad
	_bsp(Rect2i(params.pad, params.pad, inner, inner), 0)
	_build_graph()
	_assign_zones()
	_carve_zones()
	_carve_corridors()
	_cellular()
	_keep_connected()
	_paint_terrain()
	_decorate()
	_export_graph()
	return _m


# ----------------------------------------------------------------- BSP
func _bsp(r: Rect2i, depth: int) -> void:
	var can_x := r.size.x >= params.min_leaf * 2
	var can_y := r.size.y >= params.min_leaf * 2
	var small_enough := r.size.x <= params.max_leaf and r.size.y <= params.max_leaf
	if (not can_x and not can_y) or (depth >= 2 and small_enough and rng.randf() < 0.4):
		_leaves.append(r)
		return
	var split_x := can_x and (not can_y or r.size.x > r.size.y or (r.size.x == r.size.y and rng.randf() < 0.5))
	if split_x:
		var s := rng.randi_range(params.min_leaf, r.size.x - params.min_leaf)
		_bsp(Rect2i(r.position, Vector2i(s, r.size.y)), depth + 1)
		_bsp(Rect2i(r.position + Vector2i(s, 0), Vector2i(r.size.x - s, r.size.y)), depth + 1)
	else:
		var s := rng.randi_range(params.min_leaf, r.size.y - params.min_leaf)
		_bsp(Rect2i(r.position, Vector2i(r.size.x, s)), depth + 1)
		_bsp(Rect2i(r.position + Vector2i(0, s), Vector2i(r.size.x, r.size.y - s)), depth + 1)


# ----------------------------------------------------------------- grafo
static func _adjacent(a: Rect2i, b: Rect2i) -> bool:
	if a.end.x == b.position.x or b.end.x == a.position.x:
		return mini(a.end.y, b.end.y) - maxi(a.position.y, b.position.y) >= 4
	if a.end.y == b.position.y or b.end.y == a.position.y:
		return mini(a.end.x, b.end.x) - maxi(a.position.x, b.position.x) >= 4
	return false


func _build_graph() -> void:
	var n := _leaves.size()
	_center.clear()
	for l in _leaves:
		_center.append(l.position + l.size / 2)
	var cand: Array = []
	for i in n:
		for j in range(i + 1, n):
			if _adjacent(_leaves[i], _leaves[j]):
				cand.append([float(_center[i].distance_to(_center[j])) * rng.randf_range(0.85, 1.15), i, j])
	cand.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var parent: Array[int] = []
	for i in n:
		parent.append(i)
	var spare: Array = []
	for c in cand:
		var ra := _find(parent, c[1])
		var rb := _find(parent, c[2])
		if ra != rb:
			parent[ra] = rb
			_edges.append({"a": c[1], "b": c[2], "kind": "main"})
		else:
			spare.append(c)
	var loops := 0
	for c in spare:
		if rng.randf() < params.loop_chance:
			_edges.append({"a": c[1], "b": c[2], "kind": "loop"})
			loops += 1
	for c in spare:   # garante caminhos alternativos mínimos (os mais curtos que faltarem)
		if loops >= params.min_loops:
			break
		if not _has_edge(c[1], c[2]):
			_edges.append({"a": c[1], "b": c[2], "kind": "loop"})
			loops += 1


static func _find(parent: Array[int], x: int) -> int:
	while parent[x] != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x


func _has_edge(a: int, b: int) -> bool:
	for e in _edges:
		if (e["a"] == a and e["b"] == b) or (e["a"] == b and e["b"] == a):
			return true
	return false


func _degree(i: int) -> int:
	var d := 0
	for e in _edges:
		if e["a"] == i or e["b"] == i:
			d += 1
	return d


## Saltos a partir de `from` (-1 = inalcançável), ignorando o nó `skip`.
func _hops(from: int, skip: int = -1) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(_leaves.size())
	dist.fill(-1)
	dist[from] = 0
	var q: Array[int] = [from]
	while not q.is_empty():
		var u: int = q.pop_front()
		for e in _edges:
			var v := -1
			if e["a"] == u:
				v = e["b"]
			elif e["b"] == u:
				v = e["a"]
			if v >= 0 and v != skip and dist[v] < 0:
				dist[v] = dist[u] + 1
				q.append(v)
	return dist


func _assign_zones() -> void:
	var n := _leaves.size()
	_kind.clear()
	_template_of.clear()
	for i in n:
		_kind.append("room")
		_template_of.append("")
	# spawn: a folha mais central
	var mid := Vector2(_w, _w) * 0.5
	var best := INF
	for i in n:
		var d := Vector2(_center[i]).distance_to(mid)
		if d < best:
			best = d
			_spawn_id = i
	_kind[_spawn_id] = "spawn"
	_template_of[_spawn_id] = "spawn_clearing"
	# chefe: a mais distante em saltos, preferindo folhas grandes
	var hops := _hops(_spawn_id)
	var boss_t: Dictionary = templates.get("boss_arena", {})
	var need := mini(int(boss_t.get("w", 15)), int(boss_t.get("h", 15))) - 4
	var score := -1
	for i in n:
		if i == _spawn_id:
			continue
		var side := mini(_leaves[i].size.x, _leaves[i].size.y)
		var s := hops[i] * 100 + side + (1000 if side >= need else 0)
		if s > score:
			score = s
			_boss_id = i
	_kind[_boss_id] = "boss"
	_template_of[_boss_id] = "boss_arena"
	# segredo: folha de grau 1 (ou que possa virar) ligada por um único corredor estreito
	var secrets := 0
	var order: Array[int] = []
	for i in n:
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return _degree(a) < _degree(b) or (_degree(a) == _degree(b) and a < b))
	for i in order:
		if secrets >= params.secret_count:
			break
		if _kind[i] != "room" or not _fits("secret_cache", i):
			continue
		var mine: Array[Dictionary] = []
		for e in _edges:
			if e["a"] == i or e["b"] == i:
				mine.append(e)
		if mine.is_empty():
			continue
		mine.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
			return _center[x["a"]].distance_squared_to(_center[x["b"]]) < _center[y["a"]].distance_squared_to(_center[y["b"]]))
		var keep: Dictionary = mine[0]
		var removed: Array[Dictionary] = []
		for e in mine.slice(1):
			_edges.erase(e)
			removed.append(e)
		var reach := _hops(_spawn_id, i)
		var ok := true
		for k in n:
			if k != i and reach[k] < 0:
				ok = false
		if not ok:
			_edges.append_array(removed)
			continue
		keep["kind"] = "secret"
		_kind[i] = "secret"
		_template_of[i] = "secret_cache"
		secrets += 1
	# POIs: templates curados nas demais folhas onde couberem
	var pool: Array[int] = []
	for i in n:
		if _kind[i] == "room":
			pool.append(i)
	_shuffle(pool)
	var used := 0
	for t in params.poi_templates:
		for i in pool:
			if _kind[i] == "room" and _fits(t, i):
				_kind[i] = "poi"
				_template_of[i] = t
				used += 1
				break


func _fits(template_id: String, i: int) -> bool:
	var t: Dictionary = templates.get(template_id, {})
	return not t.is_empty() and int(t["w"]) <= _leaves[i].size.x and int(t["h"]) <= _leaves[i].size.y


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = a[i]
		a[i] = a[j]
		a[j] = tmp


# ----------------------------------------------------------------- escavação
func _carve_zones() -> void:
	for i in _leaves.size():
		if _template_of[i] != "":
			_stamp(_template_of[i], i)
		else:
			_blob(i)


func _stamp(template_id: String, zone: int) -> void:
	var t: Dictionary = templates[template_id]
	var w := int(t["w"])
	var h := int(t["h"])
	var origin := _center[zone] - Vector2i(w / 2, h / 2)
	var legend: Dictionary = t["legend"]
	var objs: Dictionary = t["objects"]
	var rows: Array = t["rows"]
	for y in h:
		var row: String = rows[y]
		for x in w:
			var ch := row[x]
			var c := origin + Vector2i(x, y)
			if not _inside(c, 2):
				continue
			var ter := ""
			if objs.has(ch):
				var spec: Array = objs[ch]
				ter = spec[1]
				_add_object(spec[0], c, Vector2.ZERO)
			else:
				ter = legend[ch]
				if ter == "keep":
					continue
			var k := c.y * _w + c.x
			_m.walkable[k] = 1
			_m.ground[k] = TERRAIN_OF[ter]
			_lock[k] = LOCK_TEMPLATE
			_owner[k] = zone


func _blob(zone: int) -> void:
	var l := _leaves[zone]
	var c := Vector2(_center[zone])
	var rx := (l.size.x * 0.5 - 1.5) * rng.randf_range(0.7, 0.95)
	var ry := (l.size.y * 0.5 - 1.5) * rng.randf_range(0.7, 0.95)
	for y in range(l.position.y, l.end.y):
		for x in range(l.position.x, l.end.x):
			var d := pow((x - c.x) / rx, 2.0) + pow((y - c.y) / ry, 2.0)
			if d < 1.0 + _noise.get_noise_2d(x, y) * 0.45:
				var k := y * _w + x
				_m.walkable[k] = 1
				_owner[k] = zone
	for o: Vector2i in N8 + [Vector2i.ZERO]:   # o centro nunca some no autômato
		var k := (_center[zone].y + o.y) * _w + _center[zone].x + o.x
		_m.walkable[k] = 1
		_owner[k] = zone
		_lock[k] = maxi(_lock[k], LOCK_PATH)


func _inside(c: Vector2i, margin: int) -> bool:
	return c.x >= margin and c.y >= margin and c.x < _w - margin and c.y < _w - margin


func _carve_corridors() -> void:
	for e in _edges:
		var width := 1 if e["kind"] == "secret" else 2
		_walk(_center[e["a"]], _center[e["b"]], e["b"], width)


## Passeio aleatório com viés de `from` até entrar na zona `zone_b` (ou chegar em `to`).
func _walk(from: Vector2i, to: Vector2i, zone_b: int, width: int) -> void:
	var p := from
	var limit := (absi(to.x - from.x) + absi(to.y - from.y)) * 4 + 60
	var lo := params.pad - 2
	var hi := _w - params.pad + 1
	for steps in limit:
		if p == to:
			return
		var k := p.y * _w + p.x
		if steps > 2 and _owner[k] == zone_b and _m.walkable[k] == 1:
			return
		var d := to - p
		var step: Vector2i
		if rng.randf() < params.corridor_bias:
			var ax := absi(d.x)
			var ay := absi(d.y)
			if ax > 0 and (ay == 0 or rng.randf() < float(ax) / float(ax + ay)):
				step = Vector2i(signi(d.x), 0)
			else:
				step = Vector2i(0, signi(d.y))
		else:
			step = N4[rng.randi() % 4]
		p = Vector2i(clampi(p.x + step.x, lo, hi), clampi(p.y + step.y, lo, hi))
		_carve(p, width)
	# não chegou no limite de passos: completa em L (garante a ligação)
	while p.x != to.x:
		p.x += signi(to.x - p.x)
		_carve(p, width)
	while p.y != to.y:
		p.y += signi(to.y - p.y)
		_carve(p, width)


func _carve(p: Vector2i, width: int) -> void:
	for dy in width:
		for dx in width:
			var c := p + Vector2i(dx, dy)
			if not _inside(c, 2):
				continue
			var k := c.y * _w + c.x
			_m.walkable[k] = 1
			if _lock[k] != LOCK_TEMPLATE:
				_lock[k] = LOCK_PATH
				_m.ground[k] = MapData.Terrain.DIRT


# ----------------------------------------------------------------- bordas (autômato celular)
func _cellular() -> void:
	var walk := _m.walkable
	# aspereza inicial na borda das clareiras; o autômato arredonda depois
	for y in range(2, _w - 2):
		for x in range(2, _w - 2):
			var k := y * _w + x
			if walk[k] == 0 and _lock[k] == 0 and _floor_n8(walk, x, y) > 0 and rng.randf() < 0.4:
				walk[k] = 1
	for it in params.ca_iterations:
		var next := walk.duplicate()
		for y in range(2, _w - 2):
			for x in range(2, _w - 2):
				var k := y * _w + x
				if _lock[k] != 0:
					continue
				var n := _floor_n8(walk, x, y)
				if walk[k] == 1 and n <= 2:
					next[k] = 0
				elif walk[k] == 0 and n >= 5:
					next[k] = 1
		walk = next
	_m.walkable = walk


func _floor_n8(walk: PackedByteArray, x: int, y: int) -> int:
	var n := 0
	for o in N8:
		n += walk[(y + o.y) * _w + x + o.x]
	return n


## Só o que se liga ao spawn (vizinhança 4, como a navegação sem cortar quinas) continua chão.
func _keep_connected() -> void:
	var seen := PackedByteArray()
	seen.resize(_w * _w)
	var s := _center[_spawn_id]
	var q: Array[Vector2i] = [s]
	seen[s.y * _w + s.x] = 1
	while not q.is_empty():
		var p: Vector2i = q.pop_back()
		for o in N4:
			var c := p + o
			var k := c.y * _w + c.x
			if _m.walkable[k] == 1 and seen[k] == 0:
				seen[k] = 1
				q.append(c)
	for k in _w * _w:
		if _m.walkable[k] == 1 and seen[k] == 0:
			_m.walkable[k] = 0
			_m.ground[k] = MapData.Terrain.MOSS
	var kept: Array[Dictionary] = []
	for o in _m.objects:
		if _m.walkable[int(o["cell"][1]) * _w + int(o["cell"][0])] == 1:
			kept.append(o)
		else:
			_object_cells.erase(Vector2i(int(o["cell"][0]), int(o["cell"][1])))
	_m.objects = kept


# ----------------------------------------------------------------- terreno e decoração
func _paint_terrain() -> void:
	var boss := _center[_boss_id]
	var spawn := _center[_spawn_id]
	for y in _w:
		for x in _w:
			var k := y * _w + x
			if _m.walkable[k] == 0:
				_m.ground[k] = MapData.Terrain.MOSS
				continue
			if _lock[k] != 0:
				continue
			var n := _noise.get_noise_2d(x, y)
			var n2 := _noise2.get_noise_2d(x, y)
			var c := Vector2(x, y)
			var near_boss := c.distance_to(Vector2(boss)) < 13.0
			if (near_boss and n2 > -0.05) or (n2 > 0.42 and c.distance_to(Vector2(spawn)) > 14.0):
				_m.ground[k] = MapData.Terrain.CORRUPT
			elif n < -0.22:
				_m.ground[k] = MapData.Terrain.DIRT
			else:
				_m.ground[k] = MapData.Terrain.MOSS


func _decorate() -> void:
	# distância (células, vizinhança 8) de cada parede até o chão mais próximo, até tree_band
	var dist := PackedInt32Array()
	dist.resize(_w * _w)
	dist.fill(-1)
	var q: Array[Vector2i] = []
	for y in _w:
		for x in _w:
			if _m.walkable[y * _w + x] == 1:
				dist[y * _w + x] = 0
				q.append(Vector2i(x, y))
	var head := 0
	while head < q.size():
		var p := q[head]
		head += 1
		var dp := dist[p.y * _w + p.x]
		if dp >= params.tree_band:
			continue
		for o in N8:
			var c := p + o
			if c.x < 0 or c.y < 0 or c.x >= _w or c.y >= _w:
				continue
			var k := c.y * _w + c.x
			if dist[k] < 0:
				dist[k] = dp + 1
				q.append(c)
	for o in _m.objects:
		_occupy(Vector2(int(o["cell"][0]), int(o["cell"][1])))
	# floresta: denso na borda do chão, mais aberto no fundo
	var walls: Array[Vector2i] = []
	for y in _w:
		for x in _w:
			var d := dist[y * _w + x]
			if d >= 1:
				walls.append(Vector2i(x, y))
	_shuffle(walls)
	for c in walls:
		var d := dist[c.y * _w + c.x]
		var jitter := Vector2(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
		var pos := Vector2(c) + jitter
		var spacing := params.tree_spacing * (0.85 if d <= 2 else 1.0)
		if not _free(pos, spacing):
			continue
		var name := TREES[rng.randi() % TREES.size()]
		if _near_terrain(c, MapData.Terrain.CORRUPT, 3):
			name = TREES_CORRUPT[rng.randi() % TREES_CORRUPT.size()]
		elif d == 1 and rng.randf() < 0.18:
			name = SMALL[rng.randi() % 2]   # arbustos amaciam a borda
		_add_object(name, c, jitter * Vector2(64, 32), d <= 2)
		_occupy(pos)
	# chão: objetos pequenos por ruído, longe dos corredores e do spawn
	var spawn := Vector2(_center[_spawn_id])
	for y in range(2, _w - 2):
		for x in range(2, _w - 2):
			var k := y * _w + x
			if _m.walkable[k] == 0 or _lock[k] != 0 or _floor_n8(_m.walkable, x, y) < 8:
				continue
			if Vector2(x, y).distance_to(spawn) < params.spawn_safe_radius:
				continue
			var chance := params.small_prop_density * (1.0 + _noise.get_noise_2d(x * 2.0, y * 2.0) * 1.5)
			if rng.randf() >= chance:
				continue
			var pos := Vector2(x, y)
			if not _free(pos, 2.2):
				continue
			var list := GLOW if rng.randf() < 0.22 else SMALL
			_add_object(list[rng.randi() % list.size()], Vector2i(x, y), Vector2(rng.randf_range(-16, 16), rng.randf_range(-8, 8)))
			_occupy(pos)


func _near_terrain(c: Vector2i, ter: int, r: int) -> bool:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var p := c + Vector2i(dx, dy)
			if _m.in_bounds(p) and _m.walkable[p.y * _w + p.x] == 1 and _m.ground[p.y * _w + p.x] == ter:
				return true
	return false


func _occupy(pos: Vector2) -> void:
	var key := Vector2i(floori(pos.x / 3.0), floori(pos.y / 3.0))
	if not _occupied.has(key):
		_occupied[key] = []
	(_occupied[key] as Array).append(pos)


func _free(pos: Vector2, spacing: float) -> bool:
	var key := Vector2i(floori(pos.x / 3.0), floori(pos.y / 3.0))
	var r := ceili(spacing / 3.0)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			for q: Vector2 in _occupied.get(key + Vector2i(dx, dy), []):
				if q.distance_to(pos) < spacing:
					return false
	return true


func _add_object(name: String, cell: Vector2i, offset: Vector2, solid: bool = true) -> void:
	if _object_cells.has(cell):
		return   # templates vizinhos podem se sobrepor: um objeto por célula
	_object_cells[cell] = true
	var blocks := solid and not (name.begins_with("bush") or name.begins_with("mushrooms"))
	_m.objects.append({"name": name, "cell": [cell.x, cell.y], "offset": [snappedf(offset.x, 0.1), snappedf(offset.y, 0.1)], "solid": blocks})


func _export_graph() -> void:
	_m.zones.clear()
	for i in _leaves.size():
		var l := _leaves[i]
		_m.zones.append({"id": i, "kind": _kind[i], "template": _template_of[i],
			"rect": [l.position.x, l.position.y, l.size.x, l.size.y], "center": [_center[i].x, _center[i].y]})
	_m.edges = _edges.duplicate(true)
	_m.spawn = _center[_spawn_id]
	_m.boss = _center[_boss_id]
