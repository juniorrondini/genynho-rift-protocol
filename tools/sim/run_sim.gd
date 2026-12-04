extends SceneTree
## Simulação headless de uma run completa (Issue #45). Uma run por processo:
##   godot --headless --fixed-fps 60 --path . -s res://tools/sim/run_sim.gd -- \
##       --seed=7 --sim-profile=novato --profile=sim_novato_7 --profile-reset --auto-ability
## Imprime "RUN_SIM {json}". `tools/sim/balance.py` roda o lote em paralelo e gera o relatório.
## Perfis (talentos comprados antes da run, sempre num save à parte via `--profile=`):
##   novato   — nenhum talento (primeira run);
##   veterano — 300 fragmentos investidos (≈ 6–8 runs);
##   mestre   — 1500 fragmentos (árvore quase completa).
## Compra gulosa: a cada passada, um nível do talento disponível mais barato.

const PROFILES := {"novato": 0, "veterano": 300, "mestre": 1500}

var _started: bool = false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	var s := 1
	var prof := "novato"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			s = int(a.get_slice("=", 1))
		elif a.begins_with("--sim-profile="):
			prof = a.get_slice("=", 1)
	invest(root.get_node(^"SaveService").get(&"profile"), int(PROFILES.get(prof, 0)))
	var run_script: Script = load("res://scripts/world/run_world.gd")
	run_script.set(&"next_seed", s)
	var run: Node = (load("res://scenes/world/run_world.tscn") as PackedScene).instantiate()
	run.set(&"lights_enabled", false)   # sem tela: o buffer de luz só custaria tempo
	root.add_child(run)
	var bot: Node = (load("res://tools/sim/run_bot.gd") as GDScript).new()
	bot.set(&"run", run)
	bot.set(&"player", run.get(&"player"))
	bot.set(&"profile_name", prof)
	bot.get(&"rng").set(&"seed", s * 31 + 7)
	run.add_child(bot)
	return false


## Gasta até `budget` fragmentos: um nível por vez no talento disponível mais barato.
static func invest(profile: Dictionary, budget: int) -> void:
	if budget <= 0:
		return
	var tree: Script = load("res://scripts/progression/talent_tree.gd")
	var wallet: Script = load("res://scripts/core/wallet.gd")
	wallet.call(&"earn", profile, budget, "sim", "sim:%d" % budget)
	var bought := true
	while bought:
		bought = false
		var best := &""
		var best_cost := 1 << 30
		var defs: Dictionary = tree.call(&"defs")
		for id: StringName in defs:
			if String(tree.call(&"block_reason", profile, id)) != "":
				continue
			var d: Resource = defs[id]
			var rank: int = tree.call(&"rank_of", profile, id)
			var cost: int = d.call(&"cost_of", rank + 1)
			if cost < best_cost:
				best_cost = cost
				best = id
		if best != &"":
			bought = bool(tree.call(&"buy", profile, best))
