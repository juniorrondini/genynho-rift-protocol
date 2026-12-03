class_name HurtboxComponent
extends Area2D
## Área que recebe dano. Detecta HitboxComponent da equipe oposta e aplica o dano no
## HealthComponent ligado. Dano contínuo respeita `repeat_interval` por hitbox.
## Hitboxes de acerto único (projéteis) só acertam ao entrar: um projétil devolvido ao pool não
## emite `area_exited`, e mantê-lo na lista fazia o próximo disparo acertar o alvo antigo.

const ONE_SHOT_INTERVAL: float = 10.0

signal hurt(info: Damage, hitbox: HitboxComponent)

@export var team: HitboxComponent.Team = HitboxComponent.Team.PLAYER:
	set(v):
		team = v
		_apply_layers()
@export var health: HealthComponent
## Resistências por tipo (Damage.Type -> fração; negativo = fraqueza).
@export var resistances: Dictionary = {}

var _cooldowns: Dictionary = {}  # HitboxComponent.hit_key() -> segundos restantes
var _overlapping: Array[HitboxComponent] = []


func _ready() -> void:
	monitoring = true
	monitorable = true
	_apply_layers()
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


func _try_hit(hb: HitboxComponent) -> void:
	if health == null or _cooldowns.has(hb.hit_key()):
		return
	if hb.repeat_interval < ONE_SHOT_INTERVAL:
		_cooldowns[hb.hit_key()] = hb.repeat_interval
	if health.is_dead() or health.invulnerable:
		return
	var info := hb.make_damage(resistances, global_position)
	info.amount = health.take_damage(info.amount, info.source)
	if info.amount > 0.0:
		hurt.emit(info, hb)
		hb.notify_hit(self)
