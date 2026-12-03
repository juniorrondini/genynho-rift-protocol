class_name HealthComponent
extends Node
## Vida de uma entidade. Só lógica: a apresentação (barra, flash, número de dano) escuta os sinais.

signal damaged(amount: float, source: Node)
signal healed(amount: float)
signal died(source: Node)
signal changed(current: float, maximum: float)
## Escudo (#23): absorve dano antes da vida; muda por `shield_changed`.
signal shield_changed(current: float, maximum: float)
signal shield_absorbed(amount: float, source: Node)

@export var max_health: float = 100.0:
	set(v):
		max_health = maxf(1.0, v)
		health = minf(health, max_health)
## Enquanto verdadeiro, take_damage é ignorado (dash, i-frames, cutscenes).
@export var invulnerable: bool = false

var health: float = 100.0
var _dead: bool = false
var max_shield: float = 0.0:
	set(v):
		max_shield = maxf(0.0, v)
		if shield > max_shield:
			shield = max_shield
		shield_changed.emit(shield, max_shield)
var shield: float = 0.0


func _ready() -> void:
	health = max_health


## Aplica dano; retorna o dano efetivamente aplicado (0 se ignorado).
func take_damage(amount: float, source: Node = null) -> float:
	if _dead or invulnerable or amount <= 0.0:
		return 0.0
	if shield > 0.0:
		var absorbed := minf(shield, amount)
		shield -= absorbed
		amount -= absorbed
		shield_absorbed.emit(absorbed, source)
		shield_changed.emit(shield, max_shield)
		if amount <= 0.0:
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


## Recarrega o escudo até o máximo; retorna o quanto subiu.
func restore_shield(amount: float) -> float:
	var add := minf(amount, max_shield - shield)
	if add <= 0.0 or _dead:
		return 0.0
	shield += add
	shield_changed.emit(shield, max_shield)
	return add


## Restaura a entidade (reuso por pooling ou nova run).
func revive(fraction: float = 1.0) -> void:
	_dead = false
	health = max_health * clampf(fraction, 0.01, 1.0)
	changed.emit(health, max_health)


func is_dead() -> bool:
	return _dead


func ratio() -> float:
	return health / max_health
