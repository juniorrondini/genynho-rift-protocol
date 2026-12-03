class_name Horde
extends Node
## Coordena a horda (Issue #18): um FlowField compartilhado até o alvo, hash espacial dos
## inimigos para separação (sem colisão corpo a corpo entre eles), movimento restrito às células
## livres da NavGrid (sem move_and_slide) e decisão escalonada por distância ao alvo.
## Medido: colisão entre corpos de 30 slimes empilhados derrubava o jogo para 17 FPS e o
## move_and_slide de 200 inimigos custava ~6 ms por tick (`docs/PERFORMANCE.md`).

const GROUP: StringName = &"horde"
## Lado da célula do hash de separação, no plano do chão (px). Cobre o alcance máximo
## (soma de dois raios) com a vizinhança 3×3.
const SEP_CELL: float = 96.0
## Cada inimigo recalcula a separação a cada SEP_EVERY ticks (escalonado).
const SEP_EVERY: int = 2
## Força da separação (px/s por unidade de sobreposição relativa).
const SEP_STRENGTH: float = 480.0
## Vizinhos sobrepostos considerados por inimigo: num amontoado o custo não vira O(n²).
const SEP_MAX_NEIGHBORS: int = 8
## Inimigos além desta distância (px de chão) pensam a cada FAR_THINK_EVERY ticks.
const NEAR_DISTANCE: float = 760.0
const NEAR_THINK_EVERY: int = 2
const FAR_THINK_EVERY: int = 4
const REPATH_MIN_INTERVAL: float = 0.1

var grid: NavGrid
var flow: FlowField
var target: Node2D

var _enemies: Array[Enemy] = []
var _hash: Dictionary = {}
var _leaving: Dictionary = {}   # Enemy -> true, removidos no próximo tick
var _pos: PackedVector2Array = []   # posições no plano do chão (y × 2)
var _rad: PackedFloat32Array = []   # raio do corpo; < 0 = morto
var _sep: PackedVector2Array = []   # último empurrão de separação (velocidade de tela)
var _goal_cell := Vector2i(-9999, -9999)
var _repath_left: float = 0.0
## Recalculações do campo (diagnóstico/testes).
var repaths: int = 0


func _ready() -> void:
	add_to_group(GROUP)
	process_physics_priority = -10   # antes dos inimigos: hash e campo prontos no tick


func setup(nav: NavGrid, follow: Node2D) -> void:
	grid = nav
	flow = FlowField.new(nav)
	target = follow
	_goal_cell = Vector2i(-9999, -9999)
	_refresh_flow(true)


func register(e: Enemy) -> void:
	if _leaving.erase(e):
		return
	if not _enemies.has(e):
		_enemies.append(e)


## Saída adiada para o próximo tick da Horde: os índices (`horde_slot`) ficam estáveis durante o
## tick, mesmo quando um inimigo morre no meio dele.
func unregister(e: Enemy) -> void:
	if _enemies.has(e):
		_leaving[e] = true


func count() -> int:
	return _enemies.size() - _leaving.size()


func _physics_process(delta: float) -> void:
	_repath_left -= delta
	_refresh_flow(false)
	_update_separation(Engine.get_physics_frames())


## Separação de toda a horda num passe só, sobre arrays compactos no plano do chão (sem chamar
## `global_position` dos vizinhos). Cada inimigo é recalculado a cada SEP_EVERY ticks
## (escalonado por índice); no intervalo vale o último empurrão.
func _update_separation(frame: int) -> void:
	if not _leaving.is_empty():
		var kept: Array[Enemy] = []
		for e in _enemies:
			if not _leaving.has(e) and is_instance_valid(e):
				kept.append(e)
		_enemies = kept
		_leaving.clear()
	var n := _enemies.size()
	_pos.resize(n)
	_rad.resize(n)
	if _sep.size() != n:
		_sep.resize(n)
		_sep.fill(Vector2.ZERO)
	_hash.clear()
	for i in n:
		var e := _enemies[i]
		e.horde_slot = i
		var p := e.global_position
		var f := Vector2(p.x, p.y * 2.0)
		_pos[i] = f
		_rad[i] = e.body_radius() if not e.dead else -1.0
		if e.dead:
			continue
		var key := _key(floori(f.x / SEP_CELL), floori(f.y / SEP_CELL))
		var b: Variant = _hash.get(key)
		if b == null:
			_hash[key] = [i]
		else:
			(b as Array).append(i)
	var phase := frame % SEP_EVERY
	for i in n:
		if i % SEP_EVERY != phase or _rad[i] < 0.0:
			continue
		var f := _pos[i]
		var ra := _rad[i]
		var cx := floori(f.x / SEP_CELL)
		var cy := floori(f.y / SEP_CELL)
		var push := Vector2.ZERO
		var found := 0
		for x in range(cx - 1, cx + 2):
			for y in range(cy - 1, cy + 2):
				var b: Variant = _hash.get(_key(x, y))
				if b == null:
					continue
				for j: int in b:
					if j == i:
						continue
					var d := f - _pos[j]
					var reach := ra + _rad[j]
					var dd := d.length_squared()
					if dd >= reach * reach:
						continue
					var len := sqrt(dd)
					if len < 0.01:   # mesma posição: separa por um eixo estável (índice)
						d = Vector2.RIGHT.rotated(float(i) * 2.39996)
						len = 1.0
					push += d / len * ((reach - len) / reach)
					found += 1
				if found >= SEP_MAX_NEIGHBORS:
					break
			if found >= SEP_MAX_NEIGHBORS:
				break
		_sep[i] = Vector2(push.x, push.y * 0.5) * SEP_STRENGTH


func _refresh_flow(force: bool) -> void:
	if grid == null or target == null or not is_instance_valid(target):
		return
	var c := grid.cell_of(target.global_position)
	if not grid.is_walkable(c):
		return  # alvo sobre obstáculo/limite: mantém o campo anterior
	if c != _goal_cell and (force or _repath_left <= 0.0):
		_goal_cell = c
		flow.compute(c)
		repaths += 1
		_repath_left = REPATH_MIN_INTERVAL


## Direção de tela pelo campo de fluxo até o alvo (ou direta, sem grade).
func flow_direction(pos: Vector2) -> Vector2:
	if target == null:
		return Vector2.ZERO
	if flow == null:
		return (target.global_position - pos).normalized()
	return flow.direction(pos, target.global_position)


## Empurrão de separação (velocidade de tela) dos vizinhos sobrepostos, calculado no tick da Horde.
func separation(e: Enemy) -> Vector2:
	var i := e.horde_slot
	if i < 0 or i >= _sep.size() or i >= _enemies.size() or _enemies[i] != e:
		return Vector2.ZERO
	return _sep[i]


## Posição após mover `motion` a partir de `from`, deslizando nas células bloqueadas.
func constrain(from: Vector2, motion: Vector2) -> Vector2:
	if grid == null:
		return from + motion
	var to := from + motion
	if grid.is_walkable_at(to):
		return to
	var sx := from + Vector2(motion.x, 0.0)
	if grid.is_walkable_at(sx):
		return sx
	var sy := from + Vector2(0.0, motion.y)
	if grid.is_walkable_at(sy):
		return sy
	return from if grid.is_walkable_at(from) else to   # já preso num bloqueio: deixa sair


## Decide neste tick? Perto do alvo, a cada NEAR_THINK_EVERY ticks; longe, a cada
## FAR_THINK_EVERY (escalonado pelo índice). Entre decisões o inimigo segue a última velocidade.
func should_think(e: Enemy, frame: int) -> bool:
	if target == null:
		return true
	var d := e.global_position - target.global_position
	var every := NEAR_THINK_EVERY if Vector2(d.x, d.y * 2.0).length_squared() <= NEAR_DISTANCE * NEAR_DISTANCE else FAR_THINK_EVERY
	return (frame + e.horde_slot) % every == 0


static func _key(cx: int, cy: int) -> int:
	return ((cx + 32768) << 16) | (cy + 32768)
