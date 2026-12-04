extends TestCase
## Cinemática de abertura e fundo animado do menu: a tela inicial certa, os recursos de vídeo e
## áudio, o título no fim, pular com qualquer tecla e a volta ao menu pelo roteador.

var _tree: SceneTree = Engine.get_main_loop() as SceneTree


func test_start_screen() -> void:
	t.eq(GameMain.start_screen(PackedStringArray(), "Windows"), "intro", "com janela: abre na cinemática")
	t.eq(GameMain.start_screen(PackedStringArray(), "headless"), "menu", "sem janela (testes, CI): menu")
	t.eq(GameMain.start_screen(PackedStringArray(["--no-intro"]), "Windows"), "menu", "--no-intro pula")
	t.eq(GameMain.start_screen(PackedStringArray(["--screen=hub"]), "Windows"), "hub", "--screen vence")
	t.check(SceneRouter.SCREENS.has(&"intro"), "rota da cinemática")


func test_media_resources() -> void:
	var video := load(IntroCinematic.VIDEO) as VideoStream
	t.check(video != null, "vídeo da abertura carrega")
	var music := load(IntroCinematic.MUSIC) as AudioStreamWAV
	t.check(music != null, "trilha da abertura carrega")
	if music != null:
		t.near(music.get_length(), 26.0, 0.1, "trilha de 26 s")
		t.eq(music.loop_mode, AudioStreamWAV.LOOP_DISABLED, "trilha da abertura não repete")
	t.check(load(MainMenu.SKY_VIDEO) is VideoStream, "fundo animado do menu carrega")


func test_title_then_skip_to_menu() -> void:
	var main: Node = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	_tree.root.add_child(main)
	await _tree.process_frame
	var router: SceneRouter = main.get_node("Router")
	await router.go_to("intro", true)
	var intro := router.current as IntroCinematic
	t.check(intro != null, "cinemática aberta pelo roteador")
	if intro == null:
		main.free()
		return
	t.check(intro.video.stream != null and intro.music.stream != null, "vídeo e trilha prontos")
	t.eq(intro.music.bus, &"Music", "trilha no barramento de música (respeita o volume)")
	t.check(intro.title.modulate.a < 0.01, "título escondido no começo")
	intro.elapsed = IntroCinematic.TITLE_AT
	await _tree.process_frame
	await _tree.create_timer(1.2).timeout
	t.check(intro.title.modulate.a > 0.9, "título aparece no fim (%.2f)" % intro.title.modulate.a)
	t.check(intro.line.custom_minimum_size.x > 300.0, "filete abre sob o título")
	# qualquer tecla pula
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	Input.parse_input_event(key)
	await router.screen_changed
	t.eq(router.current_path, SceneRouter.SCREENS[&"menu"], "pular leva ao menu")
	var sky := router.current.find_child("Sky", true, false) as VideoStreamPlayer
	t.check(sky != null and sky.loop, "menu com o céu animado em laço")
	var up := key.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	await _tree.create_timer(0.6).timeout   # nenhuma transição pendente antes de liberar a Main
	t.eq(router.current_path, SceneRouter.SCREENS[&"menu"], "o toque de pular não vaza para o menu")
	main.free()


func test_ignores_the_press_that_opened_the_game() -> void:
	var intro := (load("res://scenes/ui/intro.tscn") as PackedScene).instantiate() as IntroCinematic
	_tree.root.add_child(intro)
	await _tree.process_frame
	intro.elapsed = 0.0
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	intro._input(key)
	t.check(not intro.done, "toque nos primeiros %.2f s não pula" % IntroCinematic.SKIP_GRACE)
	intro.elapsed = 1.0
	intro._input(key)
	t.check(intro.done, "depois disso, pula")
	await _tree.create_timer(0.6).timeout
	intro.free()
