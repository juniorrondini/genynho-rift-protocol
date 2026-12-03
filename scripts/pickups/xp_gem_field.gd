class_name XpGemField
extends Node2D
## Fragmentos de XP no chão (Issue #21), orientados a dados como os projéteis (#17): arrays
## compactos, sem nó por fragmento, desenho por um único MultiMesh.
##
## - Cada abate solta um fragmento com o XP do inimigo, que salta do corpo (arco curto).
## - Dentro do raio de coleta do jogador o fragmento recua um instante e acelera até ele.
## - Fragmentos parados próximos se fundem (somam valor) e, acima do limite, novos se somam ao
##   mais próximo: a quantidade no chão fica limitada sem perder XP.
## - O tamanho visual cresce com o valor; acima de GOLD_VALUE vira o fragmento dourado.

const GROUP: StringName = &"xp_gems"
const TEXTURE := preload("res://assets/effects/xp_gems.png")
const SHADER := preload("res://shaders/xp_gem.gdshader")
const CELL_SIZE := Vector2(64, 88)
const GROUND_Y: float = 80.0           ## y dos pés (chão) dentro da célula da textura
const FLOATS_PER_INSTANCE: int = 12    ## TRANSFORM_2D (8) + custom data (4)

const MAX_GEMS: int = 600
## Valor mínimo para cada tamanho: pequeno, médio, grande; dourado a partir de GOLD_VALUE.
const TIER_MIN := [1, 5, 20]
const GOLD_VALUE: int = 60
const POP_TIME: float = 0.38
const POP_HEIGHT: float = 30.0
const POP_DISTANCE := Vector2(18.0, 42.0)
const RECOIL_SPEED: float = 220.0      ## recuo antes de voar ao jogador (antecipação)
const ATTRACT_ACCEL: float = 3400.0
const ATTRACT_MAX_SPEED: float = 1500.0
const COLLECT_DISTANCE: float = 30.0   ## px no chão
const MERGE_INTERVAL: float = 0.5
const MERGE_MIN_COUNT: int = 40        ## só funde quando há bastante coisa no chão
const MERGE_CELL: float = 40.0
const ANIM_FPS: float = 7.0

enum { POPPING, IDLE, ATTRACTED }

var active_count: int = 0
## XP total já coletado por este campo (diagnóstico e testes).
var collected_xp: int = 0
var target: Node2D

var _pos := PackedVector2Array()
var _from := PackedVector2Array()
var _vel := PackedVector2Array()
var _value := PackedInt32Array()
var _state := PackedByteArray()
var _age := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()
var _merge_left: float = MERGE_INTERVAL
var _time: float = 0.0
var _mmi: MultiMeshInstance2D
var _buf := PackedFloat32Array()


func _init() -> void:
	_rng.seed = 2121


func _ready() -> void:
	add_to_group(GROUP)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = CELL_SIZE
	mm.mesh = quad
	mm.instance_count = MAX_GEMS
	mm.visible_instance_count = 0
	_mmi = MultiMeshInstance2D.new()
	_mmi.name = "Gems"
	_mmi.multimesh = mm
	_mmi.texture = TEXTURE
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	_mmi.material = mat
	_mmi.z_index = -5   # sobre o chão e os telegraphs, sob as entidades
	_mmi.visibility_layer |= GlowLight.LIGHT_LAYER   # brilho próprio no LightField
	add_child(_mmi)
	_buf.resize(MAX_GEMS * FLOATS_PER_INSTANCE)


func _enter_tree() -> void:
	# o buffer de luz só desenha itens cujos ancestrais também estão na camada (ver GlowLight)
	var n: Node = self
	while n != null:
		var ci := n as CanvasItem
		if ci != null:
			ci.visibility_layer |= GlowLight.LIGHT_LAYER
		n = n.get_parent()


func _exit_tree() -> void:
	if EventBus.enemy_killed.is_connected(_on_enemy_killed):
		EventBus.enemy_killed.disconnect(_on_enemy_killed)


func _on_enemy_killed(enemy: Node2D, xp_value: int) -> void:
	if xp_value > 0 and is_instance_valid(enemy):
		spawn(enemy.global_position, xp_value)


## Solta um fragmento de `value` em `at`, saltando para um ponto próximo.
func spawn(at: Vector2, value: int, pop: bool = true) -> void:
	if value <= 0:
		return
	var a := _rng.randf() * TAU
	var d := _rng.randf_range(POP_DISTANCE.x, POP_DISTANCE.y)
	var land := at + Vector2(cos(a) * d, sin(a) * d * 0.5)
	if active_count >= MAX_GEMS:
		var j := _nearest_idle(land)
		if j >= 0:
			_value[j] += value   # limite atingido: soma ao vizinho, nada se perde
			return
		_grow()
	if active_count >= _pos.size():
		_grow()
	var i := active_count
	active_count += 1
	_from[i] = at
	_pos[i] = land if not pop else at
	_vel[i] = land   # destino do salto (reaproveita o slot enquanto POPPING)
	_value[i] = value
	_state[i] = POPPING if pop else IDLE
	_age[i] = 0.0


func total_value() -> int:
	var s := 0
	for i in active_count:
		s += _value[i]
	return s


static func tier_of(value: int) -> int:
	if value >= GOLD_VALUE:
		return 3
	for t in range(TIER_MIN.size() - 1, -1, -1):
		if value >= TIER_MIN[t]:
			return t
	return 0


func _grow() -> void:
	var n := maxi(64, _pos.size() * 2)
	_pos.resize(n)
	_from.resize(n)
	_vel.resize(n)
	_value.resize(n)
	_state.resize(n)
	_age.resize(n)


func _physics_process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		target = get_tree().get_first_node_in_group(&"player") as Node2D
	var tp := target.global_position if target != null else Vector2(INF, INF)
	var radius: float = target.get("pickup_radius") if target != null and target.get("pickup_radius") != null else 90.0
	var r2 := radius * radius
	var c2 := COLLECT_DISTANCE * COLLECT_DISTANCE
	var i := active_count - 1
	while i >= 0:
		match _state[i]:
			POPPING:
				_age[i] += delta
				var k := minf(1.0, _age[i] / POP_TIME)
				_pos[i] = _from[i].lerp(_vel[i], 1.0 - (1.0 - k) * (1.0 - k))
				if k >= 1.0:
					_state[i] = IDLE
					_vel[i] = Vector2.ZERO
			IDLE:
				var d := _pos[i] - tp
				if Vector2(d.x, d.y * 2.0).length_squared() <= r2:
					_state[i] = ATTRACTED
					_vel[i] = d.normalized() * RECOIL_SPEED
			ATTRACTED:
				var to := tp - _pos[i]
				var flat := Vector2(to.x, to.y * 2.0)
				if flat.length_squared() <= c2:
					_collect(i)
				else:
					# persegue com aceleração; mira direta (sem órbita) por move_toward da velocidade
					var want := to.normalized() * ATTRACT_MAX_SPEED
					_vel[i] = _vel[i].move_toward(want, ATTRACT_ACCEL * delta)
					_pos[i] += _vel[i] * delta
		i -= 1
	_merge_left -= delta
	if _merge_left <= 0.0:
		_merge_left = MERGE_INTERVAL
		if active_count >= MERGE_MIN_COUNT:
			merge()


func _collect(i: int) -> void:
	var v := _value[i]
	var at := _pos[i]
	_remove(i)
	collected_xp += v
	EventBus.xp_collected.emit(at, v)
	GameState.add_xp(v)


func _remove(i: int) -> void:
	var last := active_count - 1
	if i != last:
		_pos[i] = _pos[last]
		_from[i] = _from[last]
		_vel[i] = _vel[last]
		_value[i] = _value[last]
		_state[i] = _state[last]
		_age[i] = _age[last]
	active_count = last


## Funde fragmentos parados que caem na mesma célula (soma o valor no primeiro). Retorna quantos sumiram.
func merge() -> int:
	var cells := {}
	var gone := PackedInt32Array()
	for i in active_count:
		if _state[i] != IDLE:
			continue
		var p := _pos[i]
		var key := (floori(p.x / MERGE_CELL) + 32768) << 16 | (floori(p.y * 2.0 / MERGE_CELL) + 32768)
		var keep: Variant = cells.get(key)
		if keep == null:
			cells[key] = i
		else:
			_value[keep as int] += _value[i]
			gone.append(i)
	for k in range(gone.size() - 1, -1, -1):   # índices crescentes: remove do fim para o começo
		_remove(gone[k])
	return gone.size()


func _nearest_idle(p: Vector2) -> int:
	var best := -1
	var best_d := INF
	var step := maxi(1, active_count / 32)   # amostra: barato mesmo no limite
	for i in range(0, active_count, step):
		if _state[i] != IDLE:
			continue
		var d := _pos[i].distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = i
	return best


func _process(delta: float) -> void:
	_time += delta
	var n := active_count
	var mm := _mmi.multimesh
	if n > mm.instance_count:
		mm.instance_count = n
		_buf.resize(n * FLOATS_PER_INSTANCE)
	if n == 0:
		mm.visible_instance_count = 0
		return
	var lift := GROUND_Y - CELL_SIZE.y * 0.5   # centro da célula acima dos pés
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var buf := _buf
	_buf = PackedFloat32Array()   # arrays empacotados são copy-on-write: escreve sem cópia
	for i in n:
		var h := 0.0
		if _state[i] == POPPING:
			var k := minf(1.0, _age[i] / POP_TIME)
			h = POP_HEIGHT * 4.0 * k * (1.0 - k)
		elif _state[i] == ATTRACTED:
			h = 10.0
		var x := _pos[i].x
		var y := _pos[i].y - lift - h
		var o := i * FLOATS_PER_INSTANCE
		buf[o] = 1.0
		buf[o + 1] = 0.0
		buf[o + 2] = 0.0
		buf[o + 3] = x
		buf[o + 4] = 0.0
		buf[o + 5] = 1.0
		buf[o + 6] = 0.0
		buf[o + 7] = y
		buf[o + 8] = fmod(_time * ANIM_FPS + float(i % 7) * 0.61, 4.0)
		buf[o + 9] = float(tier_of(_value[i]))
		lo = lo.min(Vector2(x, y))
		hi = hi.max(Vector2(x, y))
	_buf = buf
	mm.buffer = buf   # sempre instance_count * FLOATS_PER_INSTANCE floats
	mm.visible_instance_count = n
	# caixa dos ativos: a do servidor inclui slots inativos na origem (lição do #17)
	mm.custom_aabb = AABB(Vector3(lo.x - 48.0, lo.y - 64.0, -1.0), Vector3(hi.x - lo.x + 96.0, hi.y - lo.y + 128.0, 2.0))
