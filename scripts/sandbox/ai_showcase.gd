extends Node
## Vitrine de desenvolvimento da IA (Issue #18): o Genynho percorre a clareira entre ruínas e
## árvores enquanto a horda o segue pelo campo de fluxo, contornando os obstáculos. Perseguidores,
## tanques e atiradores (definidos por dados sobre a arte do slime, até a arte própria no #19)
## mostram os telegraphs no chão.
##   godot --path . -- --screen=ai
## Não é tela do jogo: serve para inspeção visual e para gravar a evidência (Movie Maker).

const CHASERS: int = 34
const TANKS: int = 3
const SHOOTERS: int = 3
## Percurso do Genynho: direção de entrada (teclado) e duração de cada trecho, em laço.
const ROUTE := [
	[Vector2(1, 0), 1.6], [Vector2(0, 1), 1.4], [Vector2(-1, 0), 2.2],
	[Vector2(0, -1), 1.8], [Vector2(1, 0), 0.8], [Vector2(0, 0), 1.2],
]

var _arena: Node
var _player: Player
var _horde: Horde
var _leg: int = 0
var _leg_t: float = 0.0
var _crew: Array[Enemy] = []


func _ready() -> void:
	_arena = (load("res://scenes/sandbox/combat_sandbox.tscn") as PackedScene).instantiate()
	_arena.set("live_count", 0)
	add_child(_arena)
	while _arena.get("nav") == null:   # a arena monta a grade após um tick de física
		await get_tree().physics_frame
	_player = get_tree().get_first_node_in_group(&"player") as Player
	_player.set_physics_process(true)
	_horde = _arena.get("horde") as Horde
	var nav: NavGrid = _arena.get("nav")
	var world: Node2D = _player.get_parent()
	var rng := RandomNumberGenerator.new()
	rng.seed = 18
	var orb: WeaponDef = load("res://data/weapons/infected_orb.tres")
	var kinds: Array = []
	for i in CHASERS:
		kinds.append(EnemyDef.Archetype.CHASER)
	for i in TANKS:
		kinds.append(EnemyDef.Archetype.TANK)
	for i in SHOOTERS:
		kinds.append(EnemyDef.Archetype.RANGED)
	for kind: EnemyDef.Archetype in kinds:
		for attempt in 40:
			var a := rng.randf() * TAU
			var r := rng.randf_range(560.0, 1000.0)
			var pos := _player.global_position + Vector2(cos(a) * r, sin(a) * r * 0.5)
			if nav.is_walkable_at(pos):
				_crew.append(_spawn(world, pos, kind, orb))
				break
	_add_caption()


func _spawn(world: Node2D, pos: Vector2, kind: EnemyDef.Archetype, orb: WeaponDef) -> Enemy:
	var e: Enemy = (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate()
	var def: EnemyDef = (load("res://data/enemies/slime.tres") as EnemyDef).duplicate()
	def.archetype = kind
	def.max_health = 99999.0
	def.contact_damage = 0.0
	match kind:
		EnemyDef.Archetype.TANK:
			def.move_speed = 90.0
			def.radius = 34.0
			def.super_armor = true
			def.frontal_resist = 0.5
			def.attack_range = 260.0
			def.windup_time = 0.6
			def.attack_time = 0.35
			def.attack_speed_mult = 4.0
		EnemyDef.Archetype.RANGED:
			def.ranged_weapon = orb
			def.attack_cooldown = 1.6
	e.definition = def
	e.position = pos
	world.add_child(e)
	if kind == EnemyDef.Archetype.TANK:
		e.sprite.scale = Vector2.ONE * 1.3   # lê-se como o "pesado" do grupo
	return e


func _add_caption() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var label := Label.new()
	label.add_theme_font_override(&"font", UiFonts.manrope(800))
	label.add_theme_font_size_override(&"font_size", 28)
	label.add_theme_color_override(&"font_outline_color", Color("#14131F"))
	label.add_theme_constant_override(&"outline_size", 10)
	label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	label.position = Vector2(-330, 70)
	label.size = Vector2(660, 44)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text = "Horda: %d perseguidores · %d tanques · %d atiradores" % [CHASERS, TANKS, SHOOTERS]
	layer.add_child(label)


func _process(delta: float) -> void:
	if _player == null:
		return
	_leg_t += delta
	var leg: Array = ROUTE[_leg]
	if _leg_t >= float(leg[1]):
		_leg_t = 0.0
		_leg = (_leg + 1) % ROUTE.size()
		leg = ROUTE[_leg]
	var d: Vector2 = leg[0]
	_set_action(&"move_right", d.x > 0.0)
	_set_action(&"move_left", d.x < 0.0)
	_set_action(&"move_down", d.y > 0.0)
	_set_action(&"move_up", d.y < 0.0)
	# vitrine: ninguém morre
	_player.invulnerable = true
	_player.health.heal(_player.health.max_health)
	for e in _crew:
		e.health.heal(e.health.max_health)


func _set_action(action: StringName, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)
