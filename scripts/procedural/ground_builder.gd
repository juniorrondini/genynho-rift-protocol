class_name GroundBuilder
extends RefCounted
## Preenche camadas de chão a partir de terrenos definidos nos VÉRTICES da grade
## (Skill autotiling-transitions, variante por cantos / Wang 16).
##
## Cantos de uma célula (c, r): bit0 = vértice (c, r) [topo], bit1 = (c+1, r) [direita],
## bit2 = (c+1, r+1) [baixo], bit3 = (c, r+1) [esquerda].
## Overlay: config k (1..15) -> bloco b = k-1 em (b % 4, b / 4) de 8x8 tiles;
## tile = bloco * 8 + (c % 8, r % 8) — a variante posicional mantém a textura contínua.

const PERIOD: int = 8
const SRC_DIRT: int = 0
const SRC_MOSS: int = 1
const SRC_CORRUPT: int = 2


## Configuração de cantos (0..15) para a célula (c, r). `vtx` é linha-major com (w+1) colunas.
static func corner_config(vtx: PackedByteArray, w: int, c: int, r: int) -> int:
	var stride := w + 1
	return (vtx[r * stride + c]) \
		| (vtx[r * stride + c + 1] << 1) \
		| (vtx[(r + 1) * stride + c + 1] << 2) \
		| (vtx[(r + 1) * stride + c] << 3)


static func overlay_atlas_coords(config: int, c: int, r: int) -> Vector2i:
	var b := config - 1
	return Vector2i((b % 4) * PERIOD + posmod(c, PERIOD), (b / 4) * PERIOD + posmod(r, PERIOD))


static func base_atlas_coords(c: int, r: int) -> Vector2i:
	return Vector2i(posmod(c, PERIOD), posmod(r, PERIOD))


## Preenche base (terra) + overlays. `overlays` = [[layer, source_id, vtx], ...].
static func build(base: TileMapLayer, w: int, h: int, overlays: Array) -> void:
	base.clear()
	for r in h:
		for c in w:
			base.set_cell(Vector2i(c, r), SRC_DIRT, base_atlas_coords(c, r))
	for entry in overlays:
		var layer: TileMapLayer = entry[0]
		var src: int = entry[1]
		var vtx: PackedByteArray = entry[2]
		layer.clear()
		for r in h:
			for c in w:
				var cfg := corner_config(vtx, w, c, r)
				if cfg != 0:
					layer.set_cell(Vector2i(c, r), src, overlay_atlas_coords(cfg, c, r))
