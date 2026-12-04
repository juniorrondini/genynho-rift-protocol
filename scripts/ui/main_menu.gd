class_name MainMenu
extends Node2D
## Menu principal (Issue #37): diorama do Núcleo Genesys sobre o vazio do Rift, título e opções
## (Continuar, Novo jogo, Configurações, Sair), seleção de personagem e configurações.
## Mouse, teclado e controle: foco nos botões (setas/D-pad), Enter/A confirma, Esc/B volta.

enum Screen { MAIN, SELECT, SETTINGS }

const UI := "res://assets/ui/"
const SKY_VIDEO := "res://assets/cinematics/menu_sky.ogv"
const CONFIRM_TIME: float = 3.0
const LEFT_W: float = 620.0

var screen: Screen = Screen.MAIN
var buttons: Dictionary = {}   # id -> Button (continue, new, settings, quit)
var cards: Array[Button] = []
var roster: Array[CharacterDef] = []
var shown: CharacterDef
var settings_panel: SettingsPanel
var confirm_left: float = 0.0
## Último destino pedido ao roteador (testes: sem roteador na árvore).
var last_route: String = ""

var _ui: CanvasLayer
var _main: Control
var _select: Control
var _hero: TextureRect
var _detail_name: Label
var _detail_role: Label
var _detail_desc: Label
var _detail_stats: Label
var _detail_lock: Label
var _start: Button
var _font: Font
var _font_body: Font
var _genynho: AnimatedSprite2D


func _ready() -> void:
	GameState.clear_run()
	get_tree().paused = false
	Music.enter_hub()
	_font = UiFonts.manrope(800)
	_font_body = UiFonts.manrope(600)
	_build_backdrop()
	_build_diorama()
	_ui = CanvasLayer.new()
	_ui.name = "UI"
	_ui.layer = 5
	add_child(_ui)
	_build_main()
	_build_select()
	settings_panel = SettingsPanel.new()
	settings_panel.name = "Settings"
	settings_panel.visible = false
	settings_panel.anchor_left = 0.5
	settings_panel.anchor_right = 0.5
	settings_panel.anchor_top = 0.5
	settings_panel.anchor_bottom = 0.5
	settings_panel.offset_left = -470
	settings_panel.offset_right = 470
	settings_panel.offset_top = -395
	settings_panel.offset_bottom = 395
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(holder)
	holder.add_child(settings_panel)
	settings_panel.closed.connect(show_main)
	refresh()
	show_main()
	_debug_args()


# ----------------------------------------------------------------- ações
func has_progress(profile: Dictionary = SaveService.profile) -> bool:
	var stats: Dictionary = profile.get("stats", {})
	return int(stats.get("runs", 0)) > 0 or int(profile.get("fragments", 0)) > 0 \
			or not (profile.get("talents", {}) as Dictionary).is_empty()


func refresh() -> void:
	var b: Button = buttons[&"continue"]
	b.disabled = not has_progress()
	b.visible = has_progress()


func continue_game() -> void:
	if not has_progress():
		return
	GameState.character = CharacterRoster.selected(SaveService.profile)
	_route("hub")


## Com progresso salvo, pede confirmação (segundo clique em até 3 s) antes de apagar.
func new_game() -> void:
	if has_progress() and confirm_left <= 0.0:
		confirm_left = CONFIRM_TIME
		(buttons[&"new"] as Button).text = "Confirmar: apagar o progresso?"
		return
	_reset_confirm()
	SaveService.profile = SaveService.new_profile()
	SaveService.save_profile()
	refresh()
	show_select()


func start_with(def: CharacterDef) -> bool:
	if not CharacterRoster.choose(def, SaveService.profile):
		return false
	SaveService.save_profile()
	_route("hub")
	return true


func quit_game() -> void:
	get_tree().quit()


func _route(target: String) -> void:
	last_route = target
	var router := SceneRouter.find(get_tree())
	if router != null:
		router.go_to(target)


func _reset_confirm() -> void:
	confirm_left = 0.0
	(buttons[&"new"] as Button).text = "Novo jogo"


func _process(delta: float) -> void:
	if confirm_left > 0.0:
		confirm_left -= delta
		if confirm_left <= 0.0:
			_reset_confirm()


# ----------------------------------------------------------------- telas
func show_main() -> void:
	screen = Screen.MAIN
	_main.visible = true
	_select.visible = false
	settings_panel.visible = false
	var first: Button = buttons[&"continue"] if has_progress() else buttons[&"new"]
	first.grab_focus.call_deferred()


func show_select() -> void:
	screen = Screen.SELECT
	_main.visible = false
	_select.visible = true
	var sel := CharacterRoster.selected(SaveService.profile)
	var i := 0
	for k in roster.size():
		if sel != null and roster[k].id == sel.id:
			i = k
	show_character(roster[i])
	cards[i].grab_focus.call_deferred()


func show_settings() -> void:
	screen = Screen.SETTINGS
	_main.visible = false
	settings_panel.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and screen == Screen.SELECT:
		get_viewport().set_input_as_handled()
		show_main()


## Detalhe do personagem focado (retrato grande, papel, atributos ou condição de desbloqueio).
func show_character(def: CharacterDef) -> void:
	shown = def
	var profile := SaveService.profile
	var playable := def.is_playable(profile)
	_hero.texture = def.hero if def.hero != null else load(UI + "icon_lock.png")
	_hero.modulate = Color.WHITE if def.hero != null else Color(1, 1, 1, 0.9)
	_detail_name.text = CharacterRoster.display_name(def).to_upper() if def.is_unlocked(profile) or def.hero != null else "???"
	_detail_role.text = def.role
	_detail_role.add_theme_color_override(&"font_color", def.accent)
	_detail_desc.text = def.description
	if def.sprite_frames != null:
		_detail_stats.text = "Vida  %d\nVelocidade  %d\nDash  %d · recarga %.1f s\nArma inicial  %s" % [
			roundi(def.max_health), roundi(def.move_speed), roundi(def.dash_distance), def.dash_cooldown,
			TranslationServer.translate(def.starting_weapon.name_key) if def.starting_weapon != null else "—"]
	else:
		_detail_stats.text = ""
	if playable:
		_detail_lock.text = ""
	elif not def.is_unlocked(profile):
		_detail_lock.text = "BLOQUEADO — %s  (%d / %d)" % [def.unlock_hint, mini(def.progress(profile), def.unlock_value), def.unlock_value]
	else:
		_detail_lock.text = "Desbloqueado — chega numa atualização futura"
	_start.disabled = not playable
	_start.text = "Começar" if playable else "Indisponível"
	for k in cards.size():
		_style_card(k, roster[k] == def)


# ----------------------------------------------------------------- construção
func _build_backdrop() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Backdrop"
	layer.layer = -10
	add_child(layer)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/effects/hub_backdrop.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(bg)
	# nebulosa animada (laço de 10 s renderizado no Blender, `tools/art/menu_sky.py`); a imagem
	# parada fica por baixo enquanto o vídeo carrega
	if ResourceLoader.exists(SKY_VIDEO):
		var sky := VideoStreamPlayer.new()
		sky.name = "Sky"
		sky.stream = load(SKY_VIDEO)
		sky.expand = true
		sky.loop = true
		sky.autoplay = true
		sky.set_anchors_preset(Control.PRESET_FULL_RECT)
		sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(sky)


## Plataforma do Núcleo à direita, com o Genynho flutuando ao lado do Núcleo.
func _build_diorama() -> void:
	var lib := PropLibrary.new(PropLibrary.HUB_JSON, PropLibrary.HUB_PNG)
	var cam := Camera2D.new()
	cam.name = "Camera"
	cam.position = Vector2(-430, -40)
	cam.zoom = Vector2(0.92, 0.92)
	add_child(cam)
	cam.make_current()
	var stage := Node2D.new()
	stage.name = "Stage"
	add_child(stage)
	var floor_node := lib.make("floor_platform", false, false)
	floor_node.z_index = -5
	stage.add_child(floor_node)
	var world := Node2D.new()
	world.y_sort_enabled = true
	stage.add_child(world)
	for spec: Array in [["station_portal", Vector2(-1.2, -3.6)], ["core_genesys", Vector2(0.6, 0.2)],
			["deco_pylon", Vector2(-3.4, 1.4)], ["deco_pylon", Vector2(3.6, -2.2)], ["deco_crates", Vector2(2.6, 2.8)]]:
		var n := lib.make(spec[0], false, false)
		n.position = HubWorld.flat_to_screen(spec[1])
		world.add_child(n)
	_genynho = AnimatedSprite2D.new()
	_genynho.name = "Genynho"
	_genynho.sprite_frames = GameState.character.sprite_frames
	_genynho.offset = GameState.character.sprite_offset
	_genynho.scale = Vector2(1.25, 1.25)
	_genynho.position = HubWorld.flat_to_screen(Vector2(-1.4, 2.6))
	world.add_child(_genynho)
	var anim: StringName = &"idle_se" if _genynho.sprite_frames.has_animation(&"idle_se") else _genynho.sprite_frames.get_animation_names()[0]
	_genynho.play(anim)
	var p := CPUParticles2D.new()
	p.texture = load("res://assets/effects/spark_cyan.png")
	p.amount = 40
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(700, 300)
	p.direction = Vector2(0, -1)
	p.spread = 25.0
	p.gravity = Vector2.ZERO
	p.initial_velocity_min = 8.0
	p.initial_velocity_max = 22.0
	p.scale_amount_min = 0.2
	p.scale_amount_max = 0.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.4, Color(1, 1, 1, 0.8))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	p.material = mat
	p.z_index = 40
	stage.add_child(p)
	var lf := LightField.new()   # mesma luz do HUB (ambiente frio, brilhos do Núcleo e do portal)
	lf.name = "LightField"
	lf.ambient = Color("#B4C2E0")
	add_child(lf)
	for spec: Array in [[Vector2(0.6, 0.2), Color("#46E6FF"), 1.3, 3.2], [Vector2(-1.2, -3.6), Color("#46E6FF"), 0.9, 2.4]]:
		var g := GlowLight.make(spec[1], spec[2], spec[3])
		g.position = HubWorld.flat_to_screen(spec[0]) + Vector2(0, -150)
		stage.add_child(g)
	var bob := stage.create_tween().set_loops()
	bob.tween_property(stage, ^"position:y", -10.0, 2.4).set_trans(Tween.TRANS_SINE)
	bob.tween_property(stage, ^"position:y", 0.0, 2.4).set_trans(Tween.TRANS_SINE)


func _shade() -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0.02, 0.03, 0.07, 0.92))
	g.set_color(1, Color(0.02, 0.03, 0.07, 0.0))
	g.add_point(0.55, Color(0.02, 0.03, 0.07, 0.75))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 256
	tex.height = 4
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _build_main() -> void:
	_main = Control.new()
	_main.name = "Main"
	_main.set_anchors_preset(Control.PRESET_FULL_RECT)
	_main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_main)
	var shade := _shade()
	shade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	shade.size.x = LEFT_W + 260.0
	_main.add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	col.position = Vector2(110, -300)
	col.custom_minimum_size = Vector2(LEFT_W - 110, 600)
	col.add_theme_constant_override(&"separation", 14)
	_main.add_child(col)
	var title := Hud._label(_font, "GENYNHO", 96, Color("#F4F6FA"))
	title.add_theme_constant_override(&"outline_size", 10)
	title.add_theme_color_override(&"font_outline_color", Color("#0B1A2E"))
	col.add_child(title)
	var sub := Hud._label(_font, "R I F T   P R O T O C O L", 26, Color("#46E6FF"))
	col.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 40)
	col.add_child(gap)
	for spec: Array in [[&"continue", "Continuar", continue_game], [&"new", "Novo jogo", new_game],
			[&"settings", "Configurações", show_settings], [&"quit", "Sair", quit_game]]:
		var b := PauseMenu.make_button(_font, spec[1])
		b.custom_minimum_size = Vector2(380, 58)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.pressed.connect(spec[2])
		col.add_child(b)
		buttons[spec[0]] = b
	var ver := String(ProjectSettings.get_setting("application/config/version", ""))
	var foot := Hud._label(_font_body, "Enter / A confirmar   ·   Esc / B voltar   ·   v%s" % ver, 15, Color("#8E9BB3"))
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.position = Vector2(110, -56)
	_main.add_child(foot)


func _build_select() -> void:
	roster = CharacterRoster.all()
	_select = Control.new()
	_select.name = "Select"
	_select.set_anchors_preset(Control.PRESET_FULL_RECT)
	_select.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_select.visible = false
	_ui.add_child(_select)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.07, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_select.add_child(dim)
	var title := Hud._label(_font, "ESCOLHA SEU PERSONAGEM", 36, Color("#F4F6FA"))
	title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(-500, 60)
	title.size = Vector2(1000, 44)
	_select.add_child(title)
	# cartas à esquerda
	var row := HBoxContainer.new()
	row.name = "Cards"
	row.set_anchors_preset(Control.PRESET_CENTER)
	row.position = Vector2(-820, -230)
	row.add_theme_constant_override(&"separation", 22)
	_select.add_child(row)
	for i in roster.size():
		var b := _card(i, roster[i])
		row.add_child(b)
		cards.append(b)
	# detalhe à direita
	var hero_frame := Hud._nine(load(UI + "panel.png"), 20)
	hero_frame.set_anchors_preset(Control.PRESET_CENTER)
	hero_frame.position = Vector2(30, -300)
	hero_frame.size = Vector2(790, 560)
	_select.add_child(hero_frame)
	_hero = TextureRect.new()
	_hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hero.set_anchors_preset(Control.PRESET_CENTER)
	_hero.position = Vector2(40, -280)
	_hero.size = Vector2(360, 500)
	_hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_select.add_child(_hero)
	var info := VBoxContainer.new()
	info.set_anchors_preset(Control.PRESET_CENTER)
	info.position = Vector2(420, -260)
	info.custom_minimum_size = Vector2(380, 0)
	info.add_theme_constant_override(&"separation", 10)
	_select.add_child(info)
	_detail_name = Hud._label(_font, "", 34, Color("#F4F6FA"))
	info.add_child(_detail_name)
	_detail_role = Hud._label(_font_body, "", 18, Color("#46E6FF"))
	info.add_child(_detail_role)
	_detail_desc = Hud._label(_font_body, "", 17, Color("#AEB9CC"))
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_desc.custom_minimum_size = Vector2(380, 0)
	info.add_child(_detail_desc)
	_detail_stats = Hud._label(_font, "", 18, Color("#7FF3FF"))
	info.add_child(_detail_stats)
	_detail_lock = Hud._label(_font, "", 17, Color("#E15BFF"))
	_detail_lock.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_lock.custom_minimum_size = Vector2(380, 0)
	info.add_child(_detail_lock)
	var actions := HBoxContainer.new()
	actions.set_anchors_preset(Control.PRESET_CENTER)
	actions.position = Vector2(-820, 120)
	actions.add_theme_constant_override(&"separation", 18)
	_select.add_child(actions)
	_start = PauseMenu.make_button(_font, "Começar")
	_start.custom_minimum_size = Vector2(300, 58)
	_start.pressed.connect(func() -> void: start_with(shown))
	actions.add_child(_start)
	var back := PauseMenu.make_button(_font, "Voltar")
	back.custom_minimum_size = Vector2(220, 58)
	back.pressed.connect(show_main)
	actions.add_child(back)
	# do cartão para os botões (controle/teclado: baixo leva a "Começar")
	for k in cards.size():
		var c := cards[k]
		c.focus_neighbor_bottom = c.get_path_to(_start)
		c.focus_neighbor_left = c.get_path_to(cards[(k - 1 + cards.size()) % cards.size()])
		c.focus_neighbor_right = c.get_path_to(cards[(k + 1) % cards.size()])
	_start.focus_neighbor_top = _start.get_path_to(cards[0])
	back.focus_neighbor_top = back.get_path_to(cards[0])


func _card(i: int, def: CharacterDef) -> Button:
	var size := Vector2(240, 330)
	var b := Button.new()
	b.name = "Card_%s" % def.id
	b.custom_minimum_size = size
	b.pivot_offset = size * 0.5
	for st in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var frame := Hud._nine(load(UI + "card.png"), 26)
	frame.name = "Frame"
	frame.size = size
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(frame)
	var unlocked := def.is_unlocked(SaveService.profile)
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if def.portrait != null:
		pic.texture = def.portrait
		pic.position = Vector2(20, 30)
		pic.size = Vector2(200, 200)
	else:
		pic.texture = load(UI + "icon_lock.png")
		pic.position = Vector2(70, 70)
		pic.size = Vector2(100, 100)
	b.add_child(pic)
	var name := Hud._label(_font, CharacterRoster.display_name(def) if unlocked or def.portrait != null else "???", 22,
			Color("#F4F6FA"))
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.position = Vector2(10, 238)
	name.size = Vector2(size.x - 20, 28)
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(name)
	var role := Hud._label(_font_body, def.role if def.sprite_frames != null else "Em breve", 15, def.accent)
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	role.position = Vector2(10, 270)
	role.size = Vector2(size.x - 20, 20)
	role.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(role)
	b.focus_entered.connect(show_character.bind(def))
	b.mouse_entered.connect(func() -> void: b.grab_focus())
	b.pressed.connect(func() -> void:
		if def.is_playable(SaveService.profile):
			_start.grab_focus())
	return b


func _style_card(i: int, on: bool) -> void:
	var b := cards[i]
	var frame := b.get_node(^"Frame") as CanvasItem
	frame.self_modulate = roster[i].accent.lightened(0.2) if on else Color(0.55, 0.6, 0.72)
	b.create_tween().tween_property(b, ^"scale", Vector2.ONE * (1.05 if on else 1.0), 0.1)
	b.modulate = Color.WHITE if roster[i].is_playable(SaveService.profile) or on else Color(0.75, 0.75, 0.82)


# ----------------------------------------------------------------- debug/evidência
func _debug_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--menu-open=select":
			show_select()
		elif a == "--menu-open=settings":
			show_settings()
		elif a.begins_with("--settings-tab="):   # aba N das configurações (#40)
			settings_panel.show_tab.call_deferred(int(a.get_slice("=", 1)))
		elif a.begins_with("--settings-listen="):   # botão de tecla esperando (#40)
			settings_panel.listen.call_deferred(a.get_slice("=", 1))
		elif a.begins_with("--menu-focus="):   # foca o cartão N da seleção
			var k := int(a.get_slice("=", 1))
			if screen == Screen.SELECT and k < cards.size():
				cards[k].grab_focus.call_deferred()
