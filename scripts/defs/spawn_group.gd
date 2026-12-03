class_name SpawnGroup
extends Resource
## Composição de um grupo de inimigos (Issue #20): pressão vem da mistura, não só de vida extra.
## `members[i]` surge `counts[i]` vezes, juntos, a partir de `min_time` (s de run).

@export var id: StringName = &""
@export var members: Array[EnemyDef] = []
@export var counts: Array[int] = []
## Janela de tempo (s) em que o grupo pode ser escolhido; `max_time` < 0 = sem fim.
@export var min_time: float = 0.0
@export var max_time: float = -1.0
## Peso relativo no sorteio entre os grupos elegíveis.
@export var weight: float = 1.0
## Raio (px no chão) em que os membros se espalham ao redor do ponto de surgimento.
@export var spread: float = 90.0


func size() -> int:
	var n := 0
	for c in counts:
		n += c
	return n


## Custo no orçamento de ameaça: soma de `threat` de cada membro.
func cost() -> float:
	var s := 0.0
	for i in mini(members.size(), counts.size()):
		s += members[i].threat * counts[i]
	return s


func is_eligible(t: float) -> bool:
	return t >= min_time and (max_time < 0.0 or t < max_time)


## Lista plana de definições, uma por inimigo a surgir.
func expand() -> Array[EnemyDef]:
	var out: Array[EnemyDef] = []
	for i in mini(members.size(), counts.size()):
		for k in counts[i]:
			out.append(members[i])
	return out


func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	if id == &"":
		errs.append("grupo sem id")
	if members.is_empty() or members.size() != counts.size():
		errs.append("%s: members e counts devem ter o mesmo tamanho (> 0)" % id)
	for m in members:
		if m == null:
			errs.append("%s: membro nulo" % id)
	for c in counts:
		if c <= 0:
			errs.append("%s: contagem deve ser > 0" % id)
	if weight <= 0.0:
		errs.append("%s: weight deve ser > 0" % id)
	if max_time >= 0.0 and max_time <= min_time:
		errs.append("%s: max_time deve ser > min_time" % id)
	return errs
