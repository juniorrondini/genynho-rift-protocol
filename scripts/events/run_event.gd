class_name RunEvent
extends Node2D
## Base dos eventos da run (Issue #30): estrutura pré-renderizada (ativa/gasta), luz, interação por
## proximidade (o RunEvents escolhe o mais próximo e mostra o aviso) e conclusão.

const GROUP := &"run_events"

signal finished(event: RunEvent)

var def: EventDef
var used: bool = false
var rng := RandomNumberGenerator.new()

var _active: Node2D
var _used: Node2D
var _light: GlowLight
var _reach: float = 120.0
var _pulse: Tween


static func make(d: EventDef, seed_value: int) -> RunEvent:
	var e: RunEvent
	match d.kind:
		EventDef.Kind.SHRINE:
			e = CrystalShrine.new()
		EventDef.Kind.RIFT:
			e = UnstableRift.new()
		EventDef.Kind.TERMINAL:
			e = AncientTerminal.new()
		_:
			e = RunEvent.new()
	e.def = d
	e.rng.seed = seed_value
	e.name = String(d.id).to_pascal_case()
	return e


func _ready() -> void:
	add_to_group(GROUP)
	var lib := Chest.lib()
	_active = lib.make(def.prop_active, false, def.solid)
	_used = lib.make(def.prop_used, false, false)
	_used.visible = false
	add_child(_active)
	add_child(_used)
	_reach = lib.footprint_px(def.prop_active) * 0.8 + def.interact_reach
	_light = GlowLight.make(def.color, 0.8, 1.6)
	_light.position = Vector2(0, -60)
	add_child(_light)
	_pulse = _light.create_tween().set_loops()
	_pulse.tween_property(_light, ^"energy", 1.05, 1.1).set_trans(Tween.TRANS_SINE)
	_pulse.tween_property(_light, ^"energy", 0.7, 1.1).set_trans(Tween.TRANS_SINE)


## Distância no chão (y × 2) até um ponto do mundo.
func ground_distance(p: Vector2) -> float:
	var d := p - global_position
	return Vector2(d.x, d.y * 2.0).length()


func in_reach(p: Vector2) -> bool:
	return can_interact() and ground_distance(p) <= _reach


func can_interact() -> bool:
	return not used


## Texto do aviso: (título, ação).
func prompt() -> PackedStringArray:
	return PackedStringArray([def.display_name, def.verb])


## Ação do jogador. Retorna true se algo aconteceu (os filhos sobrescrevem).
func interact(_player: Player) -> bool:
	return false


## Mensagem curta para quando a interação é recusada (vida baixa etc.).
func refusal(_player: Player) -> String:
	return ""


## Marca como gasto: troca o sprite, apaga a luz.
func finish() -> void:
	if used:
		return
	used = true
	_active.visible = false
	_used.visible = true
	_used.scale = Vector2(1.06, 0.94)
	create_tween().tween_property(_used, ^"scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	if _pulse != null:
		_pulse.kill()
	var fade := _light.create_tween()
	fade.tween_property(_light, ^"energy", 0.0, 1.2)
	finished.emit(self)


## Explosão de faíscas na cor do evento (ativação).
func burst(at_height: float = 70.0, amount: int = 28) -> void:
	var p := CPUParticles2D.new()
	p.texture = load("res://assets/effects/spark_cyan.png")
	p.color = def.color * Color(1.5, 1.5, 1.5)
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = amount
	p.lifetime = 0.9
	p.direction = Vector2(0, -1)
	p.spread = 70.0
	p.initial_velocity_min = 120.0
	p.initial_velocity_max = 240.0
	p.gravity = Vector2(0, 260)
	p.scale_amount_min = 0.4
	p.scale_amount_max = 0.8
	p.position = Vector2(0, -at_height)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	p.material = mat
	p.z_index = 2
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.5, false).timeout.connect(p.queue_free)
