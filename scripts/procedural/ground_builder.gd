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
const SRC_STONE: int = 3
## Fontes de overlay, na ordem de empilhamento (de baixo para cima).
const OVERLAY_SOURCES: Array[int] = [SRC_STONE, SRC_MOSS, SRC_CORRUPT]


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
## `origin` desloca a grade: a célula local (c, r) vai para `origin + (c, r)`; a variante
## do atlas usa a coordenada absoluta para manter a textura contínua.
static func build(base: TileMapLayer, w: int, h: int, overlays: Array, origin: Vector2i = Vector2i.ZERO) -> void:
	base.clear()
	for r in h:
		for c in w:
			var cell := origin + Vector2i(c, r)
			base.set_cell(cell, SRC_DIRT, base_atlas_coords(cell.x, cell.y))
	for entry in overlays:
		var layer: TileMapLayer = entry[0]
		var src: int = entry[1]
		var vtx: PackedByteArray = entry[2]
		layer.clear()
		for r in h:
			for c in w:
				var cfg := corner_config(vtx, w, c, r)
				if cfg != 0:
					var cell := origin + Vector2i(c, r)
					layer.set_cell(cell, src, overlay_atlas_coords(cfg, cell.x, cell.y))
