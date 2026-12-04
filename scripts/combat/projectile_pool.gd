class_name ProjectilePool
extends Node2D
## Sistema de projéteis orientado a dados (Issue #17). Sem nó nem Area2D por projétil:
##  - estado em arrays compactos (ativos em 0..active_count-1; remoção troca com o último);
##  - movimento em espaço de tela, sem física rígida;
##  - colisão: a cada tick, as hurtboxes da equipe-alvo entram numa grade espacial (CELL px),
##    já ampliadas por MAX_PROJECTILE_RADIUS; cada projétil consulta só a própria célula;
##  - desenho: um MultiMeshInstance2D por visual (uma chamada de desenho para todos);
##  - comportamentos por WeaponDef: atravessar, ricochete, fragmentação, teleguiado; equipes
##    PLAYER (acerta inimigos) e ENEMY (acerta o jogador).
## Medido em `docs/PERFORMANCE.md` (benchmark `--screen=bench`).

signal projectile_finished(world_position: Vector2, hit_something: bool)

const GROUP: StringName = &"projectile_pool"
const IMPACT_SCENE := preload("res://scenes/combat/impact.tscn")
const SHADER := preload("res://shaders/projectile_multimesh.gdshader")
const CELL: float = 128.0
const MAX_PROJECTILE_RADIUS: float = 32.0
## Altura (px de tela) do centro do projétil acima do chão: colisão e desenho.
const HIT_HEIGHT: float = 44.0
const DRAW_HEIGHT: float = 48.0
const ANIM_FPS: float = 14.0
const FLOATS_PER_INSTANCE: int = 12  # Transform2D (8) + custom data (4)
const VISUALS := ProjectileVisuals.ALL

## Capacidade inicial (cresce dobrando se necessário).
@export var prewarm: int = 1024

var active_count: int = 0

var _capacity: int = 0
var _pos: PackedVector2Array = []
var _vel: PackedVector2Array = []
var _speed: PackedFloat32Array = []
var _travel: PackedFloat32Array = []
var _pierce: PackedInt32Array = []
var _bounce: PackedInt32Array = []
var _team: PackedInt32Array = []
var _visual: PackedInt32Array = []
var _dmg_scale: PackedFloat32Array = []
var _fragment: PackedByteArray = []
var _homing: PackedByteArray = []       # 1 = teleguiado (evita ler o Resource por tick)
var _radius: PackedFloat32Array = []
var _weapon: Array[WeaponDef] = []
var _source: Array = []    # Node que disparou (crédito de abate), pode ser liberado
var _hits: Array = []      # PackedInt64Array: hurtboxes já atingidas por este projétil
var _target: Array = []    # HurtboxComponent perseguido (teleguiado) ou null

var _visual_ids: Array[StringName] = []
var _mmi: Array[MultiMeshInstance2D] = []
var _buffers: Array[PackedFloat32Array] = []
var _impacts: Array[AnimatedSprite2D] = []
var _rng := RandomNumberGenerator.new()
var _time: float = 0.0

# grade por equipe-alvo: hurtboxes válidas no tick e baldes célula -> índices
var _hb: Array = [[], []]
var _hb_center: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]
var _hb_radius: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
var _hb_id: Array[PackedInt64Array] = [PackedInt64Array(), PackedInt64Array()]
var _buckets: Array[Dictionary] = [{}, {}]


func _ready() -> void:
	add_to_group(GROUP)
	_rng.randomize()
	for id: StringName in VISUALS:
		_add_visual(id)
	_grow(maxi(prewarm, 16))


# ------------------------------------------------------------------ API
## Dispara um projétil da arma `weapon` a partir de `origin` (pés) na direção de tela `dir`.
func fire(origin: Vector2, dir: Vector2, weapon: WeaponDef, shooter: Node, team: HitboxComponent.Team) -> void:
	_spawn(origin, dir.normalized(), weapon, shooter, team, 1.0, false, PackedInt64Array())


## Capacidade alocada (não muda durante o combate, salvo se `active_count` passar dela).
func capacity() -> int:
	return _capacity


# ------------------------------------------------------------------ simulação
func _physics_process(delta: float) -> void:
	if active_count == 0:
		return
	_build_grid(HitboxComponent.Team.PLAYER)
	_build_grid(HitboxComponent.Team.ENEMY)
	var frame := Engine.get_physics_frames()
	var i := active_count - 1
	while i >= 0:   # de trás para frente: remover i traz um projétil já processado
		_step(i, delta, frame)
		i -= 1


func _step(i: int, delta: float, frame: int) -> void:
	var target_team := 1 - _team[i]
	if _homing[i] == 1:
		_home(i, delta, _weapon[i], target_team, frame)
	var p := _pos[i] + _vel[i] * delta
	_pos[i] = p
	_travel[i] -= _speed[i] * delta
	var cy := p.y - HIT_HEIGHT
	# chave da célula inline (ver _cell_key): o laço roda para cada projétil a cada tick
	var bucket: Variant = _buckets[target_team].get(((floori(p.x / CELL) + 32768) << 16) | (floori(cy / CELL) + 32768))
	if bucket != null:
		var j := _query(bucket, Vector2(p.x, cy), _radius[i], target_team, _hits[i])
		if j >= 0:
			_on_hit(i, j, _weapon[i], target_team)
			return
	if _travel[i] <= 0.0:
		_finish(i, false)


## Índice (na lista da equipe) da primeira hurtbox do balde sobreposta e ainda não atingida, ou -1.
func _query(bucket: Array, c: Vector2, r: float, team: int, already: PackedInt64Array) -> int:
	var centers := _hb_center[team]
	var radii := _hb_radius[team]
	var ids := _hb_id[team]
	var list: Array = _hb[team]
	for j: int in bucket:
		var rr := r + radii[j]
		if c.distance_squared_to(centers[j]) > rr * rr:
			continue
		if already.has(ids[j]) or not (list[j] as HurtboxComponent).can_be_hit():
			continue
		return j
	return -1


func _on_hit(i: int, j: int, w: WeaponDef, team: int) -> void:
	var hb: HurtboxComponent = _hb[team][j]
	var atk := Damage.Attack.new()
	atk.base = w.damage * _dmg_scale[i]
	atk.type = w.damage_type
	atk.crit_chance = w.crit_chance
	atk.crit_mult = w.crit_mult
	atk.knockback = w.knockback
	var src: Node = _source[i] if is_instance_valid(_source[i]) else null
	hb.receive(atk, _vel[i], src, _rng)
	var hits: PackedInt64Array = _hits[i]
	hits.append(_hb_id[team][j])
	_hits[i] = hits
	if _pierce[i] > 0:
		_pierce[i] -= 1
		return
	if _bounce[i] > 0:
		var from := _hb_center[team][j]
		var k := _nearest(team, from, w.bounce_range, hits)
		if k >= 0:
			_bounce[i] -= 1
			_spawn_impact(_pos[i])
			var to := _hb_center[team][k] + Vector2(0, HIT_HEIGHT)  # mira nos pés equivalentes
			_vel[i] = (to - _pos[i]).normalized() * _speed[i]
			_travel[i] = w.bounce_range * 1.25
			return
	if w.split_count > 0 and _fragment[i] == 0:
		_split(i, w)
	_finish(i, true)


func _split(i: int, w: WeaponDef) -> void:
	var base := _vel[i].angle()
	var spread := deg_to_rad(w.split_angle_deg)
	var n := w.split_count
	for k in n:
		var a := base if n == 1 else base - spread * 0.5 + spread * float(k) / float(n - 1)
		_spawn(_pos[i], Vector2.from_angle(a), w, _source[i], _team[i] as HitboxComponent.Team,
			_dmg_scale[i] * w.split_damage_scale, true, (_hits[i] as PackedInt64Array).duplicate())


func _home(i: int, delta: float, w: WeaponDef, team: int, frame: int) -> void:
	var t: HurtboxComponent = _target[i]
	# alvo já atingido (atravessou) também é largado: senão o projétil orbita quem já acertou
	if t == null or not is_instance_valid(t) or not t.can_be_hit() or (_hits[i] as PackedInt64Array).has(t.get_instance_id()):
		_target[i] = null
		if (frame + i) % 6 != 0:   # readquirir alvo a cada 6 ticks, escalonado por projétil
			return
		var c := Vector2(_pos[i].x, _pos[i].y - HIT_HEIGHT)
		var k := _nearest(team, c, w.homing_range, _hits[i])
		if k < 0:
			return
		t = _hb[team][k]
		_target[i] = t
	var to_target := t.center() - Vector2(_pos[i].x, _pos[i].y - HIT_HEIGHT)
	var cur := _vel[i].angle()
	# giro cresce perto do alvo (até 6x): sem isso, quando o raio de curva (v/ω) é maior que a
	# distância, o projétil orbita o alvo sem nunca acertar
	var boost := clampf(w.homing_range / maxf(to_target.length(), 1.0), 1.0, 6.0)
	var max_turn := deg_to_rad(w.homing_turn_deg) * boost * delta
	var turn := clampf(angle_difference(cur, to_target.angle()), -max_turn, max_turn)
	_vel[i] = Vector2.from_angle(cur + turn) * _speed[i]


## Hurtbox válida mais próxima de `from` dentro de `max_range`, fora de `exclude`; -1 se nenhuma.
func _nearest(team: int, from: Vector2, max_range: float, exclude: PackedInt64Array) -> int:
	var best := -1
	var best_d := max_range * max_range
	var centers := _hb_center[team]
	for j in centers.size():
		var d := from.distance_squared_to(centers[j])
		if d < best_d and not exclude.has(_hb_id[team][j]) and (_hb[team][j] as HurtboxComponent).can_be_hit():
			best = j
			best_d = d
	return best


func _build_grid(team: int) -> void:
	var list: Array = _hb[team]
	list.clear()
	var centers := PackedVector2Array()
	var radii := PackedFloat32Array()
	var ids := PackedInt64Array()
	var buckets: Dictionary = _buckets[team]
	buckets.clear()
	for h: HurtboxComponent in HurtboxComponent.of_team(team as HitboxComponent.Team):
		if not h.can_be_hit():
			continue
		var j := list.size()
		var c := h.center()
		var r := h.radius()
		list.append(h)
		centers.append(c)
		radii.append(r)
		ids.append(h.get_instance_id())
		var reach := r + MAX_PROJECTILE_RADIUS
		for cx in range(floori((c.x - reach) / CELL), floori((c.x + reach) / CELL) + 1):
			for cy in range(floori((c.y - reach) / CELL), floori((c.y + reach) / CELL) + 1):
				var key := _cell_key(cx, cy)
				var b: Variant = buckets.get(key)
				if b == null:
					buckets[key] = [j]
				else:
					(b as Array).append(j)
	_hb_center[team] = centers
	_hb_radius[team] = radii
	_hb_id[team] = ids


static func _cell_key(cx: int, cy: int) -> int:
	return ((cx + 32768) << 16) | (cy + 32768)


# ------------------------------------------------------------------ ciclo de vida
func _spawn(origin: Vector2, dir: Vector2, w: WeaponDef, shooter: Node, team: HitboxComponent.Team,
		dmg_scale: float, fragment: bool, hits: PackedInt64Array) -> void:
	if active_count >= _capacity:
		_grow(_capacity * 2)
	var i := active_count
	_pos[i] = origin
	_speed[i] = w.projectile_speed
	_vel[i] = dir * w.projectile_speed
	_travel[i] = w.split_range if fragment else w.range_px
	_pierce[i] = 0 if fragment else w.pierce
	_bounce[i] = 0 if fragment else w.bounces
	_team[i] = team
	_visual[i] = maxi(0, _visual_ids.find(w.projectile_visual))
	_dmg_scale[i] = dmg_scale
	_fragment[i] = 1 if fragment else 0
	_homing[i] = 1 if (w.homing_turn_deg > 0.0 and not fragment) else 0
	_radius[i] = w.projectile_radius
	_weapon[i] = w
	_source[i] = shooter
	_hits[i] = hits
	_target[i] = null
	active_count += 1


func _finish(i: int, hit: bool) -> void:
	var at := _pos[i]
	if hit:
		_spawn_impact(at)
	var last := active_count - 1
	if i != last:
		_pos[i] = _pos[last]
		_vel[i] = _vel[last]
		_speed[i] = _speed[last]
		_travel[i] = _travel[last]
		_pierce[i] = _pierce[last]
		_bounce[i] = _bounce[last]
		_team[i] = _team[last]
		_visual[i] = _visual[last]
		_dmg_scale[i] = _dmg_scale[last]
		_fragment[i] = _fragment[last]
		_homing[i] = _homing[last]
		_radius[i] = _radius[last]
		_weapon[i] = _weapon[last]
		_source[i] = _source[last]
		_hits[i] = _hits[last]
		_target[i] = _target[last]
	_weapon[last] = null
	_source[last] = null
	_hits[last] = null
	_target[last] = null
	active_count = last
	projectile_finished.emit(at, hit)


func _grow(new_capacity: int) -> void:
	_capacity = new_capacity
	_pos.resize(new_capacity)
	_vel.resize(new_capacity)
	_speed.resize(new_capacity)
	_travel.resize(new_capacity)
	_pierce.resize(new_capacity)
	_bounce.resize(new_capacity)
	_team.resize(new_capacity)
	_visual.resize(new_capacity)
	_dmg_scale.resize(new_capacity)
	_fragment.resize(new_capacity)
	_homing.resize(new_capacity)
	_radius.resize(new_capacity)
	_weapon.resize(new_capacity)
	_source.resize(new_capacity)
	_hits.resize(new_capacity)
	_target.resize(new_capacity)
	for v in _mmi.size():
		_mmi[v].multimesh.instance_count = new_capacity
		_buffers[v].resize(new_capacity * FLOATS_PER_INSTANCE)


# ------------------------------------------------------------------ apresentação
func _add_visual(id: StringName) -> void:
	var spec: Dictionary = VISUALS[id]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = spec["size"]
	mm.mesh = quad
	var mmi := MultiMeshInstance2D.new()
	mmi.name = "Projectiles_%s" % id
	mmi.multimesh = mm
	mmi.texture = spec["texture"]
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"frames", int(spec["frames"]))
	mmi.material = mat
	mmi.z_index = 10   # projéteis brilham sobre o cenário (legibilidade > oclusão fina)
	add_child(mmi)
	_visual_ids.append(id)
	_mmi.append(mmi)
	_buffers.append(PackedFloat32Array())


func _process(delta: float) -> void:
	_time += delta
	var frame_base := _time * ANIM_FPS
	for v in _mmi.size():
		var spec: Dictionary = VISUALS[_visual_ids[v]]
		var s: float = spec["scale"]
		var off_x: float = (spec["offset"] as Vector2).x * s
		var frames := float(spec["frames"])
		# tira o buffer do array antes de escrever: arrays empacotados são copy-on-write
		var buf: PackedFloat32Array = _buffers[v]
		_buffers[v] = PackedFloat32Array()
		var n := 0
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for i in active_count:
			if _visual[i] != v:
				continue
			var dir := _vel[i] / _speed[i] if _speed[i] > 0.0 else Vector2.RIGHT
			var o := n * FLOATS_PER_INSTANCE
			buf[o] = dir.x * s
			buf[o + 1] = -dir.y * s
			buf[o + 2] = 0.0
			buf[o + 3] = _pos[i].x + dir.x * off_x
			buf[o + 4] = dir.y * s
			buf[o + 5] = dir.x * s
			buf[o + 6] = 0.0
			buf[o + 7] = _pos[i].y - DRAW_HEIGHT + dir.y * off_x
			buf[o + 8] = fmod(frame_base + float(i) * 0.37, frames)
			lo = lo.min(Vector2(buf[o + 3], buf[o + 7]))
			hi = hi.max(Vector2(buf[o + 3], buf[o + 7]))
			n += 1
		_buffers[v] = buf
		var mm := _mmi[v].multimesh
		mm.visible_instance_count = n
		if n > 0:
			mm.buffer = buf
			# caixa envolvente dos ativos: a calculada pelo servidor inclui os slots inativos
			# (zerados na origem) e descartava o desenho quando havia poucos projéteis longe dela
			var pad := (spec["size"] as Vector2).length() * s
			mm.custom_aabb = AABB(Vector3(lo.x - pad, lo.y - pad, -1.0), Vector3(hi.x - lo.x + pad * 2.0, hi.y - lo.y + pad * 2.0, 2.0))


func _spawn_impact(pos: Vector2) -> void:
	var fx: AnimatedSprite2D = null
	for f in _impacts:
		if not f.visible:
			fx = f
			break
	if fx == null:
		fx = IMPACT_SCENE.instantiate()
		var created := fx
		created.animation_finished.connect(func() -> void: created.visible = false)
		add_child(created)
		_impacts.append(created)
	fx.global_position = pos
	fx.visible = true
	fx.play(&"burst")
	fx.frame = 0
