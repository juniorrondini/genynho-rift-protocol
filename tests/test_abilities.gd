extends TestCase
## Issue #25: habilidade ativa (Sobrecarga, com recarga no HUD) e 6 passivas com efeito medido.

var _root: Node2D


func before_each() -> void:
	_root = Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_root)


func after_each() -> void:
	if is_instance_valid(_root):
		_root.free()
	_root = null
	(Engine.get_main_loop() as SceneTree).paused = false


func _frames(n: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for i in n:
		await tree.physics_frame


func _player() -> Player:
	var p: Player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate()
	_root.add_child(p)
	return p


func _enemy(pos: Vector2, hp: float = 1000.0) -> Enemy:
	var e: Enemy = (load("res://scenes/enemies/enemy.tscn") as PackedScene).instantiate()
	e.position = pos
	_root.add_child(e)
	e.set_physics_process(false)
	e.health.max_health = hp
	e.health.revive()
	return e


func _passive(id: String) -> PassiveDef:
	return load("res://data/passives/%s.tres" % id) as PassiveDef


func test_data_is_valid() -> void:
	var ov := load("res://data/abilities/overload.tres") as AbilityDef
	t.eq(ov.validate(), PackedStringArray(), "Sobrecarga válida")
	var pool := load("res://data/progression/upgrade_pool.tres") as UpgradePool
	t.eq(pool.validate(), PackedStringArray(), "pool válido com passivas")
	t.check(pool.passives.size() >= 6, "≥ 6 passivas (%d)" % pool.passives.size())
	var effects := {}
	for ps in pool.passives:
		effects[ps.effect] = true
		t.check(not ps.describe(1).contains("{"), "%s: texto sem marcador" % ps.id)
	t.eq(effects.size(), pool.passives.size(), "cada passiva com um efeito diferente")
	t.eq((load("res://data/characters/genynho.tres") as CharacterDef).ability, ov, "Genynho tem a Sobrecarga")


func test_overload_hits_area_and_starts_cooldown() -> void:
	var p := _player()
	await _frames(1)
	t.check(p.ability.def != null, "habilidade ligada ao jogador")
	var near := _enemy(Vector2(180, 40))
	var far := _enemy(Vector2(700, 0))
	var hp_near := near.health.health
	var hp_far := far.health.health
	var cdr0 := p.stats.block.value("cooldown_reduction")
	t.check(p.ability.try_cast(), "usou")
	t.check(near.health.health < hp_near, "inimigo no raio levou dano (%.0f)" % (hp_near - near.health.health))
	t.eq(far.health.health, hp_far, "fora do raio, nada")
	t.eq(p.ability.last_hits, 1, "um atingido")
	t.near(p.ability.cooldown_left, p.ability.def.cooldown * (1.0 - cdr0), 0.001, "recarga cheia")
	t.near(p.ability.ratio(), 1.0, 0.001, "HUD: recarga cheia")
	t.check(not p.ability.try_cast(), "em recarga não usa")
	t.near(p.stats.block.value("cooldown_reduction"), cdr0 + p.ability.def.buff_cooldown_reduction, 0.001, "sobrecarga: Recarga a mais")
	p.ability._physics_process(p.ability.def.buff_duration + 0.01)
	t.near(p.stats.block.value("cooldown_reduction"), cdr0, 0.001, "buff acaba")
	p.ability._physics_process(p.ability.def.cooldown)
	t.check(p.ability.ready_to_cast(), "recarga termina")


func test_ability_key_and_hud_slot() -> void:
	var has_key := false
	for ev in InputMap.action_get_events(&"ability"):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_Q or ev is InputEventKey and (ev as InputEventKey).keycode == KEY_Q:
			has_key = true
		t.check(not (ev is InputEventKey and ((ev as InputEventKey).keycode == KEY_E or (ev as InputEventKey).physical_keycode == KEY_E)),
			"E fica só para interagir")
	t.check(has_key, "Q usa a habilidade")


func test_energy_surge_refunds_cooldown() -> void:
	var p := _player()
	await _frames(1)
	p.passives.add(_passive("energy_surge"))
	p.passives.add(_passive("energy_surge"))
	var e := _enemy(Vector2(2000, 0))
	p.ability.try_cast()
	var before := p.ability.cooldown_left
	EventBus.enemy_killed.emit(e, 1)
	t.near(before - p.ability.cooldown_left, _passive("energy_surge").value(2), 0.001, "abate reduz a recarga (nv 2)")


func test_data_siphon_heals_on_kill() -> void:
	var p := _player()
	await _frames(1)
	p.passives.add(_passive("data_siphon"))
	p.health.take_damage(30.0)
	var hp := p.health.health
	EventBus.enemy_killed.emit(_enemy(Vector2(2000, 0)), 1)
	t.near(p.health.health - hp, _passive("data_siphon").value(1), 0.001, "abate cura")


func test_fragmentation_damages_neighbours_only() -> void:
	var p := _player()
	await _frames(1)
	p.passives.add(_passive("fragmentation"))
	var victim := _enemy(Vector2(400, 0), 10.0)
	var near := _enemy(Vector2(460, 20))
	var far := _enemy(Vector2(900, 0))
	var hp_near := near.health.health
	var hp_far := far.health.health
	victim.health.take_damage(999.0, p)
	t.check(near.health.health < hp_near, "vizinho levou estilhaço (%.0f)" % (hp_near - near.health.health))
	t.eq(far.health.health, hp_far, "longe, nada")
	t.check(float(p.passives.totals.get(&"fragmentation", 0.0)) > 0.0, "dano contabilizado")
	# morte por estilhaço não estilhaça de novo
	var weak := _enemy(Vector2(1400, 0), 1.0)
	var witness := _enemy(Vector2(1440, 10))
	var hp_w := witness.health.health
	var chain := _enemy(Vector2(1380, 0), 5.0)
	chain.health.take_damage(999.0, p)   # estilhaça e mata `weak`, que não pode estilhaçar
	t.check(weak.dead, "estilhaço matou o fraco")
	var direct := hp_w - witness.health.health
	t.check(direct > 0.0 and direct <= _passive("fragmentation").value(1) * 1.6, "sem estilhaço em cadeia (%.0f)" % direct)


func test_thermal_core_burns_over_time() -> void:
	var p := _player()
	await _frames(1)
	p.passives.add(_passive("thermal_core"))
	var e := _enemy(Vector2(300, 0))
	var atk := Damage.Attack.new()
	atk.base = 5.0
	atk.crit_chance = 0.0
	e.hurtbox.receive(atk, Vector2.RIGHT, p, RandomNumberGenerator.new())
	t.check(p.passives.burning.has(e), "acerto acende a queimadura")
	var hp := e.health.health
	await _frames(70)
	t.check(e.health.health < hp, "queima depois do acerto (%.1f)" % (hp - e.health.health))
	t.check(float(p.passives.totals.get(&"thermal_core", 0.0)) > 0.0, "dano de queimadura contabilizado")
	await _frames(150)
	t.check(not p.passives.burning.has(e), "queimadura acaba (não se renova sozinha)")


func test_reactive_shield_and_dash_echo() -> void:
	var p := _player()
	await _frames(1)
	var max0 := p.health.max_shield
	p.passives.add(_passive("reactive_shield"))
	t.near(p.health.max_shield - max0, _passive("reactive_shield").value(1), 0.001, "escudo máximo a mais")
	p.health.take_damage(p.health.shield)   # gasta o escudo
	var sh := p.health.shield
	p.passives.add(_passive("dash_echo"))
	var e := _enemy(p.global_position + Vector2(60, 10))
	var hp := e.health.health
	p.request_dash()
	await _frames(2)
	t.check(p.health.shield > sh, "dash recarrega escudo (%.0f → %.0f)" % [sh, p.health.shield])
	t.check(e.health.health < hp, "eco do dash atingiu quem estava perto")


func test_level_up_offers_passives() -> void:
	var p := _player()
	await _frames(1)
	var d := UpgradeDrafter.new()
	var opts := d.eligible(p.inventory, p.stats, 2)
	var passive_ids := {}
	for o in opts:
		if o["kind"] == UpgradeDrafter.Kind.PASSIVE:
			passive_ids[(o["def"] as PassiveDef).id] = true
	t.check(passive_ids.size() >= 6, "passivas no sorteio (%d)" % passive_ids.size())
	var none := 0
	for o in d.eligible(p.inventory, p.stats, 1):
		if o["kind"] == UpgradeDrafter.Kind.PASSIVE:
			none += 1
	t.eq(none, 0, "a partir do nível 2")
	var echo := _passive("dash_echo")
	var card := {"kind": UpgradeDrafter.Kind.PASSIVE, "def": echo, "rarity": 0}
	var info := d.describe(card, p.inventory, p.stats)
	t.eq(info["footer"], "Nv 0 → 1 / 3", "rodapé de nível")
	t.check((info["lines"] as Array).size() == 1 and String(info["lines"][0]).contains("18"), "efeito com número: %s" % info["lines"])
	for i in echo.max_level():
		d.apply(card, p)
	t.eq(p.stats.level_of(&"dash_echo"), 3, "três escolhas")
	for o in d.eligible(p.inventory, p.stats, 9):
		t.check(o["def"] != echo, "no máximo, sai do sorteio")
