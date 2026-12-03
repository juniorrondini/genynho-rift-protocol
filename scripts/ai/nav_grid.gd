class_name NavGrid
extends RefCounted
## Grade navegável sobre as células de um TileMapLayer isométrico (Issue #18, Skill
## `isometric-pathfinding`): célula livre/bloqueada, conversões mundo <-> célula.
## Em DIAMOND_DOWN as coordenadas de mapa formam uma grade quadrada girada: os 8 vizinhos são os
## usuais (±1, ±1), e as conversões passam pelo TileMapLayer (`isometric-grid-math`).

var size: Vector2i
var _layer: TileMapLayer
var _walk: PackedByteArray = []
## Mundo -> coordenadas de célula contínuas (centro da célula em inteiros). Derivada do
## TileMapLayer uma vez: em DIAMOND_DOWN a grade é afim, e cada célula é |u|,|v| < 0,5 em torno
## do centro. Evita `to_local` + `local_to_map` por consulta (chamado milhares de vezes por tick).
var _to_cell: Transform2D
var _astar: AStarGrid2D
var _to_world: Transform2D


func _init(layer: TileMapLayer, grid_size: Vector2i) -> void:
	_layer = layer
	size = grid_size
	_walk.resize(size.x * size.y)
	_walk.fill(1)
	var o := center_of_layer(Vector2i.ZERO)
	_to_world = Transform2D(center_of_layer(Vector2i(1, 0)) - o, center_of_layer(Vector2i(0, 1)) - o, o)
	_to_cell = _to_world.affine_inverse()


## Marca como bloqueadas as células cujo centro está a menos de `probe_radius` de um corpo estático
## da camada `mask`. Chamar depois de um tick de física (o espaço precisa conhecer os corpos).
func bake_obstacles(space: PhysicsDirectSpaceState2D, probe_radius: float = 22.0, mask: int = 1) -> int:
	var shape := CircleShape2D.new()
	shape.radius = probe_radius
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = shape
	q.collision_mask = mask
	q.collide_with_areas = false
	q.collide_with_bodies = true
	var blocked := 0
	for y in size.y:
		for x in size.x:
			var c := Vector2i(x, y)
			q.transform = Transform2D(0.0, center_of(c))
			if not space.intersect_shape(q, 1).is_empty():
				set_walkable(c, false)
				blocked += 1
	return blocked


## AStarGrid2D com a mesma grade e a mesma regra de diagonais do FlowField (sem cortar quinas),
## para caminhos individuais (elites). Construído sob demanda; `set_walkable` o mantém em dia.
func astar() -> AStarGrid2D:
	if _astar == null:
		_astar = AStarGrid2D.new()
		_astar.region = Rect2i(Vector2i.ZERO, size)
		_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		_astar.update()
		for y in size.y:
			for x in size.x:
				if _walk[y * size.x + x] == 0:
					_astar.set_point_solid(Vector2i(x, y))
	return _astar


## Caminho de células livres de `from` até `to` (vazio se não houver).
func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not is_walkable(from) or not is_walkable(to):
		return []
	return astar().get_id_path(from, to)


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < size.x and c.y < size.y


func is_walkable(c: Vector2i) -> bool:
	return in_bounds(c) and _walk[c.y * size.x + c.x] == 1


func set_walkable(c: Vector2i, walkable: bool) -> void:
	if in_bounds(c):
		_walk[c.y * size.x + c.x] = 1 if walkable else 0
		if _astar != null:
			_astar.set_point_solid(c, not walkable)


func index_of(c: Vector2i) -> int:
	return c.y * size.x + c.x


## Célula que contém o ponto do mundo.
func cell_of(world: Vector2) -> Vector2i:
	var u := _to_cell * world
	return Vector2i(floori(u.x + 0.5), floori(u.y + 0.5))


## Centro da célula no mundo.
func center_of(c: Vector2i) -> Vector2:
	return _to_world * Vector2(c)


## Centro da célula pelo próprio TileMapLayer (referência das conversões rápidas).
func center_of_layer(c: Vector2i) -> Vector2:
	return _layer.to_global(_layer.map_to_local(c))


## Célula pelo próprio TileMapLayer (referência das conversões rápidas).
func cell_of_layer(world: Vector2) -> Vector2i:
	return _layer.local_to_map(_layer.to_local(world))


## Ponto do mundo está numa célula livre.
func is_walkable_at(world: Vector2) -> bool:
	return is_walkable(cell_of(world))
