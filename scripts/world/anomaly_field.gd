class_name AnomalyField
extends Node
## Mecânica das Ruínas Digitais (Issue #49): o chão de anomalia (terreno CORRUPT do mapa) é uma
## zona de risco e recompensa. Em cima dela o Genynho ganha XP multiplicado
## (`BiomeDef.anomaly_xp_mult`), mas a carcaça corrói (`anomaly_damage` a cada TICK s, que o escudo
## absorve). O jogador lê a zona pelo brilho magenta do chão e por um tom magenta no próprio Genynho
## enquanto está nela. Desligada com a arena do chefe travada. Biomas com `anomaly_damage` 0 não
## criam este nó.

const TICK: float = 0.5
const TINT := Color(1.25, 0.8, 1.2)

var biome: BiomeDef
var map: MapData
var ground: TileMapLayer
var player: Player
var inside: bool = false
var _t: float = 0.0


static func attach(parent: Node, b: BiomeDef, m: MapData, g: TileMapLayer, p: Player) -> AnomalyField:
	var f := AnomalyField.new()
	f.name = "AnomalyField"
	f.biome = b
	f.map = m
	f.ground = g
	f.player = p
	parent.add_child(f)
	return f


func _physics_process(delta: float) -> void:
	if player == null or not GameState.is_running():
		return
	# na arena travada a anomalia some: a luta com o Guardião não vira desgaste contínuo
	var arena := get_parent().get_node_or_null(^"BossArena") as BossArena
	var fight := arena != null and (arena.phase == BossArena.Phase.FIGHT or arena.phase == BossArena.Phase.DONE)
	var now := not fight and is_anomaly(player.global_position)
	if now != inside:
		inside = now
		GameState.run.zone_xp_mult = biome.anomaly_xp_mult if inside else 1.0
		player.modulate = TINT if inside else Color.WHITE
		_t = TICK
	if not inside:
		return
	_t -= delta
	if _t <= 0.0:
		_t += TICK
		player.health.take_damage(biome.anomaly_damage, self)


## O ponto do mundo está sobre chão de anomalia.
func is_anomaly(world_pos: Vector2) -> bool:
	var c := ground.local_to_map(ground.to_local(world_pos))
	return map.terrain_at(c) == MapData.Terrain.CORRUPT


func _exit_tree() -> void:
	if GameState.run != null:
		GameState.run.zone_xp_mult = 1.0
