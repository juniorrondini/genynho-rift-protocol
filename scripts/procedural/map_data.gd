class_name MapData
extends RefCounted
## Mapa gerado (Issue #14) em formato de dados (Skill `tilemap-data-format`): camadas separadas por
## célula, independentes do motor, serializáveis em JSON com versão e validadas ao carregar.
##
##   ground   : terreno por célula (Terrain), vira as camadas de chão com transições Wang
##   walkable : 1 = chão jogável, 0 = floresta (parede)
##   objects  : [{name, cell:[c,r], offset:[x,y] px, solid}] — nome do atlas de objetos
##   zones    : [{id, kind, template, rect:[x,y,w,h], center:[c,r]}] — spawn, room, poi, secret, boss
##   edges    : [{a, b, kind}] — grafo de zonas (main, loop, secret)

const VERSION: int = 1

enum Terrain { DIRT, MOSS, STONE, CORRUPT }

var map_seed: int = 0
var width: int = 0
var height: int = 0
var ground := PackedByteArray()
var walkable := PackedByteArray()
var objects: Array[Dictionary] = []
var zones: Array[Dictionary] = []
var edges: Array[Dictionary] = []
var spawn := Vector2i.ZERO
var boss := Vector2i.ZERO


func _init(w: int = 0, h: int = 0) -> void:
	width = w
	height = h
	ground.resize(w * h)
	walkable.resize(w * h)


func idx(c: Vector2i) -> int:
	return c.y * width + c.x


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func is_walkable(c: Vector2i) -> bool:
	return in_bounds(c) and walkable[idx(c)] == 1


func terrain_at(c: Vector2i) -> int:
	return ground[idx(c)] if in_bounds(c) else Terrain.MOSS


func floor_count() -> int:
	return walkable.count(1)


func zones_of(kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for z in zones:
		if z["kind"] == kind:
			out.append(z)
	return out


func to_dict() -> Dictionary:
	return {
		"version": VERSION,
		"seed": map_seed,
		"w": width,
		"h": height,
		"layers": {"ground": Array(ground), "objects": objects},
		"meta": {"walkable": Array(walkable), "terrain_names": Terrain.keys()},
		"zones": zones,
		"edges": edges,
		"spawn": [spawn.x, spawn.y],
		"boss": [boss.x, boss.y],
	}


func to_json() -> String:
	return JSON.stringify(to_dict())


## Impressão digital do conteúdo (mesma seed => mesmo valor).
func fingerprint() -> String:
	return to_json().sha256_text()


## Carrega de um dicionário (JSON). Retorna null se inválido; erros em `errors`.
static func from_dict(d: Dictionary, errors: PackedStringArray = PackedStringArray()) -> MapData:
	if int(d.get("version", -1)) != VERSION:
		errors.append("versão %s não suportada (esperado %d)" % [str(d.get("version")), VERSION])
		return null
	var w := int(d.get("w", 0))
	var h := int(d.get("h", 0))
	var m := MapData.new(w, h)
	m.map_seed = int(d.get("seed", 0))
	var layers: Dictionary = d.get("layers", {})
	var meta: Dictionary = d.get("meta", {})
	var g: Array = layers.get("ground", [])
	var wk: Array = meta.get("walkable", [])
	if w <= 0 or h <= 0 or g.size() != w * h or wk.size() != w * h:
		errors.append("dimensões inconsistentes (%dx%d, ground %d, walkable %d)" % [w, h, g.size(), wk.size()])
		return null
	for i in g.size():
		m.ground[i] = int(g[i])
		m.walkable[i] = int(wk[i])
	for o: Dictionary in layers.get("objects", []):
		m.objects.append({"name": String(o["name"]), "cell": [int(o["cell"][0]), int(o["cell"][1])],
			"offset": [float(o["offset"][0]), float(o["offset"][1])], "solid": bool(o["solid"])})
	for z: Dictionary in d.get("zones", []):
		m.zones.append({"id": int(z["id"]), "kind": String(z["kind"]), "template": String(z["template"]),
			"rect": (z["rect"] as Array).map(func(v: Variant) -> int: return int(v)),
			"center": [int(z["center"][0]), int(z["center"][1])]})
	for e: Dictionary in d.get("edges", []):
		m.edges.append({"a": int(e["a"]), "b": int(e["b"]), "kind": String(e["kind"])})
	var s: Array = d.get("spawn", [0, 0])
	var b: Array = d.get("boss", [0, 0])
	m.spawn = Vector2i(int(s[0]), int(s[1]))
	m.boss = Vector2i(int(b[0]), int(b[1]))
	for e in m.validate():
		errors.append(e)
	return m if errors.is_empty() else null


static func from_json(text: String, errors: PackedStringArray = PackedStringArray()) -> MapData:
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		errors.append("JSON inválido")
		return null
	return from_dict(parsed, errors)


## Valida índices e regras de jogo do mapa.
func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	var n_terrain := Terrain.size()
	for i in ground.size():
		if ground[i] >= n_terrain:
			errs.append("terreno fora do intervalo na célula %d" % i)
			break
		if walkable[i] > 1:
			errs.append("walkable fora do intervalo na célula %d" % i)
			break
	if not is_walkable(spawn):
		errs.append("spawn fora do chão")
	if not is_walkable(boss):
		errs.append("arena do chefe fora do chão")
	for o in objects:
		if not in_bounds(Vector2i(int(o["cell"][0]), int(o["cell"][1]))):
			errs.append("objeto %s fora do mapa" % o["name"])
			break
	return errs
