class_name BossController
extends CharacterBody2D
## Framework de chefes (Issue #28): fases por fração de vida, sequenciador de padrões com pesos,
## recarga e alcance, ciclo WINDUP (telegraph) → ACTIVE → RECOVER, transição de fase invulnerável,
## combos (`BossPattern.chain_to`), dano recebido por fase (`BossPhase.damage_taken_mult`).
## O comportamento de cada padrão fica no script do chefe (ganchos `_on_*`), os números nos dados.
##   INTRO → IDLE (persegue) → WINDUP → ACTIVE → RECOVER → IDLE …;  TRANSITION ao cruzar uma fase;
##   DEAD ao morrer (`EventBus.boss_defeated` e sinal `defeated` ao fim da animação).

signal phase_changed(index: int)
signal pattern_started(pattern: BossPattern)
signal defeated

enum State { INTRO, IDLE, WINDUP, ACTIVE, RECOVER, TRANSITION, DEAD }

const FLASH_TIME: float = 0.1
const INTRO_TIME: float = 1.8

@export var definition: BossDef

var state: State = State.INTRO
var phase: int = 0
var pattern: BossPattern
var target: Node2D
var dead: bool = false
var facing: String = "s"
var rng := RandomNumberGenerator.new()
## id -> segundos restantes de recarga
var cooldowns: Dictionary = {}
## Histórico de padrões iniciados (testes e depuração).
var history: Array[StringName] = []
var _t: float = 0.0
var _last_id: StringName = &""
var _queued: StringName = &""
var _flash_tween: Tween

var sprite: AnimatedSprite2D
var health: HealthComponent
var hurtbox: HurtboxComponent
var contact: HitboxComponent


func _ready() -> void:
	add_to_group(&"enemies")
	add_to_group(&"boss")
	collision_layer = 0
	collision_mask = 1   # mundo: não atravessa paredes
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	_build()
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	hurtbox.hurt.connect(func(info: Damage, _hb: HitboxComponent) -> void:
		_flash()
		EventBus.damage_dealt.emit(global_position + Vector2(0, -definition.hurt_height - 40), info.amount, info.critical, false))
	hurtbox.damage_scale = func(_dir: Vector2) -> float: return current_phase().damage_taken_mult
	health.invulnerable = true   # na entrada
	EventBus.boss_spawned.emit(self)
	EventBus.boss_health_changed.emit(health.health, health.max_health)
	_enter(State.INTRO)
	_play("idle")


func _build() -> void:
	var sh := Sprite2D.new()
	sh.name = "Shadow"
	sh.texture = load("res://assets/effects/shadow_soft.png")
	sh.modulate = Color(1, 1, 1, 0.9)
	sh.scale = Vector2.ONE * definition.radius / 26.0 * 0.7
	add_child(sh)
	sprite = AnimatedSprite2D.new()
	sprite.name = "Sprite"
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/hit_flash.gdshader")
	mat.set_shader_parameter(&"flash", 0.0)
	mat.set_shader_parameter(&"flash_color", Color.WHITE)
	mat.set_shader_parameter(&"hue_shift", deg_to_rad(definition.hue_shift_deg))
	mat.set_shader_parameter(&"saturation", definition.saturation)
	sprite.material = mat
	sprite.sprite_frames = definition.sprite_frames
	sprite.offset = definition.sprite_offset
	sprite.scale = Vector2.ONE * definition.visual_scale
	add_child(sprite)
	var col := CollisionPolygon2D.new()
	col.polygon = Iso.ground_ellipse(definition.radius * 0.6)
	add_child(col)
	health = HealthComponent.new()
	health.name = "Health"
	health.max_health = definition.max_health
	add_child(health)
	health.revive()
	hurtbox = HurtboxComponent.new()
	hurtbox.name = "Hurtbox"
	hurtbox.team = HitboxComponent.Team.ENEMY
	hurtbox.health = health
	hurtbox.position = Vector2(0, -definition.hurt_height)
	var hs := CollisionShape2D.new()
	var hc := CircleShape2D.new()
	hc.radius = definition.hurt_radius
	hs.shape = hc
	hurtbox.add_child(hs)
	add_child(hurtbox)
	contact = HitboxComponent.new()
	contact.name = "Contact"
	contact.team = HitboxComponent.Team.ENEMY
	contact.damage = definition.contact_damage
	contact.repeat_interval = 0.8
	contact.source = self
	contact.position = Vector2(0, -24)
	var cs := CollisionShape2D.new()
	var cc := CircleShape2D.new()
	cc.radius = definition.radius * 0.7
	cs.shape = cc
	contact.add_child(cs)
	add_child(contact)


func current_phase() -> BossPhase:
	return definition.phases[phase]


func fraction() -> float:
	return health.health / maxf(health.max_health, 1.0)


# ------------------------------------------------------------------ máquina de estados
func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	if target == null or not is_instance_valid(target):
		target = get_tree().get_first_node_in_group(&"player") as Node2D
	for id: StringName in cooldowns.keys():
		cooldowns[id] = maxf(0.0, float(cooldowns[id]) - delta)
	_t += delta
	velocity = Vector2.ZERO
	match state:
		State.INTRO:
			if _t >= INTRO_TIME:
				health.invulnerable = false
				_enter(State.IDLE)
		State.IDLE:
			_chase()
			if _t >= current_phase().idle_between or _queued != &"":
				var p := pick_pattern(ground_distance_to_target())
				if p != null:
					_start(p)
		State.WINDUP:
			_face_target()
			if _t >= pattern.windup:
				_enter(State.ACTIVE)
				_on_active(pattern)
		State.ACTIVE:
			_on_active_tick(pattern, delta)
			if _t >= pattern.active:
				_on_end(pattern)
				_enter(State.RECOVER)
				_play("idle")
		State.RECOVER:
			if _t >= pattern.recover * current_phase().recover_mult:
				_queued = pattern.chain_to
				_enter(State.IDLE)
		State.TRANSITION:
			if _t >= definition.transition_time:
				health.invulnerable = false
				_enter(State.IDLE)
	move_and_slide()


## Escolhe o próximo padrão da fase atual: combo enfileirado primeiro; senão sorteio ponderado
## entre os que estão fora de recarga, no alcance e diferentes do último (se houver outro).
func pick_pattern(dist: float) -> BossPattern:
	var pool := current_phase().patterns
	if _queued != &"":
		var q := _queued
		_queued = &""
		for p in pool:
			if p.id == q:
				return p
	var options: Array[BossPattern] = []
	for p in pool:
		if float(cooldowns.get(p.id, 0.0)) <= 0.0 and p.in_range(dist):
			options.append(p)
	if options.size() > 1:
		options = options.filter(func(p: BossPattern) -> bool: return p.id != _last_id)
	if options.is_empty():
		return null
	var total := 0.0
	for p in options:
		total += p.weight
	var roll := rng.randf() * total
	for p in options:
		roll -= p.weight
		if roll < 0.0:
			return p
	return options.back()


func _start(p: BossPattern) -> void:
	pattern = p
	_last_id = p.id
	cooldowns[p.id] = p.cooldown
	history.append(p.id)
	_face_target()
	_enter(State.WINDUP)
	pattern_started.emit(p)
	_on_windup(p)


func _enter(s: State) -> void:
	state = s
	_t = 0.0


func _chase() -> void:
	if target == null:
		return
	var to := target.global_position - global_position
	var ground := Vector2(to.x, to.y * 2.0)
	if ground.length() > definition.radius + 120.0:
		var dir := ground.normalized()
		velocity = Vector2(dir.x, dir.y * 0.5) * definition.move_speed * current_phase().move_speed_mult
		facing = Iso.facing_from_screen(velocity, facing)
		_play("move")
	else:
		_play("idle")


func _face_target() -> void:
	if target != null:
		facing = Iso.facing_from_screen(target.global_position - global_position, facing)


func ground_distance_to_target() -> float:
	if target == null:
		return INF
	var to := target.global_position - global_position
	return Vector2(to.x, to.y * 2.0).length()


## Direção de tela até o alvo (normalizada).
func dir_to_target() -> Vector2:
	if target == null:
		return Vector2.DOWN
	return (target.global_position - global_position).normalized()


# ------------------------------------------------------------------ vida e fases
func _on_damaged(_amount: float, _source: Node) -> void:
	EventBus.boss_health_changed.emit(health.health, health.max_health)
	var want := definition.phase_index_for(fraction())
	if want > phase and not health.is_dead():
		# atravessa as fases em ordem, mesmo que um golpe pule uma delas
		while phase < want:
			phase += 1
			phase_changed.emit(phase)
			EventBus.boss_phase_changed.emit(phase, current_phase().name)
			_on_phase(phase)
		_queued = &""
		if state == State.WINDUP or state == State.ACTIVE:
			_on_cancel(pattern)
		health.invulnerable = true
		_enter(State.TRANSITION)
		_play("hurt", true)
		EventBus.screen_shake_requested.emit(10.0, 0.5)


func _on_died(_source: Node) -> void:
	dead = true
	if state == State.WINDUP or state == State.ACTIVE:
		_on_cancel(pattern)
	_enter(State.DEAD)
	hurtbox.set_deferred(&"monitoring", false)
	contact.set_deferred(&"monitorable", false)
	EventBus.boss_health_changed.emit(0.0, health.max_health)
	EventBus.boss_defeated.emit(self)
	EventBus.screen_shake_requested.emit(14.0, 0.9)
	_play("death", true)
	if sprite.sprite_frames != null and sprite.sprite_frames.has_animation("death_%s" % facing):
		await sprite.animation_finished
	defeated.emit()


func _flash() -> void:
	var mat := sprite.material as ShaderMaterial
	if _flash_tween != null:
		_flash_tween.kill()
	mat.set_shader_parameter(&"flash", 0.6)
	_flash_tween = create_tween()
	_flash_tween.tween_method(func(v: float) -> void: mat.set_shader_parameter(&"flash", v), 0.6, 0.0, FLASH_TIME)


func _play(anim: String, restart: bool = false, speed: float = 1.0) -> void:
	var key := "%s_%s" % [anim, facing]
	if sprite == null or sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(key):
		return
	sprite.speed_scale = speed
	if sprite.animation != key or restart:
		sprite.play(key)
		if restart:
			sprite.frame = 0


## Aplica dano de padrão ao jogador (respeita esquiva/invulnerabilidade da hurtbox do jogador).
func hit_player(damage: float, knockback: float = 0.0) -> bool:
	var p := target as Player
	if p == null or p.hurtbox == null:
		return false
	var atk := Damage.Attack.new()
	atk.base = damage
	atk.crit_chance = 0.0
	atk.knockback = knockback
	return p.hurtbox.receive(atk, p.global_position - global_position, self, rng) != null


# ------------------------------------------------------------------ ganchos do chefe
func _on_windup(_p: BossPattern) -> void:
	pass


func _on_active(_p: BossPattern) -> void:
	pass


func _on_active_tick(_p: BossPattern, _delta: float) -> void:
	pass


func _on_end(_p: BossPattern) -> void:
	pass


## Padrão interrompido (transição de fase ou morte): limpar avisos e efeitos.
func _on_cancel(_p: BossPattern) -> void:
	pass


func _on_phase(_index: int) -> void:
	pass
