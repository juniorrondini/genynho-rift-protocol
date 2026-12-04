class_name AffixDef
extends Resource
## Afixo de inimigo elite (Issue #27; dados em `data/affixes/*.tres`). Os multiplicadores de
## atributo entram na cópia do EnemyDef (WaveTable.make_elite); os comportamentos (resistência,
## roubo de vida, regeneração, explosão ao morrer, salto pelo Rift) rodam no EliteAffixes do inimigo.

@export var id: StringName = &""
@export var display_name: String = ""        ## adjetivo no nome ("Blindado")
@export var description: String = ""
@export var color: Color = Color.WHITE       ## cor da aura, da luz e da placa
@export var icon: Texture2D

@export_group("Atributos")
@export var health_mult: float = 1.0
@export var speed_mult: float = 1.0
@export var cooldown_mult: float = 1.0       ## recarga do ataque (< 1 = ataca mais)
@export_range(0.0, 0.8) var resist: float = 0.0   ## resistência a todos os tipos de dano
@export var knockback_mult: float = 1.0

@export_group("Comportamento")
@export var lifesteal: float = 0.0           ## fração da vida máxima curada a cada acerto no jogador
@export var regen: float = 0.0               ## fração da vida máxima por segundo
@export var explode_radius: float = 0.0      ## px de chão (0 = não explode)
@export var explode_damage: float = 0.0
@export var explode_delay: float = 0.9
@export var blink_interval: float = 0.0      ## s entre saltos pelo Rift (0 = não salta)
@export var blink_distance: float = 0.0      ## px de chão percorridos por salto


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("afixo sem id")
	if display_name == "":
		errs.append("%s: sem nome" % id)
	if icon == null:
		errs.append("%s: sem ícone" % id)
	if health_mult <= 0.0 or speed_mult <= 0.0 or cooldown_mult <= 0.0:
		errs.append("%s: multiplicador inválido" % id)
	if explode_radius > 0.0 and explode_damage <= 0.0:
		errs.append("%s: explosão sem dano" % id)
	if blink_interval > 0.0 and blink_distance <= 0.0:
		errs.append("%s: salto sem distância" % id)
	return errs
