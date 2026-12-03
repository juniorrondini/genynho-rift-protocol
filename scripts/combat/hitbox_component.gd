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

var source: Node = null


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
