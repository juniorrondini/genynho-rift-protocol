class_name Telegraph
extends Sprite2D
## Aviso no chão de um ataque inimigo (Issue #18): área circular (achatada 2:1) ou faixa de
## investida. Desenhado sobre o chão e sob as entidades; o preenchimento cresce até o impacto.

enum Shape { NONE, CIRCLE, LINE }

const SHADER := preload("res://shaders/telegraph.gdshader")
const TEX_CIRCLE := preload("res://assets/effects/telegraph_circle.png")
const TEX_LINE := preload("res://assets/effects/telegraph_line.png")
const TEX_CONE := preload("res://assets/effects/telegraph_cone.png")
## Meia-abertura do cone desenhado na textura (graus).
const CONE_TEX_HALF_DEG: float = 30.0
## Acima das camadas de chão (z -20..-17), abaixo das entidades (z 0).
const Z: int = -10

var duration: float = 0.5
var _t: float = 0.0
var _mat: ShaderMaterial


func _init() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	material = _mat
	top_level = true   # fica no chão onde foi marcado, mesmo se o dono for empurrado
	z_as_relative = false
	z_index = Z
	# também no buffer do LightField: o aviso emite luz própria (não some no escuro da floresta) e
	# tinge de vermelho o chão e quem estiver sobre a área — legível mesmo sob a horda
	visibility_layer |= GlowLight.LIGHT_LAYER
	visible = false
	set_process(false)


## Como a GlowLight: a viewport de luz só desenha itens cujos ancestrais também estão na camada.
func _enter_tree() -> void:
	var n := get_parent()
	while n != null:
		var ci := n as CanvasItem
		if ci != null:
			ci.visibility_layer |= GlowLight.LIGHT_LAYER
		n = n.get_parent()


## Mostra uma área circular de raio `radius` (px, eixo horizontal) centrada em `world_pos`.
func show_circle(world_pos: Vector2, radius: float, time: float) -> void:
	texture = TEX_CIRCLE
	centered = true
	offset = Vector2.ZERO
	rotation = 0.0
	scale = Vector2.ONE * (radius * 2.0 / TEX_CIRCLE.get_width())
	global_position = world_pos
	_start(time)


## Mostra uma faixa de `length` px na direção de tela `dir`, a partir de `world_pos`, com
## largura `width` px. A faixa é desenhada no plano do chão (achatada 2:1 conforme o ângulo).
func show_line(world_pos: Vector2, dir: Vector2, length: float, width: float, time: float) -> void:
	texture = TEX_LINE
	centered = false
	offset = Vector2(0, -TEX_LINE.get_height() * 0.5)
	global_position = world_pos
	# no chão: gira no plano "plano" (desfaz 2:1), depois achata — rotação + escala não uniforme
	var flat := Vector2(dir.x, dir.y * 2.0).normalized()
	var sx := length / TEX_LINE.get_width()
	var sy := width / TEX_LINE.get_height()
	var basis_x := Vector2(flat.x, flat.y * 0.5) * sx
	var perp := Vector2(-flat.y, flat.x)
	var basis_y := Vector2(perp.x, perp.y * 0.5) * sy
	transform = Transform2D(basis_x, basis_y, world_pos)
	_start(time)


## Cone de `length` px com abertura total `angle_deg`, a partir de `world_pos`, na direção de tela
## `dir` (laser do chefe, Issue #29). No plano do chão, como a faixa.
func show_cone(world_pos: Vector2, dir: Vector2, length: float, angle_deg: float, time: float) -> void:
	texture = TEX_CONE
	centered = false
	offset = Vector2(0, -TEX_CONE.get_height() * 0.5)
	var flat := Vector2(dir.x, dir.y * 2.0).normalized()
	var w := float(TEX_CONE.get_width())
	var tex_half := w * tan(deg_to_rad(CONE_TEX_HALF_DEG))
	var sx := length / w
	var sy := length * tan(deg_to_rad(angle_deg * 0.5)) / tex_half
	var basis_x := Vector2(flat.x, flat.y * 0.5) * sx
	var perp := Vector2(-flat.y, flat.x)
	var basis_y := Vector2(perp.x, perp.y * 0.5) * sy
	transform = Transform2D(basis_x, basis_y, world_pos)
	_start(time)


func cancel() -> void:
	visible = false
	set_process(false)


## Fração do aviso já decorrida (0..1).
func progress() -> float:
	return clampf(_t / maxf(duration, 0.001), 0.0, 1.0)


func _start(time: float) -> void:
	duration = time
	_t = 0.0
	_mat.set_shader_parameter(&"progress", 0.0)
	visible = true
	set_process(true)


func _process(delta: float) -> void:
	_t += delta
	_mat.set_shader_parameter(&"progress", progress())
	_mat.set_shader_parameter(&"pulse", 0.5 + 0.5 * sin(_t * 18.0))
	if _t >= duration:
		cancel()
