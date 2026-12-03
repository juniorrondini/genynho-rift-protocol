class_name HitboxComponent
extends Area2D
## Área que causa dano (ataque, projétil, contato). Detectada por HurtboxComponent da equipe oposta.
## Camadas de física: 5 = hitbox do jogador, 6 = hitbox inimiga, 7 = hurtbox do jogador,
## 8 = hurtbox inimiga (nomes em project.godot). A equipe define camada e máscara.

signal hit(hurtbox: HurtboxComponent)

enum Team { PLAYER, ENEMY }

const LAYER_PLAYER_HITBOX: int = 5
const LAYER_ENEMY_HITBOX: int = 6
const LAYER_PLAYER_HURTBOX: int = 7
const LAYER_ENEMY_HURTBOX: int = 8

@export var team: Team = Team.PLAYER:
	set(v):
		team = v
		_apply_layers()
@export var damage: float = 10.0
@export var knockback: float = 0.0
## Para dano contínuo (contato): intervalo mínimo entre acertos no mesmo alvo.
@export var repeat_interval: float = 0.5
@export var damage_type: Damage.Type = Damage.Type.ENERGY
@export_range(0.0, 1.0) var crit_chance: float = 0.0
@export var crit_mult: float = 1.5

var source: Node = null
## Multiplicador vindo de upgrades/talentos (1.0 = sem bônus).
var damage_mult: float = 1.0
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Incrementado a cada reuso (pool): a hurtbox trata cada disparo como uma hitbox nova.
var serial: int = 0


func hit_key() -> String:
	return "%d:%d" % [get_instance_id(), serial]


## Monta o dano contra um alvo (pipeline em Damage.compute).
func make_damage(resistances: Dictionary, target_pos: Vector2) -> Damage:
	var atk := Damage.Attack.new()
	atk.base = damage
	atk.type = damage_type
	atk.damage_mult = damage_mult
	atk.crit_chance = crit_chance
	atk.crit_mult = crit_mult
	atk.knockback = knockback
	return Damage.compute(atk, resistances, rng, target_pos - global_position,
		source if source != null else self)


func _ready() -> void:
	monitoring = false   # quem detecta é a hurtbox
	monitorable = true
	_apply_layers()


func _apply_layers() -> void:
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(LAYER_PLAYER_HITBOX if team == Team.PLAYER else LAYER_ENEMY_HITBOX, true)


func notify_hit(hurtbox: HurtboxComponent) -> void:
	hit.emit(hurtbox)
