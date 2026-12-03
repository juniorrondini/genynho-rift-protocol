extends Node
## Autoload `DevTools`: utilidades de desenvolvimento acionadas por argumentos de usuário.
##   godot --path . <cena> -- --screenshot=<arquivo.png> [--frames=90] [--quit]
## Captura o viewport após N frames (para inspeção visual automatizada) e sai.

var _shot_path: String = ""
var _frames_left: int = 90
var _quit_after: bool = true


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--frames="):
			_frames_left = int(arg.get_slice("=", 1))
		elif arg == "--stay":
			_quit_after = false
	set_process(_shot_path != "")


func _process(_delta: float) -> void:
	_frames_left -= 1
	if _frames_left > 0:
		return
	set_process(false)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(_shot_path)
	print("SCREENSHOT %s %s (%dx%d)" % [_shot_path, "ok" if err == OK else "erro %d" % err, img.get_width(), img.get_height()])
	if _quit_after:
		get_tree().quit()
