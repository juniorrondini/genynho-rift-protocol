extends Node
## Cena raiz do jogo: mantém o SceneRouter e a camada de transição.
## Debug: `-- --screen=<nome|res://...>` abre outra tela (ver SceneRouter.SCREENS).

@onready var router: SceneRouter = $Router


func _ready() -> void:
	var start := "menu"   # o jogo abre no menu principal (#37); dele, o Núcleo Genesys (#36)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screen="):
			start = arg.get_slice("=", 1)
	router.go_to(start, true)
