extends TestCase
## Issue #46: o último lote de benchmarks (`tools/bench/run_benchmarks.py`) cobre os cenários de
## estresse da Issue e mantém a meta de 60 FPS médios até 200 inimigos (acima do teto do jogo).

const PATH := "res://data/benchmarks/results.json"


func test_benchmarks_cover_stress_scenarios() -> void:
	t.check(FileAccess.file_exists(PATH), "resultados gerados por tools/bench/run_benchmarks.py")
	if not FileAccess.file_exists(PATH):
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var runs: Array = data["runs"]
	for q in [1, 2]:
		for n in [50, 100, 200, 400]:
			var found := runs.filter(func(r: Dictionary) -> bool: return int(r["quality"]) == q and int(r["enemies"]) == n)
			t.check(found.size() >= 3, "qualidade %d, %d inimigos: %d execuções" % [q, n, found.size()])


func test_target_fps_up_to_game_cap() -> void:
	if not FileAccess.file_exists(PATH):
		t.check(false, "resultados ausentes")
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var cap := (load("res://data/spawning/forest_waves.tres") as WaveTable).max_alive
	for r: Dictionary in data["runs"]:
		if int(r["enemies"]) <= 200:
			t.check(float(r["avg_fps"]) >= 60.0, "q%d %d inimigos: %.0f FPS" % [int(r["quality"]), int(r["enemies"]), float(r["avg_fps"])])
	t.check(cap <= 200, "teto da horda (%d) dentro da faixa medida acima de 60 FPS" % cap)
