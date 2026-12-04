class_name ChainExecutor
extends Node2D
## Raios Encadeados (Issue #24): a cada `cooldown` acerta o inimigo mais próximo dentro de
## `range_px` e salta para o mais próximo ainda não atingido (até `count` alvos, `chain_range` por
## salto). Dano pelo mesmo caminho dos projéteis (`HurtboxComponent.receive`). Visual: Line2D
## serrilhada com a textura `chain_bolt` (tile), que tremula e some em BOLT_TIME.

const BOLT_TEX := preload("res://assets/effects/chain_bolt.png")
const BOLT_TIME: float = 0.22
const LIFT: float = 40.0

var player: Node2D
var stats: WeaponDef
var cooldown_left: float = 0.4
## Alvos (hurtboxes) do último disparo, na ordem dos saltos (testes e depuração).
var last_targets: Array[HurtboxComponent] = []
## Inimigos atingidos pelas descargas da Tempestade de Íons no último disparo.
var storm_hits: int = 0
var _rng := RandomNumberGenerator.new()


func set_stats(s: WeaponDef) -> void:
	stats = s


func _ready() -> void:
	_rng.seed = 2424
	top_level = true   # o raio fica no mundo, não acompanha o jogador depois de disparado
	global_position = Vector2.ZERO   # pontos do raio em coordenadas globais


func _physics_process(delta: float) -> void:
	if stats == null or player == null:
		return
	cooldown_left -= delta
	if cooldown_left > 0.0:
		return
	if fire() > 0:
		cooldown_left = stats.cooldown
	else:
		cooldown_left = 0.15   # sem alvo: tenta de novo logo


## Dispara agora; retorna quantos alvos foram atingidos.
func fire() -> int:
	last_targets.clear()
	storm_hits = 0
	var from := player.global_position + Vector2(0, -LIFT)
	var hit_ids := {}
	var points := PackedVector2Array([from])
	var reach := stats.range_px
	var origin := player.global_position
	for k in stats.count:
		var hb := _nearest(origin, reach, hit_ids)
		if hb == null:
			break
		hit_ids[hb.get_instance_id()] = true
		last_targets.append(hb)
		var atk := Damage.Attack.new()
		atk.base = stats.damage
		atk.type = stats.damage_type
		atk.crit_chance = stats.crit_chance
		atk.crit_mult = stats.crit_mult
		atk.knockback = stats.knockback
		hb.receive(atk, hb.global_position - origin, player, _rng)
		if stats.storm_radius > 0.0:   # Tempestade de Íons (#26): descarga em área em cada alvo
			var storm := Damage.Attack.new()
			storm.base = stats.damage * stats.storm_damage_scale
			storm.type = stats.damage_type
			storm.crit_chance = 0.0
			storm.knockback = stats.knockback
			storm_hits += AbilityRunner.area_damage(get_tree(), hb.global_position, stats.storm_radius, storm, player, _rng, hb.get_parent()).size()
			AbilityRunner.ring_fx(get_parent(), hb.global_position, stats.storm_radius, Color("#7FF3FF"), 0.26)
		points.append(hb.global_position)
		origin = hb.global_position
		reach = stats.chain_range
	if last_targets.is_empty():
		return 0
	_draw_bolt(points)
	Sfx.play(&"chain_zap", player.global_position, -4.0)
	return last_targets.size()


func _nearest(from: Vector2, max_range: float, skip: Dictionary) -> HurtboxComponent:
	var best: HurtboxComponent = null
	var best_d := max_range * max_range
	for n in HurtboxComponent.of_team(HitboxComponent.Team.ENEMY):
		var hb := n as HurtboxComponent
		if hb == null or skip.has(hb.get_instance_id()) or not hb.can_be_hit():
			continue
		var d := hb.global_position - from
		var dd := Vector2(d.x, d.y * 2.0).length_squared()   # distância no chão
		if dd < best_d:
			best_d = dd
			best = hb
	return best


func _draw_bolt(points: PackedVector2Array) -> void:
	var line := Line2D.new()
	line.texture = BOLT_TEX
	line.texture_mode = Line2D.LINE_TEXTURE_TILE
	line.width = 26.0 if stats.storm_radius <= 0.0 else 38.0
	if stats.storm_radius > 0.0:
		line.modulate = Color(1.3, 1.5, 1.8)
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	line.material = mat
	line.z_index = 40
	line.visibility_layer |= GlowLight.LIGHT_LAYER
	line.points = _jagged(points)
	add_child(line)
	var tw := line.create_tween()
	tw.tween_callback(func() -> void: line.points = _jagged(points)).set_delay(BOLT_TIME * 0.35)
	tw.tween_property(line, ^"modulate:a", 0.0, BOLT_TIME * 0.65)
	tw.tween_callback(line.queue_free)


## Serrilha cada segmento com desvios perpendiculares (mais no meio, zero nas pontas).
func _jagged(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array([points[0]])
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var seg := b - a
		var steps := maxi(2, int(seg.length() / 34.0))
		var normal := seg.orthogonal().normalized()
		for s in range(1, steps):
			var u := float(s) / steps
			out.append(a + seg * u + normal * _rng.randf_range(-14.0, 14.0) * sin(u * PI))
		out.append(b)
	return out
