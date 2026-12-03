class_name TalentDef
extends Resource
## Nó da árvore de talentos permanente (dados em `data/talents/*.tres`).

@export var id: StringName = &""
@export var name_key: String = ""
@export var description_key: String = ""
@export var cost: int = 1                    ## fragmentos por nível
@export var max_rank: int = 1
@export var requires: Array[StringName] = [] ## talentos que precisam ter ao menos 1 nível
@export var position: Vector2 = Vector2.ZERO ## posição na árvore (layout radial)
@export var modifiers: Dictionary = {}       ## estatística -> valor por nível
@export var icon: Texture2D


## Pode comprar o próximo nível dado o mapa id -> nível atual e o saldo de fragmentos?
func can_unlock(ranks: Dictionary, currency: int) -> bool:
	if int(ranks.get(id, 0)) >= max_rank or currency < cost:
		return false
	for req in requires:
		if int(ranks.get(req, 0)) < 1:
			return false
	return true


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
	return errs
