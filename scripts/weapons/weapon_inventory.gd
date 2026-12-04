class_name WeaponInventory
extends Node
## Armas do jogador (Issue #24): até MAX_SLOTS armas, cada uma com nível 1..5. Cada arma tem um
## executor pelo padrão (projétil: o Player dispara; órbita: OrbitExecutor; raio: ChainExecutor).
## O nível vira valores pela `WeaponDef.at_level`; os executores recebem a cópia nivelada.

signal changed

const MAX_SLOTS: int = 4

## [{base: WeaponDef, level: int, stats: WeaponDef, executor: Node}]
var slots: Array[Dictionary] = []
var player: Node2D
## Modificadores globais das melhorias (PlayerStats.weapon_mods): damage_mult, cooldown_reduction,
## crit_chance_add. Aplicados sobre o nível de cada arma.
var mods: Dictionary = {}


func _init(owner_player: Node2D = null) -> void:
	player = owner_player


func has(id: StringName) -> bool:
	return _find(id) >= 0


func level_of(id: StringName) -> int:
	var i := _find(id)
	return slots[i]["level"] if i >= 0 else 0


func stats_of(id: StringName) -> WeaponDef:
	var i := _find(id)
	return slots[i]["stats"] if i >= 0 else null


func is_full() -> bool:
	return slots.size() >= MAX_SLOTS


## Pode receber `def` agora (nova com espaço livre, ou já tem e não está no nível máximo).
func can_take(def: WeaponDef) -> bool:
	var i := _find(def.id)
	if i >= 0:
		return slots[i]["level"] < def.max_level()
	return not is_full()


## Adiciona a arma (nível 1) ou sobe o nível se já a tem. Retorna o nível resultante (0 = recusado).
func add(def: WeaponDef) -> int:
	var i := _find(def.id)
	if i >= 0:
		return level_up(def.id)
	if is_full():
		return 0
	slots.append({"base": def, "level": 1, "stats": leveled(def, 1), "executor": null})
	_attach(slots.size() - 1)
	_emit()
	return 1


func level_up(id: StringName) -> int:
	var i := _find(id)
	if i < 0:
		return 0
	var s := slots[i]
	var base: WeaponDef = s["base"]
	if s["level"] >= base.max_level():
		return s["level"]
	s["level"] += 1
	_restat(i)
	_emit()
	return s["level"]


## Valores de `base` no nível `level` com os modificadores globais.
func leveled(base: WeaponDef, level: int) -> WeaponDef:
	var w := base.at_level(level)
	w.damage *= 1.0 + float(mods.get("damage_mult", 0.0))
	w.cooldown *= 1.0 - float(mods.get("cooldown_reduction", 0.0))
	w.crit_chance = minf(1.0, w.crit_chance + float(mods.get("crit_chance_add", 0.0)))
	w.crit_mult *= float(mods.get("crit_mult", 1.0))
	var area := float(mods.get("area", 1.0))   # área (#23): órbita, alcance do raio, tamanho do projétil
	w.orbit_radius *= area
	w.chain_range *= area
	w.projectile_radius *= area
	w.storm_radius *= area
	w.vortex_radius *= area
	return w


## Troca os modificadores globais e recalcula todas as armas.
func set_modifiers(m: Dictionary) -> void:
	mods = m.duplicate()
	for i in slots.size():
		_restat(i)
	_emit()


func _restat(i: int) -> void:
	var s := slots[i]
	s["stats"] = leveled(s["base"], s["level"])
	var ex: Node = s["executor"]
	if ex != null and ex.has_method(&"set_stats"):
		ex.call(&"set_stats", s["stats"])


## Evolução (#26): troca a arma `from_id` por `result` (nível 1, mesmo slot), com executor novo.
func evolve(from_id: StringName, result: WeaponDef) -> bool:
	var i := _find(from_id)
	if i < 0 or result == null:
		return false
	var ex: Variant = slots[i]["executor"]
	if is_instance_valid(ex):
		(ex as Node).queue_free()
	slots[i] = {"base": result, "level": 1, "stats": leveled(result, 1), "executor": null}
	_attach(i)
	_emit()
	return true


## Arma de projétil principal (a que o Player dispara por mira/auto).
func primary() -> WeaponDef:
	for s in slots:
		if (s["stats"] as WeaponDef).pattern == WeaponDef.Pattern.PROJECTILE:
			return s["stats"]
	return null


## Debug/vitrine: `--weapons=pulse:3,orbit:2,chain:1`.
func apply_debug_args() -> void:
	for a in OS.get_cmdline_user_args():
		if not a.begins_with("--weapons="):
			continue
		for part in a.get_slice("=", 1).split(","):
			var bits := part.split(":")
			var path := "res://data/weapons/%s.tres" % bits[0]
			if not ResourceLoader.exists(path):
				push_warning("arma desconhecida: %s" % bits[0])
				continue
			var def: WeaponDef = load(path)
			var target := int(bits[1]) if bits.size() > 1 else 1
			while level_of(def.id) < target and add(def) > 0:
				pass


func _find(id: StringName) -> int:
	for i in slots.size():
		if (slots[i]["base"] as WeaponDef).id == id:
			return i
	return -1


func _attach(i: int) -> void:
	var stats: WeaponDef = slots[i]["stats"]
	var ex: Node = null
	match stats.pattern:
		WeaponDef.Pattern.ORBIT:
			ex = OrbitExecutor.new()
		WeaponDef.Pattern.CHAIN:
			ex = ChainExecutor.new()
		WeaponDef.Pattern.VORTEX:
			ex = VortexExecutor.new()
	if ex == null:
		return
	ex.name = "%sExecutor" % String(stats.id).to_pascal_case()
	ex.set(&"player", player)
	ex.call(&"set_stats", stats)
	slots[i]["executor"] = ex
	if player != null:
		player.add_child(ex)


func _emit() -> void:
	changed.emit()
	var info: Array = []
	for s in slots:
		info.append({"id": (s["base"] as WeaponDef).id, "icon": (s["base"] as WeaponDef).icon, "level": s["level"]})
	EventBus.weapons_changed.emit(info)


func _notification(what: int) -> void:
	# executores sem jogador (testes/inventário solto) não estão na árvore: liberar junto
	if what == NOTIFICATION_PREDELETE:
		for s in slots:
			var ex: Variant = s["executor"]
			if is_instance_valid(ex) and (ex as Node).get_parent() == null:
				(ex as Node).free()
