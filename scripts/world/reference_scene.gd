extends Node2D
## Cena de referência visual (Issue #13): define a barra de qualidade do jogo.
## Contém Genynho, inimigos, terreno com transições, vegetação, objetos, iluminação,
## sombras, partículas e HUD. Montada de forma determinística a partir de uma seed.

const W: int = 34
const H: int = 34
const SEED: int = 4242
## Borda decorativa (fora da área jogável): cobre o retângulo envolvente do losango jogável,
## então a câmera limitada a esse retângulo nunca mostra vazio.
const PAD: int = 19

@export var lights_enabled: bool = true
## Arena de combate: inimigos vivos (IA, dano) que reaparecem para manter `live_count`.
@export var live_enemies: bool = false
@export var live_count: int = 10
## Arena com SpawnDirector (orçamento de ameaça e ondas, Issue #20) em vez de `live_count` fixo.
@export var use_director: bool = false
@export var wave_table: WaveTable

const ENEMY_SCENE := preload("res://scenes/enemies/enemy.tscn")

var _rng := RandomNumberGenerator.new()
var _props: PropLibrary
var _placed: Array[Vector2] = []
## Navegação da horda (Issue #18): grade jogável W×H com obstáculos dos objetos.
var nav: NavGrid
var horde: Horde
var director: SpawnDirector

@onready var ground: TileMapLayer = $Ground
@onready var stone: TileMapLayer = $Stone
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
	_build_boundary()
	_place_props(center)
	_place_enemies(center)
	_apply_debug_start()
	_setup_camera()
	_setup_atmosphere()


## Inspeção visual: `-- --player-cell=c,r` posiciona o Genynho numa célula (ex.: cantos do mapa).
func _apply_debug_start() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--player-cell="):
			var parts := arg.trim_prefix("--player-cell=").split(",")
			if parts.size() == 2:
				player.position = ground.map_to_local(Vector2i(int(parts[0]), int(parts[1])))


# ----------------------------------------------------------------- terreno
func _build_ground() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = SEED
	noise.frequency = 0.09
	var moss_v := PackedByteArray()
	var cor_v := PackedByteArray()
	var stone_v := PackedByteArray()
	var gw := W + 2 * PAD
	var gh := H + 2 * PAD
	stone_v.resize((gw + 1) * (gh + 1))
	moss_v.resize((gw + 1) * (gh + 1))
	cor_v.resize((gw + 1) * (gh + 1))
	var cor_center := Vector2(W * 0.72, H * 0.62)
	var ruin_center := Vector2(W * 0.5 - 1.5, H * 0.5 - 2.5)  # piso antigo entre os pilares
	for gr in gh + 1:
		for gc in gw + 1:
			var c := gc - PAD
			var r := gr - PAD
			var i := gr * (gw + 1) + gc
			var p := Vector2(c, r)
			var n := noise.get_noise_2d(c, r)
			# trilha de terra serpenteando do canto até a clareira central
			var path_x: float = W * 0.5 + sin(float(r) * 0.28) * 4.0
			var on_path := absf(float(c) - path_x) < 1.6 + n * 1.2 and r < H * 0.55
			var clearing := p.distance_to(Vector2(W, H) * 0.5) < 3.2 + n * 2.0
			moss_v[i] = 0 if (on_path or clearing or n < -0.35) else 1
			cor_v[i] = 1 if p.distance_to(cor_center) < 3.6 + n * 3.0 else 0
			stone_v[i] = 1 if p.distance_to(ruin_center) < 2.6 + n * 1.5 else 0
	GroundBuilder.build(ground, gw, gh, [[stone, GroundBuilder.SRC_STONE, stone_v], [moss, GroundBuilder.SRC_MOSS, moss_v],
		[corrupt, GroundBuilder.SRC_CORRUPT, cor_v]], Vector2i(-PAD, -PAD))


## Vértices do losango jogável em coordenadas locais: topo, direita, baixo, esquerda.
func playable_corners() -> PackedVector2Array:
	return PackedVector2Array([
		ground.map_to_local(Vector2i(0, 0)) + Vector2(0, -32),
		ground.map_to_local(Vector2i(W - 1, 0)) + Vector2(64, 0),
		ground.map_to_local(Vector2i(W - 1, H - 1)) + Vector2(0, 32),
		ground.map_to_local(Vector2i(0, H - 1)) + Vector2(-64, 0),
	])


func _is_playable(pos: Vector2) -> bool:
	var cell := ground.local_to_map(pos)
	return cell.x >= 0 and cell.y >= 0 and cell.x < W and cell.y < H


## Parede invisível no contorno do losango (a floresta da borda é só cenário).
func _build_boundary() -> void:
	var body := StaticBody2D.new()
	body.name = "Boundary"
	var k := playable_corners()
	for i in 4:
		var seg := SegmentShape2D.new()
		seg.a = k[i]
		seg.b = k[(i + 1) % 4]
		var cs := CollisionShape2D.new()
		cs.shape = seg
		body.add_child(cs)
	add_child(body)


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
	# floresta densa na borda: emoldura a área jogável e esconde o limite
	_scatter(families["tree"], 160, 210.0, 0.0, center, true)
	_scatter(families["small"], 60, 150.0, 0.0, center, true)


func _scatter(names: Array, count: int, min_dist: float, clear_radius: float, center: Vector2, border: bool = false) -> void:
	var lo := Vector2i(1, 1)
	var hi := Vector2i(W - 2, H - 2)
	var view := camera_bounds().grow(220.0)
	if border:
		lo = Vector2i(-PAD, -PAD)
		hi = Vector2i(W + PAD - 1, H + PAD - 1)
	var tries := 0
	var placed := 0
	while placed < count and tries < count * 40:
		tries += 1
		var cell := Vector2i(_rng.randi_range(lo.x, hi.x), _rng.randi_range(lo.y, hi.y))
		var pos := ground.map_to_local(cell) + Vector2(_rng.randf_range(-30, 30), _rng.randf_range(-15, 15))
		var flat := Vector2(pos.x - center.x, (pos.y - center.y) * 2.0)
		if flat.length() < clear_radius:
			continue
		if border and (_is_playable(pos) or not view.has_point(pos)):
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
	var pool := ProjectilePool.new()
	pool.name = "Projectiles"
	world.add_child(pool)
	var fb := CombatFeedback.new()
	fb.name = "CombatFeedback"
	add_child(fb)
	if live_enemies:
		_start_horde(center)
		return
	# [id, posição, direção, animação]: um de cada inimigo do bioma, posados (Issue #19)
	var spots := [["slime", Vector2(250, 140), "w", "idle"], ["slime", Vector2(330, 60), "sw", "attack"],
		["slime", Vector2(420, 170), "w", "move"], ["beetle", Vector2(-420, 210), "se", "idle"],
		["drone", Vector2(470, -60), "sw", "idle"]]
	for s in spots:
		var def: EnemyDef = load("res://data/enemies/%s.tres" % s[0])
		var e := Node2D.new()
		e.position = center + s[1]
		var sh := Sprite2D.new()
		sh.texture = load("res://assets/effects/shadow_soft.png")
		sh.scale = Vector2.ONE * 0.7 * def.radius / 26.0
		e.add_child(sh)
		var spr := AnimatedSprite2D.new()
		spr.sprite_frames = def.sprite_frames
		spr.offset = def.sprite_offset
		spr.play("%s_%s" % [s[3], s[2]])
		spr.frame = _rng.randi_range(0, 4)
		e.add_child(spr)
		if lights_enabled:
			var l := GlowLight.make(Color(def.light_color, 1.0), def.light_color.a, 0.9)
			l.position = Vector2(0, -30)
			e.add_child(l)
		world.add_child(e)


# ----------------------------------------------------------------- câmera e atmosfera
## Retângulo envolvente do losango jogável (+ folga no topo para copas). Coberto pelo chão da borda.
func camera_bounds() -> Rect2:
	var k := playable_corners()
	return Rect2(Vector2(k[3].x, k[0].y - 200.0), Vector2(k[1].x - k[3].x, k[2].y - k[0].y + 200.0))


func _setup_camera() -> void:
	var cam := CameraRig.new()
	cam.name = "Camera"
	add_child(cam)
	cam.setup(player, camera_bounds())
	cam.make_current()


func _setup_atmosphere() -> void:
	if lights_enabled:
		var lf := LightField.new()
		lf.name = "LightField"
		lf.ambient = Color("#8FA6C9")
		add_child(lf)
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


## Grade navegável + Horde, depois os inimigos vivos. Espera um tick de física para que os corpos
## dos objetos já estejam no espaço consultado por `bake_obstacles`.
func _start_horde(center: Vector2) -> void:
	GameState.start_run(SEED)
	var gems := XpGemField.new()
	gems.name = "XpGems"
	world.add_child(gems)
	horde = Horde.new()
	horde.name = "Horde"
	world.add_child(horde)
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	nav = NavGrid.new(ground, Vector2i(W, H))
	nav.bake_obstacles(get_world_2d().direct_space_state)
	horde.setup(nav, player)
	if use_director:
		_start_director()
		return
	for i in live_count:
		_spawn_live_enemy(center)


## Debug/evidência: `-- --director-time=S` começa o diretor no segundo S da run.
func _start_director() -> void:
	director = SpawnDirector.new()
	director.name = "SpawnDirector"
	director.setup(wave_table if wave_table != null else load("res://data/spawning/forest_waves.tres"), SEED)
	director.nav = nav
	director.world = world
	director.player = player
	add_child(director)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--director-time="):
			director.fast_forward(float(arg.get_slice("=", 1)))


## Surge num anel ao redor do jogador, fora da tela próxima, sobre chão jogável.
func _spawn_live_enemy(around: Vector2) -> void:
	for attempt in 30:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(520.0, 820.0)
		var pos := around + Vector2(cos(a) * r, sin(a) * r * 0.5)
		if not _is_playable(pos) or (nav != null and not nav.is_walkable_at(pos)):
			continue
		var e: Enemy = ENEMY_SCENE.instantiate()
		e.position = pos
		e.killed.connect(func(_e: Enemy) -> void: _on_live_enemy_killed())
		world.add_child(e)
		return


func _on_live_enemy_killed() -> void:
	if is_inside_tree():
		get_tree().create_timer(1.2).timeout.connect(func() -> void: _spawn_live_enemy(player.global_position))
