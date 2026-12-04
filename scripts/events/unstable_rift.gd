class_name UnstableRift
extends RunEvent
## Fenda instável (Issue #30): desafio por tempo. Ao ativar, a fenda se abre (vórtice) e despeja
## inimigos em ondas em volta dela; o Genynho precisa derrotar `def.goal` deles em `def.duration` s
## sem sair do anel (LEASH px de chão por mais de LEASH_GRACE s). Vitória: baú `def.reward_rarity`
## (épico se terminar na primeira metade do tempo). Derrota: a fenda colapsa sem recompensa.

enum State { IDLE, ACTIVE, WON, LOST }

const LEASH: float = 620.0
const LEASH_GRACE: float = 3.0
const WAVE_EVERY: float = 2.4
const WAVE_SIZE: int = 3
const MAX_ALIVE: int = 9
const SPAWN_MIN: float = 230.0
const SPAWN_MAX: float = 380.0
const POOL: PackedStringArray = ["slime", "slime", "beetle", "drone"]

var state: State = State.IDLE
var time_left: float = 0.0
var kills: int = 0
var outside: float = 0.0
var spawned: Array[Enemy] = []
var reward: Chest = null

var _wave_left: float = 0.0
var _vortex: AnimatedSprite2D
var _ring: Line2D


func can_interact() -> bool:
	return state == State.IDLE


func interact(_player: Player) -> bool:
	if state != State.IDLE:
		return false
	start()
	return true


func start() -> void:
	state = State.ACTIVE
	time_left = def.duration
	kills = 0
	_wave_left = 0.6
	_vortex = AnimatedSprite2D.new()
	_vortex.sprite_frames = _frames()
	_vortex.position = Vector2(0, -6)
	_vortex.scale = Vector2(0.95, 0.95)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_vortex.material = mat
	_vortex.z_index = 1   # sobre o sprite da fenda (que é plano), dentro do Y-sort
	add_child(_vortex)
	_vortex.play()
	_vortex.modulate.a = 0.0
	create_tween().tween_property(_vortex, ^"modulate:a", 1.0, 0.4)
	_ring = Line2D.new()
	var pts := Iso.ground_ellipse(LEASH, 48)
	pts.append(pts[0])
	_ring.points = pts
	_ring.width = 3.0
	_ring.default_color = Color(def.color, 0.55)
	_ring.z_as_relative = false
	_ring.z_index = -9
	_ring.material = mat
	add_child(_ring)
	_light.energy = 1.4
	if _pulse != null:
		_pulse.kill()
	EventBus.screen_shake_requested.emit(6.0, 0.3)
	Sfx.play(&"enemy_death", global_position, 2.0)
	burst(30.0, 30)


func _physics_process(delta: float) -> void:
	if state != State.ACTIVE:
		return
	time_left -= delta
	var player := get_tree().get_first_node_in_group(&"player") as Node2D
	if player != null:
		outside = outside + delta if ground_distance(player.global_position) > LEASH else 0.0
	if outside > LEASH_GRACE:
		_end(false)
		return
	if time_left <= 0.0:
		_end(false)
		return
	_wave_left -= delta
	if _wave_left <= 0.0:
		_wave_left = WAVE_EVERY
		spawn_wave()
	if _ring != null:
		_ring.default_color.a = 0.35 + 0.3 * absf(sin(time_left * 3.0)) + (0.35 if outside > 0.0 else 0.0)


## Uma leva de inimigos em volta da fenda (só em chão caminhável). Retorna quantos nasceram.
func spawn_wave() -> int:
	var alive := 0
	for e in spawned:
		if is_instance_valid(e) and not e.dead:
			alive += 1
	var n := mini(WAVE_SIZE, MAX_ALIVE - alive)
	var horde := get_tree().get_first_node_in_group(Horde.GROUP) as Horde
	var made := 0
	for k in n:
		for attempt in 8:
			var a := rng.randf() * TAU
			var d := rng.randf_range(SPAWN_MIN, SPAWN_MAX)
			var pos := global_position + Vector2(cos(a) * d, sin(a) * d * 0.5)
			if horde != null and horde.grid != null and not horde.grid.is_walkable_at(pos):
				continue
			var e: Enemy = SpawnDirector.ENEMY_SCENE.instantiate()
			e.definition = load("res://data/enemies/%s.tres" % POOL[rng.randi() % POOL.size()])
			e.position = pos
			get_parent().add_child(e)
			e.killed.connect(_on_spawn_killed)
			spawned.append(e)
			_rift_flash(pos)
			made += 1
			break
	return made


func _on_spawn_killed(_e: Enemy) -> void:
	if state != State.ACTIVE:
		return
	kills += 1
	if kills >= def.goal:
		_end(true)


func _end(won: bool) -> void:
	state = State.WON if won else State.LOST
	if _vortex != null:
		var tw := create_tween()
		tw.tween_property(_vortex, ^"scale", Vector2(0.05, 0.05), 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_callback(_vortex.queue_free)
	if _ring != null:
		_ring.queue_free()
		_ring = null
	EventBus.screen_shake_requested.emit(5.0, 0.25)
	if won:
		var fast := time_left >= def.duration * 0.5
		var r := Chest.Rarity.EPIC if fast else def.reward_rarity as Chest.Rarity
		reward = Chest.make(r, rng.randi())
		reward.position = position + Vector2(0, 70)
		get_parent().add_child.call_deferred(reward)
		burst(40.0, 36)
	finish()


## Texto do placar do desafio (HUD).
func status() -> String:
	if state != State.ACTIVE:
		return ""
	return "%d / %d   ·   %d s" % [kills, def.goal, ceili(time_left)]


static var _rift_frames: SpriteFrames


static func _frames() -> SpriteFrames:
	if _rift_frames == null:
		var tex: Texture2D = load("res://assets/effects/rift_portal.png")
		_rift_frames = SpriteFrames.new()
		_rift_frames.set_animation_speed(&"default", 12.0)
		for f in int(tex.get_width() / 256):
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(f * 256, 0, 256, 128)
			_rift_frames.add_frame(&"default", at)
	return _rift_frames


func _rift_flash(at: Vector2) -> void:
	var fx := AnimatedSprite2D.new()
	fx.sprite_frames = _frames()
	fx.global_position = at
	fx.scale = Vector2(0.4, 0.4)
	fx.z_as_relative = false
	fx.z_index = -9
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	fx.material = mat
	get_parent().add_child(fx)
	fx.play()
	var tw := fx.create_tween()
	tw.tween_property(fx, ^"modulate:a", 0.0, 0.6)
	tw.tween_callback(fx.queue_free)
