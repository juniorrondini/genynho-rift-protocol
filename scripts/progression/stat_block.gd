class_name StatBlock
extends RefCounted
## Bloco de atributos (Issue #23): valor base + modificadores de várias fontes.
## Ordem de cálculo (fixa, testada):
##     valor = (base + Σ flat) × (1 + Σ increased) × Π (1 + more)   → limitado a [min, max]
## Cada modificador tem origem (`source`): talentos, melhorias da run, itens. `remove_source`
## tira tudo de uma origem; `breakdown` mostra de onde vem o valor. Toda mudança emite `changed`
## com o atributo (quem usa o valor recalcula ao ouvir o sinal).

signal changed(stat: String)

## atributo -> {label, fmt, base, min, max}
## fmt: "rel" (porcentagem sobre o base: +12%), "pct" (fração absoluta: 15%), "flat" (+15),
##      "rate" (+0,4/s).
const DEFS: Dictionary = {
	"max_health": {"label": "Vida máxima", "fmt": "flat", "base": 100.0, "min": 1.0, "max": INF},
	"shield": {"label": "Escudo", "fmt": "flat", "base": 0.0, "min": 0.0, "max": INF},
	"damage": {"label": "Dano", "fmt": "rel", "base": 1.0, "min": 0.1, "max": INF},
	"move_speed": {"label": "Velocidade", "fmt": "rel", "base": 260.0, "min": 60.0, "max": INF},
	"crit_chance": {"label": "Chance de crítico", "fmt": "pct", "base": 0.0, "min": 0.0, "max": 0.75},
	"crit_mult": {"label": "Dano crítico", "fmt": "rel", "base": 1.0, "min": 1.0, "max": INF},
	"area": {"label": "Área", "fmt": "rel", "base": 1.0, "min": 0.4, "max": 3.0},
	"cooldown_reduction": {"label": "Recarga", "fmt": "pct", "base": 0.0, "min": 0.0, "max": 0.6},
	"luck": {"label": "Sorte", "fmt": "flat_dec", "base": 0.0, "min": 0.0, "max": 5.0},
	"pickup_radius": {"label": "Raio de coleta", "fmt": "rel", "base": 90.0, "min": 20.0, "max": INF},
	"regen": {"label": "Regeneração", "fmt": "rate", "base": 0.0, "min": 0.0, "max": INF},
	"resist_physical": {"label": "Resistência física", "fmt": "pct", "base": 0.0, "min": -1.0, "max": 0.75},
	"resist_energy": {"label": "Resistência a energia", "fmt": "pct", "base": 0.0, "min": -1.0, "max": 0.75},
	"resist_corruption": {"label": "Resistência à corrupção", "fmt": "pct", "base": 0.0, "min": -1.0, "max": 0.75},
	"dash_cooldown": {"label": "Recarga do dash", "fmt": "rel", "base": 1.0, "min": 0.3, "max": INF},
	"xp_gain": {"label": "Ganho de XP", "fmt": "rel", "base": 1.0, "min": 0.1, "max": INF},
	"fragment_gain": {"label": "Fragmentos", "fmt": "rel", "base": 1.0, "min": 0.1, "max": INF},
}

var bases: Dictionary = {}
var _mods: Array[StatModifier] = []
var _cache: Dictionary = {}


static func has_stat(stat: String) -> bool:
	return DEFS.has(stat)


func set_base(stat: String, value: float) -> void:
	assert(DEFS.has(stat), "atributo desconhecido: %s" % stat)
	if bases.has(stat) and is_equal_approx(float(bases[stat]), value):
		return
	bases[stat] = value
	_dirty(stat)


func base(stat: String) -> float:
	return float(bases.get(stat, DEFS[stat]["base"]))


func add(m: StatModifier) -> void:
	assert(DEFS.has(m.stat), "atributo desconhecido: %s" % m.stat)
	_mods.append(m)
	_dirty(m.stat)


func add_new(stat: String, kind: StatModifier.Kind, value: float, source: String) -> StatModifier:
	var m := StatModifier.new(stat, kind, value, source)
	add(m)
	return m


## Remove todos os modificadores de `source` (ex.: redistribuir talentos). Retorna quantos.
func remove_source(source: String) -> int:
	var touched := {}
	var kept: Array[StatModifier] = []
	for m in _mods:
		if m.source == source:
			touched[m.stat] = true
		else:
			kept.append(m)
	var n := _mods.size() - kept.size()
	_mods = kept
	for s: String in touched:
		_dirty(s)
	return n


## Remove os modificadores cujas origens começam com `prefix` (ex.: "talent:").
func remove_prefix(prefix: String) -> int:
	var sources := {}
	for m in _mods:
		if m.source.begins_with(prefix):
			sources[m.source] = true
	var n := 0
	for s: String in sources:
		n += remove_source(s)
	return n


func value(stat: String) -> float:
	if _cache.has(stat):
		return _cache[stat]
	var flat := 0.0
	var inc := 0.0
	var more := 1.0
	for m in _mods:
		if m.stat != stat:
			continue
		match m.kind:
			StatModifier.Kind.FLAT:
				flat += m.value
			StatModifier.Kind.INCREASED:
				inc += m.value
			StatModifier.Kind.MORE:
				more *= 1.0 + m.value
	var d: Dictionary = DEFS[stat]
	var v := (base(stat) + flat) * maxf(0.0, 1.0 + inc) * more
	v = clampf(v, float(d["min"]), float(d["max"]))
	_cache[stat] = v
	return v


## Diferença em relação ao base, no formato do atributo: "rel" vira fração (+0,12 = +12%).
func bonus(stat: String) -> float:
	var b := base(stat)
	if DEFS[stat]["fmt"] == "rel":
		return value(stat) / b - 1.0 if b != 0.0 else 0.0
	return value(stat) - b


## De onde vem o valor: [{source, kind, value}] do atributo.
func breakdown(stat: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for m in _mods:
		if m.stat == stat:
			out.append(m.describe())
	return out


func modifiers() -> Array[StatModifier]:
	return _mods.duplicate()


## Cópia independente (prévia de uma escolha sem mexer no original).
func duplicate_block() -> StatBlock:
	var c := StatBlock.new()
	c.bases = bases.duplicate()
	for m in _mods:
		c._mods.append(StatModifier.new(m.stat, m.kind, m.value, m.source))
	return c


func _dirty(stat: String) -> void:
	_cache.erase(stat)
	changed.emit(stat)


static func label(stat: String) -> String:
	return DEFS[stat]["label"] if DEFS.has(stat) else stat


## Texto de um bônus: "+12%", "15%", "+15", "+0,4/s", "+1,5".
static func format_bonus(stat: String, v: float) -> String:
	var fmt: String = DEFS[stat]["fmt"] if DEFS.has(stat) else "flat"
	var sign := "+" if v >= 0.0 else "−"
	var a := absf(v)
	match fmt:
		"rel", "pct":
			return "%s%d%%" % [sign, roundi(a * 100.0)]
		"rate":
			return ("%s%.1f/s" % [sign, a]).replace(".", ",")
		"flat_dec":
			return ("%s%.1f" % [sign, a]).replace(".", ",")
	return "%s%d" % [sign, roundi(a)]
