extends SceneTree
## Playtest automatizado da luta com o Guardião (Issue #29). Uma luta por execução:
##   godot --headless --fixed-fps 60 --path . -s res://tools/sim/boss_sim.gd -- --build=media --seed=1
## Imprime uma linha "BOSS_SIM {json}". `--fixed-fps` faz a simulação rodar sem esperar o relógio.
## Builds (o que o jogador tem perto das 10:00, quando o Rift abre):
##   inicial — só o Pulso nível 1, sem melhorias (limite inferior);
##   media   — build inicial + melhorias de uma run típica (~11 escolhas);
##   forte   — três armas altas e várias melhorias.
## As classes do jogo são carregadas no primeiro quadro (autoloads ainda não existem no _init).

const BUILDS := {
	"inicial": {"weapons": {"pulse": 1}, "upgrades": {}},
	"media": {"weapons": {"pulse": 3, "orbit": 2, "chain": 1},
			"upgrades": {"might": 2, "haste": 2, "plating": 1, "thrusters": 1}},
	"forte": {"weapons": {"pulse": 5, "orbit": 4, "chain": 4},
			"upgrades": {"might": 4, "haste": 3, "precision": 2, "plating": 2}},
}

var _started: bool = false


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	var name := "media"
	var s := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--build="):
			name = a.get_slice("=", 1)
		elif a.begins_with("--seed="):
			s = int(a.get_slice("=", 1))
	var bot: Node = (load("res://tools/sim/boss_bot.gd") as GDScript).new()
	bot.set(&"build", BUILDS[name])
	bot.set(&"build_name", name)
	bot.set(&"run_seed", s)
	root.add_child(bot)
	return false
