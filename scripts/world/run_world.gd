class_name RunWorld
extends Node2D
## Run com mapa procedural (Issue #14): gera o MapData pela seed e o aplica ao mundo:
## chão com transições Wang (TileMapLayers), paredes de floresta (colisão nas bordas), objetos,
## NavGrid da horda, SpawnDirector (#20), XP (#21), câmera e pausa com a seed.
##
## Argumentos (debug/evidência): `--seed=N` (padrão: aleatória), `--overview` (mapa inteiro,
## sem inimigos nem HUD), `--director-time=S` (diretor começa no segundo S), `--show-pause`,
## `--biome=forest|ruins` (#49; padrão: o escolhido no portal, senão a floresta).

## Faixa extra de chão (células) além da grade do mapa: a câmera nunca mostra vazio.
const EXTRA: int = 12
const CAMERA_MARGIN: float = 360.0

@export var lights_enabled: bool = true
@export var use_director: bool = true
@export var gen_params: MapGenParams
@export var wave_table: WaveTable
## Seed fixa (> 0) para testes e cenas montadas; 0 = `--seed=N` ou aleatória.
@export var fixed_seed: int = 0

## Seed da próxima run, definida pela tela de fim (#39): > 0 repete a seed; -1 sorteia uma nova
## (ignora `--seed`); 0 = regra normal. Consumida no `_ready`.
static var next_seed: int = 0
## Bioma da próxima run (#49), escolhido no portal do HUB; consumido no `_ready`.
static var next_biome: StringName = &""

var map: MapData
var map_seed: int = 0
var biome: BiomeDef
var nav: NavGrid
var horde: Horde
var director: SpawnDirector
var pause_menu: PauseMenu
var loot: RunLoot
var events: RunEvents
var overview: bool = false
var gen_ms: float = 0.0

@onready var ground: TileMapLayer = $Ground
@onready var stone: TileMapLayer = $Stone
@onready var moss: TileMapLayer = $Moss
@onready var corrupt: TileMapLayer = $Corrupt
@onready var world: Node2D = $World
@onready var player: Player = $World/Player


func _ready() -> void:
	if fixed_seed > 0:
		map_seed = fixed_seed
	elif next_seed > 0:
		map_seed = next_seed
	elif next_seed < 0:
		map_seed = randi_range(1, 999_999)
	else:
		map_seed = seed_from_args()
	next_seed = 0
	biome = BiomeDef.get_def(biome_from_args(next_biome))
	if biome == null:
		biome = BiomeDef.get_def(&"forest")
	next_biome = &""
	_apply_biome()
	overview = OS.get_cmdline_user_args().has("--overview")
	var t0 := Time.get_ticks_usec()
	map = MapGenerator.new(gen_params).generate(map_seed)
	gen_ms = (Time.get_ticks_usec() - t0) / 1000.0
	print("RUN seed=%d biome=%s gen=%.0fms floor=%d objects=%d" % [map_seed, biome.id, gen_ms, map.floor_count(), map.objects.size()])
	GameState.start_run(map_seed, biome.id)
	GameState.run_clock = true
	build_ground()
	_build_walls()
	_place_objects()
	player.position = cell_position(map.spawn)
	if overview:
		_setup_overview()
	else:
		_setup_camera()
	Atmosphere.setup(self, player, lights_enabled, biome.id)
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	pause_menu.map_seed = map_seed
	add_child(pause_menu)
	if not overview:
		LevelUpScreen.attach(self)
		RunEndScreen.attach(self)
		EliteHud.attach(self)
		loot = RunLoot.attach(self, world, map_seed)
	events = RunEvents.attach(self, world, map, map_seed, cell_position)   # também na visão geral
	if biome.anomaly_damage > 0.0 and not overview:
		AnomalyField.attach(self, biome, map, ground, player)
	if not overview and OS.get_cmdline_user_args().has("--events-showcase"):
		_events_showcase()
	if OS.get_cmdline_user_args().has("--show-pause"):   # evidência: abre a pausa logo após entrar
		get_tree().create_timer(0.6).timeout.connect(pause_menu.open)
	_setup_combat()


## `--biome=id` vence; senão `fallback` (escolha do portal); senão a floresta.
static func biome_from_args(fallback: StringName = &"") -> StringName:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--biome="):
			return StringName(a.get_slice("=", 1))
	return fallback if fallback != &"" else &"forest"


## O bioma troca o chão (mesmo layout de fontes), as ondas, o mapa e o chefe; o que a cena
## exportou explicitamente (testes, cena de referência) continua valendo.
func _apply_biome() -> void:
	if biome.tileset != null:
		for layer: TileMapLayer in [ground, stone, moss, corrupt]:
			layer.tile_set = biome.tileset
	if gen_params == null:
		gen_params = biome.gen_params
	if wave_table == null:
		wave_table = biome.wave_table


## `--seed=N`; sem argumento, uma seed nova a cada run.
static func seed_from_args() -> int:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			return int(a.get_slice("=", 1))
	var r := RandomNumberGenerator.new()
	r.randomize()
	return r.randi_range(1, 999_999)


func cell_position(c: Vector2i) -> Vector2:
	return ground.map_to_local(c)


# ----------------------------------------------------------------- chão
## Terreno por célula -> vértices (cantos) por camada; um vértice entra na camada quando ao
## menos 2 das 4 células em volta dele são daquele terreno (Skill autotiling-transitions).
func build_ground() -> void:
	var gw := map.width + 2 * EXTRA
	var overlays := []
	for spec in [[stone, GroundBuilder.SRC_STONE, MapData.Terrain.STONE],
			[moss, GroundBuilder.SRC_MOSS, MapData.Terrain.MOSS],
			[corrupt, GroundBuilder.SRC_CORRUPT, MapData.Terrain.CORRUPT]]:
		var vtx := PackedByteArray()
		vtx.resize((gw + 1) * (gw + 1))
		for vr in gw + 1:
			for vc in gw + 1:
				var n := 0
				for o: Vector2i in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
					var c := Vector2i(vc - EXTRA, vr - EXTRA) + o
					if map.terrain_at(c) == spec[2]:
						n += 1
				vtx[vr * (gw + 1) + vc] = 1 if n >= 2 else 0
		overlays.append([spec[0], spec[1], vtx])
	GroundBuilder.build(ground, gw, gw, overlays, Vector2i(-EXTRA, -EXTRA))


# ----------------------------------------------------------------- paredes e objetos
## Colisão das paredes de floresta que tocam o chão, em faixas por linha (paralelogramos):
## poucas formas em vez de uma por célula.
func _build_walls() -> void:
	var body := StaticBody2D.new()
	body.name = "Walls"
	body.collision_layer = 1
	for r in map.height:
		var c := 0
		while c < map.width:
			if not _is_edge_wall(Vector2i(c, r)):
				c += 1
				continue
			var c0 := c
			while c + 1 < map.width and _is_edge_wall(Vector2i(c + 1, r)):
				c += 1
			var a := cell_position(Vector2i(c0, r))
			var b := cell_position(Vector2i(c, r))
			var poly := CollisionPolygon2D.new()
			poly.polygon = PackedVector2Array([a + Vector2(0, -32), b + Vector2(64, 0), b + Vector2(0, 32), a + Vector2(-64, 0)])
			body.add_child(poly)
			c += 1
	add_child(body)


func _is_edge_wall(c: Vector2i) -> bool:
	if map.is_walkable(c):
		return false
	for o in MapGenerator.N8:
		if map.is_walkable(c + o):
			return true
	return false


func _place_objects() -> void:
	var lib := PropLibrary.new() if biome.props_json == "" else PropLibrary.new(biome.props_json, biome.props_png)
	if not biome.prop_lights.is_empty():
		lib.lights = biome.prop_lights
	for o in map.objects:
		var n := lib.make(o["name"], lights_enabled, o["solid"])
		n.position = cell_position(Vector2i(int(o["cell"][0]), int(o["cell"][1]))) + Vector2(o["offset"][0], o["offset"][1])
		world.add_child(n)


## Retângulo (mundo) que envolve todo o chão jogável.
func floor_bounds() -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for r in map.height:
		for c in map.width:
			if map.walkable[r * map.width + c] == 1:
				var p := cell_position(Vector2i(c, r))
				lo = lo.min(p)
				hi = hi.max(p)
	return Rect2(lo, hi - lo)


# ----------------------------------------------------------------- câmera
func _setup_camera() -> void:
	var cam := CameraRig.new()
	cam.name = "Camera"
	add_child(cam)
	cam.setup(player, floor_bounds().grow(CAMERA_MARGIN))
	cam.make_current()


func _setup_overview() -> void:
	var b := floor_bounds().grow(260.0)
	var cam := Camera2D.new()
	cam.name = "OverviewCamera"
	cam.position = b.get_center()
	var vp := get_viewport().get_visible_rect().size
	var z := minf(vp.x / b.size.x, vp.y / b.size.y)
	cam.zoom = Vector2(z, z)
	add_child(cam)
	cam.make_current()
	var hud := get_node_or_null(^"Hud") as CanvasLayer
	if hud != null:
		hud.visible = false


# ----------------------------------------------------------------- combate
func _setup_combat() -> void:
	var pool := ProjectilePool.new()
	pool.name = "Projectiles"
	world.add_child(pool)
	var fb := CombatFeedback.new()
	fb.name = "CombatFeedback"
	add_child(fb)
	var gems := XpGemField.new()
	gems.name = "XpGems"
	world.add_child(gems)
	horde = Horde.new()
	horde.name = "Horde"
	world.add_child(horde)
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	nav = NavGrid.new(ground, Vector2i(map.width, map.height))
	for r in map.height:
		for c in map.width:
			if map.walkable[r * map.width + c] == 0:
				nav.set_walkable(Vector2i(c, r), false)
	nav.bake_obstacles(get_world_2d().direct_space_state)
	horde.setup(nav, player)
	if use_director and not overview:
		director = SpawnDirector.new()
		director.name = "SpawnDirector"
		director.setup(wave_table if wave_table != null else biome.wave_table, map_seed)
		director.nav = nav
		director.world = world
		director.player = player
		add_child(director)
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--director-time="):
				director.fast_forward(float(a.get_slice("=", 1)))
		_setup_boss_arena()
		if OS.get_cmdline_user_args().has("--elite-showcase"):
			_elite_showcase.call_deferred()
	var hud := get_node_or_null(^"Hud") as Hud
	if hud != null and not overview:
		hud.setup_minimap(map, cell_position, player, events, arena)


## Debug/evidência (#30): os três eventos em volta do spawn; com `--events-auto`, o Genynho usa
## cada um em sequência (santuário, terminal com a 1ª bênção, fenda).
func _events_showcase() -> void:
	var spots := [Vector2(-330, -40), Vector2(330, -40), Vector2(0, -240)]
	var ids := [&"crystal_shrine", &"ancient_terminal", &"unstable_rift"]
	var made: Array[RunEvent] = []
	for i in ids.size():
		made.append(events.spawn_event(events.table.find(ids[i]), player.position + spots[i], hash([map_seed, "showcase", i])))
	if not OS.get_cmdline_user_args().has("--events-auto"):
		return
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)   # segue com a tela de bênção
	tw.tween_interval(1.2)
	tw.tween_callback(func() -> void: events.use(made[0]))
	tw.tween_interval(1.6)
	tw.tween_callback(func() -> void:
		events.use(made[1]))
	tw.tween_interval(1.4)
	tw.tween_callback(func() -> void:
		var s := get_tree().get_first_node_in_group(&"blessing_screen") as BlessingScreen
		if s != null:
			s.choose_now(0))
	tw.tween_interval(0.8)
	tw.tween_callback(func() -> void: events.use(made[2]))


## Debug/evidência (#27): três elites com afixos fixos e um baú de cada raridade perto do Genynho.
func _elite_showcase() -> void:
	var table := director.table
	var combos := [["armored", "vampiric"], ["swift", "explosive"], ["rift_touched"]]
	var bases := ["beetle", "slime", "beetle"]
	var offsets := [Vector2(-330, -120), Vector2(330, -120), Vector2(0, -260)]
	for i in combos.size():
		var list: Array[AffixDef] = []
		for id: String in combos[i]:
			list.append(load("res://data/affixes/%s.tres" % id) as AffixDef)
		var e: Enemy = SpawnDirector.ENEMY_SCENE.instantiate()
		e.definition = table.make_elite(load("res://data/enemies/%s.tres" % bases[i]), list)
		e.position = player.position + offsets[i]
		world.add_child(e)
		EventBus.elite_spawned.emit(e)
	loot.drop_chest(Chest.Rarity.COMMON, player.position + Vector2(-200, 150))
	loot.drop_chest(Chest.Rarity.RARE, player.position + Vector2(200, 150))
	# o épico cai aos pés do Genynho depois de 2,5 s: abre na hora (carta extra)
	get_tree().create_timer(2.5).timeout.connect(func() -> void:
		loot.drop_chest(Chest.Rarity.EPIC, player.position + Vector2(0, 20)))


## Arena do chefe na zona "boss" do mapa (#29): raio pelo menor lado da folha, no chão.
var arena: BossArena


func _setup_boss_arena() -> void:
	var zones := map.zones_of("boss")
	if zones.is_empty():
		return
	var rect: Array = zones[0]["rect"]
	var edge := cell_position(Vector2i(1, 0)) - cell_position(Vector2i.ZERO)
	var cell_ground := Vector2(edge.x, edge.y * 2.0).length()
	arena = BossArena.new()
	arena.name = "BossArena"
	arena.boss_def = biome.boss
	add_child(arena)
	arena.setup(cell_position(map.boss), 0.42 * minf(float(rect[2]), float(rect[3])) * cell_ground, world, player, director)
	if OS.get_cmdline_user_args().has("--boss"):   # debug/evidência: começa na arena, luta já
		player.position = cell_position(map.boss) + Vector2(0, 160)
		arena.lock()
		if OS.get_cmdline_user_args().has("--boss-bot"):   # evidência: o bot de playtest joga a luta
			var bot: Node = (load("res://tools/sim/boss_bot.gd") as GDScript).new()
			bot.set(&"player", player)
			bot.set(&"arena", arena)
			add_child(bot)
