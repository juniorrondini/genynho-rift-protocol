class_name CharacterRoster
extends RefCounted
## Personagens da seleção (Issue #37), na ordem de exibição. O Genynho é jogável; os demais são
## personagens futuros, bloqueados por estatísticas do perfil e ainda sem animações.

const ORDER: PackedStringArray = ["genynho", "sentinel", "analyst"]
const DIR := "res://data/characters/"


static func all() -> Array[CharacterDef]:
	var out: Array[CharacterDef] = []
	for id in ORDER:
		out.append(load(DIR + id + ".tres") as CharacterDef)
	return out


static func find(id: String) -> CharacterDef:
	return load(DIR + id + ".tres") as CharacterDef if ResourceLoader.exists(DIR + id + ".tres") else null


static func display_name(def: CharacterDef) -> String:
	var t := TranslationServer.translate(def.name_key)
	return t if t != def.name_key else String(def.id).capitalize()


## Personagem escolhido no perfil (cai no Genynho se o salvo não for jogável).
static func selected(profile: Dictionary) -> CharacterDef:
	var id := String(profile.get("characters", {}).get("selected", "genynho"))
	var def := find(id)
	return def if def != null and def.is_playable(profile) else find("genynho")


## Escolhe `def` (se jogável): grava no perfil e vale para a próxima run.
static func choose(def: CharacterDef, profile: Dictionary) -> bool:
	if def == null or not def.is_playable(profile):
		return false
	var chars: Dictionary = profile.get("characters", {})
	chars["selected"] = String(def.id)
	profile["characters"] = chars
	GameState.character = def
	return true
