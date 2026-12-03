class_name HurtboxComponent
extends Area2D
## Área que recebe dano. Detecta HitboxComponent da equipe oposta e aplica o dano no
## HealthComponent ligado. Dano contínuo respeita `repeat_interval` por hitbox.
## Hitboxes de acerto único só acertam ao entrar (não ficam na lista de sobreposição).
## Projéteis não usam Area2D: o ProjectilePool consulta o registro por equipe (`of_team`) numa
## grade espacial e aplica o ataque por `receive` (Issue #17).

const ONE_SHOT_INTERVAL: float = 10.0

signal hurt(info: Damage, hitbox: HitboxComponent)

@export var team: HitboxComponent.Team = HitboxComponent.Team.PLAYER:
	set(v):
		if is_inside_tree():
			(_registry[team] as Array).erase(self)
			(_registry[v] as Array).append(self)
		team = v
		_apply_layers()
@export var health: HealthComponent
## Resistências por tipo (Damage.Type -> fração; negativo = fraqueza).
@export var resistances: Dictionary = {}

## Hurtboxes na árvore, por equipe (consultadas pelo ProjectilePool).
static var _registry: Dictionary = {HitboxComponent.Team.PLAYER: [], HitboxComponent.Team.ENEMY: []}

## Escala opcional do dano pela direção do golpe (tela, do atacante para o alvo) -> fator.
## Ex.: carapaça frontal do tanque (Issue #18).
var damage_scale: Callable

var _cooldowns: Dictionary = {}  # HitboxComponent.hit_key() -> segundos restantes
var _overlapping: Array[HitboxComponent] = []
var _shape: CollisionShape2D


static func of_team(t: HitboxComponent.Team) -> Array:
	return _registry[t]


func _enter_tree() -> void:
	(_registry[team] as Array).append(self)


func _exit_tree() -> void:
	(_registry[team] as Array).erase(self)


func _ready() -> void:
	monitoring = true
	monitorable = true
	_apply_layers()
	for c in get_children():
		if c is CollisionShape2D:
			_shape = c
			break
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)


func _apply_layers() -> void:
	collision_layer = 0
	collision_mask = 0
	var mine := HitboxComponent.LAYER_PLAYER_HURTBOX if team == HitboxComponent.Team.PLAYER \
		else HitboxComponent.LAYER_ENEMY_HURTBOX
	var enemy_hitbox := HitboxComponent.LAYER_ENEMY_HITBOX if team == HitboxComponent.Team.PLAYER \
		else HitboxComponent.LAYER_PLAYER_HITBOX
	set_collision_layer_value(mine, true)
	set_collision_mask_value(enemy_hitbox, true)


func _on_area_entered(area: Area2D) -> void:
	var hb := area as HitboxComponent
	if hb == null or hb.team == team:
		return
	if hb.repeat_interval < ONE_SHOT_INTERVAL:
		_overlapping.append(hb)
	_try_hit(hb)


func _on_area_exited(area: Area2D) -> void:
	var hb := area as HitboxComponent
	if hb != null:
		_overlapping.erase(hb)


func _physics_process(delta: float) -> void:
	for key in _cooldowns.keys():
		_cooldowns[key] -= delta
		if _cooldowns[key] <= 0.0:
			_cooldowns.erase(key)
	for hb in _overlapping.duplicate():
		if not is_instance_valid(hb):
			_overlapping.erase(hb)
		elif not _cooldowns.has(hb.hit_key()):
			_try_hit(hb)


## Pode receber dano agora (vivo, detectando, sem invulnerabilidade).
func can_be_hit() -> bool:
	return monitoring and health != null and not health.is_dead() and not health.invulnerable


## Centro da área de dano no mundo.
func center() -> Vector2:
	return _shape.global_position if _shape != null else global_position


## Raio da área de dano (CircleShape2D; outras formas usam o retângulo envolvente).
func radius() -> float:
	if _shape == null or _shape.shape == null:
		return 0.0
	var s := _shape.shape
	var k := absf(_shape.global_scale.x)
	if s is CircleShape2D:
		return (s as CircleShape2D).radius * k
	return s.get_rect().size.length() * 0.5 * k


## Aplica um ataque vindo de fora do sistema de áreas (projéteis). Retorna o dano aplicado ou null.
func receive(attack: Damage.Attack, direction: Vector2, source: Node, rng: RandomNumberGenerator) -> Damage:
	if not can_be_hit():
		return null
	var info := Damage.compute(attack, resistances, rng, direction, source)
	if damage_scale.is_valid():
		info.amount *= float(damage_scale.call(direction))
	info.amount = health.take_damage(info.amount, info.source)
	if info.amount <= 0.0:
		return null
	hurt.emit(info, null)
	return info


func _try_hit(hb: HitboxComponent) -> void:
	if health == null or _cooldowns.has(hb.hit_key()):
		return
	if hb.repeat_interval < ONE_SHOT_INTERVAL:
		_cooldowns[hb.hit_key()] = hb.repeat_interval
	if health.is_dead() or health.invulnerable:
		return
	var info := hb.make_damage(resistances, global_position)
	if damage_scale.is_valid():
		info.amount *= float(damage_scale.call(global_position - hb.global_position))
	info.amount = health.take_damage(info.amount, info.source)
	if info.amount > 0.0:
		hurt.emit(info, hb)
		hb.notify_hit(self)
