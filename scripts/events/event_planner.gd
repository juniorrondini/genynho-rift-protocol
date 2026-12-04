class_name EventPlanner
extends RefCounted
## Distribui eventos e baús pelo mapa (Issue #30). Lógica pura: MapData + tabela + seed -> plano.
##   - um item por zona; eventos só em salas (room/poi) longe do spawn, nunca no chefe
##   - todo evento aparece entre `min_count` e `max_count` vezes; o resto por peso
##   - cópias do mesmo evento vão para as zonas mais afastadas umas das outras
##   - salas sem evento podem ter baú (comum/raro); a sala secreta tem o baú épico
##   - a célula escolhida é a livre mais próxima do centro da zona, com folga sem objetos
## Saída: [{type: "event"|"chest", id, rarity, cell: Vector2i, zone: int}]

const EVENT_ZONES: PackedStringArray = ["room", "poi"]

var map: MapData
var table: EventTable
var rng := RandomNumberGenerator.new()

var _blocked: Dictionary = {}   # célula -> true (objetos e itens já postos)


func _init(m: MapData, t: EventTable, run_seed: int) -> void:
	map = m
	table = t
	rng.seed = hash([run_seed, "events"])
	for o in map.objects:
		_blocked[Vector2i(int(o["cell"][0]), int(o["cell"][1]))] = true


func plan() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	# candidatos: salas com lugar livre, longe do spawn
	var free: Array[Dictionary] = []
	for z in map.zones:
		if not EVENT_ZONES.has(String(z["kind"])):
			continue
		var cell := spot(z, table.event_clearance)
		if cell.x < 0 or _cells_apart(cell, map.spawn) < table.min_spawn_distance:
			continue
		free.append({"zone": z, "cell": cell})
	_shuffle(free)
	# quais eventos e quantos
	var defs := table.placed_events()
	var want := clampi(roundi(free.size() * table.event_fraction), _sum_min(defs), _sum_max(defs))
	want = mini(want, free.size())
	var ids: Array[EventDef] = []
	var count := {}
	for d in defs:
		for k in d.min_count:
			ids.append(d)
		count[d.id] = d.min_count
	ids = ids.slice(0, want)
	while ids.size() < want:
		var d := _weighted(defs, count)
		if d == null:
			break
		ids.append(d)
		count[d.id] = int(count[d.id]) + 1
	# cada evento na zona mais longe das cópias dele (e um pouco longe dos outros)
	var placed: Array[Dictionary] = []
	for d in ids:
		var best := -1
		var best_score := -INF
		for i in free.size():
			var c: Vector2i = free[i]["cell"]
			var same := 1e6
			var other := 1e6
			for p in placed:
				var dist := float(_cells_apart(c, p["cell"]))
				if p["id"] == d.id:
					same = minf(same, dist)
				else:
					other = minf(other, dist)
			var score := minf(same, 200.0) * 2.0 + minf(other, 30.0) + rng.randf() * 3.0
			if score > best_score:
				best_score = score
				best = i
		if best < 0:
			break
		var item := {"type": "event", "id": d.id, "rarity": -1, "cell": free[best]["cell"],
			"zone": int(free[best]["zone"]["id"])}
		placed.append(item)
		out.append(item)
		_block(item["cell"], table.event_clearance)
		free.remove_at(best)
	# baús nas salas que sobraram
	for f in free:
		if rng.randf() >= table.chest_chance:
			continue
		var cell := spot(f["zone"], table.chest_clearance)
		if cell.x < 0:
			continue
		var r := Chest.Rarity.RARE if rng.randf() < table.rare_chest_chance else Chest.Rarity.COMMON
		out.append({"type": "chest", "id": &"chest", "rarity": r, "cell": cell, "zone": int(f["zone"]["id"])})
		_block(cell, table.chest_clearance)
	# baú épico na sala secreta
	for z in map.zones_of("secret"):
		var cell := spot(z, table.chest_clearance)
		if cell.x < 0:   # sala secreta apertada (template cheio): basta a célula livre
			cell = spot(z, 0)
		if cell.x >= 0:
			out.append({"type": "chest", "id": &"chest", "rarity": table.secret_chest_rarity, "cell": cell, "zone": int(z["id"])})
			_block(cell, table.chest_clearance)
	return out


## Célula caminhável mais próxima do centro da zona com `clear` células livres em volta
## (caminháveis e sem objetos). (-1, -1) se não houver.
func spot(zone: Dictionary, clear: int) -> Vector2i:
	var rect: Array = zone["rect"]
	var center := Vector2i(int(zone["center"][0]), int(zone["center"][1]))
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in range(int(rect[1]), int(rect[1]) + int(rect[3])):
		for x in range(int(rect[0]), int(rect[0]) + int(rect[2])):
			var c := Vector2i(x, y)
			var d := Vector2(c - center).length_squared()
			if d < best_d and is_clear(c, clear):
				best_d = d
				best = c
	return best


func is_clear(c: Vector2i, clear: int) -> bool:
	for dy in range(-clear, clear + 1):
		for dx in range(-clear, clear + 1):
			var n := c + Vector2i(dx, dy)
			if not map.is_walkable(n) or _blocked.has(n):
				return false
	return true


func _block(c: Vector2i, clear: int) -> void:
	for dy in range(-clear, clear + 1):
		for dx in range(-clear, clear + 1):
			_blocked[c + Vector2i(dx, dy)] = true


static func _cells_apart(a: Vector2i, b: Vector2i) -> int:
	return maxi(absi(a.x - b.x), absi(a.y - b.y))


func _weighted(defs: Array[EventDef], count: Dictionary) -> EventDef:
	var total := 0.0
	for d in defs:
		if int(count[d.id]) < d.max_count:
			total += d.weight
	if total <= 0.0:
		return null
	var roll := rng.randf() * total
	for d in defs:
		if int(count[d.id]) >= d.max_count:
			continue
		roll -= d.weight
		if roll <= 0.0:
			return d
	return null


static func _sum_min(defs: Array[EventDef]) -> int:
	var s := 0
	for d in defs:
		s += d.min_count
	return s


static func _sum_max(defs: Array[EventDef]) -> int:
	var s := 0
	for d in defs:
		s += d.max_count
	return s


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = a[i]
		a[i] = a[j]
		a[j] = tmp
