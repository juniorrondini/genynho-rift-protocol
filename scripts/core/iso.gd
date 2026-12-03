class_name Iso
extends RefCounted
## Convenções isométricas do projeto (Skill isometric-grid-math).
## Tile 128x64 (2:1). Conversão grade<->tela é SEMPRE via TileMapLayer.local_to_map/map_to_local;
## este arquivo cobre apenas o que não depende de um TileMapLayer.

const TILE_W: float = 128.0
const TILE_H: float = 64.0
## Ordem das direções em "espaço achatado" (y*2), ângulos de 45° a partir do leste, sentido horário.
const DIRS: PackedStringArray = ["e", "se", "s", "sw", "w", "nw", "n", "ne"]
## 1 unidade de mundo (1 tile de lado) em px no eixo horizontal da tela.
const PX_PER_UNIT: float = 90.50967


## Converte uma intenção de movimento (entrada) em velocidade de tela isométrica:
## o eixo vertical da tela é achatado pela metade, como o chão em perspectiva 2:1.
static func input_to_screen(dir: Vector2) -> Vector2:
	return Vector2(dir.x, dir.y * 0.5)


## Direção de sprite (8) a partir de um vetor de tela.
static func facing_from_screen(v: Vector2, fallback: String = "s") -> String:
	if v.length_squared() < 0.0001:
		return fallback
	var flat := Vector2(v.x, v.y * 2.0)
	var idx: int = int(round(flat.angle() / (PI / 4.0)))
	return DIRS[posmod(idx, 8)]


## Polígono elíptico 2:1 (círculo no chão visto em isometria) para colisões.
static func ground_ellipse(radius_px: float, segments: int = 16) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in segments:
		var a := TAU * float(i) / float(segments)
		pts.append(Vector2(cos(a) * radius_px, sin(a) * radius_px * 0.5))
	return pts
