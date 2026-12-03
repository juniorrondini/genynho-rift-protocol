class_name CombatFeedback
extends Node2D
## Feedback de combate (Issue #16), só apresentação, guiado pelo EventBus:
##  - números de dano flutuantes (pool de Labels; crítico maior e laranja; dano no jogador em vermelho)
##  - hit stop (pausa curtíssima do tempo de jogo) em críticos e quando o jogador é atingido
##  - screen shake quando o jogador sofre dano (intensidade em Settings "game/screen_shake")
##  - efeitos sonoros (autoload Sfx): disparo, impacto, morte de inimigo, dano no jogador, dash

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


func _ready() -> void:
	z_index = 60
	EventBus.damage_dealt.connect(_on_damage)
	EventBus.hit_stop_requested.connect(hit_stop)
	EventBus.player_damaged.connect(_on_player_damaged)
	EventBus.weapon_fired.connect(_on_weapon_fired)
	EventBus.player_dashed.connect(_on_player_dashed)
	EventBus.enemy_killed.connect(_on_enemy_killed)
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
