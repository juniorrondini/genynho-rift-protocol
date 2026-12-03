extends TestCase
## Issue #15: todo mapa gerado é jogável — validador e lote de 500 seeds (relatório com a seed).

const BATCH: int = 500


func test_500_seeds_are_playable() -> void:
	var gen := MapGenerator.new()
	var fails: Array[String] = []
	for s in range(1, BATCH + 1):
		var errs := MapValidator.validate(gen.generate(s))
		if not errs.is_empty():
			fails.append("seed %d: %s" % [s, "; ".join(errs)])
	t.eq(fails.size(), 0, "0 falhas em %d seeds\n    %s" % [BATCH, "\n    ".join(fails.slice(0, 10))])


func test_validator_catches_broken_maps() -> void:
	var base := MapGenerator.new().generate(7)
	t.eq(MapValidator.validate(base).size(), 0, "mapa de referência válido")

	var island := MapData.from_json(base.to_json())
	var far := Vector2i(1, 1)   # dentro da faixa de floresta: chão solto, sem ligação
	island.walkable[island.idx(far)] = 1
	t.check(_has(MapValidator.validate(island), "isoladas"), "ilha de chão detectada")

	var cut := MapData.from_json(base.to_json())
	var boss_zone: Dictionary = cut.zones_of("boss")[0]
	var r: Array = boss_zone["rect"]
	for y in range(r[1] - 3, r[1] + r[3] + 3):   # cerca a folha do chefe com floresta
		for x in range(r[0] - 3, r[0] + r[2] + 3):
			var inside: bool = x >= r[0] and y >= r[1] and x < r[0] + r[2] and y < r[1] + r[3]
			if not inside and cut.in_bounds(Vector2i(x, y)):
				cut.walkable[cut.idx(Vector2i(x, y))] = 0
	var errs := MapValidator.validate(cut)
	t.check(_has(errs, "inalcançável"), "arena isolada detectada: %s" % "; ".join(errs))

	var overlap := MapData.from_json(base.to_json())
	var o: Dictionary = overlap.objects[0].duplicate()
	var floor_obj := overlap.objects.filter(func(x: Dictionary) -> bool: return overlap.is_walkable(Vector2i(x["cell"][0], x["cell"][1])))
	if not floor_obj.is_empty():
		o = (floor_obj[0] as Dictionary).duplicate()
	overlap.objects.append(o)
	t.check(_has(MapValidator.validate(overlap), "sobrepostos"), "objetos sobrepostos detectados")

	var blocked := MapData.from_json(base.to_json())
	blocked.objects.append({"name": "rock_a", "cell": [blocked.spawn.x + 1, blocked.spawn.y], "offset": [0.0, 0.0], "solid": true})
	t.check(_has(MapValidator.validate(blocked), "raio do spawn"), "obstáculo no spawn detectado")


func _has(errs: PackedStringArray, needle: String) -> bool:
	for e in errs:
		if e.contains(needle):
			return true
	return false
