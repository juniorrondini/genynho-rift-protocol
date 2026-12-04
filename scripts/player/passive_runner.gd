class_name PassiveRunner
extends Node
## Passivas da run (Issue #25), filho do `Player`. O nível de cada passiva fica em
## `player.stats.levels` (mesmo registro das melhorias, vai para o resumo da run); aqui ficam os
## efeitos, ligados a abates (`EventBus.enemy_killed`), acertos (`EventBus.enemy_hit`) e ao dash.
## Dano das passivas usa fontes próprias (`frag_source`, `burn_source`, `echo_source`) para não
## realimentar a si mesmo (estilhaço não estilhaça, queimadura não renova queimadura).

const SHARD := preload("res://assets/effects/crystal_shard.png")
const SPARK := preload("res://assets/effects/spark_cyan.png")
const BURN_TICK: float = 0.5
const SHIELD_SOURCE := "passive:reactive_shield"
const C_FRAG := Color("#E15BFF")
const C_BURN := Color("#FF8A3D")
const C_ECHO := Color("#7FF3FF")

var player: Player
var defs: Dictionary = {}          # id -> PassiveDef escolhida
var frag_source := Node.new()
var burn_source := Node.new()
var echo_source := Node.new()
## inimigo -> {left, dps, tick}
var burning: Dictionary = {}
## Totais da run (testes e telemetria): dano causado e cura por passiva.
var totals: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	frag_source.name = "Fragmentation"
	burn_source.name = "ThermalCore"
	echo_source.name = "DashEcho"
	for n in [frag_source, burn_source, echo_source]:
		add_child(n)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.enemy_hit.connect(_on_enemy_hit)


func setup(p: Player) -> void:
	player = p
	player.dashed.connect(_on_dashed)


func level(id: StringName) -> int:
	return player.stats.level_of(id) if player != null else 0


## Nível da passiva com o efeito `e` (0 = não tem).
func level_of_effect(e: PassiveDef.Effect) -> int:
	for id: StringName in defs:
		if (defs[id] as PassiveDef).effect == e:
			return level(id)
	return 0


func _def_of(e: PassiveDef.Effect) -> PassiveDef:
	for id: StringName in defs:
		if (defs[id] as PassiveDef).effect == e:
			return defs[id]
	return null


## Escolha no level up: +1 nível (até o máximo).
func add(def: PassiveDef) -> void:
	if level(def.id) >= def.max_level():
		return
	defs[def.id] = def
	player.stats.levels[def.id] = level(def.id) + 1
	if def.effect == PassiveDef.Effect.REACTIVE_SHIELD:
		player.stats.block.remove_source(SHIELD_SOURCE)
		player.stats.block.add_new("shield", StatModifier.Kind.FLAT, def.value(level(def.id)), SHIELD_SOURCE)
		player.apply_stats()
		player.health.restore_shield(def.value(level(def.id)))


func _count(id: StringName, amount: float) -> void:
	totals[id] = float(totals.get(id, 0.0)) + amount


func _alive() -> bool:
	return player != null and is_instance_valid(player) and not player.health.is_dead()


func _on_enemy_killed(enemy: Node2D, _xp: int) -> void:
	if not _alive() or enemy == null:
		return
	burning.erase(enemy)
	var surge := _def_of(PassiveDef.Effect.ENERGY_SURGE)
	if surge != null and player.ability != null:
		player.ability.refund(surge.value(level(surge.id)))
		_count(surge.id, surge.value(level(surge.id)))
	var siphon := _def_of(PassiveDef.Effect.DATA_SIPHON)
	if siphon != null:
		_count(siphon.id, player.health.heal(siphon.value(level(siphon.id))))
	var frag := _def_of(PassiveDef.Effect.FRAGMENTATION)
	if frag != null and enemy.get_meta(&"killer", null) != frag_source and is_instance_valid(enemy):
		_shatter(frag, enemy)


func _shatter(frag: PassiveDef, enemy: Node2D) -> void:
	var lv := level(frag.id)
	var at := enemy.global_position
	var atk := _attack(frag.value(lv), Damage.Type.PHYSICAL)
	atk.knockback = 120.0
	var hits := AbilityRunner.area_damage(get_tree(), at, frag.value2(lv), atk, frag_source, _rng, enemy)
	_count(frag.id, frag.value(lv) * hits.size())
	_shards_fx(enemy.get_parent(), at, frag.value2(lv), 3 + lv)


func _on_enemy_hit(enemy: Node2D, info: Damage) -> void:
	if not _alive() or info == null or info.source == burn_source:
		return
	var thermal := _def_of(PassiveDef.Effect.THERMAL_CORE)
	if thermal == null or enemy == null or enemy.get(&"dead") == true:
		return
	var lv := level(thermal.id)
	var b: Dictionary = burning.get(enemy, {"tick": BURN_TICK})
	b["left"] = thermal.value2(lv)
	b["dps"] = thermal.value(lv)
	burning[enemy] = b


## Queimadura vinda de fora das passivas (Coroa Solar, #26): renova e fica com o maior dano.
func ignite(enemy: Node2D, dps: float, duration: float) -> void:
	if enemy == null or enemy.get(&"dead") == true or dps <= 0.0:
		return
	var b: Dictionary = burning.get(enemy, {"tick": BURN_TICK, "dps": 0.0, "left": 0.0})
	b["dps"] = maxf(float(b["dps"]), dps)
	b["left"] = maxf(float(b["left"]), duration)
	burning[enemy] = b


func _physics_process(delta: float) -> void:
	if burning.is_empty():
		return
	var thermal := _def_of(PassiveDef.Effect.THERMAL_CORE)
	for enemy: Variant in burning.keys():
		var e := enemy as Node2D
		if e == null or not is_instance_valid(e) or e.get(&"dead") == true:
			burning.erase(enemy)
			continue
		var b: Dictionary = burning[enemy]
		b["left"] = float(b["left"]) - delta
		b["tick"] = float(b["tick"]) - delta
		if float(b["tick"]) <= 0.0:
			b["tick"] = BURN_TICK
			var hb := e.get(&"hurtbox") as HurtboxComponent
			if hb != null:
				var info := hb.receive(_attack(float(b["dps"]) * BURN_TICK, Damage.Type.ENERGY), Vector2.ZERO, burn_source, _rng)
				if info != null and thermal != null:
					_count(thermal.id, info.amount)
				_ember_fx(e)
		if float(b["left"]) <= 0.0:
			burning.erase(enemy)


func _on_dashed() -> void:
	if not _alive():
		return
	var shield := _def_of(PassiveDef.Effect.REACTIVE_SHIELD)
	if shield != null:
		_count(shield.id, player.health.restore_shield(shield.value2(level(shield.id))))
	var echo := _def_of(PassiveDef.Effect.DASH_ECHO)
	if echo != null:
		var lv := level(echo.id)
		var atk := _attack(echo.value(lv), Damage.Type.ENERGY)
		atk.knockback = 200.0
		var at := player.global_position
		var hits := AbilityRunner.area_damage(get_tree(), at, echo.value2(lv), atk, echo_source, _rng)
		_count(echo.id, echo.value(lv) * hits.size())
		AbilityRunner.ring_fx(player.get_parent(), at, echo.value2(lv), C_ECHO, 0.3)


## Ataque das passivas: escala com o Dano do jogador, sem crítico.
func _attack(base: float, type: Damage.Type) -> Damage.Attack:
	var atk := Damage.Attack.new()
	atk.base = base
	atk.type = type
	atk.damage_mult = player.stats.block.value("damage") if player != null else 1.0
	atk.crit_chance = 0.0
	return atk


func _shards_fx(parent: Node, at: Vector2, radius: float, count: int) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	AbilityRunner.ring_fx(parent, at, radius, C_FRAG, 0.28)
	for k in count:
		var s := Sprite2D.new()
		s.texture = SHARD
		s.offset = Vector2(0, -SHARD.get_height() * 0.5)
		s.scale = Vector2.ONE * 0.32
		s.global_position = at + Vector2(0, -30)
		var a := TAU * (float(k) + _rng.randf() * 0.4) / float(count)
		s.rotation = a + PI * 0.5
		s.modulate = Color(1.3, 1.1, 1.4)
		parent.add_child(s)
		var dest := at + Vector2(cos(a), sin(a) * 0.5) * radius * 0.85
		var tw := s.create_tween().set_parallel()
		tw.tween_property(s, ^"global_position", dest, 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(s, ^"modulate:a", 0.0, 0.4).set_delay(0.12)
		tw.chain().tween_callback(s.queue_free)


func _ember_fx(e: Node2D) -> void:
	var s := Sprite2D.new()
	s.texture = SPARK
	s.modulate = C_BURN * Color(1.8, 1.6, 1.4)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	s.material = mat
	s.scale = Vector2.ONE * 1.4
	s.position = Vector2(_rng.randf_range(-18.0, 18.0), -50.0)
	e.add_child(s)
	var tw := s.create_tween().set_parallel()
	tw.tween_property(s, ^"position:y", s.position.y - 40.0, 0.45)
	tw.tween_property(s, ^"modulate:a", 0.0, 0.45)
	tw.chain().tween_callback(s.queue_free)
