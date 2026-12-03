extends SceneTree
## Simula o SpawnDirector (Issue #20) por N minutos sem instanciar nada e imprime uma linha JSON
## por minuto: ameaça gasta e inimigos por tipo, elites. Usado na evidência e no balanceamento.
##   godot --headless --path . -s res://tools/sim/wave_sim.gd -- --minutes=10 --seed=7
## As classes do jogo são carregadas no primeiro quadro (como em tests/run_tests.gd): no _init os
## autoloads (EventBus) ainda não existem e os scripts que os usam não compilam.

var _done: bool = false


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var minutes := 10
	var run_seed := 7
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--minutes="):
			minutes = int(a.get_slice("=", 1))
		elif a.begins_with("--seed="):
			run_seed = int(a.get_slice("=", 1))
	var table: Resource = load("res://data/spawning/forest_waves.tres")
	var d: Node = (load("res://scripts/spawning/spawn_director.gd") as GDScript).new()
	d.setup(table, run_seed)
	var bucket := {}
	d.alive_counter = func() -> int: return 0
	d.spawner = func(defs: Array, elite: bool, _s: float) -> int:
		for e: Resource in defs:
			var k := "elite" if elite else String(e.id)
			bucket[k] = int(bucket.get(k, 0)) + 1
			if not elite:
				var tk := "threat_" + String(e.id)
				bucket[tk] = float(bucket.get(tk, 0.0)) + float(e.threat)
		return defs.size()
	for m in minutes:
		bucket.clear()
		var spent: float = d.spent
		for i in 600:
			d.step(0.1)
		bucket["minute"] = m + 1
		bucket["spent"] = snappedf(d.spent - spent, 0.1)
		bucket["rate"] = snappedf(table.budget_rate((m + 0.5) * 60.0), 0.1)
		print("WAVE ", JSON.stringify(bucket))
	d.free()
	quit()
	return true
