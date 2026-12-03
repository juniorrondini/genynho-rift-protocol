class_name Enemy
extends CharacterBody2D
## Inimigo guiado por EnemyDef: persegue o jogador no plano isométrico, causa dano por contato,
## reage a acertos (flash, knockback, animação) e morre emitindo `EventBus.enemy_killed`.
## A IA completa por máquina de estados chega na Issue #18; aqui fica o comportamento base.

signal killed(enemy: Enemy)

const KNOCKBACK_DECAY: float = 900.0
const FLASH_TIME: float = 0.12

@export var definition: EnemyDef

var target: Node2D
var facing: String = "s"
var dead: bool = false
var _knock: Vector2 = Vector2.ZERO
var _lock_time: float = 0.0
var _ranged_cooldown: float = 0.5  # primeiro disparo após meio segundo
var _flash_tween: Tween

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var health: HealthComponent = $Health
@onready var hurtbox: HurtboxComponent = $Hurtbox
@onready var contact: HitboxComponent = $Contact


func _ready() -> void:
	add_to_group(&"enemies")
	collision_layer = 1 << 2          # enemies
	collision_mask = 1 | (1 << 2)     # world + enemies
	sprite.material = sprite.material.duplicate()  # flash por instância
	if definition != null:
		_apply_definition()
	hurtbox.hurt.connect(_on_hurt)
	health.died.connect(_on_died)
	contact.source = self
	_play("idle")


func _apply_definition() -> void:
	health.max_health = definition.max_health
	health.revive()
	contact.damage = definition.contact_damage
	sprite.sprite_frames = definition.sprite_frames
	sprite.offset = definition.sprite_offset
	($Collision as CollisionPolygon2D).polygon = Iso.ground_ellipse(definition.radius)
	if definition.light_color.a > 0.0:
		var l := GlowLight.make(Color(definition.light_color, 1.0), definition.light_color.a, 0.8)
		l.position = Vector2(0, -30)
		add_child(l)


func _physics_process(delta: float) -> void:
	if dead:
		return
	_lock_time = maxf(0.0, _lock_time - delta)
	if target == null or not is_instance_valid(target):
		target = get_tree().get_first_node_in_group(&"player") as Node2D
	var move := Vector2.ZERO
	if target != null:
		var to := target.global_position - global_position
		var flat := Vector2(to.x, to.y * 2.0)  # distância real no chão (desfaz o 2:1)
		if flat.length() > 10.0:
			var d := flat.normalized()
			move = Vector2(d.x, d.y * 0.5) * definition.move_speed
			facing = Iso.facing_from_screen(move, facing)
	_knock = _knock.move_toward(Vector2.ZERO, KNOCKBACK_DECAY * delta)
	_ranged_attack(delta)
	velocity = move + _knock
	move_and_slide()
	if _lock_time <= 0.0:
		_play("move" if move != Vector2.ZERO else "idle")


## Disparo à distância guiado por `EnemyDef.ranged_weapon` (Issue #17; IA de manter distância: #18).
func _ranged_attack(delta: float) -> void:
	var w := definition.ranged_weapon
	if w == null or target == null:
		return
	_ranged_cooldown = maxf(0.0, _ranged_cooldown - delta)
	if _ranged_cooldown > 0.0:
		return
	var to := target.global_position - global_position
	if Vector2(to.x, to.y * 2.0).length() > definition.ranged_range:
		return
	var pool := get_tree().get_first_node_in_group(ProjectilePool.GROUP) as ProjectilePool
	if pool == null:
		return
	pool.fire(global_position, to, w, self, HitboxComponent.Team.ENEMY)
	_ranged_cooldown = w.cooldown
	if _lock_time <= 0.0:
		_play("attack", true)
		_lock_time = 0.25


func _on_hurt(info: Damage, _hb: HitboxComponent) -> void:
	_knock += Vector2(info.knockback.x, info.knockback.y * 0.5)
	_flash()
	EventBus.damage_dealt.emit(global_position + Vector2(0, -60), info.amount, info.critical, false)
	if info.critical:
		EventBus.hit_stop_requested.emit(0.045)
	if not health.is_dead():
		_play("hurt", true)
		_lock_time = 0.22


func _flash() -> void:
	var mat := sprite.material as ShaderMaterial
	if _flash_tween != null:
		_flash_tween.kill()
	mat.set_shader_parameter(&"flash", 0.85)
	_flash_tween = create_tween()
	_flash_tween.tween_method(func(v: float) -> void: mat.set_shader_parameter(&"flash", v), 0.85, 0.0, FLASH_TIME)


func _on_died(_source: Node) -> void:
	dead = true
	velocity = Vector2.ZERO
	collision_layer = 0
	collision_mask = 0
	hurtbox.set_deferred(&"monitoring", false)
	contact.set_deferred(&"monitorable", false)
	EventBus.enemy_killed.emit(self, definition.xp_value if definition != null else 0)
	GameState.register_kill(definition.xp_value if definition != null else 0)
	killed.emit(self)
	_play("death", true)
	await sprite.animation_finished
	var tw := create_tween()
	tw.tween_property(self, ^"modulate:a", 0.0, 0.35)
	await tw.finished
	queue_free()


func _play(anim: String, restart: bool = false) -> void:
	var key := "%s_%s" % [anim, facing]
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(key):
		return
	if sprite.animation != key or restart:
		sprite.play(key)
		if restart:
			sprite.frame = 0
