extends TestCase
## Skills: isometric-grid-math (ida-e-volta exata), godot4-isometric-tilemap (TileSet 2:1 Diamond Down),
## autotiling-transitions (todos os 16 casos de canto resolvem para um tile válido).

const TILESET := "res://assets/tilesets/forest/forest_tileset.tres"


func _layer() -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.tile_set = load(TILESET)
	return layer


func test_tileset_is_isometric_2_to_1() -> void:
	var ts: TileSet = load(TILESET)
	t.eq(ts.tile_shape, TileSet.TILE_SHAPE_ISOMETRIC, "tile_shape")
	t.eq(ts.tile_layout, TileSet.TILE_LAYOUT_DIAMOND_DOWN, "tile_layout")
	t.eq(ts.tile_size, Vector2i(128, 64), "tile_size")
	t.eq(ts.get_source_count(), 4, "fontes (terra, musgo, corrupção, pedra)")


func test_round_trip_10k_cells() -> void:
	var layer := _layer()
	var bad := 0
	for r in range(-50, 50):
		for c in range(-50, 50):
			var cell := Vector2i(c, r)
			if layer.local_to_map(layer.map_to_local(cell)) != cell:
				bad += 1
	t.eq(bad, 0, "células que não voltam à mesma coordenada")
	layer.free()


func test_diamond_down_projection() -> void:
	# Diamond Down: +c anda (+64, +32) e +r anda (-64, +32) na tela
	var layer := _layer()
	var o := layer.map_to_local(Vector2i(0, 0))
	t.eq(layer.map_to_local(Vector2i(1, 0)) - o, Vector2(64, 32), "passo em c")
	t.eq(layer.map_to_local(Vector2i(0, 1)) - o, Vector2(-64, 32), "passo em r")
	layer.free()


func test_picking_inside_diamond() -> void:
	# pontos dentro do losango (até 90% do raio) resolvem para a própria célula
	var layer := _layer()
	var cell := Vector2i(7, 3)
	var ctr := layer.map_to_local(cell)
	for off in [Vector2(0, 0), Vector2(57, 0), Vector2(-57, 0), Vector2(0, 28), Vector2(0, -28), Vector2(25, 12)]:
		t.eq(layer.local_to_map(ctr + off), cell, "picking em %s" % str(off))
	layer.free()


func test_facing_8_directions() -> void:
	t.eq(Iso.facing_from_screen(Vector2(1, 0)), "e", "leste")
	t.eq(Iso.facing_from_screen(Vector2(0, 1)), "s", "sul")
	t.eq(Iso.facing_from_screen(Vector2(-1, 0)), "w", "oeste")
	t.eq(Iso.facing_from_screen(Vector2(0, -1)), "n", "norte")
	# diagonal de entrada vira o eixo do tile (2:1) e deve escolher o sprite diagonal
	t.eq(Iso.facing_from_screen(Iso.input_to_screen(Vector2(1, 1))), "se", "sudeste")
	t.eq(Iso.facing_from_screen(Iso.input_to_screen(Vector2(-1, -1))), "nw", "noroeste")
	t.eq(Iso.facing_from_screen(Vector2.ZERO, "ne"), "ne", "parado mantém direção")


func test_all_corner_configs_map_to_existing_tiles() -> void:
	var ts: TileSet = load(TILESET)
	t.check(ts.get_source_count() >= 4, "4 tipos de terreno (terra, pedra, musgo, corrupção)")
	for sid in GroundBuilder.OVERLAY_SOURCES:
		var src := ts.get_source(sid) as TileSetAtlasSource
		t.check(src != null, "fonte %d existe" % sid)
		if src == null:
			continue
		for cfg in range(1, 16):
			for r in 8:
				for c in 8:
					var ac := GroundBuilder.overlay_atlas_coords(cfg, c, r)
					if not src.has_tile(ac):
						t.check(false, "fonte %d config %d (%d,%d) -> %s inexistente" % [sid, cfg, c, r, str(ac)])
						return


func test_corner_config_bits() -> void:
	# grade 1x1 de células (2x2 vértices): topo=1, direita=2, baixo=4, esquerda=8
	t.eq(GroundBuilder.corner_config(PackedByteArray([1, 0, 0, 0]), 1, 0, 0), 1, "topo")
	t.eq(GroundBuilder.corner_config(PackedByteArray([0, 1, 0, 0]), 1, 0, 0), 2, "direita")
	t.eq(GroundBuilder.corner_config(PackedByteArray([0, 0, 0, 1]), 1, 0, 0), 4, "baixo")
	t.eq(GroundBuilder.corner_config(PackedByteArray([0, 0, 1, 0]), 1, 0, 0), 8, "esquerda")
	t.eq(GroundBuilder.corner_config(PackedByteArray([1, 1, 1, 1]), 1, 0, 0), 15, "cheio")
