class_name Enemy
extends CharacterBody2D
## Inimigo guiado por EnemyDef com máquina de estados (Issue #18):
##   IDLE -> CHASE -> WINDUP (telegraph no chão) -> ATTACK -> RECOVER -> CHASE
##   STUNNED ao ser atingido (exceto super armor na preparação/ataque); DEAD ao morrer.
## Arquétipos: perseguidor (bote curto), tanque (investida em linha, carapaça frontal) e à
## distância (mantém faixa de distância, dispara `ranged_weapon`).
## Movimento cinemático pela Horde (campo de fluxo + separação + células livres), sem física de
## corpo: a colisão corpo a corpo da horda era o gargalo medido (`docs/PERFORMANCE.md`).
## Sem Horde (testes, telas simples) persegue em linha reta.

signal killed(enemy: Enemy)
signal state_changed(from: State, to: State)

enum State { IDLE, CHASE, WINDUP, ATTACK, RECOVER, STUNNED, DEAD }

const KNOCKBACK_DECAY: float = 900.0
const FLASH_TIME: float = 0.12
const ARCH := EnemyDef.Archetype
## Folga além do próprio raio em que o inimigo para de avançar sobre o alvo (corpo do jogador):
## sem isso a horda inteira empurra para o centro e se compacta num ponto.
const ARRIVE_MARGIN: float = 36.0

@export var definition: EnemyDef

var target: Node2D
var facing: String = "s"
var dead: bool = false
var state: State = State.IDLE
## Índice nos arrays da Horde (atualizado por ela a cada tick).
var horde_slot: int = -1
## Fração do recuo recebido (afixo Blindado reduz, #27).
var knock_scale: float = 1.0
## Afixos ativos do elite (null se não houver).
var elite_affixes: EliteAffixes
var _state_time: float = 0.0
var _attack_cd: float = 0.6
var _lock_dir: Vector2 = Vector2.RIGHT   # direção de tela travada na preparação
var _heading: Vector2 = Vector2.DOWN     # direção de tela para onde o corpo aponta
var _desired: Vector2 = Vector2.ZERO     # velocidade decidida no último "pensar"
var _knock: Vector2 = Vector2.ZERO
var _flash_tween: Tween
## Duração da dissolução depois da animação de morte (#43).
const DISSOLVE_TIME: float = 0.45
static var _noise_tex: Texture2D
var _squash_tween: Tween
var _horde: Horde
var _telegraph: Telegraph
var _path: Array[Vector2i] = []   # caminho individual (A*), sem a célula atual
var _repath_left: float = 0.0
var _anim: String = ""      # última animação tocada (sem direção) ...
var _anim_facing: String = ""  # ... e a direção dela

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var health: HealthComponent = $Health
@onready var hurtbox: HurtboxComponent = $Hurtbox
@onready var contact: HitboxComponent = $Contact


func _ready() -> void:
	add_to_group(&"enemies")
	# sem física de corpo: a horda move por células livres e separa por grade espacial
	collision_layer = 0
	collision_mask = 0
	($Collision as CollisionPolygon2D).disabled = true
	sprite.material = sprite.material.duplicate()  # flash por instância
	if definition != null:
		_apply_definition()
	hurtbox.hurt.connect(_on_hurt)
	hurtbox.damage_scale = _frontal_scale
	health.died.connect(_on_died)
	contact.source = self
	_telegraph = Telegraph.new()
	add_child(_telegraph)
	_horde = get_tree().get_first_node_in_group(Horde.GROUP) as Horde
	if _horde != null:
		_horde.register(self)
	_play("idle")


func _exit_tree() -> void:
	if _horde != null:
		_horde.unregister(self)


func _apply_definition() -> void:
	health.max_health = definition.max_health
	health.revive()
	contact.damage = definition.contact_damage
	sprite.sprite_frames = definition.sprite_frames
	sprite.offset = definition.sprite_offset
	var sm := sprite.material as ShaderMaterial
	sm.set_shader_parameter(&"hue_shift", deg_to_rad(definition.hue_shift_deg))
	sm.set_shader_parameter(&"saturation", definition.saturation)
	($Collision as CollisionPolygon2D).polygon = Iso.ground_ellipse(definition.radius)
	var hurt_shape := ($Hurtbox/Shape as CollisionShape2D)
	hurt_shape.shape = hurt_shape.shape.duplicate()
	(hurt_shape.shape as CircleShape2D).radius = definition.hurt_radius
	hurtbox.position = Vector2(0, -definition.hurt_height)
	($Shadow as Sprite2D).scale = Vector2.ONE * 0.7 * definition.radius / 26.0   # 26 = slime
	sprite.scale = Vector2.ONE * definition.visual_scale
	if definition.elite:
		_add_elite_aura()
		if not definition.affixes.is_empty():
			elite_affixes = EliteAffixes.attach(self, definition.affixes)
	if definition.light_color.a > 0.0:
		var l := GlowLight.make(Color(definition.light_color, 1.0), definition.light_color.a, 0.8)
		l.position = Vector2(0, -30)
		add_child(l)


## Aura de elite no chão (rift, ART_DIRECTION): anel animado + luz magenta.
func _add_elite_aura() -> void:
	var aura := AnimatedSprite2D.new()
	aura.name = "EliteAura"
	aura.sprite_frames = _elite_frames()
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	aura.material = mat
	aura.z_as_relative = false
	aura.z_index = -9   # no chão, sob as entidades
	aura.scale = Vector2.ONE * definition.radius / 42.0   # largura ≈ 5,3 × raio (2,6 × o corpo)
	aura.visibility_layer |= GlowLight.LIGHT_LAYER
	add_child(aura)
	aura.play(&"loop")
	var l := GlowLight.make(Color("#FF2BD6"), 0.7, 1.2)
	l.position = Vector2(0, -10)
	add_child(l)


static var _aura_frames: SpriteFrames


static func _elite_frames() -> SpriteFrames:
	if _aura_frames == null:
		var tex: Texture2D = load("res://assets/effects/elite_aura.png")
		_aura_frames = SpriteFrames.new()
		_aura_frames.remove_animation(&"default")
		_aura_frames.add_animation(&"loop")
		_aura_frames.set_animation_speed(&"loop", 10.0)
		_aura_frames.set_animation_loop(&"loop", true)
		for f in 8:
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(f * 224, 0, 224, 112)
			_aura_frames.add_frame(&"loop", at)
	return _aura_frames


func body_radius() -> float:
	return definition.radius if definition != null else 26.0


# ------------------------------------------------------------------ ciclo
func _physics_process(delta: float) -> void:
	if dead:
		return
	_state_time += delta
	_attack_cd = maxf(0.0, _attack_cd - delta)
	if target == null or not is_instance_valid(target):
		target = get_tree().get_first_node_in_group(&"player") as Node2D
	if _horde == null or _horde.should_think(self, Engine.get_physics_frames()):
		_think()
	_knock = _knock.move_toward(Vector2.ZERO, KNOCKBACK_DECAY * delta)
	var v := _desired + _knock
	if _horde != null and state != State.ATTACK:
		v += _horde.separation(self)
	velocity = v
	var motion := v * delta
	if motion.length_squared() > 0.0025:   # parado (encostado no alvo): não mexe na transformação
		if _horde != null:
			global_position = _horde.constrain(global_position, motion)
		else:
			global_position += motion
	_update_animation()


## Decide estado e velocidade desejada. Escalonado pela Horde para inimigos distantes.
func _think() -> void:
	match state:
		State.IDLE:
			_desired = Vector2.ZERO
			if target != null and _ground_distance() <= definition.aggro_range:
				_enter(State.CHASE)
		State.CHASE:
			_desired = _chase_velocity()
			if _attack_cd <= 0.0 and _can_start_attack():
				_enter(State.WINDUP)
		State.WINDUP:
			_desired = Vector2.ZERO
			if _state_time >= definition.windup_time:
				_enter(State.ATTACK)
		State.ATTACK:
			if definition.archetype == ARCH.RANGED:
				_desired = Vector2.ZERO
			else:
				_desired = _to_speed(_lock_dir, definition.move_speed * definition.attack_speed_mult)
			if _state_time >= definition.attack_time:
				_enter(State.RECOVER)
		State.RECOVER:
			_desired = _chase_velocity() * 0.3
			if _state_time >= definition.recover_time:
				_enter(State.CHASE)
		State.STUNNED:
			_desired = Vector2.ZERO
			if _state_time >= definition.stun_time:
				_enter(State.CHASE)


func _enter(next: State) -> void:
	var prev := state
	if prev == State.ATTACK:
		contact.damage = definition.contact_damage
	if prev == State.WINDUP and next != State.ATTACK:
		_telegraph.cancel()
	state = next
	_state_time = 0.0
	match next:
		State.WINDUP:
			_begin_windup()
		State.ATTACK:
			_telegraph.cancel()
			_begin_attack()
		State.RECOVER:
			_attack_cd = definition.attack_cooldown
	state_changed.emit(prev, next)


# ------------------------------------------------------------------ comportamento
func _chase_velocity() -> Vector2:
	if target == null:
		return Vector2.ZERO
	var to := target.global_position - global_position
	if definition.archetype != ARCH.RANGED and _ground_distance() <= definition.radius + ARRIVE_MARGIN:
		return Vector2.ZERO
	var dir := _path_direction() if _horde != null else to.normalized()
	if definition.archetype == ARCH.RANGED:
		var d := _ground_distance()
		if d < definition.keep_min:
			dir = -to.normalized()           # recua
		elif d <= definition.keep_max:
			var side := 1.0 if get_instance_id() % 2 == 0 else -1.0
			return _to_speed(Vector2(-to.y, to.x).normalized() * side, definition.move_speed * 0.45)  # circula
	return _to_speed(dir, definition.move_speed)


## Direção de navegação: campo de fluxo da horda, ou caminho A* próprio (`individual_path`).
func _path_direction() -> Vector2:
	if not definition.individual_path or _horde.grid == null:
		return _horde.flow_direction(global_position)
	var g := _horde.grid
	_repath_left -= get_physics_process_delta_time()
	if _repath_left <= 0.0 or _path.is_empty():
		_repath_left = definition.repath_interval
		_path = g.find_path(g.cell_of(global_position), g.cell_of(target.global_position))
		if not _path.is_empty():
			_path.remove_at(0)   # a célula atual
	var here := g.cell_of(global_position)
	while not _path.is_empty() and _path[0] == here:
		_path.remove_at(0)
	if _path.size() <= 1:
		return (target.global_position - global_position).normalized()
	return (g.center_of(_path[0]) - global_position).normalized()


func _can_start_attack() -> bool:
	if target == null:
		return false
	var d := _ground_distance()
	match definition.archetype:
		ARCH.RANGED:
			return definition.ranged_weapon != null and d <= definition.ranged_range
		_:
			return d <= definition.attack_range


func _begin_windup() -> void:
	_lock_dir = (target.global_position - global_position).normalized()
	_heading = _lock_dir
	facing = Iso.facing_from_screen(_lock_dir, facing)
	var dash := definition.move_speed * definition.attack_speed_mult * definition.attack_time
	match definition.archetype:
		ARCH.CHASER:
			var land := global_position + _to_speed(_lock_dir, dash)
			_telegraph.show_circle(land, definition.radius * 2.4, definition.windup_time)
		ARCH.TANK:
			_telegraph.show_line(global_position, _lock_dir, dash + definition.radius, definition.radius * 2.2, definition.windup_time)
		ARCH.RANGED:
			_telegraph.show_line(global_position, _lock_dir, 220.0, 34.0, definition.windup_time)
	if _has_anim("windup"):
		_play("windup", true)   # antecipação pintada na arte (#19)
	else:
		# sem arte de preparação: achata e estica (squash & stretch)
		if _squash_tween != null:
			_squash_tween.kill()
		_squash_tween = create_tween()
		_squash_tween.tween_property(sprite, ^"scale", Vector2(1.14, 0.86), definition.windup_time * 0.8)
		_play("idle", true)


func _begin_attack() -> void:
	if _squash_tween != null:
		_squash_tween.kill()
	_squash_tween = create_tween()
	_squash_tween.tween_property(sprite, ^"scale", Vector2.ONE, 0.12)
	_play("attack", true)
	if definition.archetype == ARCH.RANGED:
		var pool := get_tree().get_first_node_in_group(ProjectilePool.GROUP) as ProjectilePool
		if pool != null and definition.ranged_weapon != null:
			pool.fire(global_position, _lock_dir, definition.ranged_weapon, self, HitboxComponent.Team.ENEMY)
	else:
		contact.damage = definition.contact_damage * definition.attack_contact_mult


## Carapaça: golpes vindos da frente (atacante à frente do corpo) sofrem `frontal_resist`.
func _frontal_scale(hit_direction: Vector2) -> float:
	if definition == null or definition.frontal_resist <= 0.0 or hit_direction == Vector2.ZERO:
		return 1.0
	return 1.0 - definition.frontal_resist if hit_direction.normalized().dot(_heading) < -0.3 else 1.0


## Velocidade de tela com `speed` px/s medidos no chão, na direção de tela `dir`.
static func _to_speed(dir: Vector2, speed: float) -> Vector2:
	var flat := Vector2(dir.x, dir.y * 2.0)
	if flat.length_squared() < 0.0001:
		return Vector2.ZERO
	flat = flat.normalized()
	return Vector2(flat.x, flat.y * 0.5) * speed


func _ground_distance() -> float:
	var to := target.global_position - global_position
	return Vector2(to.x, to.y * 2.0).length()


func _update_animation() -> void:
	match state:
		State.CHASE, State.RECOVER, State.IDLE:
			if _desired.length_squared() > 1.0:
				_heading = _desired.normalized()
				facing = Iso.facing_from_screen(_desired, facing)
				_play("move")
			else:
				_play("idle")
		State.ATTACK:
			if definition.archetype == ARCH.RANGED:
				facing = Iso.facing_from_screen(_lock_dir, facing)


# ------------------------------------------------------------------ dano e morte
## Puxão externo (Singularidade, #26): soma ao empurrão, que decai como o knockback.
func pull(v: Vector2) -> void:
	if not dead:
		_knock += v * knock_scale


func _on_hurt(info: Damage, _hb: HitboxComponent) -> void:
	var armored := definition.super_armor and (state == State.WINDUP or state == State.ATTACK)
	_knock += Vector2(info.knockback.x, info.knockback.y * 0.5) * (0.3 if armored else 1.0) * knock_scale
	_flash()
	EventBus.damage_dealt.emit(global_position + Vector2(0, -60), info.amount, info.critical, false)
	EventBus.enemy_hit.emit(self, info)
	if info.critical:
		EventBus.hit_stop_requested.emit(0.045)
	if not health.is_dead() and not armored:
		if state == State.WINDUP or state == State.ATTACK:
			_attack_cd = definition.attack_cooldown * 0.5   # interrompido: tenta de novo mais cedo
		_enter(State.STUNNED)
		_play("hurt", true)


func _flash() -> void:
	var mat := sprite.material as ShaderMaterial
	if _flash_tween != null:
		_flash_tween.kill()
	mat.set_shader_parameter(&"flash", 0.85)
	_flash_tween = create_tween()
	_flash_tween.tween_method(func(v: float) -> void: mat.set_shader_parameter(&"flash", v), 0.85, 0.0, FLASH_TIME)


func _on_died(source: Node) -> void:
	dead = true
	set_meta(&"killer", source)   # passivas (#25) distinguem o próprio dano
	_telegraph.cancel()
	var prev := state
	state = State.DEAD
	state_changed.emit(prev, State.DEAD)
	velocity = Vector2.ZERO
	if _horde != null:
		_horde.unregister(self)
	hurtbox.set_deferred(&"monitoring", false)
	contact.set_deferred(&"monitorable", false)
	EventBus.enemy_killed.emit(self, definition.xp_value if definition != null else 0)
	GameState.register_kill(definition.xp_value if definition != null else 0, definition != null and definition.elite)
	killed.emit(self)
	sprite.scale = Vector2.ONE
	_play("death", true)
	await sprite.animation_finished
	# dissolve com borda do Rift (#43) em vez de só sumir
	var mat := sprite.material as ShaderMaterial
	mat.set_shader_parameter(&"dissolve_noise", dissolve_noise())
	var tw := create_tween()
	tw.tween_method(func(v: float) -> void: mat.set_shader_parameter(&"dissolve", v), 0.0, 1.0, DISSOLVE_TIME)
	await tw.finished
	queue_free()


## Ruído contínuo (sem emenda) da dissolução, gerado uma vez e compartilhado.
static func dissolve_noise() -> Texture2D:
	if _noise_tex == null:
		var n := FastNoiseLite.new()
		n.seed = 4310
		n.frequency = 0.06
		n.fractal_octaves = 3
		var img := n.get_seamless_image(128, 128)
		_noise_tex = ImageTexture.create_from_image(img)
	return _noise_tex


func _has_anim(anim: String) -> bool:
	return sprite.sprite_frames != null and sprite.sprite_frames.has_animation("%s_%s" % [anim, facing])


func _play(anim: String, restart: bool = false) -> void:
	# chamado todo tick: só monta o nome quando algo mudou (horda de 200 = 200 strings por tick)
	if not restart and anim == _anim and facing == _anim_facing:
		return
	_anim = anim
	_anim_facing = facing
	var key := "%s_%s" % [anim, facing]
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(key):
		return
	if sprite.animation != key or restart:
		sprite.play(key)
		if restart:
			sprite.frame = 0
