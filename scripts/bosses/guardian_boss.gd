class_name GuardianBoss
extends BossController
## Guardião do Núcleo Corrompido (Issue #29, GDD §9). Padrões por `BossPattern.behaviour()`:
##   stomp        — pisão: aviso circular em volta do corpo, onda de choque no chão.
##   laser        — varredura do núcleo: aviso em cone, feixe(s) girando pelo arco (`count` = 2: duplo,
##                  em sentidos opostos).
##   summon       — invoca `count` Drones Infectados nos pontos avisados (máx. MAX_SUMMONS vivos).
##   crystal_rain — `count` cristais caem do alto: um sobre o jogador, os outros em volta.
##   charge       — investida em linha travada no aviso.
## Fase 3 (Colapso): núcleo exposto (dano recebido pelos dados da fase) com brilho pulsante.

const ENEMY_SCENE := preload("res://scenes/enemies/enemy.tscn")
const DRONE := preload("res://data/enemies/drone.tres")
const SHOCKWAVE := preload("res://assets/effects/shockwave_ring.png")
const BEAM := preload("res://assets/effects/laser_beam.png")
const SHARD := preload("res://assets/effects/crystal_shard.png")
const MAX_SUMMONS: int = 6
## Altura do núcleo no peito (px de tela acima dos pés, escala 1).
const CORE_HEIGHT: float = 178.0
const LASER_HIT_INTERVAL: float = 0.35
const PLAYER_RADIUS: float = 22.0

var _telegraphs: Array[Telegraph] = []
var _beams: Array[Line2D] = []
var _beam_base: float = 0.0      # ângulo no chão (rad) do centro da varredura
var _beam_hit_cd: float = 0.0
var _points: Array[Vector2] = []
var _shards: Array[Sprite2D] = []
var _charge_dir: Vector2 = Vector2.ZERO   # direção no chão (normalizada)
var _charge_hit: bool = false
var _core_light: GlowLight


func _ready() -> void:
	super._ready()
	_core_light = GlowLight.make(Color("#FF4FD8"), 0.8, 1.4)
	_core_light.position = Vector2(0, -CORE_HEIGHT * definition.visual_scale)
	add_child(_core_light)
	# luz de preenchimento do corpo: a armadura lavanda some no ambiente noturno sem ela
	var fill := GlowLight.make(Color("#C9C2FF"), 0.75, 2.6)
	fill.position = Vector2(0, -CORE_HEIGHT * 0.8 * definition.visual_scale)
	add_child(fill)


func core_position() -> Vector2:
	return global_position + Vector2(0, -CORE_HEIGHT * definition.visual_scale)


# ------------------------------------------------------------------ ganchos
func _on_windup(p: BossPattern) -> void:
	_clear()
	match p.behaviour():
		&"stomp":
			_tele().show_circle(global_position, p.radius, p.windup)
			_play_timed("stomp", 7.0 / 14.0, p.windup)   # quadro do impacto = fim do aviso
		&"laser":
			var d := _ground(dir_to_target())
			_beam_base = d.angle()
			# aviso cobre o arco inteiro da varredura
			_tele().show_cone(global_position, dir_to_target(), p.length, p.angle_deg + 14.0, p.windup)
			_play_timed("laser", 0.35 * 10.0 / 12.0, p.windup)
		&"summon":
			_points.clear()
			for k in p.count:
				var a := TAU * k / p.count + rng.randf() * 0.4
				_points.append(global_position + Vector2(cos(a), sin(a) * 0.5) * (definition.radius + 110.0))
				_tele().show_circle(_points[k], 46.0, p.windup)
			_play_timed("summon", 0.5 * 10.0 / 12.0, p.windup)
		&"crystal_rain":
			_points.clear()
			var center := target.global_position if target != null else global_position
			_points.append(center)
			for k in p.count - 1:
				var a := rng.randf() * TAU
				var r := 110.0 + rng.randf() * 190.0
				_points.append(center + Vector2(cos(a), sin(a) * 0.5) * r)
			for pt in _points:
				_tele().show_circle(pt, p.radius, p.windup)
				_shards.append(_make_shard(pt, p.windup))
			_play_timed("summon", 0.5 * 10.0 / 12.0, p.windup)
		&"charge":
			_charge_dir = _ground(dir_to_target())
			_charge_hit = false
			_tele().show_line(global_position, _screen(_charge_dir), p.length, p.width, p.windup)
			_play("idle", true)


func _on_active(p: BossPattern) -> void:
	match p.behaviour():
		&"stomp":
			_shockwave(global_position, p.radius, 0.35)
			EventBus.screen_shake_requested.emit(9.0, 0.35)
			Sfx.play(&"boss_slam", global_position, 0.0, 0.04)
			if ground_distance_to_target() <= p.radius + PLAYER_RADIUS:
				hit_player(p.damage, 420.0)
		&"laser":
			_beam_hit_cd = 0.0
			Sfx.play(&"boss_laser", global_position, -1.0, 0.03)
			for k in maxi(1, p.count):
				_beams.append(_make_beam())
			_update_beams(p, 0.0)
		&"summon":
			var alive := get_tree().get_nodes_in_group(&"boss_summons").size()
			for pt in _points:
				if alive >= MAX_SUMMONS:
					break
				var e: Enemy = ENEMY_SCENE.instantiate()
				e.definition = definition.summon if definition.summon != null else DRONE
				e.position = pt
				e.add_to_group(&"boss_summons")
				get_parent().add_child(e)
				alive += 1
		&"crystal_rain":
			var hit := false
			for pt in _points:
				_shockwave(pt, p.radius, 0.25)
				var to := (target.global_position - pt) if target != null else Vector2.INF
				if not hit and Vector2(to.x, to.y * 2.0).length() <= p.radius + PLAYER_RADIUS:
					hit = hit_player(p.damage, 250.0)   # no máximo um acerto por chuva
			for s in _shards:
				_shatter(s)
			_shards.clear()
			EventBus.screen_shake_requested.emit(6.0, 0.3)
			Sfx.play(&"boss_slam", global_position, -3.0, 0.04, 1.25)
		&"charge":
			_play_timed("charge", 8.0 / 14.0, p.active)


func _on_active_tick(p: BossPattern, delta: float) -> void:
	match p.behaviour():
		&"laser":
			_update_beams(p, delta)
		&"charge":
			velocity = _screen(_charge_dir) * (p.length / maxf(p.active, 0.05))
			facing = Iso.facing_from_screen(velocity, facing)
			if not _charge_hit and ground_distance_to_target() <= definition.radius + PLAYER_RADIUS + 20.0:
				_charge_hit = hit_player(p.damage, 650.0)


func _on_end(_p: BossPattern) -> void:
	_clear()


func _on_cancel(_p: BossPattern) -> void:
	_clear()


func _on_phase(index: int) -> void:
	if index >= definition.phases.size() - 1:   # Colapso: núcleo exposto
		_core_light.energy = 1.6
		_core_light.radius_scale = 2.0
		var tw := sprite.create_tween().set_loops()
		tw.tween_property(sprite, ^"self_modulate", Color(1.25, 0.85, 1.2), 0.45)
		tw.tween_property(sprite, ^"self_modulate", Color.WHITE, 0.45)


# ------------------------------------------------------------------ laser
func _update_beams(p: BossPattern, delta: float) -> void:
	_beam_hit_cd = maxf(0.0, _beam_hit_cd - delta)
	var u := clampf(_t / maxf(p.active, 0.01), 0.0, 1.0)
	var half := deg_to_rad(p.angle_deg) * 0.5
	var origin := global_position
	for k in _beams.size():
		var sweep := lerpf(-half, half, u) if k % 2 == 0 else lerpf(half, -half, u)
		var g := Vector2.from_angle(_beam_base + sweep)
		var end := origin + _screen(g) * p.length
		var b := _beams[k]
		b.points = PackedVector2Array([core_position(), end])
		b.width = p.width * (0.85 + 0.15 * sin(_t * 40.0))
		if _beam_hit_cd <= 0.0 and target != null and _segment_hits(origin, g, p.length, p.width * 0.5):
			if hit_player(p.damage, 160.0):
				_beam_hit_cd = LASER_HIT_INTERVAL


## O jogador está na faixa do feixe (no chão)?
func _segment_hits(origin: Vector2, g: Vector2, length: float, half_width: float) -> bool:
	var to := target.global_position - origin
	var v := Vector2(to.x, to.y * 2.0)
	var along := v.dot(g)
	if along < 0.0 or along > length:
		return false
	return absf(v.cross(g)) <= half_width + PLAYER_RADIUS


func _make_beam() -> Line2D:
	var l := Line2D.new()
	l.texture = BEAM
	l.texture_mode = Line2D.LINE_TEXTURE_TILE
	l.width = 60.0
	l.begin_cap_mode = Line2D.LINE_CAP_ROUND
	l.end_cap_mode = Line2D.LINE_CAP_ROUND
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	l.material = mat
	l.top_level = true
	l.z_index = 30
	l.visibility_layer |= GlowLight.LIGHT_LAYER
	add_child(l)
	return l


# ------------------------------------------------------------------ efeitos
func _tele() -> Telegraph:
	var t := Telegraph.new()
	add_child(t)
	_telegraphs.append(t)
	return t


func _clear() -> void:
	for t in _telegraphs:
		if is_instance_valid(t):
			t.queue_free()
	_telegraphs.clear()
	for b in _beams:
		if is_instance_valid(b):
			b.queue_free()
	_beams.clear()
	for s in _shards:
		if is_instance_valid(s):
			s.queue_free()
	_shards.clear()


func _shockwave(at: Vector2, radius: float, time: float) -> void:
	var s := Sprite2D.new()
	s.texture = SHOCKWAVE
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	s.material = mat
	s.top_level = true
	s.z_as_relative = false
	s.z_index = -8
	s.global_position = at
	s.visibility_layer |= GlowLight.LIGHT_LAYER
	var full := radius * 2.0 / SHOCKWAVE.get_width() * 1.08
	s.scale = Vector2.ONE * full * 0.25
	get_parent().add_child(s)
	var tw := s.create_tween().set_parallel()
	tw.tween_property(s, ^"scale", Vector2.ONE * full, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(s, ^"modulate:a", 0.0, time * 1.6).set_delay(time * 0.3)
	tw.chain().tween_callback(s.queue_free)


## Cristal que aparece no alto e cai no ponto no fim do aviso.
func _make_shard(at: Vector2, windup: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = SHARD
	s.offset = Vector2(0, -SHARD.get_height() * 0.5)
	s.top_level = true
	s.z_index = 25
	s.global_position = at + Vector2(0, -620)
	s.modulate.a = 0.0
	s.visibility_layer |= GlowLight.LIGHT_LAYER
	add_child(s)
	var fall := minf(0.4, windup * 0.5)
	var tw := s.create_tween()
	tw.tween_interval(windup - fall - 0.2)
	tw.tween_property(s, ^"modulate:a", 1.0, 0.2)
	tw.tween_property(s, ^"global_position", at, fall).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	return s


func _shatter(s: Sprite2D) -> void:
	if not is_instance_valid(s):
		return
	s.reparent(get_parent())
	var tw := s.create_tween().set_parallel()
	tw.tween_property(s, ^"scale", Vector2(1.6, 0.3), 0.2)
	tw.tween_property(s, ^"modulate:a", 0.0, 0.25)
	tw.chain().tween_callback(s.queue_free)


## Toca `anim` ajustando a velocidade para que `anim_time` (s na velocidade normal) dure `real_time`.
func _play_timed(anim: String, anim_time: float, real_time: float) -> void:
	_play(anim, true, anim_time / maxf(real_time, 0.05))


static func _ground(screen_dir: Vector2) -> Vector2:
	return Vector2(screen_dir.x, screen_dir.y * 2.0).normalized()


static func _screen(ground_dir: Vector2) -> Vector2:
	return Vector2(ground_dir.x, ground_dir.y * 0.5)
