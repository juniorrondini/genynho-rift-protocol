class_name FlowField
extends RefCounted
## Campo de fluxo compartilhado pela horda (Issue #18, Skill `isometric-pathfinding`).
## Distâncias da célula-alvo para todas as células livres (Dijkstra com custos 10/14 em fila de
## baldes); cada inimigo só consulta a vizinha mais próxima do alvo. Diagonais nunca cortam
## quinas bloqueadas. Recalcula só quando o alvo muda de célula (custo independe do nº de inimigos).

const UNREACHABLE: int = 1 << 30
const STRAIGHT: int = 10
const DIAGONAL: int = 14
const DIRS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

var grid: NavGrid
var goal: Vector2i = Vector2i(-1, -1)
var dist: PackedInt32Array = []
## Ponto de mira por célula (string-pulling a partir do centro), preenchido na primeira consulta
## e invalidado a cada `compute`: com a horda inteira na mesma região, a busca é feita uma vez
## por célula em vez de uma vez por inimigo por tick.
var _aim: PackedVector2Array = []
var _aim_ok: PackedByteArray = []


func _init(nav: NavGrid) -> void:
	grid = nav
	dist.resize(grid.size.x * grid.size.y)
	dist.fill(UNREACHABLE)
	_aim.resize(dist.size())
	_aim_ok.resize(dist.size())
	_aim_ok.fill(0)


## Passo permitido de `c` em `d`: destino livre e, na diagonal, as duas ortogonais livres.
func can_step(c: Vector2i, d: Vector2i) -> bool:
	if not grid.is_walkable(c + d):
		return false
	if d.x != 0 and d.y != 0:
		return grid.is_walkable(c + Vector2i(d.x, 0)) and grid.is_walkable(c + Vector2i(0, d.y))
	return true


func compute(target: Vector2i) -> void:
	goal = target
	dist.fill(UNREACHABLE)
	_aim_ok.fill(0)
	if not grid.is_walkable(target):
		return
	var buckets: Dictionary = {0: PackedInt32Array([grid.index_of(target)])}
	dist[grid.index_of(target)] = 0
	var current := 0
	var pending := 1
	var w := grid.size.x
	while pending > 0:
		var bucket: Variant = buckets.get(current)
		if bucket == null:
			current += 1
			continue
		buckets.erase(current)
		for idx: int in bucket:
			pending -= 1
			if dist[idx] != current:
				continue  # entrada obsoleta (achou-se caminho melhor depois)
			var c := Vector2i(idx % w, idx / w)
			for d in DIRS:
				if not can_step(c, d):
					continue
				var n := c + d
				var nd := current + (DIAGONAL if d.x != 0 and d.y != 0 else STRAIGHT)
				var ni := n.y * w + n.x
				if nd < dist[ni]:
					dist[ni] = nd
					# cópia tipada + regravação: o cast `as PackedInt32Array` geraria uma cópia
					# descartada e o item sumiria (o laço nunca terminaria)
					var b: PackedInt32Array = buckets.get(nd, PackedInt32Array())
					b.append(ni)
					buckets[nd] = b
					pending += 1
		current += 1


func distance(c: Vector2i) -> int:
	return dist[grid.index_of(c)] if grid.in_bounds(c) else UNREACHABLE


## Vizinha alcançável de menor distância ao alvo (a própria célula se nenhuma for melhor).
func next_cell(c: Vector2i) -> Vector2i:
	var best := c
	var best_d := distance(c) if grid.is_walkable(c) else UNREACHABLE
	for d in DIRS:
		var n := c + d
		var nd := distance(n)
		if nd >= best_d:
			continue
		# fora de uma célula livre (empurrado para um obstáculo), qualquer saída livre serve
		if grid.is_walkable(c) and not can_step(c, d):
			continue
		best = n
		best_d = nd
	return best


## Direção de tela (normalizada) para seguir o campo a partir de `pos` até `goal_pos`.
## Suaviza o caminho (string-pulling): mira duas células à frente quando a reta até lá é livre.
func direction(pos: Vector2, goal_pos: Vector2) -> Vector2:
	var c := grid.cell_of(pos)
	if not grid.in_bounds(c):
		return (goal_pos - pos).normalized()
	var idx := grid.index_of(c)
	if _aim_ok[idx] == 0:
		_aim[idx] = _aim_from(c)
		_aim_ok[idx] = 1
	var aim := _aim[idx]
	if aim.x == INF:
		return (goal_pos - pos).normalized()
	return (aim - pos).normalized()


## Ponto de mira de quem está em `c` (INF = seguir direto para o alvo).
func _aim_from(c: Vector2i) -> Vector2:
	var direct := Vector2(INF, INF)
	var dc := distance(c)
	var free := grid.is_walkable(c)
	if free and (dc == UNREACHABLE or dc <= DIAGONAL):
		return direct   # região isolada, ou na célula do alvo/vizinha: direto
	var n1 := next_cell(c)
	if n1 == c:
		return direct
	var aim := grid.center_of(n1)
	var n2 := next_cell(n1)
	if n2 != n1 and _clear_line(grid.center_of(c), grid.center_of(n2)):
		aim = grid.center_of(n2)
	return aim


## A reta de `a` a `b` só passa por células livres (amostrada a cada ~1/3 de célula).
func _clear_line(a: Vector2, b: Vector2) -> bool:
	var steps := int(ceil(a.distance_to(b) / 24.0))
	for i in range(1, steps):
		if not grid.is_walkable_at(a.lerp(b, float(i) / float(steps))):
			return false
	return true
