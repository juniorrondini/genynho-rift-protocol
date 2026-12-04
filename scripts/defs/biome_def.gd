class_name BiomeDef
extends Resource
## Bioma (Issue #43): luz ambiente (o papel do CanvasModulate no LightField), limiar e tom do
## brilho, e as faixas de música/ambiente (#42). Um `.tres` por bioma em `data/biomes/`.
## #49: o bioma também escolhe o mundo da run — TileSet do chão, atlas de objetos (mesmas chaves
## do gerador), cores das luzes dos objetos, ondas de inimigos, parâmetros do mapa e chefe — e
## qual bioma ele libera ao ser vencido.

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

@export_group("Mundo")
@export_multiline var description: String = ""
## Cor de destaque do bioma na escolha do portal.
@export var accent: Color = Color("#46E6FF")
## Mesmo layout de fontes do tileset da floresta (0 base, 1 musgo, 2 corrupção, 3 pedra).
@export var tileset: TileSet
@export_file("*.json") var props_json: String = ""
@export_file("*.png") var props_png: String = ""
## Família de objeto -> [cor, energia, escala]; vazio = luzes da floresta (PropLibrary.LIGHTS).
@export var prop_lights: Dictionary = {}
@export var wave_table: WaveTable
@export var gen_params: MapGenParams
@export var boss: BossDef
## Bioma liberado quando este é vencido (chefe derrotado), ex.: floresta -> ruínas.
@export var unlocks: StringName = &""

@export_group("Mecânica")
## Chão de anomalia (terreno CORRUPT): dano a cada 0,5 s e multiplicador de XP enquanto o jogador
## está nele (`AnomalyField`). 0 = chão comum (floresta).
@export var anomaly_damage: float = 0.0
@export var anomaly_xp_mult: float = 1.0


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
	if tileset == null or wave_table == null or boss == null:
		errors.append("%s: tileset, ondas e chefe são obrigatórios" % id)
	if props_json == "" or not FileAccess.file_exists(props_json):
		errors.append("%s: atlas de objetos ausente (%s)" % [id, props_json])
	return errors


## Biomas que o perfil pode escolher no portal (liberados e com dados), na ordem da campanha.
const ORDER: Array[StringName] = [&"forest", &"ruins"]


static func unlocked(profile: Dictionary) -> Array[BiomeDef]:
	var out: Array[BiomeDef] = []
	var ids: Array = (profile.get("biomes", {}) as Dictionary).get("unlocked", ["forest"])
	for id in ORDER:
		if ids.has(String(id)):
			var d := get_def(id)
			if d != null:
				out.append(d)
	return out


## Marca o bioma como vencido e libera o seguinte. Retorna o id liberado agora (ou &"").
static func register_clear(profile: Dictionary, biome_id: StringName) -> StringName:
	var b: Dictionary = profile.get("biomes", {"unlocked": ["forest"], "cleared": []})
	var cleared: Array = b.get("cleared", [])
	var unl: Array = b.get("unlocked", ["forest"])
	if not cleared.has(String(biome_id)):
		cleared.append(String(biome_id))
	var def := get_def(biome_id)
	var fresh := &""
	if def != null and def.unlocks != &"" and not unl.has(String(def.unlocks)):
		unl.append(String(def.unlocks))
		fresh = def.unlocks
	b["cleared"] = cleared
	b["unlocked"] = unl
	profile["biomes"] = b
	return fresh
