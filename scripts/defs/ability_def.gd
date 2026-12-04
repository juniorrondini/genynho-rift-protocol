class_name AbilityDef
extends Resource
## Habilidade ativa de um personagem (Issue #25; dados em `data/abilities/*.tres`).
## Sobrecarga do Genynho: onda de choque em volta (dano + empurrão, medida no chão) e, em seguida,
## `buff_duration` s de recarga das armas reduzida em `buff_cooldown_reduction`.
## A recarga da habilidade segue a Recarga do jogador (`cooldown_reduction`).

@export var id: StringName = &""
@export var name_key: String = ""
@export var description_key: String = ""
@export var icon: Texture2D
@export var cooldown: float = 12.0          ## segundos
@export var radius: float = 260.0           ## raio da onda no chão (px, y × 2)
@export var damage: float = 40.0
@export var damage_type: Damage.Type = Damage.Type.ENERGY
@export var knockback: float = 420.0
@export var buff_duration: float = 4.0
@export var buff_cooldown_reduction: float = 0.25   ## somada à Recarga durante o buff (teto do StatBlock)


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("habilidade sem id")
	if cooldown <= 0.0:
		errs.append("%s: cooldown deve ser > 0" % id)
	if radius <= 0.0 or damage <= 0.0:
		errs.append("%s: raio e dano devem ser > 0" % id)
	if buff_duration < 0.0 or buff_cooldown_reduction < 0.0:
		errs.append("%s: buff negativo" % id)
	if icon == null:
		errs.append("%s: sem ícone" % id)
	return errs
