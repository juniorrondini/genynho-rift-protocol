extends Node
## Vitrine de desenvolvimento dos projéteis (Issue #17): alterna os comportamentos da arma do
## Genynho contra uma formação fixa de slimes, com dois atiradores disparando esporos nele.
##   godot --path . -- --screen=projectiles
## Não é tela do jogo: serve para inspeção visual e para gravar a evidência (Movie Maker).

const MODE_SECONDS: float = 2.6
const MODES := [
	["Pulso", {}],
	["Atravessar (3)", {"pierce": 3}],
	["Ricochete (3)", {"bounces": 3, "bounce_range": 300.0}],
	["Fragmentação (5)", {"split_count": 5, "split_angle_deg": 80.0, "split_range": 260.0}],
	["Teleguiado", {"homing_turn_deg": 200.0, "homing_range": 520.0}],
]

var _arena: Node
var _player: Player
var _label: Label
var _mode: int = -1
var _t: float = 0.0
var _formation: Array[Enemy] = []


func _ready() -> void:
	_arena = (load("res://scenes/sandbox/combat_sandbox.tscn") as PackedScene).instantiate()
	_arena.set("live_count", 0)
	add_child(_arena)
	await get_tree().process_frame
	_player = get_tree().get_first_node_in_group(&"player") as Player
	_player.set_physics_process(true)
	_player.autofire = true
	var world: Node2D = _player.get_parent()
	var c := _player.global_position
	# formação em leque à direita do jogador
	for row in 3:
		for col in 4:
			var pos := c + Vector2(240 + col * 95, -130 + row * 115 + (col % 2) * 30)
			_formation.append(_spawn_enemy(world, pos, null))
	# dois atiradores à esquerda
	var orb: WeaponDef = load("res://data/weapons/infected_orb.tres")
	for k in 2:
		_spawn_enemy(world, c + Vector2(-380, -140 + k * 280), orb)
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_label = Label.new()
	_label.add_theme_font_override(&"font", UiFonts.manrope(800))
	_label.add_theme_font_size_override(&"font_size", 34)
	_label.add_theme_color_override(&"font_outline_color", Color("#14131F"))
	_label.add_theme_constant_override(&"outline_size", 10)
	_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_label.position = Vector2(-160, 70)
	_label.size = Vector2(320, 50)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layer.add_child(_label)
	_next_mode()


func _spawn_enemy(world: Node2D, pos: Vector2, ranged: WeaponDef) -> Enemy:
	var e: Enemy = (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate()
	var def: EnemyDef = (load("res://data/enemies/slime.tres") as EnemyDef).duplicate()
	def.max_health = 99999.0
	def.move_speed = 0.0
	def.contact_damage = 0.0
	def.ranged_weapon = ranged
	def.ranged_range = 900.0
	e.definition = def
	e.position = pos
	world.add_child(e)
	return e


func _process(delta: float) -> void:
	if _player == null:
		return
	_t += delta
	if _t >= MODE_SECONDS:
		_t = 0.0
		_next_mode()
	# vitrine: o Genynho não morre e os alvos não somem
	_player.health.heal(_player.health.max_health)
	for e in _formation:
		e.health.heal(e.health.max_health)


func _next_mode() -> void:
	_mode = (_mode + 1) % MODES.size()
	var w := (load("res://data/weapons/pulse.tres") as WeaponDef).duplicate() as WeaponDef
	var changes: Dictionary = MODES[_mode][1]
	for k: String in changes:
		w.set(k, changes[k])
	w.cooldown = 0.32
	_player.weapon = w
	_label.text = MODES[_mode][0]
