class_name HealthComponent
extends Node
## Vida de uma entidade. Só lógica: a apresentação (barra, flash, número de dano) escuta os sinais.

signal damaged(amount: float, source: Node)
signal healed(amount: float)
signal died(source: Node)
signal changed(current: float, maximum: float)

@export var max_health: float = 100.0:
	set(v):
		max_health = maxf(1.0, v)
		health = minf(health, max_health)
## Enquanto verdadeiro, take_damage é ignorado (dash, i-frames, cutscenes).
@export var invulnerable: bool = false

var health: float = 100.0
var _dead: bool = false


func _ready() -> void:
	health = max_health


## Aplica dano; retorna o dano efetivamente aplicado (0 se ignorado).
func take_damage(amount: float, source: Node = null) -> float:
	if _dead or invulnerable or amount <= 0.0:
		return 0.0
	var applied := minf(amount, health)
	health -= applied
	damaged.emit(applied, source)
	changed.emit(health, max_health)
	if health <= 0.0:
		_dead = true
		died.emit(source)
	return applied


## Cura; retorna o quanto curou (limitado à vida máxima). Mortos não curam.
func heal(amount: float) -> float:
	if _dead or amount <= 0.0:
		return 0.0
	var applied := minf(amount, max_health - health)
	if applied <= 0.0:
		return 0.0
	health += applied
	healed.emit(applied)
	changed.emit(health, max_health)
	return applied


## Restaura a entidade (reuso por pooling ou nova run).
func revive(fraction: float = 1.0) -> void:
	_dead = false
	health = max_health * clampf(fraction, 0.01, 1.0)
	changed.emit(health, max_health)


func is_dead() -> bool:
	return _dead


func ratio() -> float:
	return health / max_health
