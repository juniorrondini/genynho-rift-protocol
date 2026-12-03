extends SceneTree
## Gera um mapa (Issue #14) e imprime em ASCII + estatísticas; `--json=caminho` salva o MapData.
##   godot --headless --path . -s res://tools/sim/map_dump.gd -- --seed=7 [--json=user://m.json]

var _done: bool = false


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var map_seed := 7
	var json_path := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			map_seed = int(a.get_slice("=", 1))
		elif a.begins_with("--json="):
			json_path = a.get_slice("=", 1)
	var gen: RefCounted = (load("res://scripts/procedural/map_generator.gd") as GDScript).new()
	var t0 := Time.get_ticks_usec()
	var m: RefCounted = gen.generate(map_seed)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var chars := ",.sc"
	var solid := {}
	for o: Dictionary in m.objects:
		solid[Vector2i(o["cell"][0], o["cell"][1])] = "T" if String(o["name"]).begins_with("tree") else "o"
	for y in m.height:
		var line := ""
		for x in m.width:
			var c := Vector2i(x, y)
			if c == m.spawn:
				line += "@"
			elif c == m.boss:
				line += "B"
			elif solid.has(c) and m.is_walkable(c):
				line += solid[c]
			elif m.is_walkable(c):
				line += chars[m.terrain_at(c)]
			else:
				line += "T" if solid.has(c) else " "
		print(line)
	var kinds := {}
	for z: Dictionary in m.zones:
		kinds[z["kind"]] = int(kinds.get(z["kind"], 0)) + 1
	var ek := {}
	for e: Dictionary in m.edges:
		ek[e["kind"]] = int(ek.get(e["kind"], 0)) + 1
	print("MAP ", JSON.stringify({"seed": map_seed, "ms": snappedf(ms, 0.1), "floor": m.floor_count(), "objects": m.objects.size(),
		"zones": kinds, "edges": ek, "errors": Array(m.validate())}))
	if json_path != "":
		var f := FileAccess.open(json_path, FileAccess.WRITE)
		f.store_string(m.to_json())
	quit()
	return true
