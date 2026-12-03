extends Node2D
## Cena de referência visual (Issue #13): define a barra de qualidade do jogo.
## Contém Genynho, inimigos, terreno com transições, vegetação, objetos, iluminação,
## sombras, partículas e HUD. Montada de forma determinística a partir de uma seed.

const W: int = 34
const H: int = 34
const SEED: int = 4242

@export var lights_enabled: bool = true

var _rng := RandomNumberGenerator.new()
var _props: PropLibrary
var _placed: Array[Vector2] = []

@onready var ground: TileMapLayer = $Ground
@onready var moss: TileMapLayer = $Moss
@onready var corrupt: TileMapLayer = $Corrupt
@onready var world: Node2D = $World
@onready var player: Player = $World/Player


func _ready() -> void:
	_rng.seed = SEED
	_props = PropLibrary.new()
	_build_ground()
	var center := ground.map_to_local(Vector2i(W / 2, H / 2))
	player.position = center
	_place_props(center)
	_place_enemies(center)
	_setup_camera()
	_setup_atmosphere()


# ----------------------------------------------------------------- terreno
func _build_ground() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = SEED
	noise.frequency = 0.09
	var moss_v := PackedByteArray()
	var cor_v := PackedByteArray()
	moss_v.resize((W + 1) * (H + 1))
	cor_v.resize((W + 1) * (H + 1))
	var cor_center := Vector2(W * 0.72, H * 0.62)
	for r in H + 1:
		for c in W + 1:
			var p := Vector2(c, r)
			var n := noise.get_noise_2d(c, r)
			# trilha de terra serpenteando do canto até a clareira central
			var path_x: float = W * 0.5 + sin(float(r) * 0.28) * 4.0
			var on_path := absf(float(c) - path_x) < 1.6 + n * 1.2 and r < H * 0.55
			var clearing := p.distance_to(Vector2(W, H) * 0.5) < 3.2 + n * 2.0
			moss_v[r * (W + 1) + c] = 0 if (on_path or clearing or n < -0.35) else 1
			cor_v[r * (W + 1) + c] = 1 if p.distance_to(cor_center) < 3.6 + n * 3.0 else 0
	GroundBuilder.build(ground, W, H, [[moss, GroundBuilder.SRC_MOSS, moss_v], [corrupt, GroundBuilder.SRC_CORRUPT, cor_v]])


# ----------------------------------------------------------------- objetos
func _place_props(center: Vector2) -> void:
	# composição curada ao redor da clareira + dispersão por regras
	var curated := [
		["ruin_pillar_b", Vector2(-330, -150)], ["ruin_pillar_a", Vector2(300, -170)],
		["crystals_a", Vector2(-180, 120)], ["mushrooms_a", Vector2(250, 90)],
		["tree_ancient_b", Vector2(-520, 40)], ["tree_corrupted_a", Vector2(560, 210)],
		["rock_b", Vector2(-80, -230)], ["bush_a", Vector2(140, -210)],
		["stump_a", Vector2(-300, 230)], ["crystals_corrupt", Vector2(520, 380)],
	]
	for item in curated:
		_spawn_prop(item[0], center + item[1])
	var families := {
		"tree": ["tree_ancient_a", "tree_ancient_b", "tree_ancient_c", "tree_corrupted_b"],
		"small": ["bush_a", "bush_b", "mushrooms_a", "mushrooms_b", "rock_a", "rock_b"],
		"glow": ["crystals_a", "crystals_b"],
	}
	_scatter(families["tree"], 38, 260.0, 520.0, center)
	_scatter(families["small"], 60, 130.0, 360.0, center)
	_scatter(families["glow"], 14, 160.0, 380.0, center)


func _scatter(names: Array, count: int, min_dist: float, clear_radius: float, center: Vector2) -> void:
	var tries := 0
	var placed := 0
	while placed < count and tries < count * 40:
		tries += 1
		var cell := Vector2i(_rng.randi_range(1, W - 2), _rng.randi_range(1, H - 2))
		var pos := ground.map_to_local(cell) + Vector2(_rng.randf_range(-30, 30), _rng.randf_range(-15, 15))
		var flat := Vector2(pos.x - center.x, (pos.y - center.y) * 2.0)
		if flat.length() < clear_radius:
			continue
		if not _far_enough(pos, min_dist):
			continue
		if names[0].begins_with("tree") and corrupt.get_cell_source_id(corrupt.local_to_map(pos)) != -1:
			continue  # mantém a poça de corrupção visível e jogável
		_spawn_prop(names[_rng.randi() % names.size()], pos)
		placed += 1


func _far_enough(pos: Vector2, min_dist: float) -> bool:
	for q in _placed:
		if Vector2(pos.x - q.x, (pos.y - q.y) * 2.0).length() < min_dist:
			return false
	return true


func _spawn_prop(prop_name: String, pos: Vector2) -> void:
	var n := _props.make(prop_name, lights_enabled)
	n.position = pos
	world.add_child(n)
	_placed.append(pos)


# ----------------------------------------------------------------- inimigos
func _place_enemies(center: Vector2) -> void:
	var frames: SpriteFrames = load("res://assets/enemies/slime/slime_frames.tres")
	var spots := [[Vector2(250, 140), "w", "idle"], [Vector2(330, 60), "sw", "attack"], [Vector2(420, 170), "w", "move"]]
	for s in spots:
		var e := Node2D.new()
		e.position = center + s[0]
		var sh := Sprite2D.new()
		sh.texture = load("res://assets/effects/shadow_soft.png")
		sh.scale = Vector2(0.7, 0.7)
		e.add_child(sh)
		var spr := AnimatedSprite2D.new()
		spr.sprite_frames = frames
		spr.offset = Vector2(0, -44)
		spr.play("%s_%s" % [s[2], s[1]])
		spr.frame = _rng.randi_range(0, 4)
		e.add_child(spr)
		if lights_enabled:
			var l := PointLight2D.new()
			l.texture = PropLibrary.make_light_texture()
			l.color = Color("#E15BFF")
			l.energy = 0.5
			l.texture_scale = 0.9
			l.position = Vector2(0, -30)
			e.add_child(l)
		world.add_child(e)


# ----------------------------------------------------------------- câmera e atmosfera
func _setup_camera() -> void:
	var cam := Camera2D.new()
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 6.0
	var tl := ground.map_to_local(Vector2i(0, H - 1))
	var tr := ground.map_to_local(Vector2i(W - 1, 0))
	var top := ground.map_to_local(Vector2i(0, 0))
	var bot := ground.map_to_local(Vector2i(W - 1, H - 1))
	cam.limit_left = int(tl.x)
	cam.limit_right = int(tr.x)
	cam.limit_top = int(top.y - 200)
	cam.limit_bottom = int(bot.y)
	player.add_child(cam)
	cam.make_current()


func _setup_atmosphere() -> void:
	var cm := CanvasModulate.new()
	cm.color = Color("#8FA6C9") if lights_enabled else Color(1, 1, 1)
	add_child(cm)
	var spores := CPUParticles2D.new()
	spores.texture = load("res://assets/effects/spore.png")
	spores.amount = 70
	spores.lifetime = 7.0
	spores.preprocess = 7.0
	spores.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	spores.emission_rect_extents = Vector2(1100, 650)
	spores.direction = Vector2(0.2, -1)
	spores.spread = 40.0
	spores.gravity = Vector2.ZERO
	spores.initial_velocity_min = 6.0
	spores.initial_velocity_max = 18.0
	spores.scale_amount_min = 0.25
	spores.scale_amount_max = 0.6
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.3, Color(1, 1, 1, 0.9))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	spores.color_ramp = ramp
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	spores.material = mat
	spores.z_index = 50
	player.add_child(spores)
