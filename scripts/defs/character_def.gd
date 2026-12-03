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
@export var sprite_frames: SpriteFrames
@export var sprite_offset: Vector2 = Vector2(0, -72)
@export var portrait: Texture2D


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("id vazio")
	if max_health <= 0.0:
		errs.append("%s: max_health deve ser > 0" % id)
	if move_speed <= 0.0:
		errs.append("%s: move_speed deve ser > 0" % id)
	if sprite_frames == null:
		errs.append("%s: sem sprite_frames" % id)
	return errs
