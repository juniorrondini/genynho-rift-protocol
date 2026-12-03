extends TestCase
## Issue #16: fórmula de dano.


func _rng(seed_value: int = 1) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r


func _atk(base: float) -> Damage.Attack:
	var a := Damage.Attack.new()
	a.base = base
	a.crit_chance = 0.0
	return a


func test_base_and_multipliers() -> void:
	var a := _atk(10.0)
	a.flat_bonus = 2.0
	a.damage_mult = 1.5
	t.eq(Damage.compute(a, {}, _rng()).amount, 18.0, "(10+2)*1.5")


func test_critical_always_and_never() -> void:
	var a := _atk(10.0)
	a.crit_chance = 1.0
	a.crit_mult = 2.0
	var d := Damage.compute(a, {}, _rng())
	t.check(d.critical, "crítico com 100%")
	t.eq(d.amount, 20.0, "crítico dobra")
	a.crit_chance = 0.0
	t.check(not Damage.compute(a, {}, _rng()).critical, "sem crítico com 0%")


func test_crit_rate_is_statistically_right() -> void:
	var a := _atk(10.0)
	a.crit_chance = 0.25
	var r := _rng(99)
	var crits := 0
	for i in 4000:
		if Damage.compute(a, {}, r).critical:
			crits += 1
	t.check(absf(crits / 4000.0 - 0.25) < 0.03, "taxa de crítico ~25%% (%d/4000)" % crits)


func test_resistance_weakness_and_cap() -> void:
	var a := _atk(100.0)
	a.type = Damage.Type.CORRUPTION
	t.eq(Damage.compute(a, {Damage.Type.CORRUPTION: 0.5}, _rng()).amount, 50.0, "50% de resistência")
	t.eq(Damage.compute(a, {Damage.Type.CORRUPTION: -0.25}, _rng()).amount, 125.0, "fraqueza amplia")
	t.eq(Damage.compute(a, {Damage.Type.CORRUPTION: 5.0}, _rng()).amount, 20.0, "resistência limitada a 80%")
	t.eq(Damage.compute(a, {Damage.Type.ENERGY: 0.9}, _rng()).amount, 100.0, "resistência de outro tipo não afeta")


func test_minimum_and_knockback() -> void:
	var a := _atk(0.2)
	a.knockback = 150.0
	var d := Damage.compute(a, {}, _rng(), Vector2(3, 4))
	t.eq(d.amount, Damage.MIN_DAMAGE, "dano mínimo")
	t.check(d.knockback.is_equal_approx(Vector2(90, 120)), "knockback na direção do golpe (%s)" % str(d.knockback))


func test_deterministic_with_seed() -> void:
	var a := _atk(10.0)
	a.crit_chance = 0.5
	var r1 := _rng(7)
	var r2 := _rng(7)
	for i in 50:
		t.eq(Damage.compute(a, {}, r1).amount, Damage.compute(a, {}, r2).amount, "mesma seed, mesmo resultado")
