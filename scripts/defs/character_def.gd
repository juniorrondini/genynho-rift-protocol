class_name CharacterDef
extends Resource
## Definição de personagem jogável (dados em `data/characters/*.tres`).

@export var id: StringName = &""
@export var name_key: String = ""            ## chave de tradução do nome
@export var max_health: float = 100.0
@export var move_speed: float = 260.0
@export var dash_distance: float = 180.0
@export var dash_cooldown: float = 1.2
@export var pickup_radius: float = 90.0
@export var starting_weapon: WeaponDef
@export var ability: AbilityDef              ## habilidade ativa (Issue #25)
@export var sprite_frames: SpriteFrames
@export var sprite_offset: Vector2 = Vector2(0, -72)
@export var portrait: Texture2D

@export_group("Seleção (#37)")
## Corpo inteiro para o menu e a seleção.
@export var hero: Texture2D
@export var role: String = ""
@export_multiline var description: String = ""
@export var accent: Color = Color("#46E6FF")
## Desbloqueio por estatística do perfil (`stats.<unlock_stat> >= unlock_value`); vazio = livre.
@export var unlock_stat: String = ""
@export var unlock_value: int = 0
@export var unlock_hint: String = ""


## Condição de desbloqueio cumprida no perfil (ou já marcado como desbloqueado).
func is_unlocked(profile: Dictionary) -> bool:
	var unlocked: Array = profile.get("characters", {}).get("unlocked", [])
	if unlocked.has(String(id)):
		return true
	return unlock_stat == "" or progress(profile) >= unlock_value


func progress(profile: Dictionary) -> int:
	return int(profile.get("stats", {}).get(unlock_stat, 0)) if unlock_stat != "" else 0


## Jogável: desbloqueado e com arte/animações prontas (personagens futuros chegam sem elas).
func is_playable(profile: Dictionary) -> bool:
	return is_unlocked(profile) and sprite_frames != null


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("id vazio")
	if max_health <= 0.0:
		errs.append("%s: max_health deve ser > 0" % id)
	if move_speed <= 0.0:
		errs.append("%s: move_speed deve ser > 0" % id)
	if sprite_frames == null and unlock_stat == "":
		errs.append("%s: sem sprite_frames" % id)   # só personagens futuros (bloqueados) vêm sem
	if unlock_stat != "" and unlock_value <= 0:
		errs.append("%s: desbloqueio sem meta" % id)
	return errs
