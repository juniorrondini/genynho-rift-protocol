class_name IntroCinematic
extends Control
## Cinemática de abertura: vídeo pré-renderizado no Blender com os modelos do jogo
## (`tools/art/intro_cinematic.py` + `intro_post.py`), trilha própria no barramento Music e o
## título animado por cima no fim. Qualquer tecla, clique ou botão do controle pula; no fim
## (ou ao pular) vai para o menu principal pelo SceneRouter.

signal finished

const VIDEO := "res://assets/cinematics/intro.ogv"
const MUSIC := "res://assets/audio/music/intro.wav"
const TITLE_AT: float = 20.4      ## o título entra quando o Genynho encara o Guardião
const END_AT: float = 25.0        ## segura o título e sai
const SKIP_GRACE: float = 0.35    ## ignora o toque que abriu o jogo

var elapsed: float = 0.0
var done: bool = false
var video: VideoStreamPlayer
var music: AudioStreamPlayer
var title: Label
var subtitle: Label
var line: ColorRect
var shade: TextureRect
var hint: Label
var _cover: ColorRect
var _title_shown: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Music.stop(0.2)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var frame := AspectRatioContainer.new()   # 16:9 em qualquer janela, com tarjas pretas
	frame.ratio = 16.0 / 9.0
	frame.stretch_mode = AspectRatioContainer.STRETCH_COVER
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	video = VideoStreamPlayer.new()
	video.name = "Video"
	video.expand = true
	video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(VIDEO):
		video.stream = load(VIDEO)
	frame.add_child(video)
	music = AudioStreamPlayer.new()
	music.name = "Music"
	music.bus = &"Music"
	music.volume_db = Music.TRACK_DB
	if ResourceLoader.exists(MUSIC):
		music.stream = load(MUSIC)
	add_child(music)
	_build_title()
	video.play()
	music.play()


func _build_title() -> void:
	# halo escuro e suave atrás do título: legível sobre qualquer quadro do vídeo
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.03, 0.07, 0.72))
	g.set_color(1, Color(0.02, 0.03, 0.07, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 512
	tex.height = 256
	shade = TextureRect.new()
	shade.texture = tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_preset(Control.PRESET_CENTER)
	shade.offset_left = -760
	shade.offset_right = 760
	shade.offset_top = -300
	shade.offset_bottom = 300
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.modulate.a = 0.0
	add_child(shade)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override(&"separation", 10)
	box.offset_left = -640
	box.offset_right = 640
	box.offset_top = -150
	box.offset_bottom = 150
	add_child(box)
	title = _label("GENYNHO", UiFonts.manrope(800), 132, Color("#F4F6FA"), 30)
	title.add_theme_color_override(&"font_shadow_color", Color(0.27, 0.9, 1.0, 0.55))
	title.add_theme_constant_override(&"shadow_outline_size", 18)
	box.add_child(title)
	line = ColorRect.new()
	line.color = Color("#46E6FF")
	line.custom_minimum_size = Vector2(0, 3)
	line.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(line)
	subtitle = _label("RIFT PROTOCOL", UiFonts.manrope(700), 34, Color("#7FF3FF"), 18)
	box.add_child(subtitle)
	for c: CanvasItem in [title, line, subtitle]:
		c.modulate.a = 0.0
	hint = _label("Pressione qualquer tecla para pular", UiFonts.manrope(600), 17, Color(0.85, 0.9, 1.0, 0.0), 2)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.offset_left = -520
	hint.offset_top = -64
	hint.offset_right = -40
	hint.offset_bottom = -32
	add_child(hint)
	_cover = ColorRect.new()   # escurece na saída
	_cover.color = Color(0, 0, 0, 0)
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cover)


func _label(text: String, font: Font, size: int, color: Color, spacing: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	l.add_theme_constant_override(&"outline_size", 0)
	# cópia da variação (mantém o peso da Manrope) com o espaçamento entre letras
	var fv := font.duplicate() as FontVariation
	fv.spacing_glyph = spacing
	l.add_theme_font_override(&"font", fv)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _process(delta: float) -> void:
	if done:
		return
	elapsed += delta
	hint.modulate.a = clampf((elapsed - 1.0) / 0.8, 0.0, 1.0) * (0.75 if elapsed < TITLE_AT else 0.0)
	if elapsed >= TITLE_AT and not _title_shown:
		show_title()
	if elapsed >= END_AT:
		finish(1.0)


## O título: o nome cresce de leve e acende; o filete abre; o subtítulo entra em seguida.
func show_title() -> void:
	_title_shown = true
	title.pivot_offset = title.size / 2.0
	title.scale = Vector2.ONE * 1.08
	var tw := create_tween().set_parallel()
	tw.tween_property(shade, ^"modulate:a", 1.0, 0.9)
	tw.tween_property(title, ^"modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)
	tw.tween_property(title, ^"scale", Vector2.ONE, 2.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(line, ^"modulate:a", 1.0, 0.5).set_delay(0.5)
	tw.tween_property(line, ^"custom_minimum_size:x", 520.0, 1.1).set_delay(0.5) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(subtitle, ^"modulate:a", 1.0, 0.9).set_delay(0.9)


func _input(event: InputEvent) -> void:
	if done or elapsed < SKIP_GRACE:
		return
	var press: bool = (event is InputEventKey and event.pressed and not event.echo) \
			or (event is InputEventMouseButton and event.pressed) \
			or (event is InputEventJoypadButton and event.pressed)
	if press:
		get_viewport().set_input_as_handled()
		finish(0.45)


## Sai para o menu: escurece, abaixa a trilha e troca de tela.
func finish(fade: float) -> void:
	if done:
		return
	done = true
	var tw := create_tween().set_parallel()
	tw.tween_property(_cover, ^"color:a", 1.0, fade)
	tw.tween_property(music, ^"volume_db", -60.0, fade)
	await tw.finished
	video.stop()
	music.stop()
	finished.emit()
	# só troca de tela quando roda dentro do roteador (sozinha, em testes, apenas emite `finished`)
	var router := SceneRouter.find(get_tree())
	if router != null and is_instance_valid(router.container) and get_parent() == router.container:
		router.go_to("menu", true)
