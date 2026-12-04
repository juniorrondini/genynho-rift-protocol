class_name Player
extends CharacterBody2D
## Genynho: movimento em 8 direções, dash com invulnerabilidade, seleção de sprite por direção.
## A origem do nó é o ponto de contato com o chão (âncora dos sprites) -> Y-sort correto.

signal dashed

@export var move_speed: float = 260.0
@export var acceleration_time: float = 0.06
@export var dash_distance: float = 180.0
@export var dash_duration: float = 0.18
@export var dash_cooldown: float = 1.2
## Definição de personagem; vazio = GameState.character.
@export var definition: CharacterDef

var facing: String = "s"
## Invulnerabilidade curta após levar dano (com piscar): cercado pela horda, vários contatos no
## mesmo instante viram um golpe só (Issue #20).
@export var hurt_iframes: float = 0.5
## Invulnerabilidade (dash, i-frames): espelhada no HealthComponent.
var invulnerable: bool = false:
	set(v):
		invulnerable = v
		if health != null:
			health.invulnerable = v
var _dash_time_left: float = 0.0
var _iframes_left: float = 0.0
var _dash_cooldown_left: float = 0.0
var _dash_velocity: Vector2 = Vector2.ZERO
var _action_lock: float = 0.0
var _locked_anim: String = ""
var _dash_requested: bool = false
## Arma de projétil principal (nivelada), espelho de `inventory.primary()`.
var weapon: WeaponDef
## Armas e níveis (Issue #24).
var inventory: WeaponInventory
## Raio de coleta de XP (px no chão), da definição; melhorias somam aqui (#22/#23).
var pickup_radius: float = 90.0
## Atributos (Issues #22/#23): StatBlock com melhorias da run e talentos; recalcula pelo sinal.
var stats := PlayerStats.new()
## Habilidade ativa e passivas da run (Issue #25).
var ability: AbilityRunner
var passives: PassiveRunner
var _base_dash_cooldown: float = 1.2
var _shield_wait: float = 0.0
var _base_move_speed: float = 260.0
var _base_max_health: float = 100.0
var _base_pickup_radius: float = 90.0
var _regen_carry: float = 0.0
var _fire_cooldown: float = 0.0
var _attack_requested: bool = false
var _attack_dir: Vector2 = Vector2.ZERO
## Dispara sempre que possível (demonstração/captura: `-- --autofire`).
var autofire: bool = false

const MUZZLE_HEIGHT: float = 48.0  ## altura do disparo (peito); o projétil anda no chão com visual elevado

@onready var sprite: AnimatedSprite2D = $Sprite
@onready var shadow: Sprite2D = $Shadow
@onready var health: HealthComponent = $Health
@onready var hurtbox: HurtboxComponent = $Hurtbox


func _ready() -> void:
	add_to_group(&"player")
	autofire = OS.get_cmdline_user_args().has("--autofire")
	collision_layer = 1 << 1   # player
	collision_mask = 1         # world
	inventory = WeaponInventory.new(self)
	inventory.name = "Weapons"
	add_child(inventory)
	inventory.changed.connect(func() -> void: weapon = inventory.primary())
	_base_move_speed = move_speed
	_base_max_health = health.max_health
	_base_pickup_radius = pickup_radius
	_base_dash_cooldown = dash_cooldown
	stats.block.changed.connect(_on_stat_changed)
	ability = AbilityRunner.new()
	ability.name = "Ability"
	add_child(ability)
	passives = PassiveRunner.new()
	passives.name = "Passives"
	add_child(passives)
	passives.setup(self)
	_apply_definition()
	_apply_talents()
	inventory.apply_debug_args()
	_apply_debug_upgrades()
	($Collision as CollisionPolygon2D).polygon = Iso.ground_ellipse(32.0)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	# brilho azul do propulsor de flutuação, iluminando o chão sob o Genynho
	add_child(GlowLight.make(Color("#3D8BFF"), 0.55, 1.1))
	EventBus.player_spawned.emit(self)
	_play("idle")


func _physics_process(delta: float) -> void:
	_dash_cooldown_left = maxf(0.0, _dash_cooldown_left - delta)
	_action_lock = maxf(0.0, _action_lock - delta)
	_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	_regenerate(delta)
	if _iframes_left > 0.0:
		_iframes_left -= delta
		sprite.modulate.a = 0.45 if fmod(_iframes_left, 0.12) < 0.06 else 1.0
		if _iframes_left <= 0.0:
			sprite.modulate.a = 1.0
			if _dash_time_left <= 0.0:
				invulnerable = false
	if _dash_time_left > 0.0:
		_dash_time_left -= delta
		velocity = _dash_velocity
		if _dash_time_left <= 0.0:
			invulnerable = _iframes_left > 0.0
	else:
		var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
		var target := Iso.input_to_screen(input) * move_speed
		var k := clampf(delta / maxf(acceleration_time, 0.001), 0.0, 1.0)
		velocity = velocity.lerp(target, k)
		if input.length_squared() > 0.01:
			facing = Iso.facing_from_screen(target, facing)
		if Input.is_action_just_pressed("dash"):
			_dash_requested = true
		if _dash_requested and _dash_cooldown_left <= 0.0:
			_start_dash(input)
		_dash_requested = false
		_handle_attack()
	move_and_slide()
	_update_animation()


func _apply_definition() -> void:
	var def := definition if definition != null else GameState.character
	if def == null:
		return
	if def.starting_weapon != null and inventory != null and not inventory.has(def.starting_weapon.id):
		inventory.add(def.starting_weapon)
	weapon = inventory.primary() if inventory != null else def.starting_weapon
	ability.setup(self, def.ability)
	move_speed = def.move_speed
	dash_distance = def.dash_distance
	dash_cooldown = def.dash_cooldown
	pickup_radius = def.pickup_radius
	health.max_health = def.max_health
	health.revive()
	_base_move_speed = move_speed
	_base_max_health = def.max_health
	_base_pickup_radius = pickup_radius
	_base_dash_cooldown = dash_cooldown
	apply_stats()
	if def.sprite_frames != null:
		sprite.sprite_frames = def.sprite_frames
		sprite.offset = def.sprite_offset


## Aplica os atributos do StatBlock (velocidade, vida, escudo, coleta, dash, resistências, armas,
## XP e fragmentos da run). A vida máxima a mais também cura o mesmo valor.
func apply_stats() -> void:
	_applying = true   # set_base abaixo emite `changed`: não reagendar a partir daqui
	var b := stats.block
	b.set_base("move_speed", _base_move_speed)
	b.set_base("max_health", _base_max_health)
	b.set_base("pickup_radius", _base_pickup_radius)
	_applying = false
	_stats_dirty = false
	move_speed = b.value("move_speed")
	pickup_radius = b.value("pickup_radius")
	dash_cooldown = _base_dash_cooldown * b.value("dash_cooldown")
	var new_max := b.value("max_health")
	var gained := new_max - health.max_health
	health.max_health = new_max
	if gained > 0.0:
		health.heal(gained)
	health.max_shield = b.value("shield")
	if hurtbox != null:
		hurtbox.resistances = stats.resistances()
	if inventory != null:
		inventory.set_modifiers(stats.weapon_mods())
	if GameState.run != null:
		GameState.run.xp_mult = b.value("xp_gain")
		GameState.run.fragment_mult = b.value("fragment_gain")


var _stats_dirty: bool = false
var _applying: bool = false


## Recalcula uma vez por quadro quando o StatBlock muda (vários modificadores de uma escolha).
func _on_stat_changed(_stat: String) -> void:
	if _applying or _stats_dirty or not is_inside_tree():
		return
	_stats_dirty = true
	_apply_if_dirty.call_deferred()


func _apply_if_dirty() -> void:
	if _stats_dirty and is_inside_tree():
		apply_stats()


## Talentos permanentes do perfil (Issue #34), aplicados no início da run.
func _apply_talents() -> void:
	var profile := _debug_talent_profile()
	TalentTree.apply_profile(stats.block, profile)
	revives_left = int(TalentTree.mechanic(profile, "revive"))
	var def := definition if definition != null else GameState.character
	if def != null and def.starting_weapon != null and inventory != null:
		for i in int(TalentTree.mechanic(profile, "start_level")):
			inventory.add(def.starting_weapon)
	apply_stats()
	health.shield = health.max_shield


## Debug/vitrine: `--talents=def_shield:3,off_power:2` usa um perfil temporário com esses talentos
## (nada é gravado). Sem a flag, o perfil salvo.
func _debug_talent_profile() -> Dictionary:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--talents="):
			var ranks := {}
			for part in a.get_slice("=", 1).split(","):
				ranks[part.get_slice(":", 0)] = int(part.get_slice(":", 1)) if part.contains(":") else 1
			return {"talents": ranks}
	return SaveService.profile


## Revives restantes nesta run (talento Núcleo Reserva, #34).
var revives_left: int = 0


## Debug/vitrine: `--upgrades=might:2,haste:1` (escolhas comuns).
func _apply_debug_upgrades() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--upgrades="):
			continue
		for part in a.get_slice("=", 1).split(","):
			var path := "res://data/upgrades/%s.tres" % part.get_slice(":", 0)
			if not ResourceLoader.exists(path):
				push_warning("melhoria desconhecida: %s" % part)
				continue
			for i in (int(part.get_slice(":", 1)) if part.contains(":") else 1):
				stats.add(load(path), UpgradeDef.Rarity.COMMON)
		apply_stats()
	# `--passives=thermal_core:2,dash_echo:1` (#25)
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--passives="):
			continue
		for part in a.get_slice("=", 1).split(","):
			var path := "res://data/passives/%s.tres" % part.get_slice(":", 0)
			if not ResourceLoader.exists(path):
				push_warning("passiva desconhecida: %s" % part)
				continue
			for i in (int(part.get_slice(":", 1)) if part.contains(":") else 1):
				passives.add(load(path))
	# `--evolutions=ion_storm,solar_crown` (#26): cumpre a receita e evolui
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--evolutions="):
			continue
		for id in a.get_slice("=", 1).split(","):
			var path := "res://data/evolutions/%s.tres" % id
			if not ResourceLoader.exists(path):
				push_warning("evolução desconhecida: %s" % id)
				continue
			var ev: EvolutionDef = load(path)
			while inventory.level_of(ev.weapon.id) < ev.weapon.max_level() and inventory.add(ev.weapon) > 0:
				pass
			while stats.level_of(ev.passive.id) < ev.passive_level:
				passives.add(ev.passive)
			inventory.evolve(ev.weapon.id, ev.result)
		weapon = inventory.primary()


func _regenerate(delta: float) -> void:
	_recharge_shield(delta)
	var rate := stats.value("regen")
	if rate <= 0.0 or health.is_dead():
		return
	_regen_carry += rate * delta
	if _regen_carry >= 1.0:   # cura em passos inteiros (sem número de cura a cada quadro)
		health.heal(floorf(_regen_carry))
		_regen_carry -= floorf(_regen_carry)


## Escudo (#23): volta depois de SHIELD_DELAY sem levar dano, a SHIELD_RATE do máximo por segundo.
const SHIELD_DELAY: float = 4.0
const SHIELD_RATE: float = 0.25


func _recharge_shield(delta: float) -> void:
	if health.max_shield <= 0.0 or health.shield >= health.max_shield or health.is_dead():
		return
	if _shield_wait > 0.0:
		_shield_wait -= delta
		return
	health.restore_shield(health.max_shield * SHIELD_RATE * delta)


func _on_damaged(amount: float, _source: Node) -> void:
	_shield_wait = SHIELD_DELAY
	EventBus.player_damaged.emit(amount, health.health, health.max_health)
	if not health.is_dead():
		play_action("hurt")
		if hurt_iframes > 0.0:
			_iframes_left = hurt_iframes
			invulnerable = true


func _on_died(_source: Node) -> void:
	if revives_left > 0:   # Núcleo Reserva: volta com metade da vida e invulnerável por 2 s
		revives_left -= 1
		health.revive(0.5)
		_iframes_left = 2.0
		invulnerable = true
		EventBus.screen_shake_requested.emit(6.0, 0.4)
		return
	set_physics_process(false)
	velocity = Vector2.ZERO
	_play("death", true)
	EventBus.player_died.emit()


## Recargas para o HUD (#38): 0 = pronto, 1 = acabou de usar.
func attack_cooldown_ratio() -> float:
	return clampf(_fire_cooldown / weapon.cooldown, 0.0, 1.0) if weapon != null and weapon.cooldown > 0.0 else 0.0


func dash_cooldown_ratio() -> float:
	return clampf(_dash_cooldown_left / dash_cooldown, 0.0, 1.0) if dash_cooldown > 0.0 else 0.0


func dash_cooldown_left() -> float:
	return _dash_cooldown_left


## Pede um ataque na direção de tela `dir` (zero = mira atual). Usado por testes, IA e replay.
func request_attack(dir: Vector2 = Vector2.ZERO) -> void:
	_attack_requested = true
	_attack_dir = dir


func _handle_attack() -> void:
	# analógico direito inclinado também atira (twin-stick, #41)
	var wants := _attack_requested or autofire or Input.is_action_pressed(&"attack") \
			or InputSetup.aim_stick() != Vector2.ZERO
	if not wants or weapon == null or _fire_cooldown > 0.0:
		_attack_requested = false
		return
	var dir := _attack_dir if _attack_dir != Vector2.ZERO else aim_direction()
	_attack_requested = false
	_attack_dir = Vector2.ZERO
	var pool := get_tree().get_first_node_in_group(ProjectilePool.GROUP) as ProjectilePool
	if pool == null:
		return
	var n := maxi(1, weapon.count)
	for k in n:   # leque centrado na mira
		var a := deg_to_rad(weapon.spread_deg) * (k - (n - 1) * 0.5)
		var d := dir.rotated(a)
		pool.fire(global_position + d.normalized() * 26.0, d, weapon, self, HitboxComponent.Team.PLAYER)
	EventBus.weapon_fired.emit(global_position, weapon)
	_fire_cooldown = weapon.cooldown
	facing = Iso.facing_from_screen(dir, facing)
	play_action("attack")


## Direção de mira no plano da tela: analógico direito, auto-mira, mouse (a partir do peito) ou
## direção do personagem.
func aim_direction() -> Vector2:
	var stick := InputSetup.aim_stick()
	if stick != Vector2.ZERO:
		return stick
	if autofire or bool(Settings.get_value("game/auto_aim")):
		var t := nearest_enemy(weapon.range_px if weapon != null else 520.0)
		if t != null:
			return (t.global_position - global_position).normalized()
	if not InputSetup.using_joypad and is_inside_tree() and get_viewport() != null:
		var m := get_global_mouse_position() - (global_position + Vector2(0, -MUZZLE_HEIGHT))
		if m.length() > 4.0:
			return m.normalized()
	return Iso.input_to_screen(_facing_vector()).normalized()


## Inimigo vivo mais próximo dentro do alcance (distância medida no chão, desfazendo o 2:1).
func nearest_enemy(max_range: float) -> Node2D:
	var best: Node2D = null
	var best_d := max_range
	for n in get_tree().get_nodes_in_group(&"enemies"):
		var e := n as Node2D   # inimigos e chefes (todos expõem `dead`)
		if e == null or e.get(&"dead") == true:
			continue
		var to := e.global_position - global_position
		var d := Vector2(to.x, to.y * 2.0).length()
		if d < best_d:
			best_d = d
			best = e
	return best


## Pede um dash no próximo passo de física (entrada, IA, tutorial ou replay).
func request_dash() -> void:
	_dash_requested = true


func _start_dash(input: Vector2) -> void:
	var dir := input if input.length_squared() > 0.01 else _facing_vector()
	var screen_dir := Iso.input_to_screen(dir.normalized())
	_dash_velocity = screen_dir * (dash_distance / dash_duration)
	_dash_time_left = dash_duration
	_dash_cooldown_left = dash_cooldown
	invulnerable = true
	facing = Iso.facing_from_screen(screen_dir, facing)
	_lock("dash", dash_duration)
	dashed.emit()
	EventBus.player_dashed.emit(global_position)


## Reproduz uma animação de ação (ataque, conjuração, dano) travando a locomoção visual.
func play_action(anim: String) -> void:
	var frames := sprite.sprite_frames
	var key := "%s_%s" % [anim, facing]
	if not frames.has_animation(key):
		return
	var length := frames.get_frame_count(key) / frames.get_animation_speed(key)
	_lock(anim, length)


func _lock(anim: String, duration: float) -> void:
	_locked_anim = anim
	_action_lock = duration
	_play(anim, true)


func _update_animation() -> void:
	if _action_lock > 0.0:
		_play(_locked_anim)
		return
	var speed := Vector2(velocity.x, velocity.y * 2.0).length()
	if speed > move_speed * 0.75:
		_play("run")
	elif speed > 20.0:
		_play("walk")
	else:
		_play("idle")


func _play(anim: String, restart: bool = false) -> void:
	var key := "%s_%s" % [anim, facing]
	if sprite.animation != key or restart:
		var keep_frame := sprite.frame if (not restart and sprite.animation.begins_with(anim + "_")) else 0
		sprite.play(key)
		sprite.frame = keep_frame


func _facing_vector() -> Vector2:
	var idx := Iso.DIRS.find(facing)
	var a := float(idx) * PI / 4.0
	return Vector2(cos(a), sin(a))
