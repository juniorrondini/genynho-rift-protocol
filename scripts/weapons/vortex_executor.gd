class_name VortexExecutor
extends Node2D
## Singularidade (evolução do Pulso, Issue #26): a cada `cooldown` lança um vórtice do Rift em
## direção ao inimigo mais próximo (até `range_px`). Ao parar, o vórtice puxa os inimigos num raio
## `vortex_radius` (no chão) para o centro e causa `vortex_tick_damage` a cada `vortex_tick` s por
## `vortex_duration` s; no fim implode com `damage` em todo o raio.

const PORTAL := preload("res://assets/effects/rift_portal.png")
const TRAVEL_MAX: float = 0.7
const LIFT: float = 30.0
const TINT := Color(1.25, 0.75, 1.6)

var player: Node2D
var stats: WeaponDef
var cooldown_left: float = 0.6
## Vórtices vivos: [{node, from, to, t, phase (0 = indo, 1 = puxando), left, tick}]
var vortices: Array[Dictionary] = []
## Totais (testes): inimigos implodidos no último fim de vórtice.
var last_implode_hits: int = 0
var _rng := RandomNumberGenerator.new()
static var _frames: SpriteFrames


func set_stats(s: WeaponDef) -> void:
	stats = s


func _ready() -> void:
	_rng.seed = 7070
	top_level = true
	global_position = Vector2.ZERO


func _physics_process(delta: float) -> void:
	if stats == null or player == null or not is_instance_valid(player):
		return
	cooldown_left -= delta
	if cooldown_left <= 0.0:
		cooldown_left = stats.cooldown if launch() else 0.2
	for i in range(vortices.size() - 1, -1, -1):
		if _step(vortices[i], delta):
			vortices.remove_at(i)


## Lança um vórtice no inimigo mais próximo. Retorna se lançou.
func launch() -> bool:
	var target := _nearest(player.global_position, stats.range_px)
	if target == Vector2.INF:
		return false
	var node := Node2D.new()
	node.global_position = player.global_position
	var spr := AnimatedSprite2D.new()
	spr.sprite_frames = _portal_frames()
	spr.play(&"loop")
	spr.position = Vector2(0, -LIFT)
	spr.scale = Vector2.ONE * 0.35
	spr.modulate = TINT
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	spr.material = mat
	node.add_child(spr)
	node.add_child(GlowLight.make(Color("#C77DFF"), 0.9, stats.vortex_radius / 110.0))
	add_child(node)
	var travel := clampf(player.global_position.distance_to(target) / maxf(stats.projectile_speed, 1.0), 0.15, TRAVEL_MAX)
	vortices.append({"node": node, "from": player.global_position, "to": target, "t": 0.0, "travel": travel,
		"phase": 0, "left": stats.vortex_duration, "tick": 0.0, "sprite": spr})
	Sfx.play(&"overload", player.global_position, -8.0, 0.2)
	return true


func _step(v: Dictionary, delta: float) -> bool:
	var node: Node2D = v["node"]
	var spr: AnimatedSprite2D = v["sprite"]
	if int(v["phase"]) == 0:
		v["t"] = float(v["t"]) + delta
		var u := clampf(float(v["t"]) / float(v["travel"]), 0.0, 1.0)
		node.global_position = (v["from"] as Vector2).lerp(v["to"], 1.0 - pow(1.0 - u, 2.0))
		if u >= 1.0:
			v["phase"] = 1
			var tw := spr.create_tween()
			tw.tween_property(spr, ^"scale", Vector2.ONE * stats.vortex_radius * 2.0 / 256.0, 0.25).set_ease(Tween.EASE_OUT)
		return false
	var center := node.global_position
	_pull(center, delta)
	v["tick"] = float(v["tick"]) - delta
	if float(v["tick"]) <= 0.0:
		v["tick"] = stats.vortex_tick
		var atk := _attack(stats.vortex_tick_damage)
		atk.knockback = 0.0
		AbilityRunner.area_damage(get_tree(), center, stats.vortex_radius, atk, player, _rng)
	v["left"] = float(v["left"]) - delta
	if float(v["left"]) > 0.0:
		return false
	_implode(center)
	var tw := node.create_tween()
	tw.tween_property(spr, ^"scale", Vector2.ONE * 0.05, 0.18).set_ease(Tween.EASE_IN)
	tw.tween_callback(node.queue_free)
	return true


## Puxa inimigos no raio para o centro (mais forte perto da borda; nada no centro).
func _pull(center: Vector2, delta: float) -> void:
	for n in get_tree().get_nodes_in_group(&"enemies"):
		var e := n as Enemy
		if e == null or e.dead:
			continue
		var d := center - e.global_position
		var ground := Vector2(d.x, d.y * 2.0).length()
		if ground > stats.vortex_radius or ground < 8.0:
			continue
		e.pull(d.normalized() * stats.vortex_pull * delta)


func _implode(center: Vector2) -> void:
	var atk := _attack(stats.damage)
	atk.knockback = 260.0
	last_implode_hits = AbilityRunner.area_damage(get_tree(), center, stats.vortex_radius, atk, player, _rng).size()
	AbilityRunner.ring_fx(get_parent(), center, stats.vortex_radius, Color("#C77DFF"), 0.35)
	EventBus.screen_shake_requested.emit(6.0, 0.18)


func _attack(base: float) -> Damage.Attack:
	var atk := Damage.Attack.new()
	atk.base = base
	atk.type = stats.damage_type
	atk.crit_chance = stats.crit_chance
	atk.crit_mult = stats.crit_mult
	return atk


func _nearest(from: Vector2, max_range: float) -> Vector2:
	var best := Vector2.INF
	var best_d := max_range * max_range
	for n in HurtboxComponent.of_team(HitboxComponent.Team.ENEMY):
		var hb := n as HurtboxComponent
		if hb == null or not hb.can_be_hit():
			continue
		var d := hb.global_position - from
		var dd := Vector2(d.x, d.y * 2.0).length_squared()
		if dd < best_d:
			best_d = dd
			best = hb.global_position
	return best


static func _portal_frames() -> SpriteFrames:
	if _frames == null:
		_frames = SpriteFrames.new()
		_frames.remove_animation(&"default")
		_frames.add_animation(&"loop")
		_frames.set_animation_speed(&"loop", 16.0)
		_frames.set_animation_loop(&"loop", true)
		for f in int(PORTAL.get_width() / 256):
			var at := AtlasTexture.new()
			at.atlas = PORTAL
			at.region = Rect2(f * 256, 0, 256, 128)
			_frames.add_frame(&"loop", at)
	return _frames
