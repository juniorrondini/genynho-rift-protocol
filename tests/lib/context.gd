class_name TestContext
extends RefCounted
## Coleta falhas de asserção de um teste.

var errors: Array[String] = []


func check(cond: bool, msg: String) -> void:
	if not cond:
		errors.append(msg)


func eq(a: Variant, b: Variant, msg: String = "") -> void:
	if a != b:
		errors.append("%s esperado=%s obtido=%s" % [msg, str(b), str(a)])


func near(a: float, b: float, tolerance: float, msg: String = "") -> void:
	if absf(a - b) > tolerance:
		errors.append("%s esperado=%s±%s obtido=%s" % [msg, str(b), str(tolerance), str(a)])
