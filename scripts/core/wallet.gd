class_name Wallet
extends RefCounted
## Carteira de Fragmentos de Núcleo (Issue #32): moeda permanente com ledger auditável.
## Opera sobre o dicionário do perfil (`SaveService.profile`), sem estado próprio:
##   - `profile["fragments"]` é o saldo;
##   - `profile["ledger"]` guarda cada lançamento {kind, amount, reason, ref, balance, t}.
## Regras: saldo nunca negativo; ganho e gasto com `ref` são idempotentes (o mesmo `ref` não lança
## duas vezes: run creditada uma vez, compra paga uma vez); `audit` confere que a soma dos
## lançamentos é o saldo e que cada `balance` encadeia com o anterior.
## O ledger é compactado acima de LEDGER_MAX: os mais antigos viram um lançamento "carry" com a
## soma deles, e a auditoria continua fechando.

const LEDGER_MAX: int = 400
const KINDS: PackedStringArray = ["opening", "earn", "spend", "refund", "carry"]


static func entry(kind: String, amount: int, reason: String, ref: String, balance: int) -> Dictionary:
	return {"kind": kind, "amount": amount, "reason": reason, "ref": ref, "balance": balance,
			"t": int(Time.get_unix_time_from_system())}


static func balance(profile: Dictionary) -> int:
	return int(profile.get("fragments", 0))


static func can_afford(profile: Dictionary, cost: int) -> bool:
	return cost >= 0 and balance(profile) >= cost


## Já existe lançamento deste tipo com esta referência?
static func has_ref(profile: Dictionary, kind: String, ref: String) -> bool:
	if ref == "":
		return false
	for e: Dictionary in profile.get("ledger", []):
		if e.get("kind") == kind and e.get("ref") == ref:
			return true
	return false


## Ganho (fim de run, recompensa). Retorna false se `ref` já foi creditado ou o valor é inválido.
static func earn(profile: Dictionary, amount: int, reason: String, ref: String = "") -> bool:
	if amount < 0 or has_ref(profile, "earn", ref):
		return false
	_post(profile, "earn", amount, reason, ref)
	return true


## Gasto (talento, desbloqueio). Falha sem mexer em nada se o saldo não cobre ou `ref` já foi pago.
static func spend(profile: Dictionary, amount: int, reason: String, ref: String = "") -> bool:
	if amount < 0 or not can_afford(profile, amount) or has_ref(profile, "spend", ref):
		return false
	_post(profile, "spend", -amount, reason, ref)
	return true


## Devolução (redistribuição de talentos). Idempotente por `ref`.
static func refund(profile: Dictionary, amount: int, reason: String, ref: String = "") -> bool:
	if amount < 0 or has_ref(profile, "refund", ref):
		return false
	_post(profile, "refund", amount, reason, ref)
	return true


static func _post(profile: Dictionary, kind: String, delta: int, reason: String, ref: String) -> void:
	var b := balance(profile) + delta
	profile["fragments"] = b
	var ledger: Array = profile.get("ledger", [])
	ledger.append(entry(kind, delta, reason, ref, b))
	profile["ledger"] = ledger
	_compact(profile)


static func _compact(profile: Dictionary) -> void:
	var ledger: Array = profile["ledger"]
	if ledger.size() <= LEDGER_MAX:
		return
	var cut := ledger.size() - LEDGER_MAX / 2
	var sum := 0
	for i in cut:
		sum += int(ledger[i]["amount"])
	var rest := ledger.slice(cut)
	var carry := entry("carry", sum, "%d lançamentos compactados" % cut, "", sum)
	rest.push_front(carry)
	profile["ledger"] = rest


## Auditoria: lista de problemas (vazia = consistente).
static func audit(profile: Dictionary) -> PackedStringArray:
	var problems := PackedStringArray()
	var running := 0
	var i := 0
	for e: Dictionary in profile.get("ledger", []):
		if not KINDS.has(String(e.get("kind", ""))):
			problems.append("lançamento %d: tipo %s" % [i, e.get("kind")])
		running += int(e.get("amount", 0))
		if int(e.get("balance", -1)) != running:
			problems.append("lançamento %d: saldo %d, esperado %d" % [i, int(e.get("balance", -1)), running])
		if running < 0:
			problems.append("lançamento %d: saldo negativo" % i)
		i += 1
	if running != balance(profile):
		problems.append("soma do ledger %d ≠ saldo %d" % [running, balance(profile)])
	return problems
