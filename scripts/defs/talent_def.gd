class_name TalentDef
extends Resource
## Nó da árvore de talentos permanente (Issue #34; dados em `data/talents/*.tres`).
## Efeitos em atributos: `effects` "atributo/tipo" -> valor por nível, tipo flat|inc|more
## (ex.: {"damage/inc": 0.05}). Efeitos em mecânicas: `mechanics` nome -> valor por nível
## (MECHANICS). Custo do nível n (1..max_rank): round(cost × (1 + cost_growth × (n − 1))).

enum Branch { OFFENSE, DEFENSE, MOBILITY, ENERGY, TECHNOLOGY, EXPLORATION, PURIFICATION }

const BRANCH_NAMES: PackedStringArray = ["Ofensiva", "Defensiva", "Mobilidade", "Energia", "Tecnologia",
		"Exploração", "Purificação"]
const BRANCH_COLORS: Array[Color] = [Color("#FF5A6E"), Color("#5BA8FF"), Color("#46E6A0"), Color("#FFD24A"),
		Color("#46E6FF"), Color("#FFB066"), Color("#C77DFF")]
## Mecânicas que talentos podem mudar (somadas por nível):
##   rerolls      rerolagens extras no level up
##   revive       revive uma vez por run com 50% da vida
##   start_level  níveis extras da arma inicial
const MECHANICS: PackedStringArray = ["rerolls", "revive", "start_level"]

@export var id: StringName = &""
@export var name_key: String = ""
@export var description_key: String = ""
@export var branch: Branch = Branch.OFFENSE
@export var tier: int = 1                    ## anel na árvore radial (1 = perto do Núcleo)
@export var cost: int = 1                    ## fragmentos do 1º nível
@export var cost_growth: float = 0.5         ## aumento do custo por nível seguinte
@export var max_rank: int = 1
@export var requires: Array[StringName] = [] ## talentos que precisam ter ao menos 1 nível
@export var position: Vector2 = Vector2.ZERO ## posição na árvore (layout radial)
@export var effects: Dictionary = {}         ## "atributo/tipo" -> valor por nível
@export var mechanics: Dictionary = {}       ## mecânica -> valor por nível
@export var icon: Texture2D


## Custo do nível `rank` (1-based).
func cost_of(rank: int) -> int:
	return roundi(cost * (1.0 + cost_growth * (rank - 1)))


## Soma dos custos dos níveis 1..rank (o que foi pago até ali).
func total_cost(rank: int) -> int:
	var s := 0
	for r in range(1, rank + 1):
		s += cost_of(r)
	return s


## Pode comprar o próximo nível dado o mapa id -> nível atual e o saldo de fragmentos?
func can_unlock(ranks: Dictionary, currency: int) -> bool:
	var rank := int(ranks.get(id, ranks.get(String(id), 0)))
	if rank >= max_rank or currency < cost_of(rank + 1):
		return false
	for req in requires:
		if int(ranks.get(req, ranks.get(String(req), 0))) < 1:
			return false
	return true


## Modificadores do StatBlock para `rank` níveis.
func modifiers_at(rank: int) -> Array[StatModifier]:
	var out: Array[StatModifier] = []
	for key: String in effects:
		var stat := key.get_slice("/", 0)
		var kind := StatModifier.kind_from_name(key.get_slice("/", 1))
		out.append(StatModifier.new(stat, kind, float(effects[key]) * rank, "talent:%s" % id))
	return out


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("id vazio")
	if cost < 0:
		errs.append("%s: custo negativo" % id)
	if max_rank < 1:
		errs.append("%s: max_rank deve ser >= 1" % id)
	if requires.has(id):
		errs.append("%s: requer a si mesmo" % id)
	for key: String in effects:
		if not StatBlock.has_stat(key.get_slice("/", 0)):
			errs.append("%s: atributo desconhecido %s" % [id, key])
		if not StatModifier.KIND_NAMES.has(key.get_slice("/", 1)):
			errs.append("%s: tipo desconhecido %s" % [id, key])
	for m: String in mechanics:
		if not MECHANICS.has(m):
			errs.append("%s: mecânica desconhecida %s" % [id, m])
	if effects.is_empty() and mechanics.is_empty():
		errs.append("%s: sem efeito" % id)
	return errs
