class_name GameMain
extends Node
## Cena raiz do jogo: mantém o SceneRouter e a camada de transição.
## Debug: `-- --screen=<nome|res://...>` abre outra tela (ver SceneRouter.SCREENS);
## `--no-intro` pula a cinemática de abertura.

@onready var router: SceneRouter = $Router


func _ready() -> void:
	router.go_to(start_screen(), true)


## A tela inicial: a cinemática de abertura quando há janela (sem ela, em testes e no CI, o
## vídeo não faz sentido), senão o menu principal (#37), que leva ao Núcleo Genesys (#36).
static func start_screen(args: PackedStringArray = OS.get_cmdline_user_args(),
		display: String = DisplayServer.get_name()) -> String:
	var start := "menu" if display == "headless" or args.has("--no-intro") else "intro"
	for arg in args:
		if arg.begins_with("--screen="):
			start = arg.get_slice("=", 1)
	return start
