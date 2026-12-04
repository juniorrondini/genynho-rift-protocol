class_name AbilityRunner
extends Node
## Habilidade ativa do jogador (Issue #25), filho do `Player`. Tecla `ability` (Q / botão direito /
## X no controle). Recarga em `cooldown_left`, reduzida pela Recarga do jogador e pela passiva
## Sobrecarga Energética (`refund`).
## Sobrecarga: onda de choque em volta do Genynho (dano + empurrão a todos os inimigos no raio,
## medido no chão) e, por `buff_duration` s, Recarga das armas a mais (modificador temporário).

signal cast(def: AbilityDef)

const RING := preload("res://assets/effects/shockwave_ring.png")
const BUFF_SOURCE := "ability:overcharge"

var def: AbilityDef
var player: Player
var cooldown_left: float = 0.0
## Recarga cheia do último uso (fixada no uso: o buff muda a Recarga logo depois).
var cooldown_full: float = 0.0
var buff_left: float = 0.0
## Resultado do último uso (testes e telemetria): inimigos atingidos.
var last_hits: int = 0
var _rng := RandomNumberGenerator.new()
## Debug/evidência: `--auto-ability` usa a habilidade quando há ≥ 3 inimigos no raio.
var _auto: bool = OS.get_cmdline_user_args().has("--auto-ability")


func setup(p: Player, d: AbilityDef) -> void:
	player = p
	def = d


## Recarga efetiva (s), com a Recarga do jogador.
func cooldown() -> float:
	if def == null:
		return 0.0
	var cdr := player.stats.block.value("cooldown_reduction") if player != null else 0.0
	return def.cooldown * (1.0 - cdr)


func ratio() -> float:
	var full := cooldown_full if cooldown_full > 0.0 else cooldown()
	return clampf(cooldown_left / full, 0.0, 1.0) if full > 0.0 else 0.0


func ready_to_cast() -> bool:
	return def != null and cooldown_left <= 0.0 and player != null and not player.health.is_dead()


## Reduz a recarga em `seconds` (passiva Sobrecarga Energética).
func refund(seconds: float) -> void:
	cooldown_left = maxf(0.0, cooldown_left - seconds)


func _physics_process(delta: float) -> void:
	if cooldown_left > 0.0:
		cooldown_left = maxf(0.0, cooldown_left - delta)
	if buff_left > 0.0:
		buff_left -= delta
		if buff_left <= 0.0:
			_end_buff()
	if _auto and ready_to_cast() and _enemies_in_reach() >= 3:
		try_cast()


func _enemies_in_reach() -> int:
	var n := 0
	for hb in HurtboxComponent.of_team(HitboxComponent.Team.ENEMY):
		var h := hb as HurtboxComponent
		if h != null and h.can_be_hit():
			var d := h.center() - player.global_position
			if Vector2(d.x, d.y * 2.0).length() <= def.radius * 0.8:
				n += 1
	return n


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ability") and not get_tree().paused:
		try_cast()


## Usa a habilidade se pronta. Retorna se usou.
func try_cast() -> bool:
	if not ready_to_cast():
		return false
	var area := player.stats.block.value("area")
	var atk := Damage.Attack.new()
	atk.base = def.damage
	atk.type = def.damage_type
	atk.damage_mult = player.stats.block.value("damage")
	atk.crit_chance = player.stats.block.value("crit_chance")
	atk.crit_mult = 1.5 * player.stats.block.value("crit_mult")
	atk.knockback = def.knockback
	last_hits = area_damage(player.get_tree(), player.global_position, def.radius * area, atk, player, _rng).size()
	cooldown_full = cooldown()
	cooldown_left = cooldown_full
	_start_buff()
	ring_fx(player.get_parent(), player.global_position, def.radius * area, Color("#46E6FF"), 0.42)
	ring_fx(player.get_parent(), player.global_position, def.radius * area * 0.6, Color("#FF9A3D"), 0.3)
	player.play_action("attack")
	EventBus.screen_shake_requested.emit(10.0, 0.25)
	EventBus.hit_stop_requested.emit(0.05)
	Sfx.play(&"overload", player.global_position, 2.0)
	cast.emit(def)
	return true


func _start_buff() -> void:
	if def.buff_duration <= 0.0 or def.buff_cooldown_reduction <= 0.0:
		return
	player.stats.block.remove_source(BUFF_SOURCE)
	player.stats.block.add_new("cooldown_reduction", StatModifier.Kind.FLAT, def.buff_cooldown_reduction, BUFF_SOURCE)
	player.apply_stats()
	buff_left = def.buff_duration
	player.sprite.modulate = Color(1.25, 1.15, 0.95)


func _end_buff() -> void:
	buff_left = 0.0
	if player == null or not is_instance_valid(player):
		return
	player.stats.block.remove_source(BUFF_SOURCE)
	player.apply_stats()
	player.sprite.modulate = Color.WHITE


func _exit_tree() -> void:
	if buff_left > 0.0:
		_end_buff()


## Dano em área no chão (y × 2) a todos os inimigos vivos; retorna os atingidos.
## `skip`: nó que não deve ser atingido (ex.: o inimigo que acabou de morrer).
static func area_damage(tree: SceneTree, center: Vector2, radius: float, atk: Damage.Attack, source: Node,
		rng: RandomNumberGenerator, skip: Node = null) -> Array[Node]:
	var hit: Array[Node] = []
	for hb in HurtboxComponent.of_team(HitboxComponent.Team.ENEMY).duplicate():
		var h := hb as HurtboxComponent
		if h == null or not is_instance_valid(h) or not h.is_inside_tree() or h.get_tree() != tree:
			continue
		var owner_node := h.get_parent()
		if owner_node == skip:
			continue
		var d := h.center() - center
		if Vector2(d.x, d.y * 2.0).length() > radius + h.radius():
			continue
		if h.receive(atk, d if d != Vector2.ZERO else Vector2.RIGHT, source, rng) != null:
			hit.append(owner_node)
	return hit


## Anel de energia que se expande no chão (elipse 2:1) e some.
static func ring_fx(parent: Node, at: Vector2, radius: float, color: Color, duration: float) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var ring := Sprite2D.new()
	ring.texture = RING
	ring.global_position = at
	ring.modulate = color * Color(1.6, 1.6, 1.6)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	ring.material = mat
	ring.z_as_relative = false
	ring.z_index = -9
	var target := radius * 2.0 / float(RING.get_width())
	ring.scale = Vector2.ONE * target * 0.15
	parent.add_child(ring)
	var tw := ring.create_tween().set_parallel()
	tw.tween_property(ring, ^"scale", Vector2.ONE * target, duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(ring, ^"modulate:a", 0.0, duration * 1.4).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ring.queue_free)
