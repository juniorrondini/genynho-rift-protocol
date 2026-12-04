extends TestCase
## Temporário (#44): falha de propósito para provar que o CI bloqueia o merge.


func test_gate_must_fail() -> void:
	assert_eq(1, 2, "falha proposital")
