class_name CombatFeedback
extends Node2D
## Feedback de combate (Issue #16), só apresentação, guiado pelo EventBus:
##  - números de dano flutuantes (pool de Labels; crítico maior e laranja; dano no jogador em vermelho)
##  - hit stop (pausa curtíssima do tempo de jogo) em críticos e quando o jogador é atingido
##  - screen shake quando o jogador sofre dano (intensidade em Settings "game/screen_shake")
##  - efeitos sonoros (autoload Sfx): disparo, impacto, morte de inimigo, dano no jogador, dash;
##    e (#42) queda do Genynho, vitória, chefe (rugido ao surgir e a cada fase), Rift aberto, evolução

const RISE: float = 46.0
const LIFE: float = 0.7
const COLOR_NORMAL := Color("#E8F4FF")
const COLOR_CRIT := Color("#FFB066")
const COLOR_PLAYER := Color("#FF5C6C")

## Tempo real mínimo entre o fim de um hit stop e o próximo. Cercado pela horda, o jogador leva
## dezenas de golpes por segundo: sem isso o congelamento se renovava e o jogo ficava preso em
## câmera lenta (achado na vitrine da IA, Issue #18).
const HIT_STOP_COOLDOWN: float = 0.35

var _pool: Array[Label] = []
var _hit_stop_left: float = 0.0
var _hit_stop_cooldown: float = 0.0
## Coletas seguidas sobem o tom do "tim" (recompensa sonora da sequência).
const XP_COMBO_WINDOW: float = 0.6
const XP_COMBO_STEP: float = 0.045
const XP_COMBO_MAX: int = 12
var _xp_combo: int = 0
var _xp_last: float = -10.0
var _ring_frames: SpriteFrames
## Faíscas de corrupção ao derrotar inimigos (#43): pool fixo, quantidade pela qualidade.
const BURST_POOL: int = 12
var bursts: Array[CPUParticles2D] = []
var _burst_next: int = 0


func _ready() -> void:
	z_index = 60
	EventBus.damage_dealt.connect(_on_damage)
	EventBus.hit_stop_requested.connect(hit_stop)
	EventBus.player_damaged.connect(_on_player_damaged)
	EventBus.weapon_fired.connect(_on_weapon_fired)
	EventBus.player_dashed.connect(_on_player_dashed)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.xp_collected.connect(_on_xp_collected)
	EventBus.level_up.connect(_on_level_up)
	EventBus.player_died.connect(_on_player_died)
	EventBus.run_ended.connect(_on_run_ended)
	EventBus.boss_spawned.connect(_on_boss_spawned)
	EventBus.boss_phase_changed.connect(_on_boss_phase)
	EventBus.rift_opened.connect(_on_rift_opened)
	EventBus.weapon_evolved.connect(_on_weapon_evolved)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _on_damage(pos: Vector2, amount: float, critical: bool, to_player: bool) -> void:
	if not to_player:
		Sfx.play(&"pulse_hit", pos, 2.0 if critical else -2.0)
	if not bool(Settings.get_value("game/damage_numbers")):
		return
	var l := _get_label()
	l.text = str(int(amount))
	var col := COLOR_PLAYER if to_player else (COLOR_CRIT if critical else COLOR_NORMAL)
	l.add_theme_color_override(&"font_color", col)
	l.add_theme_font_size_override(&"font_size", 44 if critical else 32)
	l.position = to_local(pos) + Vector2(randf_range(-14, 14), 0) - l.size * 0.5
	l.modulate.a = 1.0
	l.scale = Vector2.ONE * (1.35 if critical else 1.0)
	l.visible = true
	var tw := l.create_tween().set_parallel()
	tw.tween_property(l, ^"position:y", l.position.y - RISE, LIFE).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, ^"scale", Vector2.ONE, 0.18)
	tw.tween_property(l, ^"modulate:a", 0.0, LIFE * 0.45).set_delay(LIFE * 0.55)
	tw.chain().tween_callback(func() -> void: l.visible = false)


func _get_label() -> Label:
	for l in _pool:
		if not l.visible:
			return l
	var l := Label.new()
	l.add_theme_font_override(&"font", UiFonts.manrope(800))
	l.add_theme_constant_override(&"outline_size", 12)
	l.add_theme_color_override(&"font_outline_color", Color("#14131F"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(110, 56)
	l.pivot_offset = l.size * 0.5
	add_child(l)
	_pool.append(l)
	return l


func _on_player_damaged(amount: float, _current: float, _maximum: float) -> void:
	var p := get_tree().get_first_node_in_group(&"player") as Node2D
	if p != null:
		_on_damage(p.global_position + Vector2(0, -110), amount, false, true)
	EventBus.screen_shake_requested.emit(10.0, 0.25)
	if p != null:
		Sfx.play(&"player_hurt", p.global_position, 0.0, 0.03)
	hit_stop(0.06)


## Congela o jogo por `duration` segundos reais (time_scale quase zero).
## Ignorado se outro estiver em curso ou se o anterior acabou há menos de HIT_STOP_COOLDOWN.
func hit_stop(duration: float) -> void:
	if _hit_stop_left > 0.0 or _hit_stop_cooldown > 0.0:
		return
	_hit_stop_left = duration
	Engine.time_scale = 0.05


func is_hit_stopped() -> bool:
	return _hit_stop_left > 0.0


func _process(_delta: float) -> void:
	# delta em tempo real: o _process é escalado pelo time_scale
	var real := get_process_delta_time() / maxf(Engine.time_scale, 0.0001)
	if _hit_stop_left > 0.0:
		_hit_stop_left -= real
		if _hit_stop_left <= 0.0:
			Engine.time_scale = 1.0
			_hit_stop_cooldown = HIT_STOP_COOLDOWN
	elif _hit_stop_cooldown > 0.0:
		_hit_stop_cooldown -= real


func label_count() -> int:
	return _pool.size()


func _on_weapon_fired(pos: Vector2, _weapon: WeaponDef) -> void:
	Sfx.play(&"pulse_fire", pos, -4.0)


func _on_player_dashed(pos: Vector2) -> void:
	Sfx.play(&"dash", pos, -2.0, 0.04)


func _on_enemy_killed(enemy: Node2D, _xp_value: int) -> void:
	Sfx.play(&"enemy_death", enemy.global_position, -1.0, 0.12)
	var def := enemy.get(&"definition") as EnemyDef
	burst(enemy.global_position + Vector2(0, -18), def != null and def.elite)


## Faíscas magenta que se espalham e apagam; com brilho, contam como luz (halo no LightField).
## Retorna o emissor usado (null na qualidade baixa).
func burst(at: Vector2, big: bool = false) -> CPUParticles2D:
	var amount := int(Settings.quality().get("burst", 0)) * (2 if big else 1)
	if amount <= 0:
		return null
	if bursts.is_empty():
		for i in BURST_POOL:
			bursts.append(_make_burst())
	var p := bursts[_burst_next]
	_burst_next = (_burst_next + 1) % bursts.size()
	if p.amount != amount:
		p.amount = amount
	p.global_position = at
	p.restart()
	return p


func _make_burst() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = load("res://assets/effects/spark_magenta.png")
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.9
	p.lifetime = 0.55
	p.amount = 8
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.gravity = Vector2(0, 260)
	p.initial_velocity_min = 70.0
	p.initial_velocity_max = 190.0
	p.damping_min = 60.0
	p.damping_max = 120.0
	p.scale_amount_min = 0.35
	p.scale_amount_max = 0.8
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 0.6, 1, 0))
	p.color_ramp = ramp
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	p.z_as_relative = false
	p.z_index = 40
	p.visibility_layer |= GlowLight.LIGHT_LAYER
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(p)
	return p


func _on_xp_collected(pos: Vector2, _value: int) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_xp_combo = mini(_xp_combo + 1, XP_COMBO_MAX) if now - _xp_last <= XP_COMBO_WINDOW else 0
	_xp_last = now
	Sfx.play(&"xp_pickup", pos, -6.0, 0.0, 1.0 + _xp_combo * XP_COMBO_STEP)


func _on_player_died() -> void:
	var p := get_tree().get_first_node_in_group(&"player") as Node2D
	Sfx.play(&"player_death", p.global_position if p != null else Vector2.ZERO, 0.0, 0.0)


func _on_run_ended(victory: bool, _time: float, _kills: int) -> void:
	if victory:
		Sfx.play_flat(&"victory", Sfx.BUS)


func _on_boss_spawned(boss: Node2D) -> void:
	Sfx.play(&"boss_roar", boss.global_position, -2.0, 0.0)


func _on_boss_phase(_index: int, _phase_name: String) -> void:
	var b := get_tree().get_first_node_in_group(&"boss") as Node2D
	Sfx.play(&"boss_roar", b.global_position if b != null else Vector2.ZERO, 0.0, 0.0, 0.85)


func _on_rift_opened(at: Vector2) -> void:
	Sfx.play(&"portal", at, 0.0, 0.0)


func _on_weapon_evolved(_e: EvolutionDef) -> void:
	Sfx.play_flat(&"unlock", Sfx.BUS, -2.0)


## Som + anel de luz que se abre no chão sob o Genynho.
func _on_level_up(_level: int) -> void:
	var p := get_tree().get_first_node_in_group(&"player") as Node2D
	if p == null:
		return
	Sfx.play(&"level_up", p.global_position, -2.0, 0.0)
	var ring := AnimatedSprite2D.new()
	ring.sprite_frames = _level_up_frames()
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	ring.material = mat
	ring.z_as_relative = false
	ring.z_index = -9
	ring.visibility_layer |= GlowLight.LIGHT_LAYER   # brilha no LightField (o Genynho já tem luz)
	p.add_child(ring)
	ring.play(&"ring")
	ring.animation_finished.connect(ring.queue_free)


func _level_up_frames() -> SpriteFrames:
	if _ring_frames == null:
		var tex: Texture2D = load("res://assets/effects/level_up.png")
		_ring_frames = SpriteFrames.new()
		_ring_frames.add_animation(&"ring")
		_ring_frames.set_animation_loop(&"ring", false)
		_ring_frames.set_animation_speed(&"ring", 16.0)
		for f in 8:
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(f * 256, 0, 256, 128)
			_ring_frames.add_frame(&"ring", at)
	return _ring_frames
