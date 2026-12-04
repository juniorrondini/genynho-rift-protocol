class_name EliteAffixes
extends Node2D
## Comportamentos e visual dos afixos de um elite (Issue #27). Filho do Enemy; os multiplicadores
## de atributo já vieram na cópia do EnemyDef (WaveTable.make_elite).
##   Blindado      resistência a todos os tipos, recuo reduzido; placas cintilando
##   Veloz         (atributos) + rastro de imagens residuais
##   Vampírico     cura a cada acerto no jogador e regenera; gotas vermelhas sugadas
##   Explosivo     ao morrer, área marcada no chão e explosão após `explode_delay`
##   Rift-tocado   salta pelo Rift em direção ao jogador a cada `blink_interval`
## Cada afixo acrescenta partículas na sua cor; a luz e a aura do elite tomam a cor do 1º afixo.

const TRAIL_EVERY: float = 0.07
const TRAIL_LIFE: float = 0.28
## Distância mínima ao alvo para saltar (perto ele só persegue).
const BLINK_MIN_GAP: float = 280.0

var enemy: Enemy
var affixes: Array[AffixDef] = []
var resist: float = 0.0
var knockback_mult: float = 1.0
var lifesteal: float = 0.0
var regen: float = 0.0
var explode: AffixDef = null
var blink: AffixDef = null
var swift: bool = false
var blinks: int = 0
var healed: float = 0.0

var _blink_left: float = 0.0
var _trail_left: float = 0.0
var _drain: CPUParticles2D


static func attach(e: Enemy, list: Array[AffixDef]) -> EliteAffixes:
	var c := EliteAffixes.new()
	c.name = "EliteAffixes"
	c.enemy = e
	c.affixes = list
	e.add_child(c)
	return c


## "Besouro Blindado Veloz" (nome do inimigo + adjetivos dos afixos).
static func title_of(def: EnemyDef) -> String:
	var base := tr_name(def)
	for a in def.affixes:
		base += " " + a.display_name
	return base


static func tr_name(def: EnemyDef) -> String:
	if def.name_key != "":
		var t := TranslationServer.translate(def.name_key)
		if t != def.name_key:
			return t
	return String(def.id).capitalize()


func _ready() -> void:
	for a in affixes:
		resist = maxf(resist, a.resist)
		knockback_mult *= a.knockback_mult
		lifesteal += a.lifesteal
		regen += a.regen
		if a.explode_radius > 0.0:
			explode = a
		if a.blink_interval > 0.0:
			blink = a
		if a.speed_mult > 1.2:
			swift = true
		_add_motes(a)
	if resist > 0.0:
		for t in [Damage.Type.PHYSICAL, Damage.Type.ENERGY, Damage.Type.CORRUPTION]:
			enemy.hurtbox.resistances[t] = clampf(float(enemy.hurtbox.resistances.get(t, 0.0)) + resist, -1.0, Damage.MAX_RESIST)
	enemy.knock_scale *= knockback_mult
	if lifesteal > 0.0:
		enemy.contact.hit.connect(_on_contact_hit)
		_drain = _particles(load("res://assets/effects/spark_magenta.png"), Color("#FF5C6E"), 0)
		_drain.one_shot = true
		_drain.emitting = false
		_drain.amount = 14
		_drain.lifetime = 0.5
		_drain.initial_velocity_min = 60.0
		_drain.initial_velocity_max = 120.0
		_drain.direction = Vector2(0, -1)
		_drain.spread = 70.0
	if explode != null:
		enemy.killed.connect(_on_killed)
	if blink != null:
		_blink_left = blink.blink_interval * 0.6
	_tint_elite_visuals()


func _physics_process(delta: float) -> void:
	if enemy == null or enemy.dead:
		return
	if regen > 0.0 and enemy.health.health < enemy.health.max_health:
		var amount := enemy.health.max_health * regen * delta
		enemy.health.heal(amount)
		healed += amount
	if swift:
		_trail_left -= delta
		if _trail_left <= 0.0 and enemy.velocity.length_squared() > 400.0:
			_trail_left = TRAIL_EVERY
			_afterimage()
	if blink != null:
		_blink_left -= delta
		if _blink_left <= 0.0:
			_blink_left = blink.blink_interval
			try_blink()


# ----------------------------------------------------------------- comportamentos
func _on_contact_hit(_hurtbox: HurtboxComponent) -> void:
	if enemy.dead:
		return
	var amount := enemy.health.max_health * lifesteal
	healed += enemy.health.heal(amount)
	if _drain != null:
		_drain.restart()


func _on_killed(_e: Enemy) -> void:
	var world := enemy.get_parent()
	if world == null:
		return
	var blast := DelayedBlast.new()
	blast.radius = explode.explode_radius
	blast.damage = explode.explode_damage
	blast.delay = explode.explode_delay
	blast.color = explode.color
	blast.position = enemy.global_position
	world.add_child.call_deferred(blast)


## Salta pelo Rift `blink_distance` em direção ao alvo (no chão), se o destino for caminhável.
## Retorna true se saltou.
func try_blink() -> bool:
	var target := enemy.target
	if target == null or not is_instance_valid(target):
		return false
	var to := target.global_position - enemy.global_position
	var ground := Vector2(to.x, to.y * 2.0)
	if ground.length() < BLINK_MIN_GAP:
		return false
	var step := ground.normalized() * minf(blink.blink_distance, ground.length() - BLINK_MIN_GAP * 0.6)
	var dest := enemy.global_position + Vector2(step.x, step.y * 0.5)
	var horde := enemy.get_tree().get_first_node_in_group(Horde.GROUP) as Horde
	if horde != null and horde.grid != null and not horde.grid.is_walkable_at(dest):
		return false
	_rift_flash(enemy.global_position)
	enemy.global_position = dest
	_rift_flash(dest)
	blinks += 1
	return true


# ----------------------------------------------------------------- visual
func _tint_elite_visuals() -> void:
	if affixes.is_empty():
		return
	var c := affixes[0].color
	var aura := enemy.get_node_or_null(^"EliteAura") as CanvasItem
	if aura != null:
		aura.modulate = Color.WHITE.lerp(c, 0.7) * Color(1.3, 1.3, 1.3)
	for child in enemy.get_children():
		if child is GlowLight:
			(child as GlowLight).color = c


## Partículas na cor do afixo orbitando o corpo (cada afixo, uma nuvem).
func _add_motes(a: AffixDef) -> void:
	var tex: Texture2D = load("res://assets/effects/spark_cyan.png")
	var p := _particles(tex, a.color, affixes.find(a))
	p.amount = 10
	p.lifetime = 1.2
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE_SURFACE
	p.emission_sphere_radius = enemy.body_radius() * 1.3
	p.direction = Vector2(0, -1)
	p.spread = 30.0
	p.initial_velocity_min = 12.0
	p.initial_velocity_max = 30.0


func _particles(tex: Texture2D, color: Color, index: int) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.texture = tex
	p.color = color * Color(1.4, 1.4, 1.4)
	p.gravity = Vector2.ZERO
	p.scale_amount_min = 0.3
	p.scale_amount_max = 0.6
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.3, Color(1, 1, 1, 1))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	p.material = mat
	p.position = Vector2(0, -enemy.definition.hurt_height - index * 8.0)
	p.z_index = 1
	add_child(p)
	return p


## Imagem residual do quadro atual (rastro do Veloz).
func _afterimage() -> void:
	var spr := enemy.sprite
	if spr.sprite_frames == null or not spr.sprite_frames.has_animation(spr.animation):
		return
	var ghost := Sprite2D.new()
	ghost.texture = spr.sprite_frames.get_frame_texture(spr.animation, spr.frame)
	ghost.offset = spr.offset
	ghost.scale = spr.scale
	ghost.flip_h = spr.flip_h
	ghost.top_level = true
	ghost.global_position = enemy.global_position
	ghost.modulate = Color(0.4, 1.0, 0.75, 0.45)
	ghost.z_index = -1
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	ghost.material = mat
	add_child(ghost)
	var tw := ghost.create_tween()
	tw.tween_property(ghost, ^"modulate:a", 0.0, TRAIL_LIFE)
	tw.tween_callback(ghost.queue_free)


static var _rift_frames: SpriteFrames


## Lampejo do Rift na origem e no destino do salto.
func _rift_flash(at: Vector2) -> void:
	if _rift_frames == null:
		var tex: Texture2D = load("res://assets/effects/rift_portal.png")
		_rift_frames = SpriteFrames.new()
		_rift_frames.set_animation_loop(&"default", false)
		_rift_frames.set_animation_speed(&"default", 24.0)
		for f in int(tex.get_width() / 256):
			var at_tex := AtlasTexture.new()
			at_tex.atlas = tex
			at_tex.region = Rect2(f * 256, 0, 256, 128)
			_rift_frames.add_frame(&"default", at_tex)
	var fx := AnimatedSprite2D.new()
	fx.sprite_frames = _rift_frames
	fx.top_level = true
	fx.global_position = at
	fx.scale = Vector2.ONE * 0.55 * enemy.definition.visual_scale
	fx.z_as_relative = false
	fx.z_index = -9
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	fx.material = mat
	var world := enemy.get_parent()
	if world == null:
		return
	world.add_child(fx)
	fx.play()
	var tw := fx.create_tween()
	tw.tween_property(fx, ^"modulate:a", 0.0, 0.5)
	tw.tween_callback(fx.queue_free)
