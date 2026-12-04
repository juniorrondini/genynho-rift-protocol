class_name OrbitExecutor
extends Node2D
## Orbes Orbitais (Issue #24): `count` orbes girando em volta do jogador no plano do chão (elipse
## 2:1), cada um com uma HitboxComponent de dano contínuo (`orbit_hit_interval` por inimigo).

const FRAMES_TEX := preload("res://assets/effects/orbit_orb.png")
const SOLAR_TEX := preload("res://assets/effects/solar_orb.png")   ## Coroa Solar (#26)
const LIFT: float = 34.0   ## altura visual dos orbes (meio do corpo)

var player: Node2D
var stats: WeaponDef
var angle: float = 0.0
var _orbs: Array[Node2D] = []
static var _frames: Dictionary = {}   # textura -> SpriteFrames


func set_stats(s: WeaponDef) -> void:
	stats = s
	if is_inside_tree():
		_rebuild()


func _ready() -> void:
	visibility_layer |= GlowLight.LIGHT_LAYER
	_rebuild()


func _rebuild() -> void:
	for o in _orbs:
		o.queue_free()
	_orbs.clear()
	for i in stats.count:
		var orb := Node2D.new()
		orb.name = "Orb%d" % i
		var spr := AnimatedSprite2D.new()
		spr.sprite_frames = _orb_frames(SOLAR_TEX if stats.ignite_dps > 0.0 else FRAMES_TEX)
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		spr.material = mat
		spr.position = Vector2(0, -LIFT)
		spr.visibility_layer |= GlowLight.LIGHT_LAYER
		spr.play(&"loop")
		spr.frame = i % 6
		if stats.ignite_dps > 0.0:   # Coroa Solar (#26): sóis maiores
			spr.scale = Vector2.ONE * 1.3
		orb.add_child(spr)
		var hb := HitboxComponent.new()
		hb.team = HitboxComponent.Team.PLAYER
		hb.damage = stats.damage
		hb.knockback = stats.knockback
		hb.repeat_interval = stats.orbit_hit_interval
		hb.damage_type = stats.damage_type
		hb.crit_chance = stats.crit_chance
		hb.crit_mult = stats.crit_mult
		hb.source = player
		hb.position = Vector2(0, -LIFT)
		var cs := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = stats.projectile_radius
		cs.shape = circle
		hb.add_child(cs)
		if stats.ignite_dps > 0.0:
			hb.hit.connect(_on_orb_hit)
		orb.add_child(hb)
		orb.visibility_layer |= GlowLight.LIGHT_LAYER
		add_child(orb)
		_orbs.append(orb)
	_place()


func _physics_process(delta: float) -> void:
	if stats == null:
		return
	angle = fmod(angle + deg_to_rad(stats.orbit_speed_deg) * delta, TAU)
	_place()


func _place() -> void:
	var n := _orbs.size()
	for i in n:
		var a := angle + TAU * i / n
		_orbs[i].position = Vector2(cos(a), sin(a) * 0.5) * stats.orbit_radius
		# atrás do jogador (metade de cima da elipse) desenha antes dele
		_orbs[i].z_index = -1 if sin(a) < 0.0 else 1


func _on_orb_hit(hurtbox: HurtboxComponent) -> void:
	var p := player as Player
	if p != null and p.passives != null and hurtbox != null:
		p.passives.ignite(hurtbox.get_parent() as Node2D, stats.ignite_dps, stats.ignite_time)


static func _orb_frames(tex: Texture2D) -> SpriteFrames:
	if not _frames.has(tex):
		var sf := SpriteFrames.new()
		sf.remove_animation(&"default")
		sf.add_animation(&"loop")
		sf.set_animation_speed(&"loop", 12.0)
		sf.set_animation_loop(&"loop", true)
		for f in 6:
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(f * 64, 0, 64, 64)
			sf.add_frame(&"loop", at)
		_frames[tex] = sf
	return _frames[tex]
