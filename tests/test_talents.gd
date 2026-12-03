extends TestCase
## Issue #34: árvore de talentos — 7 ramos, ~24 talentos, pré-requisitos, custos crescentes,
## compra pela carteira (sem cobrar duas vezes), redistribuição, aplicação no início da run.


func _rich_profile(f: int = 5000) -> Dictionary:
	var p := SaveService.new_profile()
	Wallet.earn(p, f, "teste", "seed")
	return p


func test_tree_data_is_valid() -> void:
	var all := TalentTree.defs()
	t.check(all.size() >= 22 and all.size() <= 30, "~24 talentos (%d)" % all.size())
	t.eq(TalentTree.validate_tree().size(), 0, "estrutura: %s" % ", ".join(TalentTree.validate_tree()))
	var branches := {}
	for id: StringName in all:
		var d: TalentDef = all[id]
		t.eq(d.validate().size(), 0, "%s: %s" % [id, ", ".join(d.validate())])
		branches[d.branch] = true
		t.check(tr(d.name_key) != d.name_key, "%s tem nome traduzido" % id)
	t.eq(branches.size(), 7, "7 ramos com talentos")


func test_prerequisites_block_and_unlock() -> void:
	var p := _rich_profile()
	t.eq(TalentTree.block_reason(p, &"off_precision"), "requer off_power", "pré-requisito bloqueia")
	t.check(not TalentTree.buy(p, &"off_precision"), "compra recusada")
	t.check(TalentTree.buy(p, &"off_power"), "raiz comprável")
	t.check(TalentTree.buy(p, &"off_precision"), "liberado com o pré-requisito")
	t.eq(TalentTree.rank_of(p, &"off_precision"), 1, "nível 1")


func test_costs_grow_and_max_rank() -> void:
	var d := TalentTree.get_def(&"off_power")
	t.eq(d.cost_of(1), 10, "custo do 1º nível")
	t.eq(d.cost_of(2), 15, "custo cresce 50% por nível")
	t.eq(d.total_cost(3), 10 + 15 + 20, "custo acumulado")
	var p := _rich_profile()
	for i in d.max_rank:
		t.check(TalentTree.buy(p, &"off_power"), "nível %d" % (i + 1))
	t.eq(TalentTree.block_reason(p, &"off_power"), "nível máximo", "para no máximo")
	t.check(not TalentTree.buy(p, &"off_power"), "não passa do máximo")
	t.eq(Wallet.balance(p), 5000 - d.total_cost(d.max_rank), "cobrou exatamente a soma")
	t.eq(Wallet.audit(p).size(), 0, "ledger fecha")


func test_insufficient_fragments() -> void:
	var p := _rich_profile(9)
	t.eq(TalentTree.block_reason(p, &"off_power"), "fragmentos insuficientes", "saldo baixo")
	t.check(not TalentTree.buy(p, &"off_power"), "recusa")
	t.eq(Wallet.balance(p), 9, "saldo intacto")
	t.eq(TalentTree.rank_of(p, &"off_power"), 0, "sem nível")


func test_respec_refunds_everything_and_can_rebuy() -> void:
	var p := _rich_profile(200)
	TalentTree.buy(p, &"off_power")
	TalentTree.buy(p, &"off_power")
	TalentTree.buy(p, &"def_plating")
	var spent := TalentTree.spent(p)
	t.eq(spent, 10 + 15 + 10, "gasto")
	t.eq(TalentTree.respec(p), spent, "devolve tudo")
	t.eq(Wallet.balance(p), 200, "saldo restaurado")
	t.eq((p["talents"] as Dictionary).size(), 0, "árvore zerada")
	t.check(TalentTree.buy(p, &"off_power"), "pode comprar de novo após redistribuir")
	t.eq(Wallet.balance(p), 190, "nova compra cobrada")
	t.eq(Wallet.audit(p).size(), 0, "ledger fecha após redistribuir e recomprar")


func test_apply_to_stat_block() -> void:
	var p := _rich_profile()
	for i in 3:
		TalentTree.buy(p, &"off_power")
	TalentTree.buy(p, &"def_plating")
	TalentTree.buy(p, &"def_shield")
	var b := StatBlock.new()
	TalentTree.apply_profile(b, p)
	t.near(b.value("damage"), 1.15, 0.0001, "3 níveis de Potência = +15% de dano")
	t.near(b.value("max_health"), 110.0, 0.0001, "Blindagem")
	t.near(b.value("shield"), 15.0, 0.0001, "Escudo de Fase")
	t.eq(b.breakdown("damage")[0]["source"], "talent:off_power", "origem rastreável")
	TalentTree.apply_profile(b, p)
	t.near(b.value("damage"), 1.15, 0.0001, "reaplicar não duplica")


func test_mechanics() -> void:
	var p := _rich_profile()
	TalentTree.buy(p, &"tec_nanites")
	TalentTree.buy(p, &"tec_analyzer")
	TalentTree.buy(p, &"tec_reroll")
	TalentTree.buy(p, &"tec_reroll")
	t.eq(int(TalentTree.mechanic(p, "rerolls")), 2, "rerolagens extras")
	t.eq(int(TalentTree.mechanic(p, "revive")), 0, "sem revive")


func test_player_starts_run_with_talents() -> void:
	var keep := SaveService.profile
	var p := _rich_profile()
	TalentTree.buy(p, &"mob_thrusters")
	TalentTree.buy(p, &"en_capacitor")
	TalentTree.buy(p, &"en_field")
	TalentTree.buy(p, &"en_overclock")
	TalentTree.buy(p, &"def_plating")
	TalentTree.buy(p, &"def_shield")
	TalentTree.buy(p, &"def_second_core")
	SaveService.profile = p
	var pl: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(pl)
	t.near(pl.move_speed, 260.0 * 1.04, 0.5, "velocidade com Propulsores")
	t.eq(pl.inventory.level_of(&"pulse"), 2, "Overclock: arma inicial no nível 2")
	t.near(pl.health.shield, 15.0, 0.01, "começa com escudo cheio")
	t.eq(pl.revives_left, 1, "Núcleo Reserva")
	# Núcleo Reserva: a primeira destruição revive
	var died := [0]
	var cb := func() -> void: died[0] += 1
	EventBus.player_died.connect(cb)
	pl.health.invulnerable = false
	pl.health.shield = 0.0
	pl.health.take_damage(9999.0)
	t.eq(died[0], 0, "não morreu: revive")
	t.near(pl.health.health, pl.health.max_health * 0.5, 0.5, "volta com metade da vida")
	pl.invulnerable = false
	pl.health.invulnerable = false
	pl.health.take_damage(9999.0)
	t.eq(died[0], 1, "segunda destruição é a derrota")
	EventBus.player_died.disconnect(cb)
	pl.free()
	SaveService.profile = keep
