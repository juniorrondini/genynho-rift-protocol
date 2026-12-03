class_name BossArena
extends Node2D
## Arena do chefe (Issues #28/#29): fluxo DORMANT → OPEN (o Rift abre um portal em `open_time`) →
## FIGHT (jogador entra: trava a arena com barreira física, a horda some, o diretor para, o chefe
## surge) → DONE (chefe derrotado: barreira cai, recompensa exclusiva e vitória).
## Fase final do chefe: a corrupção encolhe a área segura até SHRINK_TO × raio (dano fora dela).

signal opened
signal locked
signal finished

enum Phase { DORMANT, OPEN, FIGHT, DONE }

const PORTAL := preload("res://assets/effects/rift_portal.png")
const WALL := preload("res://assets/effects/corruption_wall.png")
const SEGMENTS: int = 48
const ENTER_FRACTION: float = 0.55   ## entra na arena a esta fração do raio do centro
const SHRINK_TO: float = 0.6
const SHRINK_TIME: float = 22.0
const HAZARD_DAMAGE: float = 7.0
const HAZARD_INTERVAL: float = 0.5
const VICTORY_DELAY: float = 2.2

@export var boss_def: BossDef

var phase: Phase = Phase.DORMANT
var center: Vector2
var radius: float = 560.0            ## raio no chão (px)
var safe_radius: float = 560.0
var open_time: float = 600.0
var world: Node2D
var player: Node2D
var director: SpawnDirector
var boss: BossController
var _portal: AnimatedSprite2D
var _wall: Sprite2D
var _barrier: StaticBody2D
var _hazard_cd: float = 0.0
var _rng := RandomNumberGenerator.new()


func setup(c: Vector2, r: float, w: Node2D, p: Node2D, d: SpawnDirector = null) -> void:
	center = c
	radius = r
	safe_radius = r
	world = w
	player = p
	director = d
	open_time = GameState.BOSS_TIME
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--boss-time="):   # debug/evidência: o Rift abre no segundo S
			open_time = float(a.get_slice("=", 1))
	if boss_def == null:
		boss_def = load("res://data/bosses/guardian.tres")
	_rng.seed = GameState.run.run_seed if GameState.run != null else 29


func _ready() -> void:
	EventBus.boss_phase_changed.connect(_on_boss_phase)
	EventBus.boss_defeated.connect(func(b: Node2D) -> void:
		if b == boss:
			_on_boss_defeated())


func _physics_process(delta: float) -> void:
	match phase:
		Phase.DORMANT:
			if GameState.is_running() and GameState.run.time >= open_time:
				open()
		Phase.OPEN:
			if player != null and ground_distance(player.global_position) <= radius * ENTER_FRACTION:
				lock()
		Phase.FIGHT:
			_hazard_cd = maxf(0.0, _hazard_cd - delta)
			if safe_radius < radius - 1.0 and player != null and _hazard_cd <= 0.0 \
					and ground_distance(player.global_position) > safe_radius:
				_hazard_cd = HAZARD_INTERVAL
				var pl := player as Player
				if pl != null:
					var atk := Damage.Attack.new()
					atk.base = HAZARD_DAMAGE
					atk.crit_chance = 0.0
					pl.hurtbox.receive(atk, center - pl.global_position, self, _rng)


func ground_distance(p: Vector2) -> float:
	var to := p - center
	return Vector2(to.x, to.y * 2.0).length()


## O Rift abre: portal no centro e aviso para o HUD (`EventBus.rift_opened`).
func open() -> void:
	if phase != Phase.DORMANT:
		return
	phase = Phase.OPEN
	_portal = AnimatedSprite2D.new()
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	frames.add_animation(&"loop")
	frames.set_animation_speed(&"loop", 10.0)
	for f in 8:
		var at := AtlasTexture.new()
		at.atlas = PORTAL
		at.region = Rect2(f * 256, 0, 256, 128)
		frames.add_frame(&"loop", at)
	_portal.sprite_frames = frames
	_portal.scale = Vector2.ONE * 1.4
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_portal.material = mat
	_portal.z_as_relative = false
	_portal.z_index = -9
	_portal.position = center
	_portal.visibility_layer |= GlowLight.LIGHT_LAYER
	visibility_layer |= GlowLight.LIGHT_LAYER
	add_child(_portal)
	_portal.play(&"loop")
	var l := GlowLight.make(Color("#E15BFF"), 1.2, 2.2)
	l.position = center
	_portal.add_child(l)
	l.position = Vector2.ZERO
	opened.emit()
	EventBus.rift_opened.emit(center)


## Trava a arena e começa a luta.
func lock() -> void:
	if phase == Phase.FIGHT or phase == Phase.DONE:
		return
	if phase == Phase.DORMANT:
		open()
	phase = Phase.FIGHT
	_build_barrier()
	_purge_horde()
	if director != null:
		director.set_physics_process(false)
	if _portal != null:
		var tw := _portal.create_tween()
		tw.tween_property(_portal, ^"modulate:a", 0.0, 1.2)
		tw.tween_callback(_portal.queue_free)
	boss = GuardianBoss.new()
	boss.definition = boss_def
	boss.position = center
	boss.modulate.a = 0.0
	(world if world != null else get_parent()).add_child(boss)
	boss.create_tween().tween_property(boss, ^"modulate:a", 1.0, 1.2)
	EventBus.screen_shake_requested.emit(8.0, 1.0)
	locked.emit()


func _build_barrier() -> void:
	_barrier = StaticBody2D.new()
	_barrier.name = "ArenaBarrier"
	_barrier.collision_layer = 1   # mundo: bloqueia jogador e chefe
	_barrier.collision_mask = 0
	for i in SEGMENTS:
		var a0 := TAU * i / SEGMENTS
		var a1 := TAU * (i + 1) / SEGMENTS
		var seg := SegmentShape2D.new()
		seg.a = center + Vector2(cos(a0), sin(a0) * 0.5) * radius
		seg.b = center + Vector2(cos(a1), sin(a1) * 0.5) * radius
		var cs := CollisionShape2D.new()
		cs.shape = seg
		_barrier.add_child(cs)
	add_child(_barrier)
	_wall = Sprite2D.new()
	_wall.texture = WALL
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_wall.material = mat
	_wall.z_as_relative = false
	_wall.z_index = -8
	_wall.position = center
	_wall.visibility_layer |= GlowLight.LIGHT_LAYER
	_set_wall_radius(radius)
	_wall.modulate.a = 0.0
	add_child(_wall)
	_wall.create_tween().tween_property(_wall, ^"modulate:a", 1.0, 0.8)


func _set_wall_radius(r: float) -> void:
	safe_radius = r
	if _wall != null:
		_wall.scale = Vector2.ONE * r / (0.93 * WALL.get_width() * 0.5)


## A horda comum some quando a arena trava (o Rift a consome): só o chefe e as invocações dele.
func _purge_horde() -> void:
	for n in get_tree().get_nodes_in_group(&"enemies"):
		var e := n as Enemy
		if e == null or e.dead:
			continue
		e.dead = true
		e.set_physics_process(false)
		var tw := e.create_tween()
		tw.tween_property(e, ^"modulate", Color(1.6, 0.6, 1.6, 0.0), 0.6)
		tw.tween_callback(e.queue_free)


func _on_boss_phase(index: int, _name: String) -> void:
	if phase != Phase.FIGHT or boss_def == null or index < boss_def.phases.size() - 1:
		return
	var tw := create_tween()
	tw.tween_method(_set_wall_radius, radius, radius * SHRINK_TO, SHRINK_TIME).set_trans(Tween.TRANS_SINE)


## Na morte do chefe (antes da animação acabar): recompensa registrada na hora; a vitória (tela
## de fim) espera VICTORY_DELAY para a animação de queda.
func _on_boss_defeated() -> void:
	if phase == Phase.DONE:
		return
	phase = Phase.DONE
	for n in get_tree().get_nodes_in_group(&"boss_summons"):
		var e := n as Enemy
		if e != null and not e.dead:
			e.health.take_damage(e.health.max_health * 10.0)
	if _barrier != null:
		_barrier.queue_free()
	if _wall != null:
		var tw := _wall.create_tween()
		tw.tween_property(_wall, ^"modulate:a", 0.0, 1.0)
	GameState.register_boss_defeat(boss_def, _rng)
	finished.emit()
	get_tree().create_timer(VICTORY_DELAY, false).timeout.connect(func() -> void: GameState.end_run(true))
