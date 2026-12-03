class_name PropLibrary
extends RefCounted
## Cria objetos de cenário a partir do atlas gerado pelo pipeline (forest_props.png/.json).
## Skills: isometric-object-sprites (âncora no centro-base), depth-sorting-occlusion
## (origem do nó = pés do objeto -> Y-sort correto no nó World).

const ATLAS_JSON := "res://assets/art/props/forest/forest_props.json"
const ATLAS_PNG := "res://assets/art/props/forest/forest_props.png"

## Luzes por família de objeto: [cor, energia, escala da textura]
const LIGHTS := {
	"crystals_a": [Color("#46E6FF"), 0.9, 1.6],
	"crystals_b": [Color("#46E6FF"), 0.9, 1.6],
	"crystals_corrupt": [Color("#E15BFF"), 1.0, 1.6],
	"mushrooms_a": [Color("#7CFFB2"), 0.6, 1.2],
	"mushrooms_b": [Color("#7CFFB2"), 0.6, 1.2],
	"ruin_pillar_a": [Color("#46E6FF"), 0.45, 1.3],
	"ruin_pillar_b": [Color("#46E6FF"), 0.45, 1.3],
	"tree_corrupted_a": [Color("#E15BFF"), 0.35, 1.8],
	"tree_corrupted_b": [Color("#E15BFF"), 0.35, 1.8],
}

var _frames: Dictionary = {}
var _atlas: Texture2D
var _light_tex: Texture2D


func _init() -> void:
	var f := FileAccess.open(ATLAS_JSON, FileAccess.READ)
	assert(f != null, "atlas de objetos ausente: rode tools/build_assets.py")
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	_frames = data["frames"]
	_atlas = load(ATLAS_PNG)
	_light_tex = make_light_texture()


func names() -> PackedStringArray:
	return PackedStringArray(_frames.keys())


func has(prop_name: String) -> bool:
	return _frames.has(prop_name)


## Raio do footprint em px de tela (eixo horizontal).
func footprint_px(prop_name: String) -> float:
	return float(_frames[prop_name]["footprint"]) * Iso.PX_PER_UNIT


func make(prop_name: String, lights_enabled: bool = true) -> Node2D:
	var fr: Dictionary = _frames[prop_name]
	var root := Node2D.new()
	root.name = prop_name
	var tex := AtlasTexture.new()
	tex.atlas = _atlas
	tex.region = Rect2(fr["x"], fr["y"], fr["w"], fr["h"])
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.centered = false
	spr.offset = -Vector2(fr["anchorX"], fr["anchorY"])
	root.add_child(spr)
	# colisão: elipse no footprint (troncos/rochas bloqueiam, arbustos e fungos não)
	if not (prop_name.begins_with("bush") or prop_name.begins_with("mushrooms")):
		var body := StaticBody2D.new()
		body.collision_layer = 1
		var poly := CollisionPolygon2D.new()
		var r := footprint_px(prop_name) * (0.55 if prop_name.begins_with("tree") else 0.8)
		poly.polygon = Iso.ground_ellipse(r)
		body.add_child(poly)
		root.add_child(body)
	if lights_enabled and LIGHTS.has(prop_name):
		var spec: Array = LIGHTS[prop_name]
		var light := PointLight2D.new()
		light.texture = _light_tex
		light.color = spec[0]
		light.energy = spec[1]
		light.texture_scale = spec[2]
		light.position = Vector2(0, -float(fr["anchorY"]) * 0.35)
		root.add_child(light)
	return root


static func make_light_texture(size: int = 256) -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.45))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = size
	t.height = size
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t
