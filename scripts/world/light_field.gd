class_name LightField
extends CanvasLayer
## Iluminação 2D em buffer único (Issue #17, desempenho). Substitui CanvasModulate + PointLight2D:
##   1. Um SubViewport compartilha o World2D da tela e desenha só a camada GlowLight.LIGHT_LAYER
##      (sprites de brilho aditivos), em `resolution_scale` da resolução.
##   2. Esta CanvasLayer (entre o mundo e o HUD) cobre a tela com esse buffer em blend_mul:
##      cor final = cor do mundo x min(1, ambiente + soma das luzes).
## Mesmo modelo de luz do Godot, mas custo fixo em vez de uma passada de cena por luz.

const SHADER := preload("res://shaders/light_field.gdshader")

## Luz ambiente (equivale à cor do CanvasModulate).
@export var ambient: Color = Color("#8FA6C9"):
	set(v):
		ambient = v
		if _mat != null:
			_mat.set_shader_parameter(&"ambient", ambient)
## Fração da resolução do buffer de luz (a luz é suave; meia resolução basta).
@export var resolution_scale: float = 0.5
## Brilho (#43): excesso de luz acima do limiar vira halo (força/anéis vêm da qualidade).
@export var glow_threshold: float = 0.35:
	set(v):
		glow_threshold = v
		if _mat != null:
			_mat.set_shader_parameter(&"glow_threshold", v)
@export var glow_tint: Color = Color.WHITE:
	set(v):
		glow_tint = v
		if _mat != null:
			_mat.set_shader_parameter(&"glow_tint", v)
var glow: float = 0.0
var glow_rings: int = 0

## LightFields vivos: numa troca de tela o mundo novo entra antes de o antigo sair, então só o
## último a sair devolve a camada de luz à tela (senão as luzes vazavam por cima de tudo).
static var _active: int = 0
## Grupo para a qualidade gráfica (#40) trocar a resolução do buffer em tempo real.
const GROUP: StringName = &"light_fields"

var _vp: SubViewport
var _rect: TextureRect
var _mat: ShaderMaterial


func _ready() -> void:
	layer = 1
	add_to_group(GROUP)
	var main_vp := get_viewport()
	_active += 1
	main_vp.canvas_cull_mask &= ~GlowLight.LIGHT_LAYER
	_vp = SubViewport.new()
	_vp.name = "LightBuffer"
	_vp.world_2d = main_vp.world_2d
	_vp.canvas_cull_mask = GlowLight.LIGHT_LAYER
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter(&"ambient", ambient)
	_mat.set_shader_parameter(&"glow_threshold", glow_threshold)
	_mat.set_shader_parameter(&"glow_tint", glow_tint)
	_rect = TextureRect.new()
	_rect.name = "Multiply"
	_rect.texture = _vp.get_texture()
	_rect.material = _mat
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	main_vp.size_changed.connect(_resize)
	apply_quality(Settings.quality())
	RenderingServer.frame_pre_draw.connect(_sync)


func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_sync):
		RenderingServer.frame_pre_draw.disconnect(_sync)
	_active = maxi(0, _active - 1)
	var main_vp := get_viewport()
	if main_vp != null and _active == 0:
		main_vp.canvas_cull_mask |= GlowLight.LIGHT_LAYER


func set_resolution_scale(s: float) -> void:
	resolution_scale = s
	if _vp != null:
		_resize()


## Perfil de qualidade (`Settings.QUALITY`): resolução do buffer e brilho, na hora.
func apply_quality(q: Dictionary) -> void:
	glow = float(q.get("glow", 0.0))
	glow_rings = int(q.get("glow_rings", 0))
	set_resolution_scale(float(q["light_scale"]))
	if _mat != null:
		_mat.set_shader_parameter(&"glow", glow)
		_mat.set_shader_parameter(&"glow_rings", glow_rings)
		# raio em pixels do buffer: mesmo tamanho na tela em qualquer resolução de luz
		_mat.set_shader_parameter(&"glow_radius_px", 7.0 * resolution_scale / 0.5)


## Luz do bioma (ambiente = CanvasModulate do bioma, limiar e tom do brilho).
func apply_biome(b: BiomeDef) -> void:
	ambient = b.ambient
	glow_threshold = b.glow_threshold
	glow_tint = b.glow_tint


func _resize() -> void:
	var size := get_viewport().get_visible_rect().size
	_vp.size = Vector2i(maxi(1, int(size.x * resolution_scale)), maxi(1, int(size.y * resolution_scale)))


## Copia a câmera da tela (já com zoom, look-ahead e shake do frame) para o buffer de luz.
func _sync() -> void:
	if not is_inside_tree():
		return
	_vp.canvas_transform = Transform2D().scaled(Vector2.ONE * resolution_scale) * get_viewport().canvas_transform


## Tamanho atual do buffer (testes/diagnóstico).
func buffer_size() -> Vector2i:
	return _vp.size
