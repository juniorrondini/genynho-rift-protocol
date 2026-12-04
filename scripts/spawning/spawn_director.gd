class_name SpawnDirector
extends Node
## Diretor de spawn (Issue #20): acumula um orçamento de ameaça que cresce com o tempo
## (`WaveTable.budget_rate`) e o gasta em grupos com composição definida em dados.
##
## - A cada `spawn_interval` escolhe (por peso) um grupo elegível pelo tempo e o guarda como
##   pendente; ele surge quando o crédito cobre o custo. Assim grupos caros também aparecem (o
##   diretor junta crédito para eles em vez de gastar sempre no mais barato).
## - O crédito guardado tem teto (`WaveTable.bank_limit`): com o limite de entidades atingido, o
##   excedente se perde em vez de virar uma avalanche quando a horda diminui.
## - Elites surgem por tempo (`elite_start`, `elite_interval`), fora do orçamento.
## - Ponto de surgimento: célula livre da NavGrid fora da área visível (+ margem), perto o bastante
##   para chegar logo. Membros se espalham ao redor dele em células livres.
## - Lógica separada da materialização (`spawner`): os testes simulam minutos sem instanciar nada.

signal group_spawned(group_id: StringName, count: int, elite: bool)

const GROUP: StringName = &"spawn_director"
const ENEMY_SCENE := preload("res://scenes/enemies/enemy.tscn")
## Quantos grupos no máximo por decisão (evita rajadas quando o crédito é alto).
const MAX_GROUPS_PER_TICK: int = 3
## Margem (px) além da borda visível para surgir, e distância máxima (px no chão) do jogador.
const VIEW_MARGIN: float = 90.0
const MAX_SPAWN_DISTANCE: float = 1500.0
const POINT_TRIES: int = 48
## Custo máximo de caminho (FlowField: 10 por passo reto) até o jogador: em mapas com corredores a
## distância em linha reta engana, e o inimigo levaria muito tempo para chegar.
const MAX_PATH_COST: int = 180

var table: WaveTable
var rng := RandomNumberGenerator.new()
var time: float = 0.0
var credit: float = 0.0
## Orçamento acumulado (integral da curva) e gasto em grupos.
var earned: float = 0.0
var spent: float = 0.0
var elites_spawned: int = 0
var groups_spawned: int = 0
var enemies_spawned: int = 0
## Contagem de vivos: Callable() -> int. Padrão: nós no grupo "enemies".
var alive_counter: Callable
## Materializa inimigos: Callable(defs: Array[EnemyDef], elite: bool, spread: float) -> int
## (quantos surgiram; 0 = sem lugar agora, tenta de novo depois). Padrão: `_materialize`.
var spawner: Callable

## Mundo (para a materialização padrão).
var nav: NavGrid
var world: Node2D
var player: Node2D

var _pending: SpawnGroup
var _tick_left: float = 0.0
var _next_elite: float = 0.0
## Sorteio dos afixos à parte: não muda a sequência do sorteio de grupos da seed.
var affix_rng := RandomNumberGenerator.new()
var _cells: Array[Vector2i] = []


func setup(t: WaveTable, run_seed: int) -> void:
	table = t
	rng.seed = run_seed
	time = 0.0
	credit = t.start_credit
	earned = 0.0
	spent = 0.0
	elites_spawned = 0
	groups_spawned = 0
	enemies_spawned = 0
	_pending = null
	_tick_left = 0.0
	_next_elite = t.elite_start
	affix_rng.seed = hash([run_seed, "affixes"])


func _ready() -> void:
	add_to_group(GROUP)
	if not alive_counter.is_valid():
		alive_counter = func() -> int: return get_tree().get_nodes_in_group(&"enemies").size()
	if not spawner.is_valid():
		spawner = _materialize


func _physics_process(delta: float) -> void:
	if table != null:
		step(delta)


## Avança o relógio do diretor sem gerar o atraso acumulado (debug/evidência: `--director-time`).
func fast_forward(t: float) -> void:
	time = t
	credit = maxf(credit, table.start_credit)
	_next_elite = maxf(table.elite_start, t)


func step(delta: float) -> void:
	var before := table.budget_total(time)
	time += delta
	var gain := table.budget_total(time) - before
	earned += gain
	credit = minf(credit + gain, table.bank_limit(time))
	_tick_left -= delta
	if _tick_left > 0.0:
		return
	_tick_left = table.spawn_interval
	var alive: int = alive_counter.call()
	if time >= _next_elite and alive < table.max_alive and not table.elite_pool.is_empty():
		var base: EnemyDef = table.elite_pool[rng.randi() % table.elite_pool.size()]
		var affixes := table.roll_affixes(table.affix_count(time), affix_rng)
		var elite_defs: Array[EnemyDef] = [table.make_elite(base, affixes)]
		if int(spawner.call(elite_defs, true, 0.0)) > 0:
			elites_spawned += 1
			alive += 1
			_next_elite += table.elite_interval
			group_spawned.emit(&"elite", 1, true)
	for k in MAX_GROUPS_PER_TICK:
		if _pending == null or not _pending.is_eligible(time):
			_pending = _choose()
		if _pending == null:
			return
		var cost := _pending.cost()
		if credit < cost or alive + _pending.size() > table.max_alive:
			return   # junta crédito ou espera a horda diminuir
		var n: int = spawner.call(_pending.expand(), false, _pending.spread)
		if n <= 0:
			return
		credit -= cost
		spent += cost
		alive += n
		groups_spawned += 1
		enemies_spawned += n
		group_spawned.emit(_pending.id, n, false)
		_pending = null


## Sorteio por peso entre os grupos elegíveis agora.
func _choose() -> SpawnGroup:
	var pool := table.eligible(time)
	if pool.is_empty():
		return null
	var total := 0.0
	for g in pool:
		total += g.weight
	var r := rng.randf() * total
	for g in pool:
		r -= g.weight
		if r <= 0.0:
			return g
	return pool[-1]


# ----------------------------------------------------------------- materialização
## Retângulo do mundo visível na tela agora.
func view_rect() -> Rect2:
	var vp := get_viewport()
	return vp.get_canvas_transform().affine_inverse() * Rect2(Vector2.ZERO, vp.get_visible_rect().size)


func _materialize(defs: Array[EnemyDef], elite: bool, spread: float) -> int:
	if nav == null or world == null or player == null:
		return 0
	if _cells.is_empty():
		_cells = walkable_cells(nav)
	var horde := get_tree().get_first_node_in_group(Horde.GROUP) as Horde
	var flow: FlowField = horde.flow if horde != null else null
	var anchor := pick_point(nav, _cells, rng, view_rect(), player.global_position, flow)
	if not anchor.is_finite():
		return 0
	var n := 0
	for def in defs:
		var pos := anchor
		if n > 0:
			for attempt in 6:
				var a := rng.randf() * TAU
				var d := spread * sqrt(rng.randf())
				var p := anchor + Vector2(cos(a) * d, sin(a) * d * 0.5)
				if nav.is_walkable_at(p):
					pos = p
					break
		var e: Enemy = ENEMY_SCENE.instantiate()
		e.definition = def
		e.position = pos
		world.add_child(e)
		if elite:
			EventBus.elite_spawned.emit(e)
		n += 1
	return n


static func walkable_cells(g: NavGrid) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y in g.size.y:
		for x in g.size.x:
			var c := Vector2i(x, y)
			if g.is_walkable(c):
				out.append(c)
	return out


## Célula livre fora de `view` (+ VIEW_MARGIN), a no máximo MAX_SPAWN_DISTANCE (chão) de `center` e,
## com `flow`, a no máximo MAX_PATH_COST de caminho. Sorteia; se nada servir, a de menor caminho (ou
## distância) que esteja fora da tela. INF se não houver.
static func pick_point(g: NavGrid, cells: Array[Vector2i], r: RandomNumberGenerator, view: Rect2, center: Vector2, flow: FlowField = null) -> Vector2:
	if cells.is_empty():
		return Vector2.INF
	var hidden := view.grow(VIEW_MARGIN)
	var max2 := MAX_SPAWN_DISTANCE * MAX_SPAWN_DISTANCE
	for i in POINT_TRIES:
		var c := cells[r.randi() % cells.size()]
		var p := g.center_of(c)
		var d := p - center
		if hidden.has_point(p) or Vector2(d.x, d.y * 2.0).length_squared() > max2:
			continue
		if flow != null and flow.distance(c) > MAX_PATH_COST:
			continue
		return p
	var best := Vector2.INF
	var best_d := INF
	for c in cells:
		var p := g.center_of(c)
		if hidden.has_point(p):
			continue
		var d := p - center
		var dd := float(flow.distance(c)) if flow != null else Vector2(d.x, d.y * 2.0).length_squared()
		if dd < best_d:
			best_d = dd
			best = p
	return best
