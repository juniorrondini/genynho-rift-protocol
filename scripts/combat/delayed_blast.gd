class_name DelayedBlast
extends Node2D
## Explosão com aviso (afixo Explosivo, #27): marca um círculo no chão e, após `delay`, causa
## `damage` (corrupção) ao jogador se ele estiver dentro do raio (medido no chão, y × 2).
## Fica no mundo, independente do elite que morreu.

const RING := preload("res://assets/effects/shockwave_ring.png")

var radius: float = 160.0
var damage: float = 20.0
var delay: float = 0.9
var color: Color = Color("#FFB066")
## Resultado (testes): o jogador foi atingido?
var hit_player: bool = false
var detonated: bool = false

var _telegraph: Telegraph
var _left: float = 0.0


func _ready() -> void:
	_left = delay
	_telegraph = Telegraph.new()
	add_child(_telegraph)
	_telegraph.show_circle(global_position, radius, delay)
	var light := GlowLight.make(color, 0.0, radius / 110.0)
	light.name = "Glow"
	add_child(light)
	light.create_tween().tween_property(light, ^"energy", 1.2, delay)


func _physics_process(delta: float) -> void:
	if detonated:
		return
	_left -= delta
	if _left <= 0.0:
		detonate()


func detonate() -> void:
	detonated = true
	_telegraph.cancel()
	var player := get_tree().get_first_node_in_group(&"player") as Player
	if player != null and is_instance_valid(player):
		var d := player.global_position - global_position
		if Vector2(d.x, d.y * 2.0).length() <= radius + 24.0:
			var atk := Damage.Attack.new()
			atk.base = damage
			atk.type = Damage.Type.CORRUPTION
			atk.crit_chance = 0.0
			atk.knockback = 260.0
			var rng := RandomNumberGenerator.new()
			hit_player = player.hurtbox.receive(atk, d, self, rng) != null
	EventBus.screen_shake_requested.emit(9.0, 0.25)
	Sfx.play(&"enemy_death", global_position, 3.0)
	var ring := Sprite2D.new()
	ring.texture = RING
	ring.modulate = color * Color(1.5, 1.5, 1.5)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	ring.material = mat
	ring.scale = Vector2(0.2, 0.1)
	ring.z_as_relative = false
	ring.z_index = -9
	add_child(ring)
	var target := radius * 2.0 / float(RING.get_width())
	var tw := create_tween().set_parallel()
	tw.tween_property(ring, ^"scale", Vector2(target, target * 0.5), 0.3).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, ^"modulate:a", 0.0, 0.45)
	tw.tween_property(get_node(^"Glow"), ^"energy", 0.0, 0.45)
	tw.chain().tween_callback(queue_free)
