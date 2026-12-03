class_name ProjectilePool
extends Node2D
## Pool de projéteis (sem alocação durante o combate). Fica no nó World (Y-sort) da tela.
## Ao terminar, um projétil que acertou ou chegou ao fim gera o impacto pintado.

const GROUP: StringName = &"projectile_pool"
const PROJECTILE_SCENE := preload("res://scenes/combat/projectile.tscn")
const IMPACT_SCENE := preload("res://scenes/combat/impact.tscn")

@export var prewarm: int = 64

var _free: Array[Projectile] = []
var _impacts: Array[AnimatedSprite2D] = []
var active_count: int = 0


func _ready() -> void:
	add_to_group(GROUP)
	for i in prewarm:
		_free.append(_make())


func _make() -> Projectile:
	var p: Projectile = PROJECTILE_SCENE.instantiate()
	add_child(p)
	p.active = false
	p.visible = false
	p.monitorable = false
	p.set_physics_process(false)
	p.finished.connect(_on_finished)
	return p


func fire(origin: Vector2, dir: Vector2, weapon: WeaponDef, shooter: Node, team: HitboxComponent.Team) -> Projectile:
	var p: Projectile = _free.pop_back() if not _free.is_empty() else _make()
	p.launch(origin, dir, weapon, shooter, team)
	active_count += 1
	return p


func _on_finished(p: Projectile, _hit: bool) -> void:
	active_count -= 1
	_spawn_impact(p.global_position)
	_free.append(p)


func _spawn_impact(pos: Vector2) -> void:
	var fx: AnimatedSprite2D = null
	for f in _impacts:
		if not f.visible:
			fx = f
			break
	if fx == null:
		fx = IMPACT_SCENE.instantiate()
		fx.animation_finished.connect(func() -> void: fx.visible = false)
		add_child(fx)
		_impacts.append(fx)
	fx.global_position = pos
	fx.visible = true
	fx.play(&"burst")
	fx.frame = 0


func free_count() -> int:
	return _free.size()
