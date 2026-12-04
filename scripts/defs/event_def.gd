class_name EventDef
extends Resource
## Evento da run (Issue #30): estrutura no mapa que oferece uma escolha ao Genynho.
##   SHRINE    Santuário de cristal — troca `cost` (fração da vida máxima) por uma escolha extra
##             de carta com sorte `luck`
##   RIFT      Fenda instável — desafio: derrotar `goal` inimigos da fenda em `duration` s sem se
##             afastar; recompensa um baú `reward_rarity` (épico se terminar em ≤ metade do tempo)
##   TERMINAL  Terminal antigo — escolha de uma entre três bênçãos até o fim da run
##   SEALED    Baú selado — não é posto no mapa: cai de todo elite (#27)

enum Kind { SHRINE, RIFT, TERMINAL, SEALED }

@export var id: StringName
@export var kind: Kind = Kind.SHRINE
@export var display_name: String = ""
@export_multiline var description: String = ""
## Texto da ação no aviso de interação ("Tocar o cristal").
@export var verb: String = ""
@export var color: Color = Color("#46E6FF")
## Sprites do atlas de eventos (ativo e gasto).
@export var prop_active: String = ""
@export var prop_used: String = ""
@export var solid: bool = true
## Distância (px de chão) a partir da borda do footprint em que o Genynho pode interagir.
@export var interact_reach: float = 90.0

@export_group("Posicionamento")
## Posto pelo planejador no mapa (o selado vem dos elites).
@export var placed: bool = true
@export var weight: float = 1.0
@export var min_count: int = 1
@export var max_count: int = 2

@export_group("Parâmetros")
@export var cost: float = 0.0
@export var luck: float = 0.0
@export var duration: float = 0.0
@export var goal: int = 0
@export var reward_rarity: int = 1


func validate() -> PackedStringArray:
	var e := PackedStringArray()
	if id == &"":
		e.append("id vazio")
	if display_name == "":
		e.append("%s: sem nome" % id)
	if placed:
		if prop_active == "" or prop_used == "":
			e.append("%s: sem sprites" % id)
		if weight <= 0.0:
			e.append("%s: peso deve ser > 0" % id)
		if min_count < 0 or max_count < min_count:
			e.append("%s: contagem inválida (%d..%d)" % [id, min_count, max_count])
	match kind:
		Kind.SHRINE:
			if cost <= 0.0 or cost >= 1.0:
				e.append("%s: custo fora de (0, 1)" % id)
		Kind.RIFT:
			if duration <= 0.0 or goal <= 0:
				e.append("%s: desafio sem duração/meta" % id)
	return e
