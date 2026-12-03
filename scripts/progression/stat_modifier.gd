class_name StatModifier
extends RefCounted
## Um modificador de atributo (Issue #23) com origem rastreável.
##   FLAT      soma ao valor base            (+15 de vida)
##   INCREASED soma às porcentagens aumentadas (+10% e +20% = ×1,30)
##   MORE      multiplica separadamente       (+10% e +20% = ×1,10 × 1,20)
## `source` identifica quem deu o modificador: "talent:core_a", "upgrade:might", "item:x".

enum Kind { FLAT, INCREASED, MORE }

const KIND_NAMES: PackedStringArray = ["flat", "inc", "more"]

var stat: String
var kind: Kind
var value: float
var source: String


func _init(p_stat: String = "", p_kind: Kind = Kind.FLAT, p_value: float = 0.0, p_source: String = "") -> void:
	stat = p_stat
	kind = p_kind
	value = p_value
	source = p_source


static func kind_from_name(n: String) -> Kind:
	var i := KIND_NAMES.find(n)
	return (i as Kind) if i >= 0 else Kind.FLAT


func describe() -> Dictionary:
	return {"stat": stat, "kind": KIND_NAMES[kind], "value": value, "source": source}
