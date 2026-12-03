class_name GlowLight
extends Sprite2D
## Luz 2D barata (substitui PointLight2D). Desenhada só no buffer do LightField: a camada de
## visibilidade LIGHT_LAYER fica fora da viewport principal. Uma GlowLight custa um sprite
## pequeno em meia resolução; uma PointLight2D no renderizador de compatibilidade redesenha tudo
## o que ilumina (medido: arena 50 FPS com PointLight2D x 246 FPS sem, Intel UHD 630, 1080p).

## Camada de visibilidade reservada à luz (bit 20).
const LIGHT_LAYER: int = 1 << 19

static var _texture: Texture2D
static var _material: CanvasItemMaterial

## Intensidade (equivale a PointLight2D.energy).
@export var energy: float = 1.0:
	set(v):
		energy = v
		_apply()
## Cor da luz.
@export var color: Color = Color.WHITE:
	set(v):
		color = v
		_apply()
## Raio relativo (equivale a PointLight2D.texture_scale; textura base de 256 px).
@export var radius_scale: float = 1.0:
	set(v):
		radius_scale = v
		scale = Vector2.ONE * v


static func make(light_color: Color, light_energy: float, light_scale: float) -> GlowLight:
	var g := GlowLight.new()
	g.color = light_color
	g.energy = light_energy
	g.radius_scale = light_scale
	return g


func _init() -> void:
	if _texture == null:
		_texture = PropLibrary.make_light_texture()
		_material = CanvasItemMaterial.new()
		_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	texture = _texture
	material = _material
	visibility_layer = LIGHT_LAYER
	z_as_relative = false
	z_index = 0


## Uma viewport só desenha um item se ele **e todos os ancestrais** estão numa camada da máscara.
## Os ancestrais ganham o bit de luz (e mantêm os seus): a tela continua a desenhá-los, e o buffer
## de luz os percorre sem desenhá-los, desde que não desenhem nada próprio (Node2D, corpos).
func _enter_tree() -> void:
	var n := get_parent()
	while n != null:
		var ci := n as CanvasItem
		if ci != null and (ci.visibility_layer & LIGHT_LAYER) == 0:
			if ci is Sprite2D or ci is AnimatedSprite2D or ci is Control:
				push_warning("GlowLight sob %s, que desenha: ele apareceria no buffer de luz" % ci.get_path())
			ci.visibility_layer |= LIGHT_LAYER
		n = n.get_parent()


func _apply() -> void:
	modulate = Color(color.r * energy, color.g * energy, color.b * energy, 1.0)
