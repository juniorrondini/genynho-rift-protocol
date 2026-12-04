class_name HubWorld
extends Node2D
## Núcleo Genesys — HUB entre runs (Issues #36/#39). Plataforma flutuante pré-renderizada no
## vazio do Rift; o Genynho anda livre (sem combate) e interage por proximidade com as estações:
##   Portal do Rift  -> começa uma run (SceneRouter "run"); com mais de um bioma liberado (#49),
##                      abre a escolha do destino
##   Terminal        -> árvore de talentos (TalentScreen, #35)
##   Registro        -> estatísticas e histórico de runs do perfil
##   Arsenal         -> armas desbloqueadas
## Skills: isometric-building-sprites (estações com footprint e âncora nos pés),
## depth-sorting-occlusion (chão fora do Y-sort; estações e jogador no nó World com Y-sort).
##
## Debug/evidência: `--hub-open=talents|records|arsenal` abre a estação após 0,6 s;
## `--hub-walk=portal|talents|records|arsenal` leva o Genynho até a estação e interage;
## `--portal-biome=ruins` escolhe o bioma na tela do portal (com `--hub-walk=portal`);
## `--hub-clear=forest` marca biomas como vencidos (libera o próximo; só em perfil de teste);
## `--hub-buy=id,id,...` compra talentos ao entrar (use com `--profile=<nome>`, nunca no perfil real).

## Raio do topo da plataforma, em unidades (tools/art/hub_models.py PLATFORM_R).
const PLATFORM_R: float = 6.6
## Margem entre a borda e o limite de caminhada (o corpo do Genynho tem ~0,35 de raio).
const EDGE_MARGIN: float = 0.6
const SPAWN := Vector2(0.0, 2.6)
## Folga do fundo além da tela (px) e fração do movimento da câmera aplicada a ele (parallax).
const BACKDROP_PAD: float = 120.0
const BACKDROP_PARALLAX: float = 0.08   ## em unidades "planas" (x, y de chão), ver flat_to_screen

## Estações: id, prop, título, verbo, posição plana, raio, altura do aviso.
const STATIONS := [
	[&"portal", "station_portal", "Portal do Rift", "Entrar no Rift", Vector2(0.0, -4.7), 1.7, 250.0],
	[&"talents", "station_terminal", "Terminal de Talentos", "Abrir", Vector2(-4.5, 0.0), 1.5, 190.0],
	[&"records", "station_records", "Registro", "Consultar", Vector2(4.5, 0.0), 1.4, 230.0],
	[&"arsenal", "station_arsenal", "Arsenal", "Inspecionar", Vector2(0.0, 4.7), 1.5, 170.0],
]
## Decoração sólida: prop, posição plana.
const DECOR := [
	["core_genesys", Vector2(0.0, 0.0)],
	["deco_pylon", Vector2(-3.3, -3.3)], ["deco_pylon", Vector2(3.3, -3.3)],
	["deco_pylon", Vector2(-3.3, 3.3)], ["deco_pylon", Vector2(3.3, 3.3)],
	["deco_crates", Vector2(-4.9, 2.1)], ["deco_crates", Vector2(4.8, -2.3)],
]
## Luzes por prop: cor, energia, escala, altura (fração da âncora).
const LIGHTS := {
	"station_portal": [Color("#46E6FF"), 1.2, 2.4, 0.5],
	"station_terminal": [Color("#46E6FF"), 0.8, 1.5, 0.7],
	"station_records": [Color("#FFB066"), 0.7, 1.4, 0.8],
	"station_arsenal": [Color("#FFB066"), 0.6, 1.5, 0.5],
	"core_genesys": [Color("#7FF3FF"), 1.3, 2.6, 0.55],
	"deco_pylon": [Color("#46E6FF"), 0.6, 1.0, 0.9],
}

@export var lights_enabled: bool = true

var stations: Array[HubStation] = []
var near: HubStation = null
var hud: HubHud
var talent_screen: TalentScreen
var info_panel: HubInfoPanel
var portal_fx: AnimatedSprite2D
var backdrop: CanvasLayer
## Flags de debug valem só no primeiro HUB do processo (voltar da run não repete o roteiro).
static var _debug_used: bool = false
var _leaving: bool = false
var _walk_to: HubStation = null

@onready var world: Node2D = $World
@onready var player: Player = $World/Player


## Chão "plano" (unidades, eixos de tela) -> posição de tela isométrica 2:1.
static func flat_to_screen(p: Vector2) -> Vector2:
	return Vector2(p.x, p.y * 0.5) * Iso.PX_PER_UNIT


func _ready() -> void:
	GameState.clear_run()   # o HUB fica fora de qualquer run
	get_tree().paused = false
	Music.enter_hub()
	var lib := PropLibrary.new(PropLibrary.HUB_JSON, PropLibrary.HUB_PNG)
	_build_backdrop()
	var floor_node := lib.make("floor_platform", false, false)
	floor_node.name = "Floor"
	floor_node.z_index = -20
	add_child(floor_node)
	move_child(floor_node, 0)
	_build_bounds()
	for spec: Array in STATIONS:
		var s := HubStation.make(lib, spec[1], spec[0], spec[2], spec[3], spec[5], spec[6], false)
		s.position = flat_to_screen(spec[4])
		_add_light(s, spec[1], lib)
		s.interacted.connect(_on_station)
		world.add_child(s)
		stations.append(s)
	for spec: Array in DECOR:
		var d := lib.make(spec[0], false, true)
		d.position = flat_to_screen(spec[1])
		_add_light(d, spec[0], lib)
		world.add_child(d)
	_build_portal_fx()
	player.position = flat_to_screen(SPAWN)
	player.facing = "n"
	_setup_camera()
	if lights_enabled:
		var lf := LightField.new()
		lf.name = "LightField"
		lf.ambient = Color("#A9B8D8")
		add_child(lf)
	_build_motes()
	hud = HubHud.new()
	hud.name = "HubHud"
	add_child(hud)
	talent_screen = TalentScreen.new()
	talent_screen.name = "TalentScreen"
	add_child(talent_screen)
	info_panel = HubInfoPanel.new()
	info_panel.name = "InfoPanel"
	add_child(info_panel)
	info_panel.biome_chosen.connect(enter_rift)
	_debug_args()


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam != null and backdrop != null:
		backdrop.offset = (-cam.get_screen_center_position() * BACKDROP_PARALLAX).clamp(
				-Vector2.ONE * BACKDROP_PAD, Vector2.ONE * BACKDROP_PAD)


func _physics_process(_delta: float) -> void:
	if _walk_to != null:
		_auto_walk()
	near = nearest_station(player.global_position)
	hud.show_prompt(near, get_viewport().get_canvas_transform())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"interact") and near != null and not _panel_open():
		get_viewport().set_input_as_handled()
		near.interact()
	elif event.is_action_pressed(&"pause") and not _panel_open():   # Esc: volta ao menu principal (#37)
		get_viewport().set_input_as_handled()
		var router := SceneRouter.find(get_tree())
		if router != null:
			router.go_to("menu")


## Estação mais próxima com o jogador dentro do raio (null se nenhuma).
func nearest_station(pos: Vector2) -> HubStation:
	var best: HubStation = null
	var best_d := INF
	for s in stations:
		var d := s.ground_distance(pos)
		if d <= s.radius_units and d < best_d:
			best = s
			best_d = d
	return best


func station(id: StringName) -> HubStation:
	for s in stations:
		if s.id == id:
			return s
	return null


func _panel_open() -> bool:
	return talent_screen.visible or info_panel.visible or _leaving


func _on_station(s: HubStation) -> void:
	match s.id:
		&"portal":
			var biomes := BiomeDef.unlocked(SaveService.profile)
			if biomes.size() > 1:
				info_panel.open_portal(biomes)
				_auto_pick_biome()
			else:
				enter_rift(&"forest")
		&"talents":
			talent_screen.open()
		&"records":
			info_panel.open_records()
		&"arsenal":
			info_panel.open_arsenal()


## Portal: o Genynho é puxado para o Rift e a run começa no bioma escolhido.
func enter_rift(biome: StringName = &"forest") -> void:
	if _leaving:
		return
	_leaving = true
	RunWorld.next_biome = biome
	var p := station(&"portal")
	Sfx.play(&"portal", p.global_position, 0.0, 0.0)
	var tw := create_tween().set_parallel()
	tw.tween_property(player, ^"global_position", p.global_position + Vector2(0, -6), 0.45).set_ease(Tween.EASE_IN)
	tw.tween_property(player, ^"modulate", Color(0.6, 1.6, 2.0, 0.0), 0.45)
	tw.tween_property(portal_fx, ^"scale", portal_fx.scale * 1.25, 0.45)
	player.set_physics_process(false)
	await tw.finished
	var router := SceneRouter.find(get_tree())
	if router != null:
		router.go_to("run")
	else:
		get_tree().change_scene_to_file(SceneRouter.SCREENS[&"run"])


# ----------------------------------------------------------------- construção
func _build_backdrop() -> void:
	backdrop = CanvasLayer.new()
	backdrop.name = "Backdrop"
	backdrop.layer = -10
	add_child(backdrop)
	var bg := TextureRect.new()
	bg.texture = load("res://assets/effects/hub_backdrop.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.offset_left = -BACKDROP_PAD
	bg.offset_top = -BACKDROP_PAD
	bg.offset_right = BACKDROP_PAD
	bg.offset_bottom = BACKDROP_PAD
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.add_child(bg)


## Limite de caminhada: octógono do topo da plataforma, recuado da borda (segmentos).
func _build_bounds() -> void:
	var body := StaticBody2D.new()
	body.name = "Bounds"
	body.collision_layer = 1
	var poly := CollisionPolygon2D.new()
	poly.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
	poly.polygon = walk_polygon()
	body.add_child(poly)
	add_child(body)


## Octógono de caminhada em px de tela (fechado).
static func walk_polygon() -> PackedVector2Array:
	var pts := PackedVector2Array()
	var r := PLATFORM_R - EDGE_MARGIN
	for k in 9:
		var a := PI / 8.0 + k * PI / 4.0
		pts.append(flat_to_screen(Vector2(cos(a), sin(a)) * r))
	return pts


func _add_light(n: Node2D, prop: String, lib: PropLibrary) -> void:
	if not lights_enabled or not LIGHTS.has(prop):
		return
	var spec: Array = LIGHTS[prop]
	var g := GlowLight.make(spec[0], spec[1], spec[2])
	var fr: Dictionary = lib._frames[prop]
	g.position = Vector2(0, -float(fr["anchorY"]) * float(spec[3]))
	n.add_child(g)


## Vórtice do Rift dentro do arco do portal (mesma animação da arena do chefe, em pé).
func _build_portal_fx() -> void:
	var tex: Texture2D = load("res://assets/effects/rift_portal.png")
	var frames := SpriteFrames.new()
	frames.add_animation(&"loop")
	frames.set_animation_speed(&"loop", 12.0)
	for f in int(tex.get_width() / 256):
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(f * 256, 0, 256, 128)
		frames.add_frame(&"loop", at)
	portal_fx = AnimatedSprite2D.new()
	portal_fx.name = "PortalVortex"
	portal_fx.sprite_frames = frames
	portal_fx.scale = Vector2(0.62, 1.12)
	portal_fx.position = Vector2(0, -112)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	portal_fx.material = mat
	portal_fx.visibility_layer |= GlowLight.LIGHT_LAYER   # também acende o buffer de luz
	station(&"portal").add_child(portal_fx)
	portal_fx.play(&"loop")


func _setup_camera() -> void:
	var cam := CameraRig.new()
	cam.name = "Camera"
	add_child(cam)
	var half := flat_to_screen(Vector2(PLATFORM_R + 3.5, PLATFORM_R + 5.0))
	cam.setup(player, Rect2(-half, half * 2.0))
	cam.make_current()


## Partículas de energia subindo do Núcleo e poeira cintilante na plataforma.
func _build_motes() -> void:
	var p := CPUParticles2D.new()
	p.name = "Motes"
	p.texture = load("res://assets/effects/spark_cyan.png")
	p.amount = 46
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = flat_to_screen(Vector2(PLATFORM_R, PLATFORM_R))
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
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	p.material = mat
	p.z_index = 40
	add_child(p)


# ----------------------------------------------------------------- debug/evidência
func _debug_args() -> void:
	if _debug_used:
		return
	_debug_used = true
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hub-open="):
			var s := station(StringName(a.get_slice("=", 1)))
			if s != null:
				get_tree().create_timer(0.6).timeout.connect(_on_station.bind(s))
		elif a.begins_with("--hub-walk="):
			_walk_to = station(StringName(a.get_slice("=", 1)))
		elif a.begins_with("--hub-clear=") and SaveService.path != SaveService.DEFAULT_PATH:
			for id in a.get_slice("=", 1).split(","):   # evidência (#49): bioma vencido, libera o próximo
				BiomeDef.register_clear(SaveService.profile, StringName(id))
			SaveService.save_profile()
		elif a.begins_with("--hub-buy=") and SaveService.path != SaveService.DEFAULT_PATH:
			for id in a.get_slice("=", 1).split(","):
				TalentTree.buy(SaveService.profile, StringName(id))
			SaveService.save_profile()
			hud.refresh()


## Evidência: `--portal-biome=id` aperta o botão do bioma 0,8 s depois de a escolha abrir.
func _auto_pick_biome() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--portal-biome="):
			var btn := info_panel.biome_buttons.get(StringName(a.get_slice("=", 1))) as Button
			if btn != null:
				btn.grab_focus()
				get_tree().create_timer(0.8, true, false, true).timeout.connect(btn.pressed.emit)


## Anda até a estação (contornando o Núcleo por um ponto de passagem lateral) e interage ao chegar.
func _auto_walk() -> void:
	var target := _walk_to.global_position + Vector2(0, 40)
	var pos := player.global_position
	var to := target - pos
	if _walk_to.in_range(pos) and to.length() < 90.0:
		var s := _walk_to
		_walk_to = null
		for act in [&"move_left", &"move_right", &"move_up", &"move_down"]:
			Input.action_release(act)
		s.interact()
		return
	# o segmento até o alvo passa pelo Núcleo? então vai antes ao lado dele
	var flat_pos := Vector2(pos.x, pos.y * 2.0)
	var flat_to := Vector2(target.x, target.y * 2.0)
	var closest := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, flat_pos, flat_to)
	if closest.length() < 1.9 * Iso.PX_PER_UNIT:
		var side := 1.0 if pos.x >= 0.0 else -1.0
		flat_to = Vector2(side * 2.4 * Iso.PX_PER_UNIT, clampf(flat_pos.y, -1.5 * Iso.PX_PER_UNIT, 1.5 * Iso.PX_PER_UNIT))
		if flat_pos.distance_to(flat_to) < 30.0:
			flat_to = Vector2(target.x, target.y * 2.0)
	var dir := (flat_to - flat_pos).normalized()
	for pair in [[&"move_right", dir.x], [&"move_left", -dir.x], [&"move_down", dir.y], [&"move_up", -dir.y]]:
		if pair[1] > 0.0:
			Input.action_press(pair[0], pair[1])
		else:
			Input.action_release(pair[0])
