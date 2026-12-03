class_name TalentTree
extends RefCounted
## Árvore de talentos permanente (Issue #34). Dados em `data/talents/*.tres` (TalentDef);
## estado no perfil (`profile["talents"]`: id -> nível). Compra e redistribuição passam pela
## carteira (`Wallet`, #32): compra é `spend` com ref única por nível; redistribuir devolve tudo
## o que foi pago (`refund`) e zera os talentos.
## No início da run, `apply_profile` põe os efeitos no StatBlock do jogador (origem "talent:<id>").

const DIR: String = "res://data/talents"

static var _defs: Dictionary = {}


## Todas as definições (id -> TalentDef), carregadas uma vez.
static func defs() -> Dictionary:
	if _defs.is_empty():
		for f in ResourceLoader.list_directory(DIR):
			if f.ends_with(".tres"):
				var d := load(DIR.path_join(f)) as TalentDef
				if d != null:
					_defs[d.id] = d
	return _defs


static func get_def(id: StringName) -> TalentDef:
	return defs().get(id)


static func rank_of(profile: Dictionary, id: StringName) -> int:
	var ranks: Dictionary = profile.get("talents", {})
	return int(ranks.get(String(id), 0))


## Motivo de não poder comprar o próximo nível ("" = pode).
static func block_reason(profile: Dictionary, id: StringName) -> String:
	var d := get_def(id)
	if d == null:
		return "desconhecido"
	var rank := rank_of(profile, id)
	if rank >= d.max_rank:
		return "nível máximo"
	for req in d.requires:
		if rank_of(profile, req) < 1:
			return "requer %s" % req
	if not Wallet.can_afford(profile, d.cost_of(rank + 1)):
		return "fragmentos insuficientes"
	return ""


## Compra o próximo nível. Retorna true se comprou.
static func buy(profile: Dictionary, id: StringName) -> bool:
	if block_reason(profile, id) != "":
		return false
	var d := get_def(id)
	var rank := rank_of(profile, id) + 1
	var stats: Dictionary = profile.get("stats", {})
	var ref := "talent:%s:%d:r%d" % [id, rank, int(stats.get("respecs", 0))]
	if not Wallet.spend(profile, d.cost_of(rank), "talento %s nv %d" % [id, rank], ref):
		return false
	var ranks: Dictionary = profile.get("talents", {})
	ranks[String(id)] = rank
	profile["talents"] = ranks
	return true


## Total pago pelos talentos atuais.
static func spent(profile: Dictionary) -> int:
	var s := 0
	var ranks: Dictionary = profile.get("talents", {})
	for k: String in ranks:
		var d := get_def(StringName(k))
		if d != null:
			s += d.total_cost(int(ranks[k]))
	return s


## Redistribuição: devolve tudo o que foi pago e zera a árvore. Retorna o valor devolvido.
static func respec(profile: Dictionary) -> int:
	var amount := spent(profile)
	var stats: Dictionary = profile.get("stats", {})
	var n := int(stats.get("respecs", 0))
	if amount > 0 and not Wallet.refund(profile, amount, "redistribuição de talentos", "respec:%d" % n):
		return 0
	stats["respecs"] = n + 1
	profile["stats"] = stats
	profile["talents"] = {}
	return amount


## Aplica os talentos do perfil num StatBlock (tira os anteriores primeiro).
static func apply_profile(block: StatBlock, profile: Dictionary) -> void:
	block.remove_prefix("talent:")
	var ranks: Dictionary = profile.get("talents", {})
	for k: String in ranks:
		var d := get_def(StringName(k))
		var rank := mini(int(ranks[k]), d.max_rank) if d != null else 0
		if rank <= 0:
			continue
		for m in d.modifiers_at(rank):
			block.add(m)


## Soma de uma mecânica (ex.: "rerolls") nos talentos do perfil.
static func mechanic(profile: Dictionary, name: String) -> float:
	var total := 0.0
	var ranks: Dictionary = profile.get("talents", {})
	for k: String in ranks:
		var d := get_def(StringName(k))
		if d != null and d.mechanics.has(name):
			total += float(d.mechanics[name]) * mini(int(ranks[k]), d.max_rank)
	return total


## Problemas de estrutura da árvore (vazio = ok): pré-requisito inexistente, ciclo, ramo vazio.
static func validate_tree() -> PackedStringArray:
	var errs := PackedStringArray()
	var all := defs()
	var per_branch := {}
	for id: StringName in all:
		var d: TalentDef = all[id]
		per_branch[d.branch] = int(per_branch.get(d.branch, 0)) + 1
		for r in d.requires:
			if not all.has(r):
				errs.append("%s requer %s, que não existe" % [id, r])
		# ciclo: subir pelos pré-requisitos não pode voltar a `id`
		var seen := {}
		var stack: Array = d.requires.duplicate()
		while not stack.is_empty():
			var cur: StringName = stack.pop_back()
			if cur == id:
				errs.append("%s: ciclo de pré-requisitos" % id)
				break
			if seen.has(cur) or not all.has(cur):
				continue
			seen[cur] = true
			stack.append_array((all[cur] as TalentDef).requires)
	for b in TalentDef.Branch.values():
		if int(per_branch.get(b, 0)) == 0:
			errs.append("ramo %s vazio" % TalentDef.BRANCH_NAMES[b])
	return errs
