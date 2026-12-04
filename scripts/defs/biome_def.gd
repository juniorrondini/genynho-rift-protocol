class_name BiomeDef
extends Resource
## Bioma (Issue #43): luz ambiente (o papel do CanvasModulate no LightField), limiar e tom do
## brilho, e as faixas de música/ambiente (#42). Um `.tres` por bioma em `data/biomes/`.

@export var id: StringName = &""
@export var display_name: String = ""

@export_group("Luz")
## Luz ambiente multiplicada sobre o mundo (equivale à cor do CanvasModulate).
@export var ambient: Color = Color("#8FA6C9")
## A partir de quanta luz somada as fontes começam a irradiar brilho (glow).
@export_range(0.0, 2.0, 0.01) var glow_threshold: float = 0.4
## Tom aplicado ao brilho (deixa o halo coerente com a paleta do bioma).
@export var glow_tint: Color = Color.WHITE

@export_group("Som")
@export var music: StringName = &""
@export var ambience: StringName = &""


static func get_def(biome_id: StringName) -> BiomeDef:
	var path := "res://data/biomes/%s.tres" % biome_id
	return load(path) as BiomeDef if ResourceLoader.exists(path) else null


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if id == &"":
		errors.append("bioma sem id")
	if ambient.v < 0.2:
		errors.append("%s: ambiente escuro demais (%.2f)" % [id, ambient.v])
	if music == &"":
		errors.append("%s: sem música" % id)
	return errors
