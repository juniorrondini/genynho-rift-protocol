class_name Projectile
extends HitboxComponent
## Projétil reutilizável (pool em ProjectilePool). Move-se em linha reta no espaço de tela,
## atravessa `pierce` alvos e é devolvido ao pool ao acertar, ao fim do alcance ou da vida.

signal finished(projectile: Projectile, hit_something: bool)

var velocity: Vector2 = Vector2.ZERO
var pierce_left: int = 0
var travel_left: float = 0.0
var active: bool = false

@onready var visual: AnimatedSprite2D = $Visual


func _ready() -> void:
	super._ready()
	repeat_interval = 999.0  # cada projétil acerta o mesmo alvo uma vez
	hit.connect(_on_hit)


## Dispara a partir de `origin` na direção de tela `dir` com os dados da arma.
func launch(origin: Vector2, dir: Vector2, weapon: WeaponDef, shooter: Node, shooter_team: Team) -> void:
	global_position = origin
	serial += 1
	team = shooter_team
	source = shooter
	damage = weapon.damage
	knockback = weapon.knockback
	velocity = dir.normalized() * weapon.projectile_speed
	pierce_left = weapon.pierce
	travel_left = weapon.range_px
	if visual != null:
		visual.rotation = velocity.angle()  # só o visual gira: colisão e Y-sort ficam no chão
	active = true
	visible = true
	set_deferred("monitorable", true)
	set_physics_process(true)
	if visual != null:
		visual.play(&"fly")


func _physics_process(delta: float) -> void:
	if not active:
		return
	var step := velocity * delta
	global_position += step
	travel_left -= step.length()
	if travel_left <= 0.0:
		_finish(false)


func _on_hit(_hurtbox: HurtboxComponent) -> void:
	if not active:
		return
	if pierce_left > 0:
		pierce_left -= 1
		return
	_finish(true)


func _finish(hit_something: bool) -> void:
	active = false
	visible = false
	set_deferred("monitorable", false)
	set_physics_process(false)
	finished.emit(self, hit_something)
