extends TestCase
## Issue #32: carteira de Fragmentos com ledger auditável — ganho, gasto, sem duplicação
## (idempotência por referência, inclusive após reiniciar), saldo nunca negativo, auditoria.

const TEST_DIR := "user://test_economy"

var _keep: Array = []


func before_each() -> void:
	_keep = [SaveService.path, SaveService.profile]
	SaveService.path = TEST_DIR + "/profile.json"
	SaveService.profile = SaveService.new_profile()


func after_each() -> void:
	SaveService.path = _keep[0]
	SaveService.profile = _keep[1]
	var abs_dir := ProjectSettings.globalize_path(TEST_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		for f in DirAccess.get_files_at(abs_dir):
			DirAccess.remove_absolute(abs_dir.path_join(f))


func test_earn_and_spend() -> void:
	var p := SaveService.new_profile()
	t.check(Wallet.earn(p, 50, "run", "r1"), "ganho")
	t.check(Wallet.spend(p, 20, "talento core_a", "buy:core_a:1"), "gasto")
	t.eq(Wallet.balance(p), 30, "saldo")
	t.eq((p["ledger"] as Array).size(), 2, "dois lançamentos")
	t.eq(int(p["ledger"][1]["amount"]), -20, "gasto lançado negativo")
	t.eq(int(p["ledger"][1]["balance"]), 30, "saldo após o lançamento")
	t.eq(Wallet.audit(p).size(), 0, "auditoria fecha")


func test_no_duplication_by_reference() -> void:
	var p := SaveService.new_profile()
	t.check(Wallet.earn(p, 10, "run", "r1"), "1º crédito")
	t.check(not Wallet.earn(p, 10, "run", "r1"), "mesmo ref recusado")
	t.check(Wallet.spend(p, 4, "compra", "buy:x"), "1ª compra")
	t.check(not Wallet.spend(p, 4, "compra", "buy:x"), "mesma compra não cobra duas vezes")
	t.check(Wallet.refund(p, 4, "redistribuir", "respec:1"), "devolução")
	t.check(not Wallet.refund(p, 4, "redistribuir", "respec:1"), "devolução única")
	t.eq(Wallet.balance(p), 10, "saldo final")
	t.eq(Wallet.audit(p).size(), 0, "auditoria")


func test_insufficient_funds_and_invalid_amounts() -> void:
	var p := SaveService.new_profile()
	Wallet.earn(p, 5, "run", "r1")
	t.check(not Wallet.spend(p, 6, "caro", "buy:caro"), "sem saldo")
	t.check(not Wallet.spend(p, -3, "negativo"), "gasto negativo recusado")
	t.check(not Wallet.earn(p, -3, "negativo"), "ganho negativo recusado")
	t.eq(Wallet.balance(p), 5, "saldo intacto")
	t.eq((p["ledger"] as Array).size(), 1, "nada lançado nas recusas")
	t.check(Wallet.spend(p, 5, "tudo", "buy:tudo"), "pode gastar o saldo inteiro")
	t.eq(Wallet.balance(p), 0, "zero, nunca negativo")


func test_audit_detects_tampering() -> void:
	var p := SaveService.new_profile()
	Wallet.earn(p, 10, "run", "r1")
	Wallet.spend(p, 3, "compra", "b1")
	p["fragments"] = 999
	t.check(Wallet.audit(p).size() > 0, "saldo editado à mão é detectado")
	p["fragments"] = 7
	p["ledger"][0]["amount"] = 50
	t.check(Wallet.audit(p).size() > 0, "lançamento editado é detectado")


func test_compaction_keeps_audit() -> void:
	var p := SaveService.new_profile()
	for i in Wallet.LEDGER_MAX + 30:
		Wallet.earn(p, 2, "run", "r%d" % i)
	t.check((p["ledger"] as Array).size() <= Wallet.LEDGER_MAX, "ledger limitado")
	t.eq(String(p["ledger"][0]["kind"]), "carry", "antigos viram um lançamento carry")
	t.eq(Wallet.balance(p), 2 * (Wallet.LEDGER_MAX + 30), "saldo")
	t.eq(Wallet.audit(p).size(), 0, "auditoria fecha após compactar")


func test_run_credit_is_idempotent_across_restart() -> void:
	t.check(SaveService.credit_run("run-a", 40), "run creditada")
	t.check(not SaveService.credit_run("run-a", 40), "segunda vez recusada")
	t.eq(SaveService.save_profile(), OK, "grava")
	SaveService.profile = {}
	SaveService.load_profile()   # reinício do jogo
	t.check(not SaveService.credit_run("run-a", 40), "recusada após reiniciar")
	t.check(not Wallet.earn(SaveService.profile, 40, "run", "run-a"), "ledger também recusa o ref")
	t.eq(Wallet.balance(SaveService.profile), 40, "creditado uma vez")
	t.eq(Wallet.audit(SaveService.profile).size(), 0, "auditoria")
	t.eq(String(SaveService.profile["ledger"][0]["ref"]), "run-a", "lançamento aponta a run")
