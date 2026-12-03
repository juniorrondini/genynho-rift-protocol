class_name TestCase
extends RefCounted
## Base para testes: herde e escreva métodos test_*.

var t: TestContext


func set_context(ctx: TestContext) -> void:
	t = ctx
