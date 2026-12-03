class_name EnemyDef
extends Resource
## Definição de inimigo (dados em `data/enemies/*.tres`).

@export var id: StringName = &""
@export var name_key: String = ""
@export var max_health: float = 20.0
@export var move_speed: float = 120.0
@export var contact_damage: float = 8.0
@export var xp_value: int = 1
@export var radius: float = 26.0             ## raio do corpo (eixo horizontal, px)
@export var sprite_frames: SpriteFrames
@export var sprite_offset: Vector2 = Vector2(0, -44)
@export var light_color: Color = Color(0, 0, 0, 0)  ## alfa 0 = sem luz


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("id vazio")
	if max_health <= 0.0:
		errs.append("%s: max_health deve ser > 0" % id)
	if xp_value < 0:
		errs.append("%s: xp_value negativo" % id)
	if sprite_frames == null:
		errs.append("%s: sem sprite_frames" % id)
	return errs
