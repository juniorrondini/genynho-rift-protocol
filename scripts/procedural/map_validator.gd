class_name MapValidator
extends RefCounted
## Validação de jogabilidade de um mapa gerado (Issue #15, Skill `isometric-pathfinding`):
## flood fill na camada walkable (vizinhança 4, como a navegação sem cortar quinas) e regras:
##   - formato válido (MapData.validate);
##   - spawn, arena do chefe e o centro de toda zona alcançáveis a partir do spawn;
##   - todo chão ligado ao spawn (sem ilhas);
##   - raio livre em volta do spawn (sem objeto sólido, chão em volta);
##   - espaço para a horda: células livres suficientes fora da área de visão inicial;
##   - objetos sem sobreposição (dois na mesma célula ou sólidos colados).
## Retorna a lista de falhas (vazia = mapa jogável).

## Células livres mínimas fora de `SPAWN_VIEW_CELLS` do spawn (onde o diretor faz surgir inimigos).
const MIN_SPAWNABLE_CELLS: int = 400
const SPAWN_VIEW_CELLS: float = 12.0
## Distância mínima (células) entre dois objetos sólidos.
const MIN_SOLID_GAP: float = 0.9


static func validate(m: MapData, safe_radius: int = 5) -> PackedStringArray:
	var errs := m.validate()
	if not errs.is_empty():
		return errs
	var seen := reach(m, m.spawn)
	for z in m.zones:
		var c := Vector2i(int(z["center"][0]), int(z["center"][1]))
		if not m.is_walkable(c) or seen[m.idx(c)] == 0:
			errs.append("zona %s (%s) inalcançável" % [z["id"], z["kind"]])
	if seen[m.idx(m.boss)] == 0:
		errs.append("arena do chefe inalcançável")
	var islands := 0
	for k in m.walkable.size():
		if m.walkable[k] == 1 and seen[k] == 0:
			islands += 1
	if islands > 0:
		errs.append("%d células de chão isoladas do spawn" % islands)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if not m.is_walkable(m.spawn + Vector2i(dx, dy)):
				errs.append("spawn sem chão livre em volta")
				break
	var cells := {}
	var solids: Array[Vector2] = []
	for o in m.objects:
		var c := Vector2i(int(o["cell"][0]), int(o["cell"][1]))
		if m.is_walkable(c) and cells.has(c):
			errs.append("objetos sobrepostos na célula %s" % str(c))
		cells[c] = true
		if o["solid"]:
			var p := Vector2(c) + Vector2(float(o["offset"][0]) / 64.0, float(o["offset"][1]) / 32.0) * 0.5
			if Vector2(c).distance_to(Vector2(m.spawn)) < safe_radius:
				errs.append("objeto sólido %s dentro do raio do spawn" % o["name"])
			solids.append(p)
	var spawnable := 0
	for k in m.walkable.size():
		if seen[k] == 1 and Vector2(k % m.width, k / m.width).distance_to(Vector2(m.spawn)) > SPAWN_VIEW_CELLS:
			spawnable += 1
	if spawnable < MIN_SPAWNABLE_CELLS:
		errs.append("pouco espaço para a horda surgir (%d células)" % spawnable)
	if _min_gap(solids) < MIN_SOLID_GAP:
		errs.append("objetos sólidos colados (%.2f células)" % _min_gap(solids))
	return errs


static func reach(m: MapData, from: Vector2i) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(m.width * m.height)
	if not m.is_walkable(from):
		return seen
	var q: Array[Vector2i] = [from]
	seen[m.idx(from)] = 1
	while not q.is_empty():
		var p: Vector2i = q.pop_back()
		for o in MapGenerator.N4:
			var c := p + o
			if m.is_walkable(c) and seen[m.idx(c)] == 0:
				seen[m.idx(c)] = 1
				q.append(c)
	return seen


## Menor distância entre dois pontos (grade espacial de 2 células).
static func _min_gap(pts: Array[Vector2]) -> float:
	var grid := {}
	var best := INF
	for p in pts:
		var key := Vector2i(floori(p.x / 2.0), floori(p.y / 2.0))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				for q: Vector2 in grid.get(key + Vector2i(dx, dy), []):
					best = minf(best, p.distance_to(q))
		if not grid.has(key):
			grid[key] = []
		(grid[key] as Array).append(p)
	return best
